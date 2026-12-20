#!/usr/bin/env python3
"""Sign-ins alike in WebKit and Chromium, both ways, all the time
(EngineCookies): a cookie made, changed or taken away on either side is made,
changed or taken away on the other within seconds, and Chromium keeps its
session cookies over a relaunch."""
import sys
import threading
import time
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent.parent))
import split_view as sv

sv.use("chromium-cookies")
requests = []


class Page(BaseHTTPRequestHandler):
    def do_GET(self):
        requests.append((self.path, self.headers.get("Cookie", "")))
        body = b"<!doctype html><title>Page</title><p>cookies</p><script>document.title = (window.chrome ? 'Chromium' : 'WebKit') + location.pathname;</script>"
        self.send_response(200)
        if self.path == "/rotate":
            self.send_header("Set-Cookie", "login=rotated; HttpOnly; Path=/; Max-Age=600")
            self.send_header("Set-Cookie", "logout=; Path=/; Max-Age=0")
        self.send_header("Cache-Control", "no-store")
        self.send_header("Content-Type", "text/html")
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def log_message(self, *_):
        pass


def engine(action, **more):
    return sv.cmd({"do": "engine", "action": action, **more})


def jar(side):
    return {c["name"]: c["value"] for c in engine("cookies" if side == "chromium" else "webkitcookies")["cookies"]}


def wait(what, check, limit=15):
    end = time.monotonic() + limit
    while time.monotonic() < end:
        if check():
            return
        time.sleep(0.25)
    raise AssertionError(f"{what}: WebKit {jar('webkit')}, Chromium {jar('chromium')}")


def page(js):
    # A page reloading (clearing sites reloads it) answers no script: asked
    # again once it has. A slower Mac (Intel, or Rosetta) is still reloading.
    for _ in range(50):
        result = engine("js", script=js)["result"]
        if not str(result).startswith("error: The page navigated"):
            return result
        time.sleep(0.2)
    return result


def opened(base):
    sv.sp("open", url=base + "/page")
    wait("the page in Chromium", lambda: any(t["active"] and t["title"] == "Chromium/page" for t in sv.cmd({"do": "tabs"})["tabs"]))


