#!/usr/bin/env python3
"""Exercise the shipped CLI and MCP server with a real hidden Savannah test world."""
import json
from pathlib import Path
import select
import subprocess
import sys
import tempfile

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
import agent_control as ac  # noqa: E402
import agent_pages  # noqa: E402

sv = ac.sv
sv.use("agent-cli")
CLI = Path(sv.APP) / "Contents/Resources/CLI/savannah"
CMD = [str(CLI), "--world", sv.W]


def run(*words, code=0):
    p = subprocess.run([*CMD, "--json", *words], text=True, capture_output=True, timeout=10)
    assert p.returncode == code, (p.returncode, p.stdout, p.stderr)
    return json.loads(p.stdout)


def reply(p):
    assert select.select([p.stdout], [], [], 25)[0], "no response"
    line = p.stdout.readline()
    assert line and "hunter2-secret" not in line, "missing or unredacted response"
    return json.loads(line)


def send(p, value):
    p.stdin.write(json.dumps(value) + "\n")
    p.stdin.flush()


def permission(client, action="allow"):
    assert ac.until(lambda: ac.agents().get("state") == "asking"), ac.agents()
    state = ac.agents()
    assert state["client"] == client and state["own"] == 0, state
    ac.agents(action)


def start(*words):
    return subprocess.Popen([*CMD, *words], stdin=subprocess.PIPE, stdout=subprocess.PIPE, text=True)


def check_cli():
    assert run("doctor")["socket"] == "present"
    assert run("mcp", "config")["mcpServers"]["savannah"]["command"] == str(CLI)
    assert run("tools", "click")["inputSchema"]["required"] == ["element"]
    assert run("call", "open_tab", "--params", '{"url":"a","url":"b"}', code=2)["error"]
    assert run("call", "open_tab", "-p", "url:=false", code=2)["error"]
    assert run("run", '[{"open":"example.org"},{"read":"text","click":"Send"}]', code=2)["error"]
    assert not ac.agents()["connected"]
    with tempfile.TemporaryDirectory() as tmp, start("batch") as p:
        shot = Path(tmp) / "test.png"
        try:
            def command(*words):
                send(p, words)
                result = reply(p)
                assert "error" not in result, result
                return result

            send(p, ["browse", "open", ac.BASE + "/form"])
            permission("Savannah CLI")
            assert "Send" in reply(p)["outline"]
            assert "Name" in command("snapshot")["outline"]
            assert command("tabs")["tabs"][0]["mine"]
            form = command("open", agent_pages.serve() + "/form")
            assert 'select "Country"' in form["outline"]
            controls = command("call", "read_page", "-p", "page=p2", "-p", "full:=true")
            assert ac.node(controls, "combobox", "Country"), "option text in the dropdown name"
            assert command("fill", '{"Country":"Japan"}')["filled"] == 1
            assert command("use", "p1")["page"] == "p1"
            command("close", "--page", "p2")
            assert command("text", "css:h1")["text"] == "Sign in"
            assert command("type", "Name", "Ada")["verified"]
            command("screenshot", str(shot))
            assert shot.read_bytes().startswith(b"\x89PNG") and shot.stat().st_mode & 0o077 == 0
            command("click", "Send")
            command("wait", "Hello Ada")
            assert command("title")["title"] == "done"
            command("close")
            assert not command("tabs")["tabs"]
            assert command("call", "read_url", "-p", "url=" + ac.BASE, "-p", "chars:=500")["text"]
            assert not command("tabs")["tabs"]
            send(p, ["go", "https://example.org"])
            assert reply(p)["error"]["code"] == "usage"
            assert p.wait(5) == 2
        finally:
            if p.poll() is None:
                p.kill()
    assert ac.until(lambda: not ac.agents()["connected"])
    with start("--json", "shell") as p:
        try:
            p.stdin.write(f'browse open {ac.BASE}/form\ntext "css:h1"\nclose\nexit\n')
            p.stdin.flush()
            permission("Savannah CLI")
            lines, _ = p.communicate(timeout=20)
            assert p.returncode == 0 and json.loads(lines.splitlines()[1]) == {"text": "Sign in"}, lines
        finally:
            if p.poll() is None:
                p.kill()
    assert ac.until(lambda: not ac.agents()["connected"])
    print("CLI passed")


def check_mcp():
    with start("mcp") as p:
        try:
            def request(n, method, **params):
                send(p, {"jsonrpc": "2.0", "id": n, "method": method, "params": params})

            send(p, [])
            assert reply(p)["error"]["code"] == -32600
            request(1, "initialize", clientInfo={"name": "codex"}, protocolVersion="2025-06-18")
            assert reply(p)["result"]["serverInfo"]["name"] == "savannah"
            send(p, {"jsonrpc": "2.0", "method": "notifications/initialized"})
            request(2, "tools/list")
            assert reply(p)["result"]["tools"] == run("tools")
            request(3, "tools/call", name="click", arguments=[])
            assert reply(p)["error"]["code"] == -32602
            assert not ac.agents()["connected"]
            # A refusal terminates only the rejected connection. Queue the
            # MCP request first so it needn't wait out the refusal cooldown.
            with start("--json", "open", ac.BASE + "/denied") as denied:
                try:
                    assert ac.until(lambda: ac.agents().get("client") == "Savannah CLI")
                    request(4, "tools/call", name="agent_status")
                    assert ac.until(lambda: len(ac.agents().get("sessions", [])) == 2)
                    permission("Savannah CLI", "deny")
                    assert reply(denied)["error"]["code"] == "not_allowed"
                    assert denied.wait(5) == 1
                finally:
                    if denied.poll() is None:
                        denied.kill()
            permission("Codex")
            assert reply(p)["result"]["structuredContent"]["seesTabs"] is False
            request(5, "tools/call", name="run", arguments={"steps": [
                {"open": ac.BASE}, {"fill": {"Name": "Grace"}}, {"click": "Send"},
                {"wait": "Hello Grace"}, {"read": "page"}]})
            assert "Hello Grace" in reply(p)["result"]["structuredContent"]["out"][0]
            request(6, "tools/call", name="navigate", arguments={"page": "p1", "url": "file:///etc/hosts"})
            assert reply(p)["result"]["isError"]
            ac.agents("stop")
            assert ac.until(lambda: not ac.agents()["connected"])
            request(7, "tools/call", name="list_tabs")
            assert ac.code(json.loads(reply(p)["result"]["content"][0]["text"])) == "stopped"
        finally:
            p.stdin.close()
            p.wait(5)
    print("MCP passed")


if __name__ == "__main__":
    try:
        sv.setup(agents=True, spaces=True)
        sv.launch()
        check_cli()
        check_mcp()
        ac.agents("off")
        assert ac.until(lambda: run("doctor")["socket"] != "present")
        assert run("read", ac.BASE, code=2)["error"]["code"] == "not_listening"
    finally:
        sv.finish()
