#!/usr/bin/env python3
"""Chromium in Savannah plays H.264 and AAC (savannah-cef's build). A site
whose video it still can't play goes to WebKit, which plays it, and stays
there. Spoof Mode, WebKit's, takes its sites there too."""
import subprocess
import sys
import tempfile
import threading
import time
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent.parent))
import split_view as sv
from chromium_fixes import launch_shown

sv.use("chromium-video")
CLIP = Path(tempfile.mkdtemp()) / "clip.mp4"
NAME = "document.title = (window.chrome ? 'Chromium' : 'WebKit') + location.pathname;"
PAGES = {
    # A plain H.264 file: Chromium fails to decode it.
    "/h264": f"""<video src="/clip.mp4" width="640" height="360" muted autoplay playsinline
        onplaying="document.title += ' playing'"></video><script>{NAME}</script>""",
    # A streaming player asking only for H.264, told no.
    "/asked": f"""<video width="640" height="360"></video><script>{NAME}
        if (!window.MediaSource || !MediaSource.isTypeSupported('video/mp4; codecs="avc1.4d401f"'))
          document.title += ' refused';</script>""",
    # A player that takes VP9 when H.264 isn't there.
    "/vp9": f"""<video width="640" height="360"></video><script>{NAME}
        MediaSource.isTypeSupported('video/mp4; codecs="avc1.4d401f"');
        MediaSource.isTypeSupported('video/webm; codecs="vp9"');</script>""",
}


class Page(BaseHTTPRequestHandler):
    def do_GET(self):
        path = self.path.split("?")[0]
        if path == "/clip.mp4":
            body, kind = CLIP.read_bytes(), "video/mp4"
        elif path in PAGES:
            body, kind = ("<!doctype html><body style=margin:0>" + PAGES[path]).encode(), "text/html"
        else:
            self.send_error(404)
            return
        self.send_response(200)
        self.send_header("Content-Type", kind)
        self.send_header("Content-Length", str(len(body)))
        self.send_header("Cache-Control", "no-store")
        self.end_headers()
        self.wfile.write(body)

    def log_message(self, *_):
        pass


def active():
    return next((t for t in sv.cmd({"do": "tabs"})["tabs"] if t["active"]), {})


def wait(what, check, limit=15):
    end = time.monotonic() + limit
    while time.monotonic() < end:
        got = check()
        if got:
            return got
        time.sleep(0.1)
    raise AssertionError(f"{what}: {active().get('title')!r}")


def titled(*titles, limit=15):
    return wait(" or ".join(titles), lambda: active().get("title") in titles and active(), limit)


def sites():
    out = subprocess.run(["defaults", "read", sv.SUITE, "savannah.chromium.webKitSites"],
                         capture_output=True, text=True).stdout
    return [s.strip(' ",') for s in out.strip("()\n").split("\n") if s.strip(' ",')]


def main():
    subprocess.run(["ffmpeg", "-loglevel", "error", "-y", "-f", "lavfi", "-i", "testsrc=size=640x360:rate=24",
                    "-t", "4", "-c:v", "libx264", "-pix_fmt", "yuv420p", "-movflags", "+faststart", str(CLIP)],
                   check=True)
    sv.setup(sidebar=True)
    subprocess.run(["defaults", "write", sv.SUITE, "savannah.chromium", "-bool", "true"], check=True)
    with ThreadingHTTPServer(("127.0.0.1", 0), Page) as server:
        threading.Thread(target=server.serve_forever, daemon=True).start()
        port = server.server_port
        try:
            # On screen: Chromium loads no video for a page out of sight.
            launch_shown()
            assert sv.cmd({"do": "engine", "action": "state"})["running"]

            # VP9 on offer: Chromium keeps the site.
            sv.sp("open", url=f"http://localhost:{port}/vp9")
            titled("Chromium/vp9")
            time.sleep(4)
            assert active()["title"] == "Chromium/vp9" and sites() == [], sites()

            # Spoof Mode turned on: the site moves to WebKit, where its fakes are.
            # (Its page says Chromium there: Spoof Mode's fakes say so. The
            # tab's WebKit process tells.)
            sv.cmd({"do": "spoof", "site": "localhost", "on": True})
            wait("the spoofed page in WebKit", lambda: active().get("process") and active().get("view"))
            sv.cmd({"do": "spoof", "site": "localhost", "on": False})

            # H.264 and AAC asked for: Chromium says yes (savannah-cef's
            # build has them), and the site stays.
            sv.sp("open", url=f"http://localhost:{port}/asked")
            titled("Chromium/asked")
            time.sleep(4)
            assert active()["title"] == "Chromium/asked" and sites() == [], (active()["title"], sites())

            # An H.264 file plays in Chromium.
            sv.sp("open", url=f"http://127.0.0.1:{port}/h264")
            titled("Chromium/h264 playing", limit=20)
            assert sites() == [], sites()

            # A video Chromium still can't play (the page script's report):
            # the site goes to WebKit, and stays there.
            sv.cmd({"do": "engine", "action": "js", "script": "window.savannahMediaBridge.unsupported({ why: 'failed' }); 1"})
            titled("WebKit/h264 playing", limit=20)
            assert sites() == ["127.0.0.1"], sites()
            sv.sp("open", url=f"http://127.0.0.1:{port}/vp9")
            titled("WebKit/vp9")
            assert sv.pids(), "the app went down"
            print("Passed: H.264 video plays in Chromium; a video it can't play sends its site to WebKit, "
                  "where it plays, and the site stays there; Spoof Mode moves a site to WebKit.")
        finally:
            sv.quit()
            sv.wipe()
            server.shutdown()


if __name__ == "__main__":
    main()
