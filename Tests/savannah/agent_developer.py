#!/usr/bin/env python3
"""The developer commands (browse, tabs, groups, events, MCP) in a real hidden
Savannah with Chromium on. Build first, then `python3 Tests/savannah/agent_developer.py`:
its parts run side by side, each in a world of its own; name one to run it alone.

One answer covers every command; without "Control my tabs" only the agent's
own tabs are there; Stop ends all of it. Needs no screen and touches no
other world. -v prints each answer; other words run only the checks naming them."""
import json
import os
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile
import threading
import time
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
import agent_control as ac  # noqa: E402

sv = ac.sv
PARTS = ["approval", "pages", "devtools", "pictures", "sessions", "organising", "events", "mcp"]
PART = next((w for w in sys.argv[1:] if w in PARTS), "pages")
sv.use("agent-dev-" + PART)
CLI = [str(Path(sv.APP) / "Contents/Resources/CLI/savannah"), "--world", sv.W]
LOUD = "-v" in sys.argv
ONLY = [w for w in sys.argv[1:] if not w.startswith("-") and w not in PARTS]
TMP = Path(tempfile.mkdtemp(prefix="sav-dev-"))
FAILED = []

PAGE = """<!doctype html><title>Shop</title><style>#menu{display:none}#hover:hover+#menu{display:block}.p{color:red}</style>
<h1>Shop</h1><p class=p id=para>Two items</p>
<form id=f onsubmit="event.preventDefault();out.textContent='sent '+name_.value+' '+country.value+' '+agree.checked">
<label>Name <input id=name_ name=name></label><label>Password <input type=password id=pw value="hunter2-secret"></label>
<label>Country <select id=country><option>France<option>Japan</select></label>
<label><input type=checkbox id=agree> Agree</label><label>File <input type=file id=file></label><button>Send</button></form>
<p id=out>nothing</p><button id=dbl ondblclick="this.textContent='doubled'">Double</button>
<button id=hover>More</button><div id=menu><a href="/two">Second page</a></div>
<div id=src draggable=true ondragstart="event.dataTransfer.setData('text/plain','x')">Drag me</div>
<div id=dst style="height:40px;border:1px solid" ondragover="event.preventDefault()" ondrop="event.preventDefault();this.textContent='dropped'">Here</div>
<table><tr><th>Item<th>Price<tr><td>Pen<td>2<tr><td>Book<td>9</table>
<ul id=list><li class=row><h2>Pen</h2><b class=price>2</b><li class=row><h2>Book</h2><b class=price>9</b></ul>
<a id=dl href="/file.txt" download>Download</a><button id=ask onclick="out.textContent=String(confirm('Sure?'))">Ask</button>
<iframe name=inner srcdoc="<p>In the frame</p><button>Framed</button>"></iframe><div style="height:2000px"></div><p id=foot>Foot</p>
<script>console.log('hello log');fetch('/api').then(r=>r.json()).then(j=>window.api=j);setTimeout(()=>{throw new Error('boom')},50);
localStorage.setItem('seen','yes');document.cookie='who=ada';</script>"""


class Site(BaseHTTPRequestHandler):
    def do_GET(self):
        path = self.path.split("?")[0]
        kind, body = "text/html", PAGE
        if path == "/two":
            body = "<!doctype html><title>Two</title><h1>Second page</h1><a href='/'>Back</a>"
        elif path == "/api":
            kind, body = "application/json", '{"ok":true}'
        elif path == "/file.txt":
            kind, body = "text/plain", "a file"
        self.send_response(200)
        self.send_header("Content-Type", kind + "; charset=utf-8")
        self.end_headers()
        self.wfile.write(body.encode())

    def log_message(self, *a):
        pass


web = ThreadingHTTPServer(("127.0.0.1", 0), Site)
threading.Thread(target=web.serve_forever, daemon=True).start()
BASE = f"http://127.0.0.1:{web.server_port}"


