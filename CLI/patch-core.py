"""Turn the pinned Ardia CLI sources into Savannah's command engine.

Everything changed from upstream is here and in socket.ts (Apache 2.0, 4b):
the transport, the names people read, and the places on disk and in the
Keychain, so it never shares any with an installed Ardia. An edit that no
longer finds its text stops the build.
"""
from pathlib import Path
import re
import shutil
import sys

ts, here = Path(sys.argv[1]), Path(__file__).resolve().parent
src = ts / "src"


def edit(name, *pairs):
    path = src / name
    text = path.read_text()
    for old, new in pairs:
        if old not in text:
            sys.exit(f"patch-core: {name} no longer has {old!r}")
        text = text.replace(old, new)
    path.write_text(text)


# DevTools over Savannah's own socket. You may take a while to answer.
shutil.copy(here / "socket.ts", src / "browse/cdp/savannah.ts")
link = src / "browse/cdp/link.ts"
text = link.read_text()
start = text.index('      const Client = require("ws")')
end = text.index("    } catch", start)
link.write_text('import { SavannahSocket } from "./savannah.ts";\n' + text[:start] +
                "      socket = new SavannahSocket(this.url) as unknown as WebSocket;\n" + text[end:])
edit("browse/cdp/browser.ts", ("CONNECT_TIMEOUT = 10;", "CONNECT_TIMEOUT = 90;"))

# The control protocol over the same socket: tabs, groups, run, events, hooks.
edit("control.ts",
     ('import { MIN_APP', 'import { controlPath } from "./browse/cdp/savannah.ts";\nimport { MIN_APP'),
     ("  const named = namedDataRoot(dataDir);\n  if (named !== undefined) return [join(named, SOCKET_FILE)];",
      "  if (!LINUX) return [controlPath()];\n  const named = namedDataRoot(dataDir);\n  if (named !== undefined) return [join(named, SOCKET_FILE)];"),
     ('"Ardia isn\'t running, or Command Line isn\'t installed (Settings › Plugins)."',
      '"Savannah isn\'t running, or Let coding agents use Savannah is off (Settings › About › Developer)."'),
     ("throw socketMissing(path, candidates);", "throw unreachable();"),
     ("errno === ENOENT ? socketMissing(path, candidates) : ", "errno === ENOENT ? unreachable() : "),
     ("limit: 70,", "limit: 90,"))
for name in ("connection.ts", "stream.ts"):
    edit(name, ("export class ", 'import { incoming, outgoing } from "./browse/cdp/savannah.ts";\nexport class ')
         if name == "stream.ts" else ('import type { Socket }', 'import { incoming, outgoing } from "./browse/cdp/savannah.ts";\nimport type { Socket }'),
         ("message = parse(line, CONTROL_JSON_DEPTH);", "message = incoming(parse(line, CONTROL_JSON_DEPTH));"),
         ('request.set("params", params);', 'request.set("params", params);\n    outgoing(request, method);'))

# History and pins are the app's to tell, not files to read.
edit("browsing-cli.ts",
     ("export function runBrowsing(args: BrowsingArgs): Said {",
      """export async function runBrowsing(args: BrowsingArgs): Promise<Said> {
  const { call, ControlFailure } = await import("./control.ts");
  const { Float, object } = await import("./json.ts");"""),
     ('rows = pinned(root, named);', 'rows = (await call(args.dataDir, "pinned", undefined)) as Row[];'),
     ("rows = history(root, { days: args.days, limit: args.limit === 0n ? undefined : Number(args.limit), profile: args.profile, domains: args.domains }, named);",
      'rows = (await call(args.dataDir, "history", object([["days", new Float(args.days)], ["limit", args.limit], ["domains", args.domains]]))) as Row[];'),
     ("  } catch (error) {", """  } catch (error) {
    if (error instanceof ControlFailure) {
      const said = "message" in error.failure ? error.failure.message : "interrupted";
      return { status: error.failure.kind === "method" ? 1 : 2, out: [], err: [error.failure.kind === "method" ? `ardia ${args.command}: ${said}` : `ardia: ${said}`] };
    }"""),
     ("  const root = dataRoot(args.dataDir);\n  const named = namedDataRoot(args.dataDir) !== undefined;\n", ""))

