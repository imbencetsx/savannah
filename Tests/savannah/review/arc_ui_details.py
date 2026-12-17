#!/usr/bin/env python3
"""Capture tab identity, uneven pin counts, and Spoof UI in hidden probes.

Run after ./build.sh:
    python3 Tests/savannah/review/arc_ui_details.py OUT_DIR [SCENARIO ...]
"""

import arc_modes as review


def pin_grid_and_identity(out, base):
    tabs = review.populate(base)
    review.arc(True)
    review.capture(out, "active-host", "light", "dark")
    review.cmd("ui", address=False)
    review.capture(out, "active-title", "light", "dark")
    review.cmd("ui", address=True)
    for tab in tabs[3:5]:
        review.cmd("pin", id=tab)
    review.cmd("select", id=tabs[5])
    review.capture(out, "five-pins", "light", "dark")
    for tab in tabs[5:7]:
        review.cmd("pin", id=tab)
    loose = review.cmd("open", url=f"{base}/Reading")["id"]
    review.cmd("wait", id=loose, seconds=5)
    review.cmd("select", id=loose)
    review.capture(out, "seven-pins", "light", "dark")
    review.settings("sidebar.size.width", 165.25)
    review.capture(out, "seven-pins-narrow", "light", "dark")


def spoof_card(out, base):
    url = f"{base}/Spoof"
    tab = review.cmd("open", url=url)["id"]
    review.cmd("wait", id=tab, seconds=5)
    review.cmd("select", id=tab)
    for enabled in (False, True):
        state = "on" if enabled else "off"
        if enabled:
            review.cmd("spoof", site="127.0.0.1")
        for appearance in ("light", "dark"):
            review.capture(out, f"spoof-button-{state}", appearance)
            path = out / f"spoof-card-{state}-{appearance}.png"
            review.say(path.name, review.cmd("site", path=str(path)))
            path = out / f"spoof-hub-{state}-{appearance}.png"
            review.say(path.name, review.cmd("site", hub=True, path=str(path)))


def roomier_pins(out, base):
    review.populate(base)
    review.arc(True)
    review.capture(out, "arc-bigger-pins", "light", "dark")


def toolbar_join(out, base):
    review.populate(base)
    review.arc(True)
    for split in (True, False):
        review.cmd("split", action="enabled", on=split)
        stage = "pane-stage" if split else "single-stage"
        review.capture(out, f"toolbar-{stage}", "light", "dark")


def settings_copy(out, base):
    rows = review.cmd("settings", find="arc mode")["found"]
    review.say("Arc mode settings row", next(row for row in rows if row["id"] == "look.arc"))
    review.cmd("ui", show="search://settings/appearance")
    review.capture(out, "arc-mode-settings", "light", "dark")


if __name__ == "__main__":
    review.SCENARIOS = {
        "pin-grid-and-identity": (pin_grid_and_identity, {"sidebar": True}),
        "spoof-card": (spoof_card, {"sidebar": True}),
        "roomier-pins": (roomier_pins, {"sidebar": True, "sidebar.roomy": True,
                                       "sidebar.roomy.squares": True}),
        "toolbar-join": (toolbar_join, {"sidebar": True, "address.place": "page"}),
        "settings-copy": (settings_copy, {}),
    }
    review.main()
