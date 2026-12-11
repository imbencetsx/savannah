# Feasibility

Milestone 0's answer: can savannah run on Linux and on Windows, all of it,
in Rust? And what is already known to be impossible, and why.

## Verdict

| | Go? | What was run |
|---|---|---|
| **Linux** | **Go** | The Linux shell was built and run on Ubuntu 24.04 (GTK 4.14.5, libadwaita 1.5.0, WebKitGTK 2.52.6) in `tools/linux.Dockerfile`, under Xvfb. It opened a libadwaita window, loaded a `data:` page with `--exit-after-load` (exit 0) and https://example.com/, and the window took the page's title. `cargo build`, `clippy -D warnings` and `test` pass for the whole workspace there. |
| **Windows** | **Go, not yet run** | There is no Windows machine here. The Windows shell passes `cargo check` and `cargo clippy --all-targets -- -D warnings` for `x86_64-pc-windows-msvc` from macOS; it has **not been run**. CI's `windows-latest` job builds it and runs it with `--exit-after-load` the first time this branch is pushed. |
| macOS (crates only) | Go | Every crate builds, lints clean and tests on macOS; the shells build as stubs that say where they belong. |

Linux is the safer of the two: WebKitGTK is Search's own engine, so its
page scripts, content-blocker JSON, script worlds and quirks carry over
nearly as they are. Windows trades that for Chromium, which brings
extensions and Chrome's own PiP and DevTools, at the price of a request
matcher instead of content rules and no isolated worlds for host scripts.

## The engine seam

`crates/engine` is the port's WKWebView: `Engine`, `PageView` (made of
`Navigate`, `UserContent` and `PageControls`), `Downloads`, `Permissions`,
and `PageHost`, which `core` implements and each shell calls. Every item
says what it is on each engine. Both shells implement `Engine` and
`Navigate` today; the rest lands with milestone 2. Where the two engines
differ, the seam takes the stricter one:

| Seam | WebKitGTK 6 | WebView2 | What the seam does |
|---|---|---|---|
| Navigation decision | `decide-policy`, kept and answered later | `NavigationStarting`, **no deferral** | answered before `ask` returns, on both |
| New window | `create` returns the view at once | `NewWindowRequested`, deferrable | answered before `ask` returns |
| Search's own world (`Web.world`) | real isolated worlds (`UserScript::new_for_world`) | **none for host scripts** | `World::Own`; on Windows the page's world, hardened: intrinsics captured first, one closure, an unguessable channel. A page can still notice it; nothing it does reaches the browser except over the channel. A private built-in extension's content scripts (Chrome's isolated worlds) are the second way to try, in M4 |
| Messages from pages | a handler per channel and world | one `WebMessageReceived` per page and per frame | named channels in a JSON envelope |
| Shield | `UserContentFilterStore` takes Search's JSON as it is | `WebResourceRequested` per request | `ContentRules::WebKitJson` or `::Matcher` + cosmetic CSS; the matcher's cost per request is measured in M3 |
| Load progress | `estimated-load-progress` | none | 0.1 at start, 0.5 at `ContentLoading`, 1 at the end |
| User-Agent per navigation (Spoof Mode) | the view's own settings, before the load | `Settings.UserAgent`, from the next request | set in the navigation decision |
| Reload from origin | `reload_bypass_cache` | none | reload with `Cache-Control: no-cache` |
| Sleep | drop the view, as Search does | `TrySuspend`, or drop it | both, by memory pressure |
| Profiles | a `NetworkSession` per data store | a `CoreWebView2Profile` per data store | `DataStore::Profile` / `Private` |

## Rows already impossible

`PARITY.md` has the evidence on each row. Linux 42, Windows 10:

- **Apple's services, both platforms:** Handoff (Continuity has no API off
  Apple's systems), the developer tools packages and their plugin contract
  (macOS bundles loaded through the Objective-C runtime), Safari web apps'
  extensions (inside Mac app bundles).
- **No meaning outside macOS, both:** `MenuImages`, `SecureInput`,
  `StayBehind`, `FullScreenReturn`, `IPhoneAsk` (off in savannah). Their
  features, where they have one, live in other rows (window controls,
  menu icons, full screen).
