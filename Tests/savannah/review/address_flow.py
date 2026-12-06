#!/usr/bin/env python3
"""Exercise the floating address through the hidden probe only.

Run python3 Tests/savannah/review/address_flow.py OUT_DIR [flow|arc|layout|port ...].
Each scenario runs in an isolated profile. No global pointer or pasteboard input.
"""
import json
import sys
import time
from pathlib import Path
from urllib.parse import urlsplit

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
import look

sv = look.sv


class Page(sv.H):
    def do_GET(self):
        path = urlsplit(self.path).path
        if not path.startswith(("/bright", "/dark")):
            return super().do_GET()
        title = path.strip("/")
        background, foreground = ("#141414", "#eee") if path.startswith("/dark") else ("#fff", "#141414")
        body = (
            f"<!doctype html><title>{title}</title><style>"
            f"body {{ background:{background}; color:{foreground}; font:24px system-ui; padding:24px; }}"
            f"</style><h1>{title}</h1><input aria-label='Page input'>"
            """<button onclick='this.textContent = "Clicked"'>Page button</button>"""
        ).encode()
        self.send_response(200)
        self.send_header("Content-Type", "text/html")
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)


def cmd(verb, **args):
    reply = sv.cmd({"do": verb, **args})
    if reply.get("onScreen") and isinstance(reply["onScreen"], list):
        raise RuntimeError(f"Probe became visible: {reply['onScreen']}")
    return reply


def split(action, **args):
    return cmd("split", action=action, **args)


def say(label, value):
    print(label, json.dumps(value, sort_keys=True), flush=True)


def state(label):
    field = cmd("suggest")
    probe = cmd("probe")
    say(label, {
        **{key: field[key] for key in ("editing", "inline", "typed", "picked", "completed", "offers")},
        **{key: probe.get(key) for key in ("fieldFrame", "fieldName", "placeholder", "responder", "responderIsAddress")},
        "active": next((tab["id"] for tab in cmd("tabs")["tabs"] if tab["active"]), None),
    })


def shot(out, label):
    time.sleep(0.35)
    say(label, cmd("picture", path=str(out / f"{label}.png")))


def press(key, *mods):
    code, chars = {
        "l": (37, "l"), "t": (17, "t"), "a": (0, "a"), "x": (7, "x"),
        "return": (36, "\r"), "escape": (53, "\x1b"), "delete": (51, "\x7f"),
        "tab": (48, "\t"), "down": (125, "\uf701"), "back": (33, "["),
    }[key]
    return cmd("press", code=code, chars=chars, mods=mods, letgo="cmd" in mods)


def click(x, y):
    say("hit", cmd("hit", x=x, y=y))
    split("mouse", points=[[x, y], [x, y]], to="view")


def open_tab(url):
    tab = split("open", url=url)["resultID"]
    cmd("wait", id=tab, seconds=4)
    cmd("select", id=tab)
    return tab


def current_tabs(label):
    say(label, [{key: tab[key] for key in ("id", "url", "canBack", "hasKeys", "blank")}
                for tab in split("state")["tabs"]])


def replace(text):
    press("a", "cmd")
    say("type", cmd("field", text=text))