def ok(name, good, why=""):
    if LOUD or not good:
        print(("ok   " if good else "FAIL ") + name, "" if good and not LOUD else str(why)[:900], flush=True)
    if not good:
        FAILED.append(name)
    return good


def run(*words, stdin=None, answer=None, timeout=40):
    """One command; `answer` clicks the question this one is expected to put up."""
    p = subprocess.Popen([*CLI, *words], stdin=subprocess.PIPE, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True)
    asked = 0
    if answer is not None:
        if ac.until(lambda: ac.agents().get("state") == "asking", 25):
            asked = 1
            ac.agents("allow" if answer else "deny", tabs=answer == "tabs")
    try:
        out = p.communicate(stdin, timeout=timeout)[0]
    except subprocess.TimeoutExpired:
        p.kill()
        out = p.communicate()[0] + "\n(timed out)"
    return p.returncode, out, asked


def check(name, words, want="", code=0, **more):
    if ONLY and not any(o in name for o in ONLY):
        return ""
    status, out, _ = run(*words, **more)
    wants = [want] if isinstance(want, str) else want
    ok(name, status == code and all(w in out for w in wants) and "hunter2-secret" not in out, f"[{status}] {out}")
    return out


def browse(name, *words, want="", **more):
    return check("browse " + name, ["browse", *words], want, **more)


def pages():
    browse("snapshot", "snapshot", "-i", want=["Send", "ref=e"])
    browse("read", "read", want="Two items")
    browse("fill", "fill", "#name_", "Ada", want="✓")
    browse("select", "select", "#country", "Japan")
    browse("check", "check", "#agree")
    browse("click", "click", 'role=button[name="Send"]')
    browse("get", "get", "text", "#out", want="sent Ada Japan true")
    browse("is", "is", "checked", "#agree", want="true")
    browse("drag", "drag", "#src", "#dst")
    browse("dropped", "get", "text", "#dst", want="dropped")
    browse("dblclick", "dblclick", "#dbl", want="doubled")
    browse("hover", "hover", "#hover", want="Second page")
    browse("type+press", "type", "#name_", "!")
    browse("press", "press", "#name_", "Enter")
    browse("pressed", "get", "text", "#out", want="sent Ada! Japan true")
    (TMP / "up.txt").write_text("up")
    browse("upload", "upload", "#file", str(TMP / "up.txt"))
    browse("upload seen", "eval", "file.files[0].name", want="up.txt")
    browse("eval", "eval", "1+1", want="2")
    browse("form", "form", want=["Country", "Japan"])
    browse("query", "query", ".row", "--fields", "name=h2,price=.price", want=["Pen", "Book", "9"])
    browse("find", "find", "role", "button", "text", "--name", "Send", want="Send")
    browse("links", "links", "two", want="/two")
    browse("scroll", "scroll", "down", "900")
    browse("scrolled", "eval", "scrollY>300", want="true")
    browse("wait", "wait", "--text", "Foot")
    browse("dialog", "click", "#ask", want="dialog accept", code=1)
    browse("dialog status", "dialog", "status", want="Sure?")
    browse("dialog accept", "dialog", "accept")
    browse("dialog answered", "get", "text", "#out", want="true")
    browse("alert goes by itself", "eval", "alert('hey'); 'after'", want="after")
    browse("prompt", "eval", "setTimeout(() => out.textContent = prompt('Who?', 'nobody'), 0); 1")
    browse("prompt answered", "dialog", "accept", "Grace")
    browse("prompt text", "get", "text", "#out", want="Grace")
    browse("frame", "frame", "inner")
    browse("in frame", "read", want="In the frame")
    browse("frame main", "frame", "main")
    browse("mouse", "mouse", "move", "50", "50")
    browse("keyboard", "keyboard", "type", "x")
    browse("download", "download", "#dl", str(TMP / "got.txt"), want="Downloaded")
    ok("browse download file", bool(ONLY) or (TMP / "got.txt").exists() and (TMP / "got.txt").read_text() == "a file")


