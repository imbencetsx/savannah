#!/usr/bin/env python3
"""The probes' harness for the port: Tests/split_view.py's head, saying the
same things on Linux, Windows and macOS. tools/probe.sh puts the Mac's own
split_view.py after this from its `def frames(` on, so every helper a probe
imports is there, the Mac's where they are the same.

What changed and why:
- APP is the port's binary, from SAVANNAH_APP, not build/Search.app.
- A world's folder is `savannah (W)` in the platform's data folder, and it
  holds everything the run kept, WebKit's stores and cache too: a wipe is
  removing it, and stores() names nothing else.
- Settings are `settings.json` in that folder, not a defaults suite; the
  port's prefs crate reads them.
- The app is started with Popen and known by that, not by pgrep and lsof:
  a probe only ever stops what it started.
- On Windows the bench is a named pipe, `\\\\.\\pipe\\savannah-bench-W`.
"""

import hashlib
import json
import os
import shutil
import subprocess
import sys
import threading
import time
from http.server import ThreadingHTTPServer, BaseHTTPRequestHandler
from pathlib import Path

ROOT = Path(os.environ.get("SAVANNAH_PORT") or Path(__file__).resolve().parents[1])
APP = os.environ.get("SAVANNAH_APP", "")
if not APP or not os.path.exists(APP):
    sys.exit("Set SAVANNAH_APP to the port's binary (target/debug/savannah-linux, …-windows.exe).")
HOME = os.path.expanduser("~")
WINDOWS = sys.platform == "win32"


def data_folder():
    """Where the app keeps its own data, as crates/bench/src/world.rs has it."""
    if WINDOWS:
        return Path(os.environ.get("LOCALAPPDATA") or Path(HOME, "AppData", "Local"))
    if sys.platform == "darwin":
        return Path(HOME, "Library", "Application Support")
    return Path(os.environ.get("XDG_DATA_HOME") or Path(HOME, ".local", "share"))


def use(name):
    """This checkout's own world for a suite, as on the Mac."""
    global W, SUPPORT, SUITE, SOCK
    W = f"{name}-{hashlib.sha1(str(ROOT).encode()).hexdigest()[:8]}"
    SUPPORT = str(data_folder() / f"savannah ({W})")
    SUITE = f"{SUPPORT}/settings.json"
    if WINDOWS:
        SOCK = "\\\\.\\pipe\\savannah-bench-" + "".join(c if c.isalnum() or c in "-_" else "-" for c in W)
    else:
        SOCK = f"{SUPPORT}/bench.sock"


use("split-tests")


class H(BaseHTTPRequestHandler):
    def do_GET(self):
        port = self.server.server_port
        if self.path.startswith("/go?to="):
            # A link shortener, as X's t.co: 302 to wherever ?to= says.
            from urllib.parse import unquote
            self.send_response(302); self.send_header("Location", unquote(self.path[len("/go?to="):])); self.send_header("Content-Length", "0"); self.end_headers()
            return
        if self.path == "/asker":
            body = f"<!doctype html><title>asker</title><iframe src='http://localhost:{port}/frame'></iframe>".encode()
        elif self.path == "/long":
            body = b"<!doctype html><title>long</title><div style='height:20000px'>long</div>"
        elif self.path == "/tall":
            body = b"<!doctype html><title>tall</title><style>body{margin:0}</style><div id=top style='height:4800px;background:#fff'><div id=box style='margin:40px;width:300px;height:150px;background:#0a0'></div></div><div style='height:200px;background:#f00'></div>"
        elif self.path == "/frame":
            body = b"<!doctype html><script>setTimeout(function(){ alert('from the frame') }, 1200)</script>"
        elif self.path == "/feed.xml":
            posts = "".join(f"<item><title>Post {n}</title><link>/post/{n}</link></item>" for n in range(FEED_POSTS, 0, -1))
            body = f"<?xml version='1.0'?><rss version='2.0'><channel><title>Probe Feed</title>{posts}</channel></rss>".encode()
            self.send_response(200); self.send_header("Content-Type", "application/rss+xml"); self.send_header("Content-Length", str(len(body))); self.end_headers(); self.wfile.write(body)
            return
        elif self.path == "/blog":
            body = b"<!doctype html><title>blog</title><link rel='alternate' type='application/rss+xml' href='/feed.xml'><p>blog"
        else:
            body = f"<!doctype html><title>{self.path.strip('/')}</title><p>{self.path}".encode()
        self.send_response(200); self.send_header("Content-Type", "text/html"); self.send_header("Content-Length", str(len(body))); self.end_headers(); self.wfile.write(body)

    def log_message(self, *a): pass


