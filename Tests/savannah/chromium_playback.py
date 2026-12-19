#!/usr/bin/env python3
"""Check Chromium playback in a visible, isolated window with silent test audio."""
import io
import re
import subprocess
import sys
import threading
import time
import wave
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent.parent))
import split_view as sv

sv.use("chromium-playback")


def silent_audio():
    data = io.BytesIO()
    with wave.open(data, "wb") as stream:
        stream.setparams((1, 2, 48_000, 0, "NONE", "not compressed"))
        stream.writeframes(bytes(48_000))
    return data.getvalue()


class Fixture(BaseHTTPRequestHandler):
    def do_GET(self):
        if self.path == "/clip.wav":
            content_type = "audio/wav"
            body = silent_audio()
        else:
            content_type = "text/html"
            title = self.path.strip("/")
            body = f'<!doctype html><title>{title}</title><audio loop src="/clip.wav"></audio>'.encode()
        requested = re.fullmatch(r"bytes=(\d+)-(\d*)", self.headers.get("Range", ""))
        if requested and int(requested[1]) < len(body):
            start = int(requested[1])
            end = min(int(requested[2] or len(body) - 1), len(body) - 1)
            self.send_response(206)
            self.send_header("Content-Range", f"bytes {start}-{end}/{len(body)}")
            body = body[start:end + 1]
        else:
            self.send_response(200)
        self.send_header("Accept-Ranges", "bytes")
        self.send_header("Content-Type", content_type)
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def log_message(self, *_):
        pass


def tab_info(tab):
    return next(t for t in sv.cmd({"do": "tabs"})["tabs"] if t["id"] == tab)


def expect(tab, **state):
    deadline = time.monotonic() + 10
    while time.monotonic() < deadline:
        actual = tab_info(tab)
        if all(actual.get(key) == value for key, value in state.items()):
            return
        time.sleep(0.1)
    raise AssertionError((state, tab_info(tab)))


def page(script):
    result = sv.cmd({"do": "engine", "action": "js", "script": script})["result"]
    assert not result.startswith("error:"), result
    return result


def main():
    sv.setup(sidebar=True)
    subprocess.run(["defaults", "write", sv.SUITE, "savannah.chromium", "-bool", "true"], check=True)
    server = ThreadingHTTPServer(("127.0.0.1", 0), Fixture)
    threading.Thread(target=server.serve_forever, daemon=True).start()
    base = f"http://127.0.0.1:{server.server_port}"
    try:
        # Chromium defers media in a hidden window. Keep this probe visible,
        # with autoplay enabled only for its silent fixture.
        subprocess.run(["open", "-n", "-g", "--env", "SEARCH_PROBE_SHOWN=1",
                        "--env", f"SEARCH_PROBE={sv.W}", sv.APP,
                        "--args", "--autoplay-policy=no-user-gesture-required"], check=True)
        deadline = time.monotonic() + 15
        while not Path(sv.SOCK).exists() and time.monotonic() < deadline:
            time.sleep(0.1)
        assert Path(sv.SOCK).exists(), "Probe did not start"
        tab = sv.sp("open", url=base + "/Player")["resultID"]
        expect(tab, title="Player", active=True, loading=False)
        sv.cmd({"do": "pin", "id": tab})
        page("document.querySelector('audio').play().catch(e => document.title = e.name); true")
        expect(tab, noisy=True)

        other = sv.sp("open", url=base + "/Other")["resultID"]
        expect(other, active=True)
        expect(tab, noisy=True, active=False)
        sv.sp("select", id=tab)
        page("document.querySelector('audio').pause(); true")
        expect(tab, noisy=False)
        page("document.querySelector('audio').play(); true")
        expect(tab, noisy=True)
        sv.cmd({"do": "go", "id": tab, "url": base + "/Replacement"})
        expect(tab, title="Replacement", noisy=False)
        print("Chromium playback follows a pinned tab through play, background, pause and navigation.")
    finally:
        sv.quit()
        sv.finish()
        server.shutdown()
        server.server_close()


if __name__ == "__main__":
    main()