def devtools():
    browse("cdp", "cdp", "Runtime.evaluate", "--param", "expression=6*7", want="42")
    browse("reload with console", "reload")
    browse("console", "console")
    browse("log it", "eval", "console.log('second log')")
    browse("console read", "console", want="second log")
    browse("errors", "errors")
    browse("network", "network", "requests", "--reload", want="/api")
    browse("har start", "network", "har", "start")
    browse("har reload", "reload")
    browse("har stop", "network", "har", "stop", str(TMP / "net.har"))
    ok("browse har file", bool(ONLY) or "/api" in (TMP / "net.har").read_text() if (TMP / "net.har").exists() else bool(ONLY))
    browse("route", "network", "route", "**/api", "--body", '{"ok":"faked"}')
    browse("route reload", "reload")
    browse("route used", "eval", "fetch('/api').then(r=>r.text())", want="faked")
    browse("unroute", "network", "unroute")
    browse("styles", "styles", "#para", "--property", "color", want="red")
    browse("issues", "issues")
    browse("vitals", "vitals")
    browse("a11y", "a11y", want="iolation")
    browse("perf", "perf", "trace", "--duration", "1s", "--reload", timeout=60)
    browse("trace start", "trace", "start")
    browse("trace stop", "trace", "stop", str(TMP / "trace.json"), timeout=60)
    browse("profiler start", "profiler", "start")
    browse("profiler stop", "profiler", "stop", str(TMP / "cpu.json"), timeout=60)
    browse("logpoint", "logpoint", "list")
    browse("highlight", "highlight", "#para")
    browse("storage", "storage", "local", "get", "seen", want="yes")
    browse("cookies", "cookies", "get", want="who")
    browse("cookies set", "cookies", "set", "extra", "1")
    browse("cookies seen", "eval", "document.cookie", want="extra=1")
    browse("state save", "state", "save", str(TMP / "state.json"))
    browse("offline", "set", "offline", "on")
    browse("online", "set", "offline", "off")
    browse("media", "set", "media", "dark")
    browse("media seen", "eval", "matchMedia('(prefers-color-scheme: dark)').matches", want="true")
    browse("geo", "set", "geo", "47.5", "19")
    browse("headers", "set", "headers", '{"X-A":"b"}')
    browse("viewport", "set", "viewport", "500", "700")
    browse("viewport seen", "eval", "innerWidth", want="500")
    browse("viewport reset", "set", "viewport", "reset")
    browse("init script", "addinitscript", "window.early=1")
    browse("init reload", "reload")
    browse("init seen", "eval", "window.early", want="1")
    browse("react", "react", "tree", code=1)


def pictures():
    for name, words, head in (
        ("screenshot", ["screenshot", str(TMP / "a.png")], b"\x89PNG"),
        ("screenshot annotated", ["screenshot", "--annotate", str(TMP / "b.png")], b"\x89PNG"),
        ("screenshot full", ["screenshot", "--full", str(TMP / "c.png")], b"\x89PNG"),
        ("pdf", ["pdf", str(TMP / "a.pdf")], b"%PDF")):
        browse(name, *words)
        if not ONLY:
            path = Path(words[-1])
            ok(f"browse {name} file", path.exists() and path.read_bytes().startswith(head))
    browse("diff baseline", "snapshot")
    browse("diff", "snapshot", "--diff")
    if shutil.which("ffmpeg"):
        browse("record start", "record", "start", str(TMP / "a.webm"))
        browse("record act", "scroll", "down", "200")
        time.sleep(1)
        browse("record stop", "record", "stop", timeout=60)
        ok("browse record file", bool(ONLY) or (TMP / "a.webm").exists() and (TMP / "a.webm").stat().st_size > 500)
    browse("flow list", "flow", "list")


