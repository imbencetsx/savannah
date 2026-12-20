#!/usr/bin/env python3
"""A Chromium page asking for the microphone, the camera or the screen is
asked on Search's card, as a WebKit page is (ChromiumCapture), and the
camera's and microphone's answers are kept for the site: before, Chromium
refused every request without asking, and Instagram's calls said the
microphone wasn't allowed. A test run's devices and screen are Chromium's
fakes, so nothing of the Mac is touched."""
import subprocess
import sys
import threading
import time
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent.parent))
import split_view as sv

sv.use("chromium-capture")

PAGE = b"""<!doctype html><title>Page</title><p>call</p><script>
document.title = window.chrome ? 'Chromium' : 'WebKit';
window.result = 'waiting';
window.ask = (what) => {
  window.result = 'waiting';
  navigator.mediaDevices.getUserMedia(what)
    .then(s => { window.result = 'live ' + s.getTracks().map(t => t.kind + ':' + t.readyState).join(','); s.getTracks().forEach(t => t.stop()); })
    .catch(e => { window.result = 'refused ' + e.name; });
};
const plain = window.ask;
window.ask = (what, screen) => {
  if (!screen) return plain(what);
  window.result = 'waiting';
  navigator.mediaDevices.getDisplayMedia({video: true})
    .then(s => { window.result = 'live ' + s.getTracks().map(t => t.kind + ':' + t.readyState).join(','); s.getTracks().forEach(t => t.stop()); })
    .catch(e => { window.result = 'refused ' + e.name; });
};
</script>"""


class Page(BaseHTTPRequestHandler):
    def do_GET(self):
        self.send_response(200)
        self.send_header("Content-Type", "text/html")
        self.send_header("Content-Length", str(len(PAGE)))
        self.end_headers()
        self.wfile.write(PAGE)

    def log_message(self, *_):
        pass


def js(script):
    for _ in range(50):
        result = sv.cmd({"do": "engine", "action": "js", "script": script})["result"]
        if not str(result).startswith("error: The page navigated"):
            # Chromium's answers come as string("…").
            text = str(result)
            return text[8:-2] if text.startswith('string("') and text.endswith('")') else text
        time.sleep(0.2)
    return result


def asking():
    return sv.cmd({"do": "notifications"})["asking"]


def until(check, limit=10):
    end = time.monotonic() + limit
    while time.monotonic() < end:
        value = check()
        if value:
            return value
        time.sleep(0.2)
    return check()


def ask(what):
    js(f"window.ask({what}); 'asked'")


def result():
    return until(lambda: (r := js("window.result")) != "waiting" and r) or js("window.result")


def main():
    fails = []

    def ok(name, cond, got=""):
        print(("PASS " if cond else "FAIL ") + name + ("" if cond else f": {got}"))
        if not cond:
            fails.append(name)

    sv.setup(sidebar=True)
    subprocess.run(["defaults", "write", sv.SUITE, "savannah.chromium", "-bool", "true"], check=True)
    subprocess.run(["defaults", "delete", sv.SUITE, "savannah.probe.realDevices"], capture_output=True)
    with ThreadingHTTPServer(("127.0.0.1", 0), Page) as server:
        threading.Thread(target=server.serve_forever, daemon=True).start()
        base = f"http://127.0.0.1:{server.server_port}"
        try:
            sv.launch()
            sv.sp("open", url=base + "/call")
            ok("the page is in Chromium", until(lambda: any(
                x["active"] and x["title"] == "Chromium" for x in sv.cmd({"do": "tabs"})["tabs"]), 20))

            ask("{audio: true}")
            q = until(asking)
            ok("the microphone is asked on Search's card", q == "127.0.0.1 microphone", q)
            time.sleep(0.6)  # the card takes no answer in its first half second
            sv.cmd({"do": "answer", "with": "no"})
            r = result()
            ok("no refuses it", r.startswith("refused NotAllowed"), r)

            ask("{audio: true}")
            time.sleep(1)
            ok("refused is kept for the site: not asked again", asking() == "", asking())
            r = result()
            ok("and refused at once", r.startswith("refused"), r)

            ask("{video: true}")
            q = until(asking)
            ok("the camera is its own question", q == "127.0.0.1 camera", q)
            time.sleep(0.6)
            sv.cmd({"do": "answer", "with": "always"})
            r = result()
            ok("allow gives the page a live camera", r == "live video:live", r)

            ask("{video: true}")
            time.sleep(1)
            ok("allowed is kept: not asked again", asking() == "", asking())
            r = result()
            ok("and given at once", r == "live video:live", r)

        finally:
            sv.quit()

        # The screen, on the Mac's own devices: Chromium's fake screen is
        # shared without asking. Only ever answered no, so nothing of the
        # screen is taken and macOS asks nothing.
        subprocess.run(["defaults", "write", sv.SUITE, "savannah.probe.realDevices", "-bool", "true"], check=True)
        try:
            sv.launch()
            sv.sp("open", url=base + "/call")
            ok("the page is in Chromium again", until(lambda: any(
                x["active"] and x["title"] == "Chromium" for x in sv.cmd({"do": "tabs"})["tabs"]), 20))

            def share():
                # No click: a test run's Chromium lets a page ask for the
                # screen without one (its window is hidden and takes none).
                js("window.ask(null, true); 'asked'")

            share()
            q = until(asking)
            ok("the screen is asked on Search's card", q == "127.0.0.1 screen", q)
            time.sleep(0.6)
            sv.cmd({"do": "answer", "with": "noscreen"})
            r = result()
            ok("no refuses the screen", r.startswith("refused NotAllowed"), r)

            share()
            q = until(asking)
            ok("the screen is asked every time, never kept", q == "127.0.0.1 screen", q)
            time.sleep(0.6)
            sv.cmd({"do": "answer", "with": "noscreen"})
            r = result()
            ok("and refused again", r.startswith("refused NotAllowed"), r)
        finally:
            sv.quit()
    print("ALL PASS" if not fails else f"{len(fails)} FAILED: {fails}")
    sys.exit(1 if fails else 0)


if __name__ == "__main__":
    main()
