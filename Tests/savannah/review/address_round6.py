"""Sol's round-6 scenarios on the hidden harness: python3 Tests/savannah/review/address_round6.py OUT [crossing_input|split_geometry|blank_race|blank_focus|toolbar_extremes|sizes|...]"""
import sys
import time
from pathlib import Path
from statistics import median

sys.path.insert(0, str(Path.cwd() / "Tests/savannah/review"))
import address_round5 as r

p = r.probe
cmd, split, press, say = r.cmd, r.split, r.press, r.say
resize, inspect = r.dimensions, r.inspect
open_tab, replace = r.open_tab, r.replace


def frames(label):
    current = split("state")
    say(label, {k: current[k] for k in ("paneFrames", "splits")})


def pair(base):
    left = open_tab(base + "/bright-left")
    right = open_tab(base + "/dark-right")
    split("enabled", on=True)
    split("pair", id=right, **{"with": left}, side="right")
    split("focus", id=left)
    return left, right


def crossing(out, base):
    resize(1300)
    left, right = pair(base)
    frames("roomy before")
    press("t", "cmd")
    replace("local fox")
    inspect(out, "cross-roomy-start")
    resize(660)
    frames("cramped after resize")
    inspect(out, "cross-roomy-to-cramped")
    press("escape")
    press("t", "cmd")
    inspect(out, "cross-cramped-reopen")
    resize(1300)
    frames("roomy after resize")
    inspect(out, "cross-cramped-to-roomy")
    press("escape")
    press("t", "cmd")
    inspect(out, "cross-roomy-reopen")


def crossing_input(out, base):
    resize(1400)
    pair(base)
    press("t", "cmd")
    replace("local fox")
    inspect(out, "caret-roomy")
    frames("roomy")
    resize(970)
    frames("narrow")
    inspect(out, "caret-after-shrink")
    press("x")
    inspect(out, "after-shrink-first-key")
    replace("local fox")
    resize(1400)
    inspect(out, "caret-after-grow")
    press("x")
    inspect(out, "after-grow-first-key")
    press("escape")
    press("l", "cmd")
    replace("local fox")
    resize(970)
    press("x")
    inspect(out, "anchored-after-shrink-first-key")


def edgecases(out, base):
    resize(730)
    main = open_tab(base + "/bright-blank-pair")
    split("enabled", on=True)
    split("start")
    frames("initial blank split")
    inspect(out, "split-blank-before-command-l")
    cmd("ui", inline=True)
    inspect(out, "split-blank-click-hook-while-editing")
    press("l", "cmd")
    replace("draft for the blank pane")
    inspect(out, "split-blank-command-l")
    press("escape")
    frames("split after Escape")
    inspect(out, "split-blank-escape")
    press("escape")
    frames("split after second Escape")
    inspect(out, "split-blank-second-escape")
    if cmd("suggest")["editing"]:
        cmd("suggest", action="esc")
    split("start")
    replace("wikipedia")
    press("tab")
    replace("local fox")
    inspect(out, "split-blank-chip")
    press("t", "cmd")
    frames("split after Command-T on empty pane")
    inspect(out, "split-blank-command-t")
    if cmd("suggest")["editing"]:
        cmd("suggest", action="esc")
    split("select", id=main)
    right = open_tab(base + "/dark-pair-web")
    split("pair", id=right, **{"with": main}, side="right")
    split("focus", id=main)
    cmd("peek", url=base.replace("127.0.0.1", "localhost") + "/dark-peek-split")
    time.sleep(0.7)
    cmd("peek", focus=True)
    resize(1300)
    frames("peek over roomy")
    press("l", "cmd")
    inspect(out, "wide-split-peek-command-l")
    press("escape")
    resize(730)
    frames("peek over cramped")
    press("l", "cmd")
    inspect(out, "split-peek-command-l")
    replace("local fox")
    say("split Peek take", cmd("suggest", action="take", index=0))
    time.sleep(0.35)
    say("split Peek location", cmd("peek", js="location.href"))
    press("t", "cmd")
    inspect(out, "split-peek-command-t")
    say("peek after Command-T", cmd("probe")["peekShown"])
    p.current_tabs("tab list after Command-T")


