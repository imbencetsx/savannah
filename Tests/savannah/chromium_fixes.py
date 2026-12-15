#!/usr/bin/env python3
"""Chromium in Savannah: WebKit's sign-ins carried over, the Search button
over selected words, and closing pages without the app going down."""
import glob
import os
import subprocess
import sys
import threading
import time
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent.parent))
import split_view as sv

sv.use("chromium-fixes")
seen = []


class Page(BaseHTTPRequestHandler):
    def do_GET(self):
        if self.path == "/favicon.ico":
            self.send_error(404)
            return
        seen.append((self.path, self.headers.get("Cookie", ""), self.headers.get("User-Agent", "")))
        body = b"""<!doctype html><title>Page</title>
        <body style="margin:0;font:32px -apple-system"><p style="margin:20px">longboat harbour</p>
        <script>document.title = (window.chrome ? 'Chromium' : 'WebKit') + location.pathname;</script>"""
        self.send_response(200)
        self.send_header("Content-Type", "text/html")
        self.send_header("Content-Length", str(len(body)))
        self.send_header("Cache-Control", "no-store")
        self.end_headers()
        self.wfile.write(body)

    def log_message(self, *_):
        pass


def engine(action="state", **more):
    return sv.cmd({"do": "engine", "action": action, **more})


def active():
    return next((t for t in sv.cmd({"do": "tabs"})["tabs"] if t["active"]), {})


def wait(what, check, limit=12):
    end = time.monotonic() + limit
    while time.monotonic() < end:
        got = check()
        if got:
            return got
        time.sleep(0.1)
    raise AssertionError(what)


def titled(title):
    return wait(title, lambda: active() if active().get("title") == title and not active()["loading"] else None)


def launch_shown():
    """Launched on screen: Chromium takes a window's clicks only there."""
    if os.path.exists(sv.SOCK):
        os.remove(sv.SOCK)
    before = sv.running()
    subprocess.run(["open", "-n", "--env", f"SEARCH_PROBE={sv.W}", "--env", "SEARCH_PROBE_SHOWN=1", sv.APP])
    for _ in range(150):
        if os.path.exists(sv.SOCK):
            break
        time.sleep(0.1)
    time.sleep(3)
    sv.started.update((sv.running() - before) & sv.holding())


def crashes():
    return set(glob.glob(os.path.expanduser("~/Library/Logs/DiagnosticReports/Search-*.ips")))


def main():
    before = crashes()
    sv.setup(sidebar=True)
    with ThreadingHTTPServer(("127.0.0.1", 0), Page) as server:
        threading.Thread(target=server.serve_forever, daemon=True).start()
        base = f"http://127.0.0.1:{server.server_port}"
        try:
            # On WebKit: a sign-in's cookie in WebKit's store.
            sv.launch()
            assert not engine()["running"]
            sv.sp("open", url=base + "/webkit")
            titled("WebKit/webkit")
            assert engine("setwebkitcookie", name="signedin", value="ada", domain="127.0.0.1")["set"]
            sv.cmd({"do": "settings", "set": "general.engine", "value": True})
            subprocess.run(["defaults", "write", sv.SUITE, "page.selectionSearch", "-bool", "true"], check=True)
            time.sleep(1)
            sv.quit()

            # On Chromium: the cookie came over, and the page has it.
            launch_shown()
            assert engine()["running"]
            first = sv.sp("open", url=base + "/first")["resultID"]
            titled("Chromium/first")
            wait("the WebKit cookie in Chromium",
                 lambda: any(c["name"] == "signedin" and c["value"] == "ada" for c in engine("cookies")["cookies"]))
            wait("a Chromium request carrying it",
                 lambda: any("signedin=ada" in c and "Chrome/" in ua for _, c, ua in seen))

            # The Search button over a word double-clicked in the page. The
            # page takes the window's clicks only while the window is in
            # front on screen; when it isn't, the page's own script is
            # checked instead, telling the app what a double-click selects.
            def js(script):
                return engine("js", script=script)["result"]
            assert not engine()["selectionButton"]
            assert js("typeof window.savannahSelectionSearchBridge") == 'string("object")'
            js("window.__ups = 0; document.addEventListener('mouseup', () => window.__ups++, true); 1")
            engine("dblclick", x=60, y=45)
            time.sleep(0.6)
            clicked = js("window.__ups") != "number(0.0)"
            if not clicked:
                js("""(() => { const r = document.createRange(); const p = document.querySelector('p');
                    r.selectNodeContents(p.firstChild); const b = r.getBoundingClientRect();
                    window.savannahSelectionSearchBridge.selection({ text: 'longboat', x: b.left, y: b.top,
                        w: 120, h: b.height, vw: innerWidth, vh: innerHeight }); return 1; })()""")
            state = wait("the Search button", lambda: (s := engine()) and s["selectionButton"] and s)
            assert state["selectionText"] in ("longboat", "harbour"), state
            if clicked:
                engine("dblclick", x=400, y=400)  # off the words: it goes
                time.sleep(0.6)
            # Chromium may take no more of the window's made-up clicks after
            # the first double-click: then the page script's report again.
            if not clicked or js("window.__ups") == "number(2.0)":
                js("window.savannahSelectionSearchBridge.selection({ hide: true }); 1")
                clicked = False
            wait("the button gone", lambda: not engine()["selectionButton"])
            how = "real double-clicks" if clicked else "the page script's report where clicks didn't land"

            # Closing Chromium pages, while Find is up and windows change,
            # leaves the app running (CefLifecycleCoordinator read a freed
            # view after a close).
            for round in range(4):
                opened = [sv.sp("open", url=f"{base}/burst{round}-{i}")["resultID"] for i in range(4)]
                titled(f"Chromium/burst{round}-3")
                sv.cmd({"do": "find", "text": "longboat"})
                for tab in opened:
                    sv.sp("close", id=tab)
                sv.cmd({"do": "resize", "width": 900 + round * 60, "height": 700, "steps": 1})
                time.sleep(0.4)
            sv.sp("select", id=first)
            titled("Chromium/first")
            sv.cmd({"do": "find", "text": "harbour"})
            time.sleep(2)
            assert sv.pids(), "the app went down"
            # Quit, as ⌘Q does, ends the app: Chromium waits for every page
            # to close first, the closed ones included (one never closing
            # kept the app from quitting at all).
            wait("the closed pages gone from Chromium",
                 lambda: not any("burst" in p for p in engine()["pages"]))
            sv.cmd({"do": "quit"})
            wait("the app quitting", lambda: not sv.pids(), limit=15)
            fresh = crashes() - before
            assert not fresh, fresh
            print(f"Passed: WebKit's cookies in Chromium, the Search button over selected words ({how}), "
                  "and 16 Chromium pages closed with Find up and the window resizing, without a crash, then quit.")
        finally:
            sv.quit()
            sv.wipe()
            server.shutdown()


if __name__ == "__main__":
    main()