def sessions():
    browse("script", "script", "--close", "-e", f"return await withTab('{BASE}/two', p => p.title())", want="Two")
    browse("tabs in script", "script", "-e",
           f"return (await withTabs(['{BASE}/','{BASE}/two'], ps => Promise.all(ps.map(p => p.title())))).join('+')", want="Shop+Two")
    browse("batch", "batch", stdin="get title\neval 40+2\n", want=["Shop", "42"])
    check("repl keeps", ["repl", "const kept = 5; kept"], "5")
    check("repl kept", ["repl", "kept * 2"], "10")
    browse("read two", "read", BASE + "/", BASE + "/two", want=["Two items", "Second page"])
    browse("second session", "--session", "other", "open", BASE + "/two", want="Two")
    browse("sessions", "session", "list", want="other")
    browse("second closed", "--session", "other", "close")
    browse("back setup", "open", BASE + "/two", want="Second page")
    browse("back", "back", want=BASE + "/\n")
    browse("forward", "forward", want="/two")
    browse("notes set", "notes", "set", "127.0.0.1", "a note")
    check("notes", ["notes", "get", "127.0.0.1"], "a note")
    browse("clipboard refused", "clipboard", "read", code=1)
    browse("home", "open", BASE + "/", want="Shop")


def rows(*words):
    return json.loads(run(*words, "--json")[1])


def organising():
    check("windows", ["windows"], "Shop")
    check("tabs", ["tabs"], "Shop")
    check("groups create plain", ["groups", "create", "--url", BASE + "/two", "--name", "Work", "--color", "blue"], "created group Work")
    check("groups pinned refused", ["apply"], "pinned", code=1, stdin=json.dumps([
        {"op": "group.create", "urls": [BASE + "/two"], "name": "No", "pinned": True}]))
    check("tabs open grouped", ["tabs", "open", BASE + "/", "--group", "work"], "opened")
    group = rows("groups")[0]
    ok("group has both", len(group["tabs"]) == 2 and group["color"] == "blue", group)
    check("groups collapse", ["groups", "update", "Work", "--collapse"], "updated")
    ok("group collapsed", rows("groups")[0]["collapsed"] is True)
    first = group["tabs"][0]
    check("tabs rename", ["tabs", "rename", first, "Renamed"], "renamed")
    check("tabs mute", ["tabs", "mute", first], "muted")
    check("tabs by short id", ["tabs", "unmute", first[:8]], "unmuted")
    check("tabs move out", ["tabs", "move", first, "--top"], "moved")
    ok("moved out", len(rows("groups")[0]["tabs"]) == 1)
    check("tabs move after", ["tabs", "move", first, "--after", group["tabs"][1]], "moved")
    ok("back in, after", rows("groups")[0]["tabs"] == [group["tabs"][1], first], rows("groups"))
    check("tabs activate", ["tabs", "activate", first], "showing")
    check("tabs pin", ["tabs", "pin", first, "--row"], "pinned")
    check("pinned", ["pinned"], "Renamed")
    check("tabs unpin", ["tabs", "unpin", first], "unpinned")
    check("apply", ["apply"], ["created group Batch", "updated"], stdin=json.dumps([
        {"op": "group.create", "urls": [BASE + "/two"], "name": "Batch"},
        {"op": "group.update", "group": "$0", "color": "red"}]))
    before = len(rows("tabs", "--flat"))
    check("apply checks first", ["apply"], "no tab", code=1, stdin=json.dumps([
        {"op": "open", "urls": [BASE]}, {"op": "tab.close", "tabs": ["nope"]}]))
    ok("nothing ran", len(rows("tabs", "--flat")) == before)
    check("groups close", ["groups", "close", "Batch"], "closed")
    check("tabs refuse file", ["tabs", "open", "file:///etc/hosts"], "http", code=1)
    check("commands", ["commands"], "file.newTab")
    check("run", ["run", "tabs.next"], "ran")
    check("run unknown", ["run", "nonsense"], "unknown command", code=1)
    check("run clear refused", ["run", "history.clearData"], "unknown command", code=1)
    check("history", ["history", "--limit", "5"], "127.0.0.1")
    check("history domains", ["history", "--domains"], "127.0.0.1")
    check("methods", ["methods"], "workspace")
    check("call", ["call", "workspace", "--json"], "windows")
    check("config list", ["config", "list"], "sidebar.position")
    check("config set", ["config", "set", "sidebar.position", "right"], "right")
    check("config get", ["config", "get", "sidebar.position"], "right")
    check("config unset", ["config", "unset", "sidebar.position"], "left")
    check("config wrong value", ["config", "set", "look", "pink"], "light, dark, system", code=2)
    check("config guarded", ["config", "set", "agents", "false"], "No setting agents", code=2)


