#!/usr/bin/env python3
"""Review Arc mode in a hidden, isolated Search probe.

Build with ./build.sh, then run:
    python3 Tests/savannah/review/arc_modes.py OUT_DIR [SCENARIO ...]
The default is to run every scenario. Results and PNG paths go to stdout.

What the pictures can't show: they are drawn with cacheDisplay, which
rounds every corner of a layer and ignores its maskedCorners. A page under
the rows inside the card (address.place = page) has square top corners on
screen but round ones here; Liquid Glass draws as an opaque white panel.
"""
import json
import sys
import threading
import time
from http.server import ThreadingHTTPServer
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
import look

sv = look.sv


def cmd(verb, **args):
    reply = sv.cmd({"do": verb, **args})
    # As address_flow's and browser_ui's: a probe on screen stops the run.
    if isinstance(reply, dict) and isinstance(reply.get("onScreen"), list) and reply["onScreen"]:
        raise RuntimeError(f"Probe became visible: {reply['onScreen']}")
    return reply


def settings(key, value):
    return cmd("settings", set=key, value=value)["values"]


def arc(on):
    return settings("look.arc", on)


def say(label, values):
    print(label, json.dumps(values, sort_keys=True), flush=True)


def capture(out, label, *appearances, window=1):
    for appearance in appearances or ("light",):
        cmd("ui", look=appearance, window=window)
        time.sleep(0.65)
        say(label, cmd("picture", window=window, path=str(out / f"{label}-{appearance}.png")))


def layout(label):
    prefs = cmd("settings")["values"]
    browser = cmd("probe")
    say(label, {"arc": prefs["look.arc.on"], "layout": prefs["tabs.layout"],
                "side": browser["sidePosition"], "icons": browser["sideIcons"]})


def space(label, window=1, **args):
    state = cmd("space", window=window, **args)
    say(label, {key: state[key] for key in ("current", "wash", "gradient", "strength", "making", "picker")})
    return state


def populate(base):
    tabs = [cmd("open", url=f"{base}/{name}")["id"] for name, _ in look.SITES]
    for tab in tabs:
        cmd("wait", id=tab, seconds=5)
    for tab in tabs[:3]:
        cmd("pin", id=tab)
    cmd("select", id=tabs[4])
    return tabs


def interactions(out, base):
    tabs = populate(base)
    cmd("split", action="enabled", on=False)
    capture(out, "plain-top", "light", "dark")
    arc(True)
    capture(out, "arc", "light", "dark")
    settings("tabs.layout", "right")
    capture(out, "arc-right")
    settings("tabs.layout", "icons")
    capture(out, "arc-icons", "light", "dark")
    settings("tabs.layout", "left")
    settings("sidebar.size.width", 165.25)
    capture(out, "arc-narrow", "light", "dark")
    settings("sidebar.size.width", 220)
    cmd("ui", folded=True)
    capture(out, "arc-folded")
    cmd("ui", hides=True)
    capture(out, "arc-hidden")
    cmd("ui", folded=False, hides=False)
    cmd("split", action="enabled", on=True)
    left = cmd("split", action="open", url=f"{base}/News")["resultID"]
    right = cmd("split", action="open", url=f"{base}/Weather")["resultID"]
    cmd("wait", id=left, seconds=5)
    cmd("wait", id=right, seconds=5)
    cmd("split", action="pair", id=right, **{"with": left}, side="right")
    capture(out, "arc-split", "light", "dark")
    pane_frames = cmd("split", action="state")["paneFrames"]
    say("split panes", pane_frames)
    if len(pane_frames) != 2:
        raise RuntimeError("expected two panes after pairing")
    cmd("select", id=tabs[6])
    capture(out, "arc-split-single")
    arc(False)
    capture(out, "restored-top")
    layout("restored-top")
    for term in ("arc mode", "zen", "dia", "vertical tabs", "set up like arc"):
        found = cmd("settings", find=term)["found"]
        say(f"settings find {term!r}", [item["id"] for item in found])
    cmd("ui", show="search://settings/appearance")
    capture(out, "settings-appearance")


def materials(out, base, label):
    populate(base)
    settings("tabs.layout", "left")
    capture(out, f"{label}-plain", "light", "dark")
    arc(True)
    capture(out, f"{label}-arc", "light", "dark")


def tab_glass(out, base):
    tabs = populate(base)
    arc(True)
    capture(out, "arc-glass-row", "light", "dark")
    cmd("select", id=tabs[0])
    capture(out, "arc-glass-pin", "light", "dark")


