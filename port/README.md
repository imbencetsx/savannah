# savannah for Linux and Windows

savannah is Search, the small, quiet WebKit browser for the Mac by Office
Commun, with savannah's patches on top. This is its port to Linux and
Windows, in Rust: one core, two shells. It is experimental, lives on its own
branch (`port-rust`, which holds the port and nothing of the Swift app), and
ships nothing until every row of [PARITY.md](PARITY.md) is done or
equivalent on both platforms, or impossible with its evidence.

"Search" and its icon are Office Commun's. The port goes by savannah's name,
`[savannah]` (Brand.swift), and never as Search.

## Where things are

| | |
|---|---|
| [PARITY.md](PARITY.md) | every Swift file, unit test and probe: where it goes, how far it is on each platform, what proves it |
| [FEASIBILITY.md](FEASIBILITY.md) | go or no-go per platform, the engine seam, what is impossible and why, Liquid Glass and the type |
| [DEPENDENCIES.md](DEPENDENCIES.md) | every crate the port uses, and why it earns its place |
| `crates/` | everything both shells need: `core`, `store`, `prefs`, `engine` (the seam), `page-js`, `spoof`, `shield`, `address`, `importers`, `passwords`, `sync`, `ai`, `bench`, `updater`, `extensions`, `glass` |
| `shells/linux` | GTK 4, libadwaita, WebKitGTK 6 |
| `shells/windows` | Win32 through windows-rs, WebView2 |
| `tools/parity.sh` | keeps PARITY.md whole; `--check` runs in CI |
| `tools/linux.sh` | the Linux build machine, from a Mac or Windows (Docker) |

Each crate's `lib.rs` names the Swift files it ports.

## Building

Every crate builds and tests on Linux, Windows and macOS. Each shell builds
only on its own platform; anywhere else it is a stub that says so, so
`cargo build` at `port/` works everywhere.

```sh
cd port
cargo build && cargo clippy --all-targets -- -D warnings && cargo test
tools/parity.sh --check
```

**Linux** needs GTK 4.14, libadwaita 1.5 and WebKitGTK 6 (Ubuntu 24.04:
`libgtk-4-dev libadwaita-1-dev libwebkitgtk-6.0-dev`). From a Mac:

```sh
docker build -t savannah-linux -f tools/linux.Dockerfile tools
tools/linux.sh cargo build -p savannah-linux
tools/linux.sh --gui /target/debug/savannah-linux https://example.com/ --exit-after-load
```

**Windows** needs the MSVC toolchain and the WebView2 Runtime (in Windows 11
already). `cargo run -p savannah-windows -- https://example.com/`. From
elsewhere, `cargo clippy -p savannah-windows --target x86_64-pc-windows-msvc`
checks it without running it.

**Probes.** The Mac's probes run against the port: `tools/probe.sh prepare`
lays `Tests/` from savannah's `main` into `.probes/`, with `probes/` over it
(the port's harness, its own probes and any probe edited for a platform),
and `tools/probe.sh run --app BIN probe.py…` runs them. On a test run
(`SEARCH_PROBE` set) the app keeps everything in `savannah (W)` in the
platform's data folder and opens the bench there: a Unix socket on Linux
and macOS, a named pipe only this user can open on Windows.

```sh
tools/probe.sh prepare
tools/linux.sh --gui tools/probe.sh run --app /target/debug/savannah-linux bench_basics.py
```

The Swift app's files are read from savannah's `main` through git
(`tools/parity.sh`), so the port's branch needs the repository's other
branches fetched, not checked out.

## Keyboard

Ctrl where the Mac has ⌘, with the same letters; each platform's own keys
too where it has them. Spaces move off Control, which the tabs take. Both
shells read one table, `crates/core/src/commands.rs`; milestone 2 brings the
bare browser's keys (address, new tab and window, private tab, close, back
and forward, reload, the tabs by place and in turn, quit), and each other
key comes with its feature. Every one can be changed in Settings ›
Shortcuts, as on the Mac.

