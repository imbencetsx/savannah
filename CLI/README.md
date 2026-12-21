# Savannah CLI and MCP

Drive Savannah from a terminal, a script or a coding agent: its pages, its DevTools, and the browser itself.

1. In Settings → About → Developer turn on **Let coding agents use Savannah**, and press **Install CLI**
   (a link in `~/.local/bin`; add that to your PATH). It needs Python 3.9 or later and nothing else.
2. For the `browse` commands turn on **Chromium** in Settings → General and reopen Savannah.
3. Connect your agents:

```sh
savannah mcp install        # Claude Code, Codex and Cursor; keeps your other servers
savannah skills install     # teaches them the commands
```

`savannah mcp uninstall` takes it out again. `savannah mcp config` prints the entry for any other client.

## Pages

```sh
savannah browse open https://example.com --read
savannah browse here                       # the tab you're looking at
savannah browse snapshot -i                # its controls, each with a ref
savannah browse click @e5
savannah browse fill "#email" ada@example.com
savannah browse download "a.export" ./report.csv
savannah browse screenshot --annotate page.png
savannah browse network requests --reload
savannah browse script --close -e "return await withTab('https://example.com', p => p.title())"
savannah repl                              # JavaScript that keeps its variables and tabs
```

`savannah browse --help-all` has all of them: hover, drag, upload, mouse, frames, dialogs, waits, forms and tables,
diffs, PDF, video, console, errors, requests, HAR and mocked answers, cookies, storage, saved sign-ins, performance,
accessibility, React, emulation and `cdp` for any DevTools command. Tabs and refs last between commands, and
`--session NAME` keeps a second set.

## The browser

```sh
savannah tabs                              # list; also open, move, pin, mute, rename, sleep, close
savannah groups create --name Work --url https://example.com
savannah apply < operations.json           # many at once, all checked before the first runs
savannah history --domains
savannah run tabs.next                     # any menu command (savannah commands)
savannah config set sidebar.position right # look and layout (savannah config list)
savannah events tab.navigated --json
savannah on tab.opened -- ./my-script      # SAVANNAH_EVENT, SAVANNAH_URL and SAVANNAH_TAB_ID are set
savannah hooks install                     # hooks.json, from login on
savannah notes get example.com             # what your agents learnt about a site
savannah computer list-tools               # native Mac apps, through cua-driver (savannah computer setup)
```

## Without Chromium

`savannah read URL`, `savannah shell` and `savannah batch` work in WebKit tabs with fewer powers: no page scripts,
and passwords, card numbers and one-time codes are held back. These are Search's own agent tools.

```sh
savannah read https://example.org css:h1
savannah batch <<'END'
["open","https://example.org"]
["text","css:h1"]
["close"]
END
savannah tools                             # the MCP tools and their inputs
savannah call read_url -p url=https://example.org -p chars:=500
```

`batch` takes one JSON list per line, answers in JSON and stops at the first failure.

## What an agent can reach

- Savannah asks in its window first. One answer lasts until you press **Stop**, close the window or leave it unused
  for an hour, and is for that client, window and space.
- Without **Control my tabs, look and history** ticked, an agent has only the tabs it opened.
- With it, an agent can read and act in your signed-in pages. Tick it for one you trust with that.
- Private tabs are never there. Nor are privacy, password, extension and agent settings, or clearing history.
- It all goes through a file only you can open. There is no debugging port, and nothing is sent to Ardia.
- Alerts in a tab an agent drives are answered by the agent. You see a sheet only when you're looking at that tab.

Exit status: 0 done, 1 refused or failed, 2 wrong use or Savannah not reachable. `--json` prints JSON.

## MCP

`savannah mcp` is a stdio server with 23 tools. `browser_repl` runs JavaScript with Playwright-style tabs and
`browser_act` runs any `browse` command, both in Chromium. The other 21 are the WebKit tools.

## Not here

Ardia's userscripts, themes, plugins and feedback, hooks that decide for the browser (`tab.opening`,
`download.deciding` and the like), its address bar hooks, and nested, pinned or icon groups. Reading the clipboard
and granting site permissions are refused, as they are in Ardia.

## Source and license

The engine behind `browse`, `repl`, `tabs`, `events` and the rest is the
[Ardia CLI](https://github.com/ardia-browser/plugins) v0.11.0 by the Ardia contributors, under
[Apache 2.0](LICENSE-Ardia). `build-core.sh` fetches one pinned revision, `patch-core.py` and `socket.ts` hold every
change made to it, and `skill/` replaces its skill. `ardia.py` adapts its v0.6.0 input handling and output.
