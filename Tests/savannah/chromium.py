#!/usr/bin/env python3
"""Exercise Savannah's real page hosts and engine preference in a disposable world."""
import json
import subprocess
import sys
import threading
import time
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent.parent))
import split_view as sv

sv.use("chromium-browser")
visits = []


class Page(BaseHTTPRequestHandler):
    def do_GET(self):
        if self.path == "/favicon.ico":
            self.send_error(404)
            return
        if self.path == "/unreachable":
            self.close_connection = True
            return
        visits.append((self.path, self.headers.get("User-Agent", "")))
        body = b"""<!doctype html><title>Loading</title>
        <body>longboat longboat<script>
        const engine = window.chrome && navigator.userAgent.includes('Chrome/') ? 'Chromium' : 'WebKit';
        if (location.pathname === "/first") localStorage.setItem("engine", engine);
        document.title = (engine === "WebKit" && localStorage.getItem("engine") === "Chromium"
            ? "Shared storage" : engine) + location.pathname;
        </script>"""
        self.send_response(200)
        self.send_header("Content-Type", "text/html")
        self.send_header("Content-Length", str(len(body)))
        self.send_header("Cache-Control", "no-store")
        self.end_headers()
        self.wfile.write(body)

    def log_message(self, *_):
        pass


def engine(action="state"):
    return sv.cmd({"do": "engine", "action": action})


def active():
    return next((t for t in sv.cmd({"do": "tabs"})["tabs"] if t["active"]), {})


def wait_for(title):
    limit = time.monotonic() + 12
    while time.monotonic() < limit:
        tab = active()
        if tab.get("title") == title and not tab["loading"] and not tab["failure"]:
            return tab
        time.sleep(0.1)
    raise AssertionError((title, active(), engine(), visits))


def choose(enabled):
    reply = sv.cmd({"do": "settings", "set": "general.engine", "value": enabled, "find": "chromium"})
    assert reply["values"]["savannah.chromium"] == enabled
    assert any(row["id"] == "general.engine" for row in reply["found"]), reply["found"]


def main():
    sv.setup(sidebar=True)
    with ThreadingHTTPServer(("127.0.0.1", 0), Page) as server:
        threading.Thread(target=server.serve_forever, daemon=True).start()
        base = f"http://127.0.0.1:{server.server_port}"
        try:
            sv.launch()
            assert not engine()["running"]
            choose(True)
            assert not engine()["running"]
            sv.quit()
            sv.launch()
            assert engine()["running"]
            first = sv.sp("open", url=base + "/first")["resultID"]
            assert wait_for("Chromium/first")["id"] == first
            assert engine()["mounted"]
            assert len(visits) == 1 and "Chrome/" in visits[0][1], visits
            result = sv.cmd({"do": "find", "text": "longboat"})
            assert result["status"] == "1 of 2", result
            assert engine("zoom")["zoom"] > 1
            sv.cmd({"do": "go", "id": first, "url": base + "/second"})
            wait_for("Chromium/second")
            assert engine()["canGoBack"]
            engine("back")
            wait_for("Chromium/first")
            assert engine()["canGoForward"]
            engine("forward")
            wait_for("Chromium/second")
            before = len(visits)
            engine("reload")
            deadline = time.monotonic() + 8
            while len(visits) == before and time.monotonic() < deadline:
                time.sleep(0.1)
            assert len(visits) > before
            wait_for("Chromium/second")
            engine("webkit")
            copy = wait_for("WebKit/second")
            assert copy["id"] != first and not engine()["chromium"]
            sv.sp("close", id=copy["id"])
            sv.sp("select", id=first)
            wait_for("Chromium/second")
            sv.sp("enabled", on=True)
            other = sv.sp("open", url=base + "/split")["resultID"]
            wait_for("Chromium/split")
            # A live page should be on stage immediately after each pick,
            # including when the previous page becomes a split pane.
            requests = len(visits)
            for target in (first, other) * 5:
                sv.sp("select", id=target)
                host = engine()
                assert host["mounted"] and host["hiddenHosts"] == 1 and active()["id"] == target, host
            assert len(visits) == requests, visits
            sv.sp("pair", id=other, **{"with": first}, side="right")
            for tab in (other, first):
                state = sv.sp("focus", id=tab)
                assert set(state["visibleIDs"]) == {first, other}, state
                assert engine()["mounted"]
            sv.sp("close", id=other)
            background = sv.sp("open", url=base + "/grouped", foreground=False)["resultID"]
            assert active()["id"] == first
            sv.cmd({"do": "group", "id": background, "new": True, "name": "Work"})
            sv.sp("select", id=background)
            assert wait_for("Chromium/grouped")["id"] == background
            assert engine()["mounted"]
            assert any(g["name"] == "Work" and background in g["tabs"]
                       for g in sv.cmd({"do": "group"})["groups"])
            sv.sp("close", id=background)
            sv.sp("select", id=first)
            broken = sv.sp("open", url=base + "/unreachable")["resultID"]
            deadline = time.monotonic() + 10
            while time.monotonic() < deadline and not active().get("failure"):
                time.sleep(0.1)
            assert active()["failure"] and active()["url"] == base + "/unreachable", active()
            sv.sp("close", id=broken)
            sv.sp("private", url=base + "/private")
            assert wait_for("WebKit/private")["shy"]
            assert not engine()["chromium"]
            sv.sp("select", id=first)
            sv.sp("save")
            sv.quit()
            sv.launch()
            wait_for("Chromium/second")
            choose(False)
            sv.quit()
            sv.launch()
            assert not engine()["running"]
            wait_for("WebKit/second")
            choose(True)
            sv.quit()
            # A saved custom proxy must prevent Chromium startup even when
            # the user has selected it. Loopback pages bypass the proxy.
            proxy = {"mode": "http", "host": "127.0.0.1", "port": "8080", "username": ""}
            subprocess.run(["defaults", "write", sv.SUITE, "network.proxy", "-data",
                            json.dumps(proxy).encode().hex()], check=True)
            sv.launch()
            assert not engine()["running"]
            sv.sp("open", url=base + "/proxy")
            wait_for("WebKit/proxy")
            print("Passed engine selection, rendering, Find, zoom, history, reload, WebKit copy, storage separation, split view, grouped background tabs, failed loads, private tabs, restoration and proxy fallback.")
        finally:
            sv.quit()
            sv.wipe()
            server.shutdown()


if __name__ == "__main__":
    main()
