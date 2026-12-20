#!/usr/bin/env python3
"""Your extensions in Chromium tabs (ChromiumExtensions.swift): added in
savannah, they are in Chromium after a relaunch under their own Web Store
ids; their content scripts and network rules work on a Chromium tab; a
button with a popup opens it over the tab, and the popup's "active tab" is
that tab; a button with no popup (WhatFont) runs its own click listener on
the tab. Needs the network (the Chrome Web Store)."""
import os
import subprocess
import sys
import time
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent.parent))
import split_view as sv

sv.use("chromium-extensions")
DARK_READER = "eimadpbcbfnmbkopoojfekhnkhdbieeh"
WHATFONT = "jabopobgcpjmedljpbcaablpmlmfcogm"
UBOL = "ddkjiahejlhfcafbddmgiahcphecmpfh"
ALL = [DARK_READER, WHATFONT, UBOL]


def engine(action, **more):
    return sv.cmd({"do": "engine", "action": action, **more})


def js(script):
    # A page still loading answers no script: asked again once it has.
    for _ in range(50):
        result = engine("js", script=script)["result"]
        if not str(result).startswith("error: The page navigated"):
            return result
        time.sleep(0.2)
    return result


def launch_shown():
    if os.path.exists(sv.SOCK):
        os.remove(sv.SOCK)
    before = sv.running()
    subprocess.run(["open", "-n", "--env", f"SEARCH_PROBE={sv.W}", "--env", "SEARCH_PROBE_SHOWN=1", sv.APP])
    for _ in range(150):
        if os.path.exists(sv.SOCK):
            break
        time.sleep(0.1)
    time.sleep(3)
    sv.started.update((sv.running() - before) & sv.holding())


def wait(what, check, limit=90):
    end = time.monotonic() + limit
    while time.monotonic() < end:
        got = check()
        if got:
            return got
        time.sleep(1)
    raise AssertionError(what)


def main():
    sv.setup(sidebar=True)
    subprocess.run(["defaults", "write", sv.SUITE, "savannah.chromium", "-bool", "true"], check=True)
    try:
        # Added in savannah (WebKit's), as you add them.
        launch_shown()
        for id in ALL:
            sv.cmd({"do": "ext-add", "id": id, "yes": True})
        wait("the extensions added", limit=240, check=lambda: all(
            any(e["id"] == id and e["loaded"] for e in sv.cmd({"do": "extensions"})["extensions"]) for id in ALL))
        sv.quit()

        # Chromium has them after a relaunch, under their own ids.
        launch_shown()
        sv.sp("open", url="https://example.com/")
        time.sleep(3)
        def chromium_ids():
            listed = engine("extensions").get("extensions", [])
            return {e["id"] for e in listed if e["enabled"]}
        wait("the extensions in Chromium", lambda: set(ALL) <= chromium_ids(), limit=180)
        print("in Chromium, under their store ids:", sorted(chromium_ids()))

        sv.cmd({"do": "ext-pin", "id": DARK_READER, "on": True})

        # Content scripts: Dark Reader darkens the page.
        sv.sp("open", url="https://example.com/?again")
        wait("Dark Reader's style in the page", lambda: js("document.querySelectorAll('style.darkreader').length") not in ("number(0.0)",), limit=20)
        print("Dark Reader's content script runs in the Chromium tab")

        # Network rules: uBlock Origin Lite blocks an ad script, not a page.
        blocked = js("fetch('https://pagead2.googlesyndication.com/pagead/js/adsbygoogle.js',{mode:'no-cors'}).then(()=>'loaded',()=>'blocked')")
        plain = js("fetch('https://example.net/',{mode:'no-cors'}).then(()=>'loaded',()=>'blocked')")
        assert "blocked" in blocked and "loaded" in plain, (blocked, plain)
        print("an ad script is blocked in the Chromium tab")

        # A popup over the tab, whose active tab is the tab.
        # Chromium suspends painting when the test window is covered.
        pid, = sv.holding()
        subprocess.run(["osascript", "-l", "JavaScript", "-e",
                        f"ObjC.import('AppKit'); $.NSRunningApplication.runningApplicationWithProcessIdentifier({int(pid)}).activateWithOptions(1)"],
                       check=True, stdout=subprocess.DEVNULL)
        sv.cmd({"do": "ext-press", "id": DARK_READER})
        # A loaded extension URL can still sit behind a blank white popover.
        def rendered():
            popup = engine("extpopup", script="document.body?.innerText.trim().length > 0")
            return (popup.get("painted") and DARK_READER in popup["url"]
                    and popup["result"] == "bool(true)")
        wait("Dark Reader's popup content and rendered frame", rendered, limit=15)
        seen = engine("extpopup", script="chrome.tabs.query({active:true,currentWindow:true}).then(t => t.map(x => x.url).join(' '))")["result"]
        assert "example.com" in seen, seen
        print("Dark Reader's popup opens over the tab, and its active tab is the tab:", seen)
        engine("extpopup", script="window.close(); 1")

        # A button with no popup: WhatFont's own click listener, on the tab.
        sv.cmd({"do": "ext-press", "id": WHATFONT})
        wait("WhatFont in the page", lambda: js("document.querySelectorAll('#what-font-ext-container').length") != "number(0.0)", limit=15)
        print("WhatFont's click runs on the Chromium tab")

        # Turned off, on and removed in savannah: Chromium follows at once.
        def state():
            return {e["id"]: e["enabled"] for e in engine("extensions").get("extensions", [])}
        sv.cmd({"do": "ext-enable", "id": WHATFONT, "on": False})
        wait("WhatFont off in Chromium", lambda: state().get(WHATFONT) is False, limit=20)
        sv.cmd({"do": "ext-enable", "id": WHATFONT, "on": True})
        wait("WhatFont on again in Chromium", lambda: state().get(WHATFONT) is True, limit=20)
        sv.cmd({"do": "ext-remove", "id": UBOL})
        # Gone, or (given at Chromium's start, so not to be uninstalled) off
        # for the rest of the run.
        wait("uBlock Origin Lite gone from Chromium", lambda: state().get(UBOL) in (None, False), limit=20)
        print("turned off, on and removed in savannah, so in Chromium, without a relaunch")
    finally:
        sv.quit()
    print("chromium_extensions: ok")


if __name__ == "__main__":
    main()