def events():
    p = subprocess.Popen([*CLI, "events", "tab.opened", "tab.navigated", "tab.closed", "--json"], stdout=subprocess.PIPE, text=True)
    q = subprocess.Popen([*CLI, "on", "tab.opened", "--", "/bin/sh", "-c", f'echo "$SAVANNAH_EVENT $SAVANNAH_URL" >> {TMP}/on.log'])
    time.sleep(2.5)
    made = rows("tabs", "open", BASE + "/two?secret=1")["results"][0]["tabs"][0]
    time.sleep(1.5)
    run("tabs", "close", made)
    time.sleep(1.5)
    p.terminate()
    q.terminate()
    seen = [json.loads(line) for line in p.communicate()[0].splitlines()]
    mine = [e["event"] for e in seen if e["data"].get("tabId") == made]
    ok("events", mine[:1] == ["tab.opened"] and mine[-1:] == ["tab.closed"], seen)
    ok("events keep queries back", "secret" not in json.dumps(seen), seen)
    ok("on runs a program", "tab.opened" in (TMP / "on.log").read_text() if (TMP / "on.log").exists() else False)
    check("hooks list", ["hooks", "list"], "hooks.json")


def skills():
    """Into a project of its own, not your agents' folders."""
    out = subprocess.run([*CLI, "skills", "install", "--project", "--target", "claude-code", "--no-cua"],
                         cwd=TMP, capture_output=True, text=True, timeout=30)
    ok("skills install", (TMP / ".claude/skills/savannah/SKILL.md").exists(), out.stdout + out.stderr)


def mcp():
    skills()
    # Never your own agents' settings.
    env = {f"SAVANNAH_MCP_{name}_CONFIG": str(TMP / f"{name}.conf") for name in ("CLAUDE", "CODEX", "CURSOR")}
    (TMP / "CLAUDE.conf").write_text('{"mcpServers":{"other":{"command":"x"}},"kept":1}')
    (TMP / "CODEX.conf").write_text('[mcp_servers.other]\ncommand = "x"\n')
    (TMP / "CURSOR.conf").write_text("{}")
    os.environ.update(env)
    _, out, _ = run("mcp", "status", "--json")
    if ok("mcp paths", out.count(str(TMP)) == 3, out):
        check("mcp install", ["mcp", "install"], ["Claude Code: added", "Codex: added", "Cursor: added"])
        found = json.loads((TMP / "CLAUDE.conf").read_text())
        ok("mcp entry", set(found["mcpServers"]) == {"other", "savannah"} and found["kept"] == 1, found)
        check("mcp uninstall", ["mcp", "uninstall"], "removed")
        ok("mcp others kept", "other" in (TMP / "CODEX.conf").read_text() and "savannah" not in (TMP / "CODEX.conf").read_text())
    p = subprocess.Popen([*CLI, "mcp"], stdin=subprocess.PIPE, stdout=subprocess.PIPE, text=True)

    def ask(n, method, **params):
        p.stdin.write(json.dumps({"jsonrpc": "2.0", "id": n, "method": method, "params": params}) + "\n")
        p.stdin.flush()
        return json.loads(p.stdout.readline())["result"]

    try:
        ask(1, "initialize", clientInfo={"name": "claude-code"}, protocolVersion="2025-06-18")
        names = [t["name"] for t in ask(2, "tools/list")["tools"]]
        ok("mcp tools", {"browser_act", "browser_repl", "open_tab"} <= set(names), names)
        threading.Thread(target=lambda: ac.until(lambda: ac.agents().get("state") == "asking", 20) and ac.agents("allow", tabs=True)).start()
        out = json.dumps(ask(3, "tools/call", name="browser_repl", arguments={"code": f"const p = await openTab('{BASE}/'); await p.title()"}))
        ok("mcp repl", "Shop" in out, out)
        out = json.dumps(ask(4, "tools/call", name="browser_repl", arguments={"code": "p.url()"}))
        ok("mcp repl keeps", BASE in out, out)
        out = json.dumps(ask(5, "tools/call", name="browser_repl", arguments={"code": "display(await p.screenshot())"}))
        ok("mcp picture", '"image"' in out, out[:300])
        out = json.dumps(ask(6, "tools/call", name="browser_act", arguments={"command": "open", "args": [BASE + "/two"]}))
        ok("mcp act", "Second page" in out, out)
    finally:
        p.stdin.close()
        p.wait(15)


