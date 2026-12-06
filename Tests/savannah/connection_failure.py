#!/usr/bin/env python3
"""Exercise the error page's actions against local HTTP and TLS servers."""
import ssl
import subprocess
import sys
import tempfile
import threading
import time
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent.parent))
import split_view as sv  # noqa: E402

sv.use("connection-failure")


class Page(BaseHTTPRequestHandler):
    def do_GET(self):
        body = b"<!doctype html><title>connection probe</title>"
        self.send_response(200)
        self.send_header("Content-Type", "text/html")
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def log_message(self, *_):
        pass


class TLSServer(ThreadingHTTPServer):
    def __init__(self, address, context):
        self.context = context
        super().__init__(address, Page)

    def process_request_thread(self, request, address):
        # A speculative WebKit connection must not block other handshakes.
        try:
            request.settimeout(8)
            connection = self.context.wrap_socket(request, server_side=True)
        except OSError:
            self.shutdown_request(request)
            return
        super().process_request_thread(connection, address)


def start(server):
    threading.Thread(target=server.serve_forever, daemon=True).start()


def until(read, ready):
    deadline = time.monotonic() + 8
    result = read()
    while not ready(result) and time.monotonic() < deadline:
        time.sleep(0.1)
        result = read()
    return result


def check(t, address, kind, expected):
    tab = sv.sp("open", url=address)["resultID"]
    action = lambda **extra: sv.cmd({"do": "connectionfailure", "id": tab, **extra})
    blocked = until(action, lambda state: state["warning"] == kind)
    t.ok(f"{kind}: the failed load offers the corresponding warning", blocked["warning"] == kind, blocked)
    action(proceed=True)

    def state():
        return next(page for page in sv.cmd({"do": "tabs"})["tabs"] if page["id"] == tab)

    arrived = until(state, lambda page: page["title"] == "connection probe" and not page["failure"])
    t.ok(f"{kind}: continuing loads the requested site",
         arrived["url"] == expected and arrived["title"] == "connection probe" and not arrived["failure"], arrived)


def main():
    t = sv.T()
    try:
        sv.setup()
        sv.launch()
        with ThreadingHTTPServer(("127.0.0.1", 0), Page) as server:
            start(server)
            url = f"http://127.0.0.1:{server.server_port}/page"
            try:
                check(t, url.replace("http:", "https:", 1), "http", url)
            finally:
                server.shutdown()

        with tempfile.TemporaryDirectory() as folder:
            cert, key = Path(folder) / "cert.pem", Path(folder) / "key.pem"
            subprocess.run(["/usr/bin/openssl", "req", "-x509", "-nodes", "-newkey", "rsa:2048",
                            "-days", "1", "-subj", "/CN=Savannah connection probe",
                            "-keyout", str(key), "-out", str(cert)], check=True, capture_output=True)
            tls = ssl.SSLContext(ssl.PROTOCOL_TLS_SERVER)
            tls.load_cert_chain(cert, key)
            with TLSServer(("127.0.0.1", 0), tls) as server:
                start(server)
                # The trailing dot resolves locally without using the
                # exact localhost name's built-in certificate exception.
                url = f"https://localhost.:{server.server_port}/page"
                try:
                    check(t, url, "certificate", url)
                finally:
                    server.shutdown()
    finally:
        sv.finish()
        t.done()
    return bool(t.failed)


if __name__ == "__main__":
    sys.exit(main())
