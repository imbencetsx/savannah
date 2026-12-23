#!/usr/bin/env python3
"""The downloads button at the foot's corner and its card
(RecentDownloads.swift).

Build first (`./build.sh`), then `python3 Tests/savannah/recent_downloads.py`.
The app is started hidden in a world of its own. Checks that the button
stands by the page with the column on either side, that a press puts the
card up inside the window over the button and another puts it away, and that a folded column stays out under it.
"""
import subprocess
import sys
import time
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent.parent))
import split_view as sv  # noqa: E402

sv.use("savannah-recentdownloads")
W, H, COLUMN = 1100, 700, 248


def card(**how): return sv.cmd({"do": "recentdownloads", **how})


def main():
    t = sv.T()
    here = str(Path(__file__).resolve())
    try:
        sv.setup(**{"sidebar": True, "window.glass": True, "spaces": True, "spaces.buttons": True, "downloads.button": True})
        # setup writes switches only.
        for key, kind, value in [("downloads.open", "-string", "recent"), ("sidebar.position", "-string", "right"),
                                 ("sidebar.width", "-float", str(COLUMN))]:
            subprocess.run(["defaults", "write", sv.SUITE, key, kind, value], check=True)
        sv.launch()
        sv.cmd({"do": "resize", "width": W, "height": H, "steps": 1})
        time.sleep(0.5)
        for side in ("right", "left"):
            sv.cmd({"do": "settings", "set": "tabs.layout", "value": side})
            time.sleep(1)
            up = card(press=True, keep=[here])
            x, y, wide, tall = up["card"]
            bx, by, bw, bh = up["button"]
            t.ok(f"{side}: up", up["up"] and up["hanging"], up)
            edge = W - COLUMN if side == "right" else COLUMN
            t.ok(f"{side}: the button by the page", min(abs(bx - edge), abs(bx + bw - edge)) <= 16, up["button"])
            t.ok(f"{side}: inside the window", x >= 0 and y >= 0 and x + wide <= W and y + tall <= H, up["card"])
            t.ok(f"{side}: over the button", y + tall <= by and x < bx + bw / 2 < x + wide, up)
            away = card(press=True)
            t.ok(f"{side}: away", not away["up"] and not away["hanging"], away)

        sv.cmd({"do": "ui", "folded": True})
        time.sleep(0.6)
        sv.cmd({"do": "ui", "peek": True})
        time.sleep(0.8)
        up = card(press=True)
        time.sleep(1)
        t.ok("folded: the column stays out under it", card()["up"], up)
        card(press=True)
        sv.quit()
    finally:
        sv.finish()
    t.done()
    sys.exit(bool(t.failed))


if __name__ == "__main__":
    main()