def flow(out, base):
    cmd("resize", width=1040, height=670, steps=1)
    tab = open_tab(base + "/bright-original")
    cmd("ui", inline=True)
    state("address click hook")
    shot(out, "click-selected")
    press("x")
    state("single keystroke replaces selection")
    press("escape")
    state("Escape after typing")
    press("l", "cmd")
    state("reopened canonical address")
    press("l", "cmd")
    state("second Command-L")

    cmd("ui", inline=True)
    replace(base + "/dark-next")
    press("return")
    cmd("wait", id=tab, seconds=4)
    current_tabs("URL Return")
    press("l", "cmd")
    replace("local fox")
    press("return")
    cmd("wait", id=tab, seconds=4)
    current_tabs("search Return")
    say("global history", cmd("history"))
    press("back", "cmd")
    cmd("wait", id=tab, seconds=4)
    current_tabs("Back from search")

    for appearance in ("light", "dark"):
        cmd("ui", look=appearance)
        for surface in ("bright", "dark"):
            cmd("ui", go=f"{base}/{surface}-material")
            cmd("wait", id=tab, seconds=4)
            press("l", "cmd")
            shot(out, f"selected-{surface}-{appearance}")
            press("delete")
            shot(out, f"placeholder-{surface}-{appearance}")
            replace("local")
            shot(out, f"suggestions-{surface}-{appearance}")
            press("down", "arrow")
            state(f"Down picks a row {surface} {appearance}")
            shot(out, f"picked-{surface}-{appearance}")
            replace("wikipedia")
            state("site offer")
            shot(out, f"site-offer-{surface}-{appearance}")
            press("tab")
            say("Tab locks site chip", cmd("sitesearch"))
            shot(out, f"site-chip-{surface}-{appearance}")
            press("escape")
            state("first Escape with site chip")
            press("escape")
            state("second Escape with site chip")

    cmd("ui", look="light", go=base + "/bright-outside")
    cmd("wait", id=tab, seconds=4)
    press("l", "cmd")
    click(430, 125)
    state("synthetic outside click")
    shot(out, "after-outside-click")
    cmd("suggest", action="esc")

    press("l", "cmd")
    replace(base + "/bright-carried-draft")
    state("before Command-T")
    shot(out, "draft-this-tab")
    press("t", "cmd")
    state("after Command-T")
    shot(out, "draft-new-tab")
    press("return")
    current_tabs("Command-T then Return")

    blank = cmd("tiles", action="newtab")
    say("new blank", blank)
    press("l", "cmd")
    replace("unsent blank draft")
    press("escape")
    state("Escape on blank")
    shot(out, "blank-escape")
    press("l", "cmd")
    replace(base + "/bright-filled-blank")
    press("return")
    current_tabs("blank Return")


def layout(out, base):
    cmd("resize", width=1040, height=670, steps=1)
    left = open_tab(base + "/bright-left")
    for mode in ("left", "top"):
        cmd("settings", set="tabs.layout", value=mode)
        for appearance in ("light", "dark"):
            cmd("ui", look=appearance, inline=True)
            state(f"{mode} address opens floating field {appearance}")
            shot(out, f"{mode}-address-{appearance}")
            press("escape")
    cmd("settings", set="tabs.layout", value="left")
    cmd("ui", look="light")
    shot(out, "page-toolbar-controls")
    for appearance in ("light", "dark"):
        cmd("ui", look=appearance, inline=True)
        state(f"page toolbar {appearance}")
        shot(out, f"page-toolbar-address-{appearance}")
        press("escape")
    say("Copy Address action", cmd("copyaddress"))
    say("Site Settings panel", cmd("site", hub=True, path=str(out / "site-settings.png")))
    state("after address actions")

    cmd("peek", url=base.replace("127.0.0.1", "localhost") + "/dark-peek")
    time.sleep(1)
    say("Copy Address with Peek in front", cmd("copyaddress"))
    shot(out, "peek-copy-address")
    cmd("ui", inline=True)
    state("address click with Peek in front")
    shot(out, "peek-address")
    replace(base + "/dark-peek-return")
    press("return")
    time.sleep(0.5)
    say("Peek after Return", cmd("peek", js="location.href"))
    current_tabs("underlying tab after Peek Return")
    press("l", "cmd")
    replace("peek search")
    press("return", "shift")
    time.sleep(0.5)
    say("Peek after Shift-Return", cmd("peek", js="location.href"))
    current_tabs("underlying tab after Peek Shift-Return")
    shot(out, "peek-shift-return")
    cmd("peek", url="close")
    shot(out, "peek-shift-return-underlying")

    right = open_tab(base + "/dark-right")
    split("enabled", on=True)
    split("pair", id=right, **{"with": left}, side="right")
    for side, tab, appearance in (("right", right, "dark"), ("left", left, "light")):
        split("focus", id=tab)
        cmd("ui", look=appearance, inline=True)
        state(f"split {side} focused")
        shot(out, f"split-{side}-address")
        replace(base + f"/bright-changed-{side}")
        press("return")
        cmd("wait", id=tab, seconds=4)
        current_tabs(f"split {side} Return")
    pair = split("state")["splits"][0]["id"]
    split("fraction", split=pair, fraction=0.25)
    split("focus", id=left)
    say("compact split panes", split("state")["paneFrames"])
    press("l", "cmd")
    replace("wikipedia")
    press("tab")
    state("site chip in compact split")
    for appearance in ("light", "dark"):
        cmd("ui", look=appearance)
        shot(out, f"compact-split-site-chip-{appearance}")