def split_geometry(out, base):
    resize(1400)
    left, right = pair(base)
    key = split("state")["splits"][0]["id"]
    cmd("peek", url=base.replace("127.0.0.1", "localhost") + "/dark-peek-width")
    time.sleep(0.7)
    cmd("peek", focus=True)
    for label, fraction in (("wide", 0.5), ("narrow", 0.25)):
        split("fraction", split=key, fraction=fraction)
        frames("peek " + label)
        press("l", "cmd")
        replace("local fox")
        inspect(out, "peek-geometry-" + label)
        press("escape")
    press("t", "cmd")
    time.sleep(0.35)
    inspect(out, "peek-command-t-covered")
    say("Peek above new tab", cmd("probe")["peekShown"])
    cmd("peek", url="close")
    inspect(out, "peek-command-t-after-close")
    split("select", id=left)
    split("close", id=right)
    resize(1040)
    split("start")
    key = split("state")["splits"][0]["id"]
    split("fraction", split=key, fraction=0.73)
    frames("actual narrow blank pair")
    inspect(out, "cramped-blank-rest")
    cmd("ui", inline=True)
    inspect(out, "cramped-blank-click-hook")
    replace("wikipedia")
    press("tab")
    replace("local fox")
    inspect(out, "cramped-blank-chip")
    press("l", "cmd")
    inspect(out, "cramped-blank-command-l")


def blank_timing(out, base):
    resize(1040)
    tab = open_tab(base + "/bright-before")
    for mode in ("left", "top"):
        cmd("settings", set="tabs.layout", value=mode)
        cmd("select", id=tab)
        cmd("tiles", action="newtab")
        press("l", "cmd")
        p.state("immediate " + mode)
        press("a", "cmd")
        p.state("after select all " + mode)
        try:
            say("paste-free field entry", cmd("field", text="local fox"))
        except RuntimeError as err:
            # Only the field without an editor falls back to a key; a probe
            # gone visible, or any other error, stops the run.
            if "has no editor" not in str(err):
                raise
            say("synthetic typing helper", str(err))
            press("x")
        inspect(out, "blank-typed-" + mode)
        press("escape")
        inspect(out, "blank-Escape-" + mode)


def blank_race(out, base):
    resize(1040)
    tab = open_tab(base + "/bright-before")
    for mode in ("left", "top"):
        cmd("settings", set="tabs.layout", value=mode)
        for wait in (0, 1):
            cmd("select", id=tab)
            cmd("tiles", action="newtab")
            time.sleep(wait)
            press("l", "cmd")
            time.sleep(0.9)
            press("x")
            inspect(out, f"blank-{mode}-wait-{wait}-first-key")


def blank_focus(out, base):
    resize(1040)
    tab = open_tab(base + "/bright-before")
    for mode, opened_by in (("left", "command-l"), ("left", "click-hook"), ("top", "command-l"), ("top", "hidden-bar")):
        cmd("select", id=tab)
        cmd("settings", set="tabs.layout", value=mode)
        cmd("ui", address=opened_by != "hidden-bar")
        cmd("tiles", action="newtab")
        time.sleep(1.0)
        if opened_by == "click-hook":
            cmd("ui", inline=True)
        else:
            press("l", "cmd")
        time.sleep(0.9)
        inspect(out, f"blank-settled-{mode}-{opened_by}")
        press("x")
        inspect(out, f"blank-after-key-{mode}-{opened_by}")


def window_field(out, base):
    resize(1020)
    open_tab(base + "/bright-window-field")
    press("t", "cmd")
    inspect(out, "setting-mid-window-command-t")
    press("escape")
    press("l", "cmd")
    inspect(out, "setting-mid-window-command-l")
    press("escape")
    cmd("tiles", action="newtab")
    inspect(out, "setting-mid-window-blank")


def modes(out, base):
    resize(1020)
    open_tab(base + "/bright-window-field")
    cmd("settings", set="look.arc", value=True)
    cmd("ui", fullscreen=True, reveal=35)
    shot = p.shot
    shot(out, "fullscreen-rest")
    press("l", "cmd")
    inspect(out, "fullscreen-anchored")
    cmd("ui", reveal=0)
    inspect(out, "fullscreen-reveal-changed")
    cmd("ui", folded=True)
    inspect(out, "folded-while-open")
    press("escape")
    press("l", "cmd")
    inspect(out, "folded-reopen")
    press("escape")
    cmd("ui", folded=False, fullscreen=False)
    press("l", "cmd")
    inspect(out, "exit-fullscreen-reopen")
    press("escape")
    cmd("settings", set="look.arc", value=False)
    cmd("settings", set="tabs.layout", value="top")
    resize(640, 460)
    for look in ("light", "dark"):
        cmd("ui", look=look)
        shot(out, "top-minimum-rest-" + look)
        press("l", "cmd")
        replace("wikipedia")
        press("tab")
        replace("long-enough text to make clipping obvious")
        inspect(out, "top-minimum-chip-" + look)
        press("escape")
        press("escape")