def main():
    import subprocess
    sv.setup(sidebar=True)
    subprocess.run(["defaults", "write", sv.SUITE, "savannah.chromium", "-bool", "true"], check=True)
    with ThreadingHTTPServer(("127.0.0.1", 0), Page) as server:
        threading.Thread(target=server.serve_forever, daemon=True).start()
        base = f"http://127.0.0.1:{server.server_port}"
        try:
            sv.launch()
            opened(base)
            t0 = time.monotonic()
            # WebKit to Chromium: made, changed, taken away.
            engine("setwebkitcookie", name="fromWebKit", value="1", domain="127.0.0.1")
            wait("WebKit's cookie in Chromium", lambda: jar("chromium").get("fromWebKit") == "1")
            engine("setwebkitcookie", name="fromWebKit", value="2", domain="127.0.0.1")
            wait("WebKit's change in Chromium", lambda: jar("chromium").get("fromWebKit") == "2")
            engine("setwebkitcookie", name="fromWebKit", value="2", domain="127.0.0.1", expired=True)
            wait("WebKit's sign-out in Chromium", lambda: "fromWebKit" not in jar("chromium"))
            # A host cookie (no leading dot) stays one in Chromium, not a domain
            # cookie `.host` beside it: two of a name is what Google reads as
            # cookies turned off.
            engine("setwebkitcookie", name="hostOnly", value="h", domain="accounts.example.test")
            def placed(side):
                return [c["domain"] for c in engine("cookies" if side == "chromium" else "webkitcookies")["cookies"]
                        if c["name"] == "hostOnly"]
            wait("the host cookie in Chromium", lambda: placed("chromium") == ["accounts.example.test"])
            time.sleep(9)  # two more rounds: nothing comes back doubled
            assert placed("chromium") == ["accounts.example.test"], placed("chromium")
            assert placed("webkit") == ["accounts.example.test"], placed("webkit")
            # Chromium to WebKit: a page's cookie, a session one, changed, taken away.
            page("document.cookie = 'fromChromium=a; path=/; max-age=3600'; document.cookie = 'session=s1; path=/'; 1")
            wait("Chromium's cookies in WebKit", lambda: jar("webkit").get("fromChromium") == "a" and jar("webkit").get("session") == "s1")
            page("document.cookie = 'fromChromium=b; path=/; max-age=3600'; 1")
            wait("Chromium's change in WebKit", lambda: jar("webkit").get("fromChromium") == "b")
            page("document.cookie = 'fromChromium=; path=/; max-age=0'; 1")
            wait("Chromium's sign-out in WebKit", lambda: "fromChromium" not in jar("webkit"))
            took = time.monotonic() - t0
            sv.quit()

            # Relaunched: Chromium's session cookie is still there, in both.
            sv.launch()
            opened(base)
            wait("the session cookie over a relaunch", lambda: jar("chromium").get("session") == "s1" and jar("webkit").get("session") == "s1")
            assert "fromChromium" not in jar("webkit") and "fromWebKit" not in jar("chromium"), "a sign-out came back"
            # Switch off without waiting for the four-second poll. WebKit
            # should receive the last change before it sends a request.
            page("document.cookie='login=original; path=/; max-age=86400'; document.cookie='logout=yes; path=/; max-age=86400'; 1")
            sv.cmd({"do": "settings", "set": "general.engine", "value": False})
            sv.quit()
            sv.launch()
            sv.sp("open", url=base + "/rotate")
            wait("WebKit rotation", lambda: jar("webkit").get("login") == "rotated")
            first = next(header for path, header in requests if path == "/rotate")
            assert "login=original" in first and "logout=yes" in first, first
            sv.cmd({"do": "settings", "set": "general.engine", "value": True})
            sv.quit()
            sv.launch()
            sv.sp("open", url=base + "/after")
            wait("Chromium first request", lambda: any(path == "/after" for path, _ in requests))
            first = next(header for path, header in requests if path == "/after")
            assert "login=rotated" in first and "logout=" not in first, first
            assert "login=original" not in first and first.count("login=") == 1, first
            assert "rotated" not in page("document.cookie"), "HttpOnly lost"
            # A later navigation in the same run must sync too.
            engine("setwebkitcookie", name="now", value="fresh", domain="127.0.0.1")
            sv.sp("open", url=base + "/next")
            wait("next request", lambda: any(path == "/next" for path, _ in requests))
            assert "now=fresh" in next(header for path, header in requests if path == "/next")
            assert engine("clearsites")["cleared"]
            assert not jar("webkit") and not jar("chromium"), "Sign out left live cookies"
            page("document.cookie='offline=before; path=/; max-age=86400'; 1")
            sv.cmd({"do": "settings", "set": "general.engine", "value": False})
            sv.quit()
            sv.launch()
            sv.sp("open", url=base + "/offline")
            wait("last cookie in WebKit", lambda: jar("webkit").get("offline") == "before")
            assert engine("clearsites")["cleared"]
            sv.cmd({"do": "settings", "set": "general.engine", "value": True})
            sv.quit()
            sv.launch()
            sv.sp("open", url=base + "/clean")
            wait("request after offline clear", lambda: any(path == "/clean" for path, _ in requests))
            assert not next(header for path, header in requests if path == "/clean")
            assert not jar("webkit") and not jar("chromium"), "Signed-out cookies came back"
            print(f"Passed bidirectional sync ({took:.0f}s), host scope, session restore, immediate switches, "
                  "HttpOnly rotation, offline logout, and full clears with Chromium on and off.")
        finally:
            sv.quit()
            sv.wipe()
            server.shutdown()


if __name__ == "__main__":
    main()
