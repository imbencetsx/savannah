#!/usr/bin/env python3
"""The bare browser, through the Mac's own bench words (split, windows):
tabs opened, chosen and closed; back and forward; last time's tabs brought
back, each made only once it is looked at; light and dark as the system
says. Milestone 2's probe; the Mac checks the same in its own suites.

Run with tools/probe.sh run --app <binary> bare_browser.py.
"""
import os
import sys
import time
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import split_view as sv  # noqa: E402

sv.use("bare-browser")
t = sv.T()


def state(): return sv.sp("state")
def tab(st, id): return next(x for x in st["tabs"] if x["id"] == id)


def until(id, want, within=3):
    """The tab once `want` holds of it, or as it is at the end: an engine
    may say a page can go back a beat after the load ends."""
    end = time.time() + within
    while time.time() < end:
        x = tab(state(), id)
        if want(x): return x
        time.sleep(0.1)
    return tab(state(), id)


def settle(id, within=15):
    until = time.time() + within
    while time.time() < until:
        x = tab(state(), id)
        if not x["loading"] and x["url"]: return x
        time.sleep(0.1)
    return tab(state(), id)


try:
    sv.setup(); sv.launch()
    st = state()
    t.ok("it starts on one tab with nothing in it, and no page yet",
         len(st["tabs"]) == 1 and st["tabs"][0]["blank"] and not st["tabs"][0]["built"], st["tabs"])

    a = sv.sp("open", url=f"{sv.BASE}/a")["resultID"]
    b = sv.sp("open", url=f"{sv.BASE}/b")["resultID"]
    t.ok("an opened tab comes to the front", state()["activeID"] == b)
    sv.sp("select", id=a)
    t.ok("choosing a tab brings it to the front", state()["activeID"] == a)

    settle(a)
    # Gone on by the browser, as a typed address goes: Chromium's Back skips
    # a page that left by script without a click (its history
    # intervention), which WebKit doesn't, so a script's move would test
    # the engine, not the port.
    sv.cmd({"do": "go", "id": a, "url": f"{sv.BASE}/a2"}); time.sleep(0.5)
    settle(a); x = until(a, lambda x: x["canBack"])
    t.ok("a page gone on from can go back", x["url"].endswith("/a2") and x["canBack"] and not x["canForward"], x)
    sv.ev(a, "history.back()"); time.sleep(0.5)
    settle(a); x = until(a, lambda x: x["canForward"])
    t.ok("back, it can go forward again", x["url"].endswith("/a") and x["canForward"], x)

    sv.sp("close", id=a)
    st = state()
    t.ok("closing the tab in front brings the next", a not in [x["id"] for x in st["tabs"]] and st["activeID"] == b, st["activeID"])

    sv.sp("select", id=b); sv.sp("save")
    sv.quit(); sv.launch()
    st = state()
    urls = [x["url"] for x in st["tabs"]]
    t.ok("last time's tabs come back", urls == [f"{sv.BASE}/b"] or urls[-1:] == [f"{sv.BASE}/b"], urls)
    front = tab(st, st["activeID"]) if st["activeID"] else None
    t.ok("the one in front is the one that was", front and front["url"] == f"{sv.BASE}/b", front)

    c = sv.sp("open", url=f"{sv.BASE}/c")["resultID"]
    settle(c); sv.sp("select", id=st["activeID"]); sv.sp("save")
    sv.quit(); sv.launch()
    st = state()
    others = [x for x in st["tabs"] if x["id"] != st["activeID"]]
    t.ok("tabs not in front come back without a page", others and not any(x["built"] for x in others), st["tabs"])
    t.ok("…and the one in front with one", tab(st, st["activeID"])["built"])
    sv.sp("select", id=others[0]["id"])
    x = settle(others[0]["id"])
    t.ok("looked at, a tab makes its page and loads", x["built"] and x["url"] == f"{sv.BASE}/c", x)

    two = sv.cmd({"do": "windows", "action": "new"})["windows"]
    t.ok("a second window, in front", len(two) == 2 and two[1]["front"] and not two[0]["front"], two)
    sv.cmd({"do": "windows", "action": "close", "n": 2})
    t.ok("closed, it is still there to come back", not sv.cmd({"do": "windows"})["windows"][1]["open"])

    # Light and dark as the system says, the page's prefers-color-scheme
    # too. Linux: libadwaita's own switch stands in for the desktop's.
    if sys.platform.startswith("linux"):
        for scheme, dark in (("prefer-light", False), ("prefer-dark", True)):
            sv.quit()
            os.environ["ADW_DEBUG_COLOR_SCHEME"] = scheme
            sv.launch()
            p = sv.cmd({"do": "open", "url": f"{sv.BASE}/scheme"})["id"]
            sv.cmd({"do": "wait", "id": p})
            seen = sv.ev(p, "matchMedia('(prefers-color-scheme: dark)').matches")
            t.ok(f"{'dark' if dark else 'light'}: pages are told so", seen is dark, seen)
        os.environ.pop("ADW_DEBUG_COLOR_SCHEME", None)
except Exception as e:
    t.ok("ran to the end", False, e)
finally:
    t.done(); sv.finish()
sys.exit(1 if t.failed else 0)
