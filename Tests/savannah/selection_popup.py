#!/usr/bin/env python3
"""The Search button over selected words stays away from a page with a
popup of its own over a selection (Claude's, Medium's): on a plain page a
double-clicked word brings it up, on a page that puts its own up beside the
words, whether at once or a little later, it doesn't come, or goes."""
import os
import subprocess
import sys
import threading
import time
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent.parent))
import split_view as sv

sv.use("selection-popup")
POPUP = """<script>
document.addEventListener('mouseup', () => setTimeout(() => {
  const s = getSelection(); if (!s || s.isCollapsed) return;
  const b = s.getRangeAt(0).getBoundingClientRect();
  const d = document.createElement('div'); d.textContent = 'Reply';
  d.style.cssText = `position:fixed;left:${b.left}px;top:${b.top - 40}px;padding:8px;background:#222;color:#fff`;
  document.body.appendChild(d);
}, DELAY));
</script>"""


# Put up while the words are still being chosen, before the mouse goes up.
EARLY = """<script>
let up = null;
document.addEventListener('selectionchange', () => {
  const s = getSelection(); if (!s || s.isCollapsed || up) return;
  const b = s.getRangeAt(0).getBoundingClientRect();
  up = document.createElement('div'); up.textContent = 'Reply';
  up.style.cssText = `position:fixed;left:${b.left}px;top:${b.bottom + 8}px;padding:8px;background:#222;color:#fff`;
  document.body.appendChild(up);
});
</script>"""
# Always there, shown by a class on a container as wide as the page.
CLASS = """<style>#bar .pop{display:none;position:absolute;left:20px;top:20px;padding:8px;background:#222;color:#fff}
#bar.open .pop{display:block}</style><div id="bar" style="position:absolute;inset:0;pointer-events:none"><div class="pop">Reply</div></div>
<script>document.addEventListener('mouseup', () => setTimeout(() => {
  if (!getSelection().isCollapsed) document.getElementById('bar').className = 'open';
}, 30));</script>"""


class Page(BaseHTTPRequestHandler):
    def do_GET(self):
        name = self.path.strip("/")
        script = {"popup": POPUP.replace("DELAY", "20"), "late": POPUP.replace("DELAY", "400"),
                  "early": EARLY, "class": CLASS}.get(name, "")
        body = f"""<!doctype html><title>{name}</title><body style="margin:0;font:32px -apple-system">
            <p style="margin:60px 20px">longboat harbour</p>{script}""".encode()
        self.send_response(200)
        self.send_header("Content-Type", "text/html")
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def log_message(self, *_):
        pass


def engine(action="state", **more):
    return sv.cmd({"do": "engine", "action": action, **more})


def launch_shown():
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


def button_after_dblclick(url):
    sv.sp("open", url=url)
    time.sleep(2)
    engine("js", script="window.__ups = 0; document.addEventListener('mouseup', () => window.__ups++, true); 1")
    engine("dblclick", x=60, y=75)
    time.sleep(1.8)
    if engine("js", script="window.__ups")["result"] == "number(0.0)":
        raise SystemExit("clicks didn't land: bring the probe's window in front and run again")
    return engine()["selectionButton"]


def main():
    sv.setup(sidebar=True)
    for key in ("savannah.chromium", "page.selectionSearch"):
        subprocess.run(["defaults", "write", sv.SUITE, key, "-bool", "true"], check=True)
    with ThreadingHTTPServer(("127.0.0.1", 0), Page) as server:
        threading.Thread(target=server.serve_forever, daemon=True).start()
        base = f"http://127.0.0.1:{server.server_port}"
        try:
            launch_shown()
            assert button_after_dblclick(f"{base}/plain"), "no button on a plain page"
            print("plain page: the button comes")
            assert not button_after_dblclick(f"{base}/popup"), "the button over the page's own popup"
            print("page with its own popup: no button")
            assert not button_after_dblclick(f"{base}/late"), "the button stayed beside a late popup"
            print("page with a late popup: the button goes")
            assert not button_after_dblclick(f"{base}/early"), "the button beside a popup put up mid-selection"
            print("page with a popup up before the mouse goes up: no button")
            assert not button_after_dblclick(f"{base}/class"), "the button beside a popup shown by its container's class"
            print("page with a popup shown by a class: no button")
            assert button_after_dblclick(f"{base}/plain"), "no button on a plain page after the rest"
            print("plain page again: the button comes")
        finally:
            sv.quit()
    print("selection_popup: ok")


if __name__ == "__main__":
    main()