- **Linux only:** browser extensions, 24 rows (the Extension files, Crx, StoreRelay and the recording pill): released WebKitGTK has no
  public API to load one. WebKit's WebExtensions are being ported to GTK
  and WPE behind `ENABLE_WK_WEB_EXTENSIONS`, a private option on only with
  experimental features ([bug 300684](https://bugs.webkit.org/show_bug.cgi?id=300684));
  every WebKitGTK release is checked again, and these rows turn to `todo`
  the day webkit6 exposes it. Apple Passwords (5 rows): Apple ships no
  Passwords app or helper for Linux; Bitwarden and KeePassXC CLI import
  take its place. Arc import: there is no Linux Arc. The three developer tools
  packages: on Windows, Chromium's DevTools take their place.
- **Windows only:** WebKit browser import: no WebKit browser runs on
  Windows.
- `DateOrder` is the one `equivalent` so far: a macOS SDK workaround Rust
  doesn't need.

Not marked impossible, because something is left to try:

- **Apple Passwords on Windows.** iCloud for Windows ships the helper
  Apple's Chrome extension talks to; pairing with it as Search pairs with
  the Mac's is tried in M8 before anything is decided.
- **Float above every window on Wayland.** GTK 4 dropped
  `gtk_window_set_keep_above` and xdg-shell has no such state. To try, in
  order: the floating window through XWayland with `_NET_WM_STATE_ABOVE`;
  the layer-shell protocol where the compositor has it (KDE, wlroots).
  On X11 it simply works.
- **The global hotkey on Wayland.** The GlobalShortcuts portal (KDE, and
  GNOME from 48); X11 keeps `XGrabKey`.
- **Screen sharing in Spoof Mode on Linux.** WebKitGTK's `getDisplayMedia`
  goes through the ScreenCast portal and PipeWire; whether a page can be
  handed this tab's own frames is checked in M6. WebView2 has
  `ScreenCaptureStarting`.
- **Spoof Mode's identity on Windows.** Chromium sends Client Hints
  (`Sec-CH-UA*`) and `navigator.userAgentData` that say Edge; the identity
  table has to rewrite the headers in `WebResourceRequested` and the
  object in the page script, and say which rows are real.
- **WebView2 extensions** (`AddBrowserExtension`) cover loading; what the
  extension shims still need, and which Chrome APIs WebView2 lacks, is
  listed per API in M9.
- **Passkeys on Linux.** WebKitGTK's WebAuthn with USB security keys is
  tested and written down in M4.

## Liquid Glass, accurately

savannah's look is the Mac's Liquid Glass, and the port copies it as
closely as each platform allows, never a flat fill in its place. Almost all
of savannah's glass is *inside* the window, over the page or the column:
the floating field, the popups and toasts, the live tab, the pinned
squares. That glass the port draws itself, with its own shader over what is
really behind it, so it doesn't depend on the compositor:

- what the glass is made of (`crates/glass`, one shader source, its numbers
  measured against the Mac at the same size): the backdrop blurred, bent by
  a lens near the rim, a specular edge catching the light, a tint and a
  lift in saturation; regular and clear, light and dark;
- **Linux:** GSK's blur over the page's own render node (the web view is a
  texture in GTK's scene), with the lens and rim in a GL shader;
- **Windows:** WebView2 hosted as a DirectComposition visual
  (`CompositionController`), so the page is a texture the same shader can
  read through D3D11;
- glass *behind* the window (the window's ground, Transparency and Grain):
  KDE's blur protocol on Linux, flat elsewhere; Mica and acrylic on
  Windows 11.

The risk is cost: a shader over a live page on every frame. It is measured
with the bench's frame timing (`FoldFrames`, `ScrollFrames`) in M6.

## Type

The Mac's San Francisco is licensed only for making software for Apple's
own systems, so the port can't ship it. The chrome uses **Inter** (SIL Open
Font License), drawn as a match for San Francisco's proportions, with its
optical sizes standing in for SF Text and SF Display, tabular figures where
the Mac uses them, and the same weights. It is bundled, not fetched. Pages
keep their own fonts.

## How both shells will draw the rest

The column, the field, the cards and Settings are drawn natively by each
shell: GTK 4 and libadwaita on Linux, Direct2D and DirectWrite on
DirectComposition on Windows (raw Win32 has no widgets worth the name).
Settings and the internal pages are drawn from data, not by hand: `prefs`
holds the index mirroring `SettingsIndex.swift`, as Search's Settings does,
and each shell draws a row kind once. If the Windows side's cost grows too
far, the internal pages can move to HTML served on a scheme of the port's
own in each engine; that is decided at M2, with numbers.

## Probes

The probes drive the Mac app through `Tests/split_view.py`, which 448 of
them import: it starts the app with `open`, finds it with `pgrep` and
`lsof`, and speaks JSON lines over a Unix socket. The port keeps the probes
as they are and puts a `split_view.py` of its own first on `sys.path`, with
`--app` pointing at the port's binary, a Unix socket on Linux and a named
pipe on Windows. The bench crate speaks Bench.swift's protocol byte for byte
(M1): the same framing, errors, patience, token and `\/` escapes, checked by
its unit tests and by `probes/bench_basics.py` on both shells.

## Which engine on Linux

WebKitGTK is Search's own engine, so its page scripts, content-blocker
JSON, quirks and probes carry over as they are; Chromium on Linux would
make every one of those a second port. What Chromium (through CEF) would
add is real: Widevine, so Spotify and Netflix play; Teams and Meet as
they run in Chrome; Chrome's extensions; WebAuthn with security keys. Its
cost is too: about 100 MB more, a second engine to keep up with, and no
plain way to put it inside a GTK 4 window on Wayland (no XEmbed; it would
draw off screen and be copied in, or need X11). The engine seam is there
so this can be decided on evidence: WebKitGTK stays, and after M2 a
time-boxed CEF spike behind the same seam measures Widevine, Meet,
embedding on Wayland and size. Windows already gets Chromium's behaviour
through WebView2.
