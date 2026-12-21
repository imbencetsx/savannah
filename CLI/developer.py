"""Savannah's Chromium commands and MCP transport (Ardia CLI 0.11.0)."""
import atexit
import base64
import json
import os
from pathlib import Path
import platform
import subprocess
import uuid

HERE = Path(__file__).resolve().parent
CORE = HERE.parents[1] / "Helpers/savannah-core"
if not CORE.is_file() and (HERE.parent / "Package.swift").is_file():
    CORE = HERE.parent / ".build" / ("agent-" + platform.machine()) / "savannah-core"
TOOLS = {t["name"]: t for t in json.loads((HERE / "browser-tools.json").read_text())}
process = None
options = {}


def configure(world, scope, session):
    options.update(world=world, scope=scope, session=session)


def command():
    """The installed link when it leads here: it outlives app updates."""
    link = Path.home() / ".local/bin/savannah"
    mine = HERE / "savannah"
    return str(link if link.exists() and link.resolve() == mine else mine)


def environment(client="Savannah CLI", ephemeral=False):
    if not CORE.is_file():
        raise ValueError("Missing Chromium command engine. Build with CLI/build-core.sh or reinstall Savannah")
    world = options.get("world") or ""
    if world:
        world = "".join(c for c in world.lower() if c.isascii() and (c.isalnum() or c == "-"))
        if world in ("", "1"):
            world = "test"
    key = dict(options.get("scope", {}), client=client, world=world)
    endpoint = base64.urlsafe_b64encode(json.dumps(key, sort_keys=True).encode()).decode().rstrip("=")
    base = Path.home() / "Library/Application Support" / ("Search" + (f" ({world})" if world else "")) / "AgentCLI"
    base.mkdir(0o700, parents=True, exist_ok=True)
    # Never another browser's address or data from the shell this runs in.
    env = {k: v for k, v in os.environ.items() if not k.startswith("ARDIA_")
           and not (k.startswith("AGENT_BROWSER_") and any(w in k for w in ("CDP", "CONNECT", "PROVIDER", "EXECUTABLE")))}
    env.update(ARDIA_WS="ws://savannah.invalid/devtools/browser/" + endpoint,
               ARDIA_DATA_DIR=str(base), ARDIA_CLI_HOME=str(base), ARDIA_CONFIG_HOME=str(base),
               ARDIA_TELEMETRY="0", ARDIA_STAR_PROMPT="0", SAVANNAH_COMMAND=command())
    if world:
        env["SAVANNAH_WORLD"] = world
    else:
        env.pop("SAVANNAH_WORLD", None)
    name = options.get("session") or ("mcp-" + uuid.uuid4().hex if ephemeral else None)
    if name:
        env["ARDIA_SESSION"] = name
    return env


def run(words):
    env = environment()
    os.execve(CORE, [str(CORE), *words], env)


def output(*words):
    p = subprocess.run([str(CORE), *words], env=environment(), text=True, stdout=subprocess.PIPE, stderr=subprocess.PIPE)
    if p.returncode:
        raise ValueError(p.stderr.strip().splitlines()[-1] if p.stderr.strip() else "Savannah refused")
    return p.stdout


def rpc(key, method, params):
    request = dict(jsonrpc="2.0", method=method, params=params)
    if key is not None:
        request["id"] = key
    process.stdin.write(json.dumps(request) + "\n")
    process.stdin.flush()
    if key is not None:
        for line in process.stdout:
            response = json.loads(line)
            if response.get("id") == key:
                if "error" in response:
                    raise ValueError(response["error"]["message"])
                return response["result"]
        raise ValueError("Chromium command engine exited")


def call(name, args, client, ephemeral):
    global process
    if process is None:
        env = environment(client, ephemeral)
        process = subprocess.Popen([str(CORE), "mcp"], env=env, text=True, stdin=subprocess.PIPE, stdout=subprocess.PIPE)
        rpc(1, "initialize", {"protocolVersion": "2025-06-18", "capabilities": {},
                              "clientInfo": {"name": client, "version": "1"}})
        rpc(None, "notifications/initialized", {})
    return rpc(2, "tools/call", {"name": name, "arguments": args})


@atexit.register
def stop():
    if process is not None:
        process.stdin.close()
        try:
            process.wait(3)
        except subprocess.TimeoutExpired:
            process.terminate()
            process.wait()