FEED_POSTS = 3
srv = ThreadingHTTPServer(("127.0.0.1", 0), H); threading.Thread(target=srv.serve_forever, daemon=True).start()
BASE = f"http://127.0.0.1:{srv.server_port}"

# The apps this run started, and only those.
started = []
def running(): return {str(p.pid) for p in started if p.poll() is None}
def holding(): return running()
def pids(): return sorted(running())
def stores(): return []
REAL = str(data_folder() / "savannah")
FIRST_SPACE = "00000000-0000-0000-0000-000000000001"
PERSONAL = "00000000-0000-0000-0000-0000000000A1"
def guarded(): return {FIRST_SPACE, PERSONAL.lower()}


def wipe():
    # Only ever a test world's folder: never yours, whatever W says.
    if not Path(SUPPORT).name.startswith("savannah (") or Path(SUPPORT) == Path(REAL):
        sys.exit(f"wipe: {SUPPORT} is not a test world's folder")
    shutil.rmtree(SUPPORT, ignore_errors=True)


def stop(p):
    p.terminate()
    try: p.wait(5)
    except subprocess.TimeoutExpired: p.kill()


def setup(**prefs):
    for p in started:
        if p.poll() is None: stop(p)
    started.clear()
    time.sleep(1); wipe()
    settings = {"bench": True, "welcomed": True, **{k: bool(v) for k, v in prefs.items()}}
    os.makedirs(SUPPORT, exist_ok=True)
    with open(SUITE, "w") as f: json.dump(settings, f)


def launch(link=None, measure=False):
    """Started in this world; with `link`, handed it to launch with
    (SEARCH_LINK); with `measure`, hidden pages slowed (SEARCH_MEASURE)."""
    if not WINDOWS and os.path.exists(SOCK): os.remove(SOCK)
    env = {**os.environ, "SEARCH_PROBE": W}
    if link: env["SEARCH_LINK"] = link
    if measure: env["SEARCH_MEASURE"] = "1"
    log = open(Path(SUPPORT).parent / f"savannah ({W}).log", "ab")
    started.append(subprocess.Popen([APP], env=env, stdout=log, stderr=log, stdin=subprocess.DEVNULL))
    for _ in range(150):
        try:
            if WINDOWS: cmd({"do": "tabs"}); break
            if os.path.exists(SOCK): break
        except OSError:
            pass
        time.sleep(0.1)
    time.sleep(2)


def quit():
    try: cmd({"do": "quit"})
    except Exception: pass
    for _ in range(30):
        if not pids(): break
        time.sleep(0.2)
    for p in started:
        if p.poll() is None: stop(p)


def cmd(req):
    line = json.dumps(req).encode() + b"\n"
    if WINDOWS:
        for _ in range(100):
            try:
                with open(SOCK, "r+b", buffering=0) as c:
                    c.write(line)
                    data = b""
                    while True:
                        try: ch = c.read(65536)
                        except OSError: break  # the bench closed its end
                        if not ch: break
                        data += ch
                break
            except FileNotFoundError:
                time.sleep(0.02)
        else:
            raise FileNotFoundError(SOCK)
    else:
        import socket
        with socket.socket(socket.AF_UNIX, socket.SOCK_STREAM) as c:
            c.settimeout(30); c.connect(SOCK); c.sendall(line)
            data = b""
            while True:
                ch = c.recv(65536)
                if not ch: break
                data += ch
    a = json.loads(data.split(b"\n", 1)[0] or b"{}")
    if "error" in a: raise RuntimeError(f"{req}: {a['error']}")
    return a


def sp(action, **f): return cmd({"do": "split", "action": action, **f})
def page(name):
    r = sp("open", url=f"{BASE}/{name}")["resultID"]; time.sleep(0.7); return r
def session(space=None):
    f = f"{SUPPORT}/session.json" if not space else f"{SUPPORT}/session-{space}.json"
    return json.load(open(f))


class T:
    def __init__(self): self.passed = self.failed = 0
    def ok(self, name, cond, extra=""):
        if cond: self.passed += 1; print("  ok  ", name)
        else: self.failed += 1; print("  FAIL", name, extra)
    def done(self):
        print(f"{self.passed} passed, {self.failed} failed")


def finish():
    quit(); time.sleep(0.5); wipe()


# ---- the Mac's split_view.py from `def frames(` on follows ----