# Places of its own: LaunchAgent, Keychain, logs, MCP entry, skill.
edit("hooks/agent.ts", ('"dev.ardia.hooks"', '"savannah.hooks"'),
     ("  const installed = join(paths.cliHome", '  if (process.env["SAVANNAH_COMMAND"]) return process.env["SAVANNAH_COMMAND"];\n  const installed = join(paths.cliHome'))
edit("skill-commit.ts", ("/ardia`", "/savannah`"))
edit("hooks/agent.ts", ('"Library", "Logs", "Ardia"', '"Library", "Logs", "Savannah"'))
# Its data folder is always named, by the front end; the LaunchAgent is this
# one's all the same, except for a test world's.
edit("hooks/commands.ts", ("Boolean(process.env.ARDIA_DATA_DIR)", 'Boolean(process.env.SAVANNAH_WORLD)'),
     ("refused while --data-dir or $ARDIA_DATA_DIR picks a data dir;", "refused with --data-dir or --world;"),
     ("for the installed Ardia only", "for the installed Savannah only"))
edit("argparse-specs.json", ("dev.ardia.hooks", "savannah.hooks"), ("~/Library/Logs/Ardia/", "~/Library/Logs/Savannah/"),
     ("(~/.config/ardia, or <data dir>/config with\\n--data-dir or $ARDIA_DATA_DIR)", "(~/Library/Application Support/Search/AgentCLI/config)"),
     ("(tab.opening, link.opening, download.deciding, permission.requested) answer before Ardia acts, as rules\\n"
      "Ardia applies itself or as a program whose stdout is the answer;", "and the address bar trigger need Ardia: Savannah doesn't ask them;"),
     ("Rules that route or rewrite links, pick folders, run decide programs or read the address bar wait for approval in\\n"
      "Ardia's Settings › Advanced › Automation. run", "run"),
     (" See docs/automation.md.", ""))
# Another file can be named, as for a test; Claude Code may keep its own elsewhere.
edit("mcp/install.ts", ("ARDIA_MCP_", "SAVANNAH_MCP_"),
     ('path.join(home, ".claude.json"),', 'path.join(env["CLAUDE_CONFIG_DIR"] || home, ".claude.json"),'))
edit("browse/auth/vault.ts", ('"dev.ardia.browse.auth"', '"savannah.browse.auth"'))
edit("hooks/decide.ts", ("ARDIA_EVENT", "SAVANNAH_EVENT"))
edit("hooks/runner.ts", *((f"ARDIA_{name}", f"SAVANNAH_{name}") for name in ("EVENT", "WINDOW_ID", "TAB_ID", "PROFILE", "URL", "TITLE")))
for name in ("mcp/install.ts", "argparse-env.ts", "hooks/cli.ts", "scripts/test-cli.ts", "skills.ts", "caller.ts", "skill-examples.ts", "argparse-specs.json"):
    edit(name, ('"ardia"', '"savannah"'))

# Our own skill, without the pages about what only Ardia has.
skill_files = src / "skill-files.ts"
skill_files.write_text(re.sub(r".*(?:config|daily-reports|userscripts)\.md.*\n", "", skill_files.read_text()))
for name in ("config", "daily-reports", "userscripts"):
    (ts / f"assets/skill/references/{name}.md").unlink()
skill = here / "skill"
for path in skill.rglob("*.md"):
    shutil.copy(path, ts / "assets/skill" / path.relative_to(skill))

# The name people read and type. Not `Ardia.method`, a DevTools domain this
# engine asks for and does without, nor names in the code.
files = [p for p in src.rglob("*") if p.suffix in (".ts", ".json")] + list((ts / "assets/skill").rglob("*.md"))
for path in files:
    text = path.read_text()
    new = re.sub(r"(?<![\w./$])Ardia(?![\w]|\.[a-z])", "Savannah", text)
    new = re.sub(r"(?<![\w./@$-])ardia(?=( [a-z<\-\[(`$]|: |-browse|`))", "savannah", new)
    new = re.sub(r"(?:(?<=[a-z,(] )|(?<=\\n))ardia(?=[ ,;)'\"]|\.(?:\s|\\n|$|\"))", "savannah", new)
    new = re.sub(r"\$ARDIA_EVENT|\$ARDIA_URL", lambda m: m[0].replace("ARDIA", "SAVANNAH"), new)
    if new != text:
        path.write_text(new)
