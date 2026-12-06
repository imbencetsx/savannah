#!/usr/bin/env python3
"""The address opened as Zen opens it (FloatingAddress.swift), in a hidden
probe: a click on the address bar brings up the floating field over the
page, on Liquid Glass, with the page's address in it; Escape puts it away;
switched off, the address is edited where it stands.

Build with ./build.sh, then run:
    python3 Tests/savannah/floating_address.py OUT_DIR
Pictures go to OUT_DIR, checks to stdout; it exits non-zero if one fails.
Liquid Glass draws as an opaque pane in hidden pictures (cacheDisplay).
"""
import sys
import threading
import time
from http.server import ThreadingHTTPServer
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import look

sv = look.sv
failed = []


def cmd(verb, **args):
    return sv.cmd({"do": verb, **args})


def check(name, ok, detail=""):
    print(("ok  " if ok else "FAIL") + f" {name}" + (f" ({detail})" if detail else ""), flush=True)
    if not ok:
        failed.append(name)


def field():
    return cmd("suggest")


def picture(out, label, appearance):
    cmd("ui", look=appearance)
    time.sleep(0.6)
    cmd("picture", path=str(out / f"{label}-{appearance}.png"))


def run(out, base):
    tabs = [cmd("open", url=f"{base}/{name}")["id"] for name, _ in look.SITES[:3]]
    for tab in tabs:
        cmd("wait", id=tab, seconds=5)
    cmd("select", id=tabs[1])
    page = f"/{look.SITES[1][0]}"

    values = cmd("settings")["values"]
    check("on unless turned off", values.get("address.floats.on") is True, str(values.get("address.floats.on")))

    cmd("ui", inline=True)
    time.sleep(0.5)
    state = field()
    check("the click opens the field", state["editing"] is True)
    check("over the page, not in place", state.get("inline") is False, str(state.get("inline")))
    check("the page's address in it", page in state["typed"], state["typed"])
    for appearance in ("light", "dark"):
        picture(out, "floating", appearance)

    cmd("suggest", action="esc")  # Escape
    time.sleep(0.4)
    check("Escape puts it away", field()["editing"] is False)

    cmd("settings", set="address.floats", value=False)
    cmd("ui", inline=True)
    time.sleep(0.5)
    state = field()
    check("switched off, the address is edited where it stands",
          state["editing"] is True and state.get("inline") is True, str(state.get("inline")))
    picture(out, "inline", "light")
    cmd("suggest", action="esc")


def main():
    if len(sys.argv) < 2:
        sys.exit(__doc__)
    out = Path(sys.argv[1]).resolve()
    out.mkdir(parents=True, exist_ok=True)
    with ThreadingHTTPServer(("127.0.0.1", 0), look.Page) as server:
        threading.Thread(target=server.serve_forever, daemon=True).start()
        base = f"http://127.0.0.1:{server.server_port}"
        sv.use("floating-address")
        try:
            sv.setup(**{"privacy.httpsFirst": False})
            look.write("address.shown", True)
            sv.launch()
            run(out, base)
        finally:
            sv.finish()
    if failed:
        sys.exit("Failed: " + ", ".join(failed))


if __name__ == "__main__":
    main()
