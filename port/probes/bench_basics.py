#!/usr/bin/env python3
"""The bench's own words, on the port: what each verb a bare browser has
answers, and its errors to the letter (Bench.swift). The port's first
probe; the Mac's probes lean on every one of these.

Run with tools/probe.sh run --app <binary> bench_basics.py.
"""
import socket
import sys
import time
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import split_view as sv  # noqa: E402

sv.use("bench-basics")
t = sv.T()


def error(req):
    try:
        sv.cmd(req)
        return None
    except RuntimeError as e:
        return str(e)[len(f"{req}: "):]


try:
    sv.setup(); sv.launch()
    tabs = sv.cmd({"do": "tabs"})["tabs"]
    t.ok("one tab of yours to start with", len(tabs) == 1 and not tabs[0]["bench"] and tabs[0]["active"], tabs)
    t.ok("a tab's id is 8 lowercase hex digits", all(len(x["id"]) == 8 and x["id"] == x["id"].lower() for x in tabs), tabs)

    a = sv.cmd({"do": "open", "url": f"{sv.BASE}/first"})
    t.ok("open answers the new tab, the bench's, not in front", a["bench"] and not a["active"], a)
    w = sv.cmd({"do": "wait", "id": a["id"], "seconds": 15})
    t.ok("wait answers once it has loaded", not w["loading"] and w["url"] == f"{sv.BASE}/first" and "timeout" not in w, w)
    t.ok("…with its title", w["title"] == "first", w)

    text = sv.cmd({"do": "text", "id": a["id"]})
    t.ok("text reads the page", text["text"].strip() == "/first" and text["truncated"] is False and text["title"] == "first", text)
    t.ok("eval answers a value", sv.ev(a["id"], "1 + 2") == 3)
    t.ok("eval answers an object", sv.ev(a["id"], "({a: [1, 'x'], b: null})") == {"a": [1, "x"], "b": None})
    t.ok("undefined is null", sv.ev(a["id"], "undefined") is None)
    sv.ev(a["id"], "window.mark = 7")
    t.ok("the page's world keeps what a script left", sv.ev(a["id"], "window.mark") == 7)
    own = sv.cmd({"do": "eval", "id": a["id"], "js": "typeof window.mark", "world": "search"})["value"]
    t.ok("the browser's own world doesn't see it", own == "undefined", own)
    t.ok("…but sees the same document", sv.cmd({"do": "eval", "id": a["id"], "js": "document.title", "world": "search"})["value"] == "first")

    sv.cmd({"do": "go", "id": a["id"][:4], "url": f"{sv.BASE}/second"})
    w = sv.cmd({"do": "wait", "id": a["id"]})
    t.ok("go, by the id's start, goes there", w["url"] == f"{sv.BASE}/second" and w["title"] == "second", w)
    t.ok("a typed address is made a place", sv.cmd({"do": "go", "id": a["id"], "url": "127.0.0.1:1/x"})["id"] == a["id"])

    b = sv.cmd({"do": "open", "url": "data:text/html,<title>b</title>b"})
    sv.cmd({"do": "wait", "id": b["id"]})
    t.ok("tabs lists them all", len(sv.cmd({"do": "tabs"})["tabs"]) == 3)
    t.ok("close one", sv.cmd({"do": "close", "id": b["id"]}) == {"closed": 1})
    t.ok("…and it is gone", len(sv.cmd({"do": "tabs"})["tabs"]) == 2)

    # A server that takes the connection and never answers.
    silent = socket.socket(); silent.bind(("127.0.0.1", 0)); silent.listen(8)
    stuck = sv.cmd({"do": "open", "url": f"http://127.0.0.1:{silent.getsockname()[1]}/"})["id"]
    late = sv.cmd({"do": "wait", "id": stuck, "seconds": 1})
    t.ok("wait at its limit says so", late.get("timeout") is True and late["loading"], late)

    t.ok("open needs a url", error({"do": "open", "url": "hello world"}) == "open needs a url")
    t.ok("go needs a url", error({"do": "go", "id": a["id"], "url": ""}) == "go needs a url")
    t.ok("eval needs js", error({"do": "eval", "id": a["id"]}) == "eval needs js")
    t.ok("no such tab", error({"do": "eval", "id": "zz", "js": "1"}) == "no tab “zz” — see tabs")
    t.ok("your tab isn't the bench's to close", error({"do": "close", "id": tabs[0]["id"]}) == "not a bench tab — only tabs the bench opened can be closed from here")
    t.ok("a word it doesn't know", error({"do": "no-such-verb"}) == "unknown")
    t.ok("close all closes the bench's", sv.cmd({"do": "close", "id": "all"}) == {"closed": 2})
    t.ok("…and leaves yours", [x["id"] for x in sv.cmd({"do": "tabs"})["tabs"]] == [tabs[0]["id"]])

    t.ok("quit answers before it goes", sv.cmd({"do": "quit"}) == {"quitting": True})
    for _ in range(50):
        if not sv.pids(): break
        time.sleep(0.1)
    t.ok("…and the app has ended", not sv.pids())
except Exception as e:
    t.ok("ran to the end", False, e)
finally:
    t.done(); sv.finish()
sys.exit(1 if t.failed else 0)
