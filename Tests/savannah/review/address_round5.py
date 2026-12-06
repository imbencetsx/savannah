"""Sol's round-5 scenarios on the hidden harness: python3 Tests/savannah/review/address_round5.py OUT [sidebar|interactions|peeksplit|blank|toolbar|ports|site_return ...]"""
import sys
import time
from pathlib import Path

ROOT = Path.cwd()
sys.path.insert(0, str(ROOT / "Tests/savannah/review"))
import address_flow as probe

cmd, press, shot = probe.cmd, probe.press, probe.shot
state, split, replace = probe.state, probe.split, probe.replace
open_tab, say = probe.open_tab, probe.say


def click(x, y, direct=True):
    say("hit", cmd("hit", x=x, y=y))
    split("mouse", points=[[x, y], [x, y]], **({"to": "view"} if direct else {}))


def dimensions(width, height=670):
    say("resized", cmd("resize", width=width, height=height, steps=4))


def inspect(out, label):
    state(label)
    shot(out, label)


def sidebar(out, base):
    dimensions(1040)
    tab = open_tab(base + "/bright-sidebar")
    for mode in ("left", "right"):
        cmd("ui", side=mode)
        for appearance in ("light", "dark"):
            cmd("ui", look=appearance)
            shot(out, f"{mode}-{appearance}-rest")
            press("l", "cmd")
            inspect(out, f"{mode}-{appearance}-anchored")
            press("escape")
            inspect(out, f"{mode}-{appearance}-escape")
    cmd("ui", look="light")
    press("l", "cmd")
    dimensions(540)
    inspect(out, "right-resize-open")
    dimensions(1040)
    inspect(out, "right-grow-open")
    cmd("ui", side="left")
    inspect(out, "move-left-open")
    press("escape")
    press("l", "cmd")
    inspect(out, "left-reopen-after-move")
    press("escape")
    dimensions(400, 460)
    cmd("settings", set="sidebar.size.width", value=145)
    shot(out, "left-narrow-rest")
    press("l", "cmd")
    replace("local fox")
    inspect(out, "left-narrow-suggestions")
    press("escape")
    cmd("ui", side="right")
    shot(out, "right-narrow-rest")
    press("l", "cmd")
    replace("local fox")
    inspect(out, "right-narrow-suggestions")
    press("escape")
    cmd("settings", set="tabs.layout", value="top")
    shot(out, "top-narrow-rest")
    press("l", "cmd")
    replace("local fox")
    inspect(out, "top-narrow-suggestions")


def interactions(out, base):
    dimensions(1040)
    main = open_tab(base + "/bright-main")
    cmd("ui", look="light")
    shot(out, "before-address-click")
    click(95, 64)
    inspect(out, "synthetic-address-click")
    if cmd("suggest")["editing"]:
        press("escape")
    press("l", "cmd")
    click(500, 380)
    inspect(out, "dismiss-mouse-to-view")
    if cmd("suggest")["editing"]:
        click(500, 380, direct=False)
        inspect(out, "dismiss-mouse-through-app")
    if cmd("suggest")["editing"]:
        press("escape")
    press("l", "cmd")
    replace("wikipedia")
    press("tab")
    replace("a visible search")
    inspect(out, "locked-chip-query")
    click(500, 380)
    inspect(out, "dismiss-mouse-with-chip")
    # Invoke exactly the same method as the SwiftUI scrim tap.
    say("scrim dismissal callback", cmd("suggest", action="esc"))
    inspect(out, "after-scrim-dismissal-callback-with-chip")
    # Keep the query's destination on the local server.
    press("escape")
    if cmd("suggest")["editing"]:
        press("escape")
    press("l", "cmd")
    replace("local fox")
    press("down", "arrow")
    inspect(out, "down-before-return")
    press("return")
    cmd("wait", id=main, seconds=4)
    probe.current_tabs("Down then Return")


def peeksplit(out, base):
    dimensions(1040)
    main = open_tab(base + "/bright-peek-source")
    # Seed a history match before opening the Peek.
    other = open_tab(base + "/bright-opening-target")
    split("close", id=other)
    cmd("select", id=main)
    cmd("peek", url=base.replace("127.0.0.1", "localhost") + "/dark-peek")
    time.sleep(0.7)
    cmd("peek", focus=True)
    press("l", "cmd")
    inspect(out, "peek-command-l")
    press("escape")
    inspect(out, "peek-command-l-escape")
    say("Peek still visible", cmd("probe")["peekShown"])
    press("l", "cmd")
    replace("opening-target")
    inspect(out, "peek-history-suggestions")
    press("down", "arrow")
    inspect(out, "peek-selected-history")
    press("return")
    time.sleep(0.6)
    say("Peek after picked Return", cmd("peek", js="location.href"))
    probe.current_tabs("Main after picked Return")
    press("l", "cmd")
    replace("mouse choice")
    inspect(out, "peek-before-clicked-suggestion")
    say("Clicked search suggestion", cmd("suggest", action="take", index=0))
    probe.current_tabs("Main after clicked suggestion")
    say("Peek after clicked suggestion", cmd("peek", js="location.href"))
    inspect(out, "peek-after-clicked-suggestion")
    cmd("peek", url="close")
    right = open_tab(base + "/dark-split-right")
    split("enabled", on=True)
    split("pair", id=right, **{"with": main}, side="right")
    pair = split("state")["splits"][0]["id"]
    split("fraction", split=pair, fraction=0.25)
    split("focus", id=main)
    cmd("settings", set="look.arc", value=True)
    cmd("settings", set="sidebar.size.width", value=145)
    for width in (1040, 660, 570):
        dimensions(width, 630)
        for appearance in ("light", "dark"):
            cmd("ui", look=appearance)
            shot(out, f"split-{width}-{appearance}-rest")
            press("l", "cmd")
            replace("wikipedia")
            press("tab")
            replace("visible search words")
            inspect(out, f"split-{width}-{appearance}-cmd-l")
            press("t", "cmd")
            inspect(out, f"split-{width}-{appearance}-cmd-t")
            if appearance == "light":
                replace("wikipedia")
                press("tab")
                replace("visible search words")
                inspect(out, f"split-{width}-{appearance}-cmd-t-chip")
            press("escape")