def approval():
    status, out, asked = run("browse", "open", BASE + "/", answer=True)
    ok("open, asked once", status == 0 and asked and "Shop" in out, out)
    status, out, _ = run("tabs", "--flat")
    ok("own tab alone without the box", status == 0 and len(out.strip().splitlines()) == 1 and "Shop" in out, out)
    check("own tabs can be moved", ["tabs", "mute", json.loads(run("tabs", "--flat", "--json")[1])[0]["id"]], "muted")
    check("history needs the box", ["history"], "Control my tabs", code=1)
    ac.agents("stop")
    status, out, _ = run("browse", "get", "title")
    ok("stopped", status != 0, out)
    time.sleep(10.5)  # quiet after Stop
    status, out, asked = run("events", answer=False, timeout=15)
    ok("events ends when refused", asked and status not in (0, None, -9) and "timed out" not in out, out)
    time.sleep(2)
    ok("and doesn't ask again", ac.agents().get("state") != "asking", ac.agents())
    time.sleep(9)
    status, out, asked = run("browse", "open", BASE + "/", answer="tabs")
    ok("asked again after Stop", status == 0 and asked, out)
    check("close", ["browse", "close"], "closed")
    ac.agents("off")
    check("off", ["tabs"], "Settings › About › Developer", code=2)


def main():
    sv.setup(agents=True, spaces=True, **{"savannah.chromium": True})
    sv.launch()
    if "SAV_READY" in os.environ:
        Path(os.environ["SAV_READY"]).touch()
    if PART not in ("approval", "mcp"):
        status, out, asked = run("browse", "open", BASE + "/", answer="tabs")
        ok("open", status == 0 and asked and "Shop" in out, out)
    globals()[PART]()


def everything():
    """Every part, four at a time."""
    begun, left, going, bad = time.time(), list(PARTS), {}, []
    while left or going:
        while left and len(going) < 4:
            name = left.pop(0)
            # One starts at a time: a copy still starting looks like your own.
            ready = TMP / name
            going[name] = p = subprocess.Popen([sys.executable, __file__, name, *sys.argv[1:]], stdout=subprocess.PIPE,
                                               stderr=subprocess.STDOUT, text=True, env={**os.environ, "SAV_READY": str(ready)})
            ac.until(lambda: ready.exists() or p.poll() is not None, 40)
        for name, p in list(going.items()):
            try:
                out = p.communicate(timeout=0.3)[0]
            except subprocess.TimeoutExpired:
                continue
            del going[name]
            print(f"== {name} ({time.time() - begun:.0f}s)\n{out.strip()}", flush=True)
            if p.returncode:
                bad.append(name)
    print("FAILED: " + ", ".join(bad) if bad else "Every part passed")
    sys.exit(bool(bad))


if __name__ == "__main__":
    if not set(sys.argv[1:]) & set(PARTS):
        everything()
    try:
        main()
    finally:
        sv.finish()
        shutil.rmtree(TMP, ignore_errors=True)
    print("FAILED: " + ", ".join(FAILED) if FAILED else "All passed")
    sys.exit(bool(FAILED))