def space_scenarios(out, base):
    populate(base)
    arc(True)
    space("arc without spaces")
    cmd("ui", spaces=True)
    space("arc uncoloured space")
    for strength in ("subtle", "rich", "vivid"):
        space("custom colour", action="colour", colour=5)
        space("custom colour strength", action="strength", strength=strength)
        capture(out, f"arc-colour-{strength}", "light", "dark")
    space("custom gradient", action="gradient", colours=["#FF4070", "#15C08A"], angle=45)
    space("custom gradient subtle", action="strength", strength="subtle")
    capture(out, "arc-custom-gradient", "light", "dark")
    space("explicit Arc gradient", action="gradient", colours=["#7FA2F7", "#C79BF2"], angle=135)
    capture(out, "arc-explicit-gradient")
    space("new uncoloured space", action="new", name="Review space")
    for distance in (-240, 240):
        space("space swipe", action="swipe", dx=distance)
        time.sleep(0.7)
        if space("after space swipe")["making"]:
            capture(out, "arc-making-space")
            break
    settings("tabs.privateWindow", True)
    cmd("split", action="private", url=f"{base}/Private")
    windows = cmd("windows")["windows"]
    private = next(w for w in windows if f"{base}/Private" in w["tabs"])
    say("private window", {k: private[k] for k in ("n", "tabs", "stores", "shown")})
    space("private window with Arc", window=private["n"])
    capture(out, "arc-private", "light", "dark", window=private["n"])
    arc(False)
    space("private window without Arc", window=private["n"])
    capture(out, "plain-private", "light", "dark", window=private["n"])


def restore(out, base):
    layout("original right icons")
    arc(True)
    layout("Arc on from right icons")
    sv.quit()
    sv.launch()
    layout("Arc on after relaunch")
    arc(False)
    layout("restored right icons")
    settings("tabs.layout", "top")
    cmd("ui", side="right", cards=False)
    layout("original top with remembered right side")
    arc(True)
    arc(False)
    layout("restored top with remembered side")
    settings("tabs.layout", "icons")
    layout("icons after restoring top")


def sizing(out, base):
    populate(base)
    for mode in (False, True):
        values = arc(mode)
        say(f"roomy, bigger squares off, Arc={mode}", values["sidebar.sizes"])
        capture(out, f"roomy-small-pins-{mode}", "light", "dark")
    settings("sidebar.size.tabHeight", 31)
    settings("sidebar.size.pinHeight", 38)
    settings("sidebar.size.addressHeight", 28)
    values = cmd("settings")["values"]
    say("custom sizes", values["sidebar.sizes"])
    capture(out, "arc-custom-sizes")


def floating_home(out, base):
    populate(base)
    arc(True)
    cmd("ui", folded=True, peek=True)
    capture(out, "arc-floating-card-column", "light", "dark")
    say("floating over card", cmd("fold", path=str(out / "arc-floating-over-card.png")))
    cmd("ui", folded=False, peek=False, cards=False)
    capture(out, "arc-edge-to-edge")
    cmd("ui", folded=True, peek=True)
    capture(out, "arc-floating-edge-to-edge")
    say("floating over edge-to-edge page", cmd("fold", path=str(out / "arc-floating-over-edge.png")))
    cmd("ui", folded=False, peek=False, cards=True)
    cmd("tiles", action="newtab")
    capture(out, "arc-themed-home", "light", "dark")
    arc(False)
    capture(out, "plain-themed-home", "light", "dark")


SCENARIOS = {
    "interactions": (interactions, {"sidebar": False, "layout.cards": False}),
    "restore": (restore, {"sidebar": True, "sidebar.icons": True, "sidebar.position": "right"}),
    "spaces": (space_scenarios, {"sidebar": True}),
    "sizing": (sizing, {"sidebar": True, "sidebar.roomy": True, "sidebar.roomy.squares": False,
                        "sidebar.sizing.on": True}),
    "floating-home": (floating_home, {"sidebar": True, "sidebar.floating": True, "home.theme": "gradient",
                                      "home.theme.behindSidebar": True}),
    "frosted": (lambda out, base: materials(out, base, "frosted"),
                {"window.glass": True, "window.glass.style": "frosted"}),
    "liquid": (lambda out, base: materials(out, base, "liquid"),
               {"window.glass": True, "window.glass.style": "liquid"}),
    "tab-glass": (tab_glass, {"tabs.liquid": True, "tabs.liquid.pins": True}),
    "page-toolbar": (lambda out, base: materials(out, base, "page-toolbar"),
                     {"address.place": "page"}),
}


def main():
    if len(sys.argv) < 2:
        sys.exit(__doc__)
    out = Path(sys.argv[1]).resolve()
    out.mkdir(parents=True, exist_ok=True)
    with ThreadingHTTPServer(("127.0.0.1", 0), look.Page) as server:
        threading.Thread(target=server.serve_forever, daemon=True).start()
        base = f"http://127.0.0.1:{server.server_port}"
        failures = []
        for name in sys.argv[2:] or SCENARIOS:
            run, prefs = SCENARIOS[name]
            print(f"--- {name} ---", flush=True)
            sv.use(f"arc-r-{name}")
            try:
                sv.setup(**{"privacy.httpsFirst": False})
                for key, value in {"address.shown": True, **prefs}.items():
                    look.write(key, value)
                sv.launch()
                run(out, base)
            except (OSError, RuntimeError, KeyError, StopIteration) as error:
                say(f"{name} failed", repr(error))
                failures.append(name)
            finally:
                sv.finish()
        if failures:
            sys.exit("Failed scenarios: " + ", ".join(failures))


if __name__ == "__main__":
    main()