def private(out, base):
    resize(1040)
    open_tab(base + "/bright-public")
    cmd("settings", set="tabs.privateWindow", value=True)
    split("private", url=base + "/dark-private")
    say("windows", cmd("windows"))
    cmd("settings", window=2, set="look.arc", value=True)
    cmd("ui", window=2, look="dark")
    cmd("resize", window=2, width=660, height=670, steps=4)
    cmd("wait", window=2, id=cmd("tabs", window=2)["tabs"][0]["id"], seconds=4)

    def private_capture(label):
        field = cmd("suggest", window=2)
        probe = cmd("probe", window=2)
        say(label, {**field, "fieldFrame": probe.get("fieldFrame"),
                    "responderIsAddress": probe.get("responderIsAddress")})
        say(label, cmd("picture", window=2, path=str(out / f"{label}.png")))

    private_capture("private-rest")
    cmd("press", window=2, code=37, chars="l", mods=["cmd"], letgo=True)
    private_capture("private-anchored")
    cmd("press", window=2, code=7, chars="x", mods=[])
    private_capture("private-typed")
    cmd("press", window=2, code=53, chars="\x1b", mods=[])
    press("l", "cmd")
    inspect(out, "public-anchored-after-private")


def toolbar_extremes(out, base):
    resize(640, 500)
    open_tab(base + "/bright-toolbar-extremes")
    cmd("settings", set="sidebar.size.width", value=440)
    cmd("ui", look="dark")
    for mode in ("left", "right"):
        cmd("ui", side=mode)
        p.shot(out, f"wide-column-{mode}-toolbar-rest")
        press("l", "cmd")
        replace("wikipedia")
        press("tab")
        replace("local fox")
        inspect(out, f"wide-column-{mode}-toolbar-chip")
        press("escape")
        press("escape")
    resize(900, 590)
    p.shot(out, "roomier-right-toolbar-rest")
    press("l", "cmd")
    inspect(out, "roomier-right-toolbar-open")


def sizes(out, base):
    resize(900)
    active = open_tab(base + "/bright-resize")
    for n in range(10):
        open_tab(base + f"/bright-tab-{n}")
    cmd("select", id=active)
    for mode in ("left", "right"):
        cmd("ui", side=mode)
        for enabled in (False, True):
            cmd("settings", set="address.floats", value=enabled)
            for opened in (False, True):
                if opened:
                    press("l", "cmd")
                    replace("draft retained while dragging")
                for start, finish in ((320, 175), (175, 320)):
                    samples = cmd("edgetime", **{"from": start, "to": finish, "steps": 60, "held": True})
                    times = sorted(x["ms"] for x in samples["passes"] if x["at"] < 1000)
                    say("edge timings", {"mode": mode, "floats": enabled, "editing": opened,
                        "direction": [start, finish], "n": len(times), "median": median(times),
                        "p95": times[int(0.95 * len(times))], "max": max(times),
                        "bodies": cmd("bodies")["bodies"]})
                inspect(out, f"edge-{mode}-{enabled}-{opened}")
                if opened:
                    press("escape")


def main():
    if len(sys.argv) < 3:
        sys.exit(__doc__ + "\nName at least one scenario.")
    out = Path(sys.argv[1]).resolve()
    out.mkdir(parents=True, exist_ok=True)
    with p.sv.ThreadingHTTPServer(("127.0.0.1", 0), p.Page) as server:
        p.sv.threading.Thread(target=server.serve_forever, daemon=True).start()
        base = f"http://127.0.0.1:{server.server_port}"
        for name in sys.argv[2:]:
            p.sv.use("sol-review6-" + name.replace("_", ""))
            try:
                p.sv.setup(sidebar=True, **{"privacy.httpsFirst": False, "address.shown": True,
                                           "sidebar.sizing.on": True})
                for k, v in {"search.engine": "custom", "search.custom": base + "/search?q=%s",
                             "newtab.floating": True, "pages.dusk": False}.items():
                    p.look.write(k, v)
                if name == "toolbar_extremes":
                    p.look.write("address.place", "page")
                if name == "window_field":
                    p.look.write("field.window", True)
                    p.look.write("address.shown", False)
                p.sv.launch()
                cmd("suggest", on=False)
                globals()[name](out, base)
            finally:
                p.sv.finish()


if __name__ == "__main__":
    main()