def blank(out, base):
    dimensions(1040)
    open_tab(base + "/bright-before-blank")
    cmd("tiles", action="newtab")
    cmd("ui", look="light")
    shot(out, "blank-rest")
    cmd("ui", inline=True)
    inspect(out, "blank-address-click")
    press("escape")
    inspect(out, "blank-after-address-escape")


def toolbar(out, base):
    dimensions(1040)
    open_tab(base + "/bright-toolbar")
    cmd("ui", look="light")
    shot(out, "toolbar-rest")
    press("l", "cmd")
    inspect(out, "toolbar-initial")
    dimensions(660)
    inspect(out, "toolbar-shrink-open")
    dimensions(1300)
    inspect(out, "toolbar-grow-open")
    press("x")
    inspect(out, "toolbar-grow-typed")
    press("escape")
    press("l", "cmd")
    inspect(out, "toolbar-grow-reopen")
    press("escape")
    cmd("settings", set="tabs.layout", value="top")
    time.sleep(1.2)
    shot(out, "top-settled-rest")
    press("l", "cmd")
    inspect(out, "top-settled-open")
    press("escape")
    cmd("settings", set="tabs.layout", value="left")
    time.sleep(1.2)
    shot(out, "toolbar-settled-rest")
    press("l", "cmd")
    inspect(out, "toolbar-settled-open")


def ports(out, base):
    cmd("settings", set="look.arc", value=True)
    cmd("ui", address=True, look="light")
    open_tab(base.replace("127.0.0.1", "a-very-long-site-name-for-the-review.localhost") + "/bright-port")
    for width in (145, 400, 460, 520, 600):
        cmd("settings", set="sidebar.size.width", value=width)
        say("column width", cmd("probe")["columnWidth"])
        shot(out, f"long-port-{width}")
    cmd("settings", set="sidebar.size.width", value=145)
    open_tab(base + "/bright-port")
    shot(out, "short-port-145")
    cmd("settings", set="sidebar.size.width", value=400)
    shot(out, "short-port-400")


def site_return(out, base):
    dimensions(1040)
    tab = open_tab(base + "/bright-site-return")
    host = "review-search.localhost"
    target = base.replace("127.0.0.1", host) + "/site?q=%s"
    say("local site installed", cmd("sitesearch", action="adopt", host=host, template=target))
    press("l", "cmd")
    replace(host)
    press("tab")
    say("locked chip", cmd("sitesearch"))
    replace("local fox")
    inspect(out, "before-site-return")
    press("return")
    cmd("wait", id=tab, seconds=4)
    probe.current_tabs("Site chip Return")
    shot(out, "after-site-return")


def run():
    if len(sys.argv) < 2:
        sys.exit(__doc__)
    # Resolved: the app, opened apart, has a working directory of its own.
    out = Path(sys.argv[1]).resolve()
    out.mkdir(parents=True, exist_ok=True)
    scenarios = {s.__name__: s for s in (sidebar, interactions, peeksplit, blank, toolbar, ports, site_return)}
    with probe.sv.ThreadingHTTPServer(("127.0.0.1", 0), probe.Page) as server:
        probe.sv.threading.Thread(target=server.serve_forever, daemon=True).start()
        base = f"http://127.0.0.1:{server.server_port}"
        for name in sys.argv[2:] or list(scenarios):  # none named: all of them
            probe.sv.use("address-round5-" + name.replace("_", ""))
            try:
                probe.sv.setup(sidebar=True, **{"privacy.httpsFirst": False, "address.shown": name != "ports", "sidebar.sizing.on": True})
                for key, value in {
                    "address.place": "page" if name == "toolbar" else "side", "search.engine": "custom", "search.custom": base + "/search?q=%s",
                    "search.shift": "custom", "search.shiftCustom": base + "/shift?q=%s",
                    "pages.dusk": False, "newtab.floating": True,
                }.items():
                    probe.look.write(key, value)
                probe.sv.launch()
                cmd("suggest", on=False)
                scenarios[name](out, base)
            finally:
                probe.sv.finish()


if __name__ == "__main__":
    run()
