#!/usr/bin/env python3
"""Ardia's tab hover card (TabHoverCard.swift).

Build first (`./build.sh`), then `python3 Tests/savannah/hover_card.py`.
The app is started hidden in a world of its own with tabs in the sidebar.
Checks that the card comes up for a row at Ardia's width, light and dark,
moves to another row while up, and is refused with its setting off. A
hidden window can't picture SwiftUI's glass, so there is no picture.
"""
import sys
import threading
import time
from http.server import ThreadingHTTPServer, BaseHTTPRequestHandler
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent.parent))
import split_view as sv  # noqa: E402

sv.use("savannah-hovercard")

# The glass card is measured directly in the browser window.
WIDTH = 264


class Page(BaseHTTPRequestHandler):
    def do_GET(self):
        name = self.path.strip("/") or "Mail"
        body = f"<!doctype html><title>{name} — a page with a long title to fade</title><h1>{name}</h1>".encode()
        self.send_response(200)
        self.send_header("Content-Type", "text/html")
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def log_message(self, *a):
        pass


def main():
    server = ThreadingHTTPServer(("127.0.0.1", 0), Page)
    threading.Thread(target=server.serve_forever, daemon=True).start()
    base = f"http://127.0.0.1:{server.server_port}"
    failures = []
    try:
        sv.setup(**{"privacy.httpsFirst": False, "sidebar": True, "window.glass": True, "sidebar.glass": True})
        sv.launch()
        tabs = [sv.cmd({"do": "open", "url": f"{base}/{name}"})["id"] for name in ("Mail", "Docs", "News", "Notes")]
        for tab in tabs:
            sv.cmd({"do": "wait", "id": tab, "seconds": 10})
        sv.cmd({"do": "select", "id": tabs[0]})
        time.sleep(1)

        for look in ("light", "dark"):
            sv.cmd({"do": "ui", "look": look})
            time.sleep(0.8)
            before = {w["number"] for w in sv.cmd({"do": "probe"})["windows"]}
            answer = sv.cmd({"do": "hovercard", "id": tabs[2]})
            if any(w["number"] not in before and w["kind"] == "NSPanel"
                   for w in sv.cmd({"do": "probe"})["windows"]):
                failures.append(f"{look}: hover glass is in a separate, inactive panel")
            print(look, answer)
            if not answer.get("shown"):
                failures.append(f"{look}: not shown: {answer}")
            elif abs(answer["width"] - WIDTH) > 1:
                failures.append(f"{look}: {answer['width']} wide, not {WIDTH}")

        answer = sv.cmd({"do": "hovercard", "id": tabs[3]})
        if answer.get("tab", "").lower()[:8] != tabs[3].lower()[:8]:
            failures.append(f"moved: still on another tab: {answer}")

        sv.cmd({"do": "settings", "set": "tabs.hoverCard", "value": False})
        try:
            answer = sv.cmd({"do": "hovercard", "id": tabs[1]})
            failures.append(f"off: still shown: {answer}")
        except RuntimeError as error:
            if not str(error).endswith(": off"):
                failures.append(f"off: {error}")
        sv.quit()
    finally:
        sv.finish()
    if failures:
        sys.exit("FAIL\n" + "\n".join(failures))
    print("ok")


if __name__ == "__main__":
    main()
