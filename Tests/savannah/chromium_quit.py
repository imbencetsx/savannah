#!/usr/bin/env python3
"""Quitting cleanly: with Chromium busy (a video playing, a tab asleep, a
tab just closed, Find up) and with WebKit, quit ends the app within a few
seconds on its own, leaves no crash report, and leaves none of Chromium's
helper processes behind. Several times over, as a quit that only sometimes
goes wrong is still a quit that goes wrong."""
import glob
import os
import subprocess
import sys
import tempfile
import threading
import time
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent.parent))
import split_view as sv

sv.use("chromium-quit")
CLIP = Path(tempfile.mkdtemp()) / "clip.mp4"
ROUNDS = int(os.environ.get("ROUNDS", "3"))


class Page(BaseHTTPRequestHandler):
    def do_GET(self):
        if self.path == "/clip.mp4":
            body, kind = CLIP.read_bytes(), "video/mp4"
        elif self.path.startswith("/video"):
            body = b"""<!doctype html><title>video</title><video src="/clip.mp4" muted autoplay loop playsinline
                onplaying="document.title = 'playing'"></video>"""
            kind = "text/html"
        else:
            body = f"<!doctype html><title>{self.path[1:]}</title><p>longboat harbour {self.path}</p>".encode()
            kind = "text/html"
        self.send_response(200)
        self.send_header("Content-Type", kind)
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def log_message(self, *_):
        pass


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


def crashes():
    logs = os.path.expanduser("~/Library/Logs/DiagnosticReports")
    return set(glob.glob(f"{logs}/Search-*.ips") + glob.glob(f"{logs}/Search Helper*.ips"))


def helpers():
    """Chromium's helpers from this build still running."""
    app = str(Path(sv.APP).resolve())
    out = subprocess.run(["pgrep", "-fl", f"{app}/Contents/Frameworks"], capture_output=True, text=True).stdout
    return [line for line in out.splitlines() if line.strip()]


def wait(what, check, limit=15):
    end = time.monotonic() + limit
    while time.monotonic() < end:
        got = check()
        if got:
            return got
        time.sleep(0.1)
    raise AssertionError(what)


def titled(tab, title):
    def check():
        row = next((t for t in sv.cmd({"do": "tabs"})["tabs"] if t["id"] == tab), {})
        return row.get("title") == title
    return wait(f"tab {tab} titled {title}", check)


def quits(label, before):
    started = time.monotonic()
    sv.cmd({"do": "quit"})
    end = started + 8
    while sv.pids() and time.monotonic() < end:
        time.sleep(0.05)
    took = time.monotonic() - started
    assert not sv.pids(), f"{label}: still running {took:.1f} s after quit"
    wait(f"{label}: Chromium's helpers gone", lambda: not helpers(), limit=5)
    time.sleep(1.5)  # a crash report is written a moment after
    fresh = crashes() - before
    assert not fresh, f"{label}: crash report {sorted(fresh)}"
    print(f"{label}: quit in {took:.1f} s, no helpers left, no crash report")


def main():
    subprocess.run(["ffmpeg", "-loglevel", "error", "-y", "-f", "lavfi", "-i", "testsrc=size=640x360:rate=24",
                    "-t", "4", "-c:v", "libx264", "-pix_fmt", "yuv420p", "-movflags", "+faststart", str(CLIP)],
                   check=True)
    before = crashes()
    sv.setup(sidebar=True)
    with ThreadingHTTPServer(("127.0.0.1", 0), Page) as server:
        threading.Thread(target=server.serve_forever, daemon=True).start()
        base = f"http://127.0.0.1:{server.server_port}"
        try:
            subprocess.run(["defaults", "write", sv.SUITE, "savannah.chromium", "-bool", "true"], check=True)
            for round in range(ROUNDS):
                launch_shown()
                assert sv.cmd({"do": "engine", "action": "state"})["running"], "Chromium isn't running"
                video = sv.sp("open", url=f"{base}/video")["resultID"]
                titled(video, "playing")
                pages = [sv.sp("open", url=f"{base}/page{round}-{i}")["resultID"] for i in range(3)]
                titled(pages[-1], f"page{round}-2")
                sv.sp("sleep", id=pages[0])
                sv.sp("close", id=pages[1])
                sv.sp("select", id=video)
                sv.cmd({"do": "find", "text": "longboat"})
                time.sleep(0.3 + round * 0.4)  # caught at a different moment each time
                quits(f"Chromium, round {round + 1}", before)

            subprocess.run(["defaults", "write", sv.SUITE, "savannah.chromium", "-bool", "false"], check=True)
            launch_shown()
            assert not sv.cmd({"do": "engine", "action": "state"})["running"]
            tab = sv.sp("open", url=f"{base}/webkit")["resultID"]
            titled(tab, "webkit")
            quits("WebKit", before)
        finally:
            sv.quit()
    print("chromium_quit: ok")


if __name__ == "__main__":
    main()