| | Mac | Linux and Windows |
|---|---|---|
| Address | ⌘L | Ctrl+L, Alt+D, F6 |
| Switch tab | ⌘K | Ctrl+K |
| New tab (the floating field) | ⌘T | Ctrl+T |
| New window | ⌘N | Ctrl+N |
| Quit | ⌘Q | Ctrl+Q |
| Close tab | ⌘W | Ctrl+W, Ctrl+F4 |
| Reopen closed tab | ⇧⌘T | Ctrl+Shift+T |
| Back, forward | ⌘[ ⌘] | Alt+Left, Alt+Right; Ctrl+[ Ctrl+] |
| Previous, next tab | ⇧⌘[ ⇧⌘], ⌃⇧Tab ⌃Tab | Ctrl+PgUp, Ctrl+PgDn; Ctrl+Shift+Tab, Ctrl+Tab |
| Tab 1–9 | ⌘1–⌘9 | Ctrl+1–Ctrl+9 |
| Space 1–9 | ⌃1–⌃9 | Alt+1–Alt+9 |
| Reload | ⌘R | F5, Ctrl+R |
| Reload from origin | ⌥⌘R | Ctrl+F5, Ctrl+Shift+R |
| Tabs down the left or across the top | ⇧⌘S | Ctrl+Shift+S |
| Fold the sidebar | ⌘S | Ctrl+S |
| Bookmark this page | ⇧⌘B | Ctrl+Shift+B, Ctrl+D |
| Duplicate tab | ⌘D | Ctrl+Shift+D (Ctrl+D bookmarks, as every browser there) |
| Reading mode | ⇧⌘R | F9 (Ctrl+Shift+R reloads from origin there) |
| Float the video | ⇧⌘P | Ctrl+Shift+P |
| Hide something | ⇧⌘H | Ctrl+Shift+H |
| What is hidden here | ⇧⌘U | Ctrl+Shift+U on Windows; on Linux IBus keeps it for Unicode input, so M2 picks another |
| Find | ⌘F | Ctrl+F, F3 |
| Copy address | ⇧⌘C | Ctrl+Shift+C (WebView2's own inspect key on it gets turned off) |
| Paste and go | ⇧⌘V | Ctrl+Shift+V in the field (in a page it stays paste as plain text) |
| History | ⌘Y | Ctrl+H |
| Downloads | ⇧⌘J | Ctrl+J, Ctrl+Shift+J |
| Settings | ⌘, | Ctrl+, |
| Passwords | ⌥⌘L | Ctrl+Alt+L on Windows; Ubuntu locks the screen with it, so Linux picks another in M2 |
| Private tab | ⇧⌘N | Ctrl+Shift+N |
| Split the page | ⌥⌘N | Ctrl+Alt+N |
| Other split page | ⌃⌘← ⌃⌘→ | Ctrl+Alt+Left, Ctrl+Alt+Right |
| Spoof Mode for this site | ⌥⌘S | Alt+Shift+S (AltGr+S types a letter on some layouts) |
| Type Clipboard | ⌃⌘V | Ctrl+Alt+Shift+V |
| Web Inspector / DevTools | ⌥⌘I | F12, Ctrl+Shift+I |
| Full screen | ⌃⌘F | F11 |
| Put away what is open | esc | Esc |

## Privacy

The port carries Search's privacy table over unchanged: no telemetry, no
analytics, no crash reports. What leaves the computer is what Search's
README lists (the pages asked for, their icons, the update check, and
anything you switched on) plus the AI provider you chose, if you chose one.
The engines have habits of their own; everything that can be turned off is,
and what can't is listed here:

- **WebView2:** SmartScreen (`IsReputationCheckingRequired`), autofill
  and password saving (the port has its own), crash dumps going to
  Microsoft (`IsCustomCrashReportingEnabled`), and Chromium's
  background networking, component updates, domain reliability and
  hyperlink auditing (browser arguments at environment creation). The
  Evergreen runtime updates itself through Microsoft Edge Update, and
  WebView2 reports its own diagnostics as Windows' diagnostic data setting
  allows; neither can be turned off by an app.
- **WebKitGTK:** no telemetry of its own. Hyperlink auditing (pings) and DNS
  prefetching go off; geolocation, only when a page you allowed
  asks, goes through GeoClue and whatever service it is set to use.