def arc(out, base):
    cmd("settings", set="look.arc", value=True)
    cmd("settings", set="sidebar.size.width", value=180)
    for index in range(5):
        pin = open_tab(base + f"/bright-pin-{index}")
        cmd("pin", id=pin)
    active = open_tab(base + "/dark-Arc-row")
    for appearance in ("light", "dark"):
        cmd("ui", look=appearance, address=True)
        shot(out, f"arc-title-grid-edge-{appearance}")
    cmd("settings", set="look.arc", value=False)
    cmd("ui", look="light", address=True)
    shot(out, "plain-sidebar-title-with-address-setting")
    cmd("settings", set="look.arc", value=True)
    cmd("settings", set="sidebar.size.width", value=145)
    cmd("ui", go=base.replace("127.0.0.1", "deep-subdomain-of-the-review.localhost") + "/bright-narrow")
    cmd("wait", id=active, seconds=4)
    for appearance in ("light", "dark"):
        cmd("ui", look=appearance)
        shot(out, f"arc-narrow-title-{appearance}")


def port(out, base):
    cmd("settings", set="look.arc", value=True)
    cmd("settings", set="sidebar.size.width", value=145)
    cmd("ui", address=True)
    url = base.replace("127.0.0.1", "a-very-long-site-name-for-the-review.localhost")
    open_tab(url + "/bright-port")
    for appearance in ("light", "dark"):
        cmd("ui", look=appearance)
        shot(out, f"arc-narrow-port-{appearance}")
    cmd("settings", set="sidebar.size.width", value=400)
    for appearance in ("light", "dark"):
        cmd("ui", look=appearance)
        shot(out, f"arc-wide-port-{appearance}")


def main():
    if len(sys.argv) < 2:
        sys.exit(__doc__)
    out = Path(sys.argv[1]).resolve()
    out.mkdir(parents=True, exist_ok=True)
    scenarios = {"flow": flow, "layout": layout, "arc": arc, "port": port}
    with sv.ThreadingHTTPServer(("127.0.0.1", 0), Page) as server:
        sv.threading.Thread(target=server.serve_forever, daemon=True).start()
        base = f"http://127.0.0.1:{server.server_port}"
        for name in sys.argv[2:] or scenarios:
            sv.use(f"address-review-{name}")
            try:
                sv.setup(sidebar=True, **{"privacy.httpsFirst": False, "address.shown": name != "port", "sidebar.sizing.on": True})
                for key, value in {
                    "address.place": "page" if name == "layout" else "side",
                    "search.engine": "custom", "search.custom": base + "/search?q=%s",
                    "search.shift": "custom", "search.shiftCustom": base + "/shift?q=%s",
                    "pages.dusk": False, "newtab.floating": True,
                }.items():
                    look.write(key, value)
                sv.launch()
                cmd("suggest", on=False)
                scenarios[name](out, base)
            finally:
                sv.finish()


if __name__ == "__main__":
    main()
