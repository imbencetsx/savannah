# [savannah]

[savannah] is the oasis fork of [Search](https://github.com/driceroland/Search),
the small, fast, quiet Mac browser by [Office Commun](https://officecommun.com).
Search is the core browser; savannah is a set of patches on top of it,
kept apart so each new Search merges in cleanly (see [PATCHES.md](PATCHES.md)).

## Building

`./build.sh debug` builds it. The build stays at `build/Search.app` for the
tools and tests; the app people use is `[savannah].app`, the same bundle under
savannah's name (copy it to Applications as `[savannah].app`). It shares the
bundle identifier, and so the browser data, of a local Search build.
`./build.sh release dmg` makes `build/Savannah-<version>-<arch>.dmg`.
For Intel Macs (`SEARCH_ARCH=x86_64 ./build.sh …`), the same go under
`build/intel/`: `build/intel/Search.app` and
`build/intel/Savannah-<version>-x86_64.dmg`.

The first build fetches the pinned Swift package and the official Chromium
Embedded Framework archive for the target architecture. The archive and
helper build stay under `.build/`. Run `python3 Tests/savannah/chromium.py`
after building to test both engines in a disposable profile.

## CLI and MCP

Search Settings for MCP to turn on agent access and install the `savannah`
command. See the [CLI guide](CLI/README.md). Building needs
[bun](https://bun.sh) for its engine. After building,
`python3 Tests/savannah/agent_developer.py` checks the Chromium commands
and `python3 Tests/savannah/agent_cli.py` the WebKit ones, each in a
disposable browser profile.

## Homepage

`site/` is savannah's homepage: a static page whose Rust, compiled to
WebAssembly, draws the landscape and the working window's glass (WebGL 2).
The page is light, the window savannah in its dark look, and the headings are
the app's own (`letters.swift` draws them with WelcomeSerif.swift's numbers,
read as it builds). `./site/build.sh ADDRESS` builds it into
`site/dist`, with the newest release's links; the page asks GitHub for the newest
release and changelog lines again as it opens. `cd site && bunx wrangler
deploy` puts it on Cloudflare.

## Releasing and updates

savannah updates itself from this repository's GitHub releases
(`Sources/Search/Savannah/SavannahUpdates.swift`), through Search's own
updater: it looks at launch and every hour, fetches the newest release's
disk image, checks it and swaps it in where the app is. **Restart to
Update** in the app's menu finishes it, or the next launch does.

Builds are signed ad hoc, with no Developer ID, so a release is trusted by
an Ed25519 key instead: `savannah-update.json` names each chip's disk image
and its SHA-256, and is signed with a private key kept in this Mac's
Keychain. The app checks it against the public half compiled in, then the
image's hash, then that the app inside is savannah, the build named, newer,
and with its signature whole.

- `./savannah.sh release-key`, once: makes the key (login Keychain,
  "savannah release key") and puts its public half in the app. Back the
  key up: without it, apps already out there accept no new release.
- `./savannah.sh release "What's new"`, from a committed and pushed tree:
  builds the DMG for Apple silicon (`SAVANNAH_RELEASE_ARCHS="arm64 x86_64"`
  adds Intel's, under the same build number, once Chromium's helper builds
  for Intel: today it is built for arm64 only and build.sh stops), writes
  and signs one `savannah-update.json` naming each, pushes the tag `v<version>-<build>`
  at this commit and publishes them as the latest release on that tag
  (needs `gh`, signed in).

What the app holds to: the files only from github.com over https; no
answer read past its size limit, the disk image exactly the size signed
for; the image's app a real folder on it; one install at a time, never
over a build as new already in place; and the swap one exchange of the two
bundles, so there is never a moment with no app where it is. A disk-image
build (`SavannahReleaseBuild` in Info.plist) never takes a test feed or key,
whatever environment it is started with.
- `python3 Tests/savannah/update_e2e.py OLD/Search.app build/Savannah-…dmg`
  tests the whole path against a local server shaped like GitHub's API.

A disk image uploaded by hand, without its signed file, is never installed.

## What savannah adds

### Browser engine

Choose **Settings › General › Browser engine › Chromium (Beta)**, then quit
and reopen Savannah. WebKit is the default. Only the bundled app includes the
Chromium framework and its sandbox helpers. A plain `swift build` produces a
WebKit executable.

Chromium renders regular web tabs inside the existing window. Each persistent
sign-in store gets its own Chromium profile under the app’s Chromium folder.
WebKit and Chromium keep separate cookies and site storage. Savannah’s existing
website data controls apply to WebKit. Private tabs, local files and bench
automation use WebKit. A custom browser proxy requires WebKit.

Choose **View › Open Copy in WebKit** for a site that needs Shield, WebKit
extensions, saved-password filling, Reading Mode, Spoof Mode, media permissions
or web archives. This opens the current address in a new tab and leaves the
Chromium tab intact. The copy uses WebKit for the current session. Chromium
downloads use the window’s folder or a save dialog and have separate tracking.

### Arc mode

**Settings › Appearance › Window › Arc mode** draws the window the way Arc,
Zen and Dia draw theirs. Turning it on puts the tabs in a column on the left
and the page on a card; turning it off puts back what you had. While it is
on, the tab you're on is a light row raised off the column, the pinned
squares are tiles (Arc's Favorites, Zen's Essentials), the rows are roomier,
the page's card is rounder and lifted with a shadow (two pages side by side
too), and a space with no colour of its own is washed with a soft gradient.
A private window keeps its own look: its colour and greys, though its rows
are Arc's sizes too, so every window is laid out alike. With **Liquid Glass** on (Tabs › Liquid
Glass, Glass on pinned squares) the rows and tiles are glass. Sizes chosen
in Sidebar sizing, and Bigger pinned squares, still win. Arc mode is the
look only: for Arc's habits (spaces, peek, tabs that close after 12 hours),
see **Spaces & Pins › Coming from Arc?**.

### Spoof Mode

Spoof Mode applies **per website**, as in oasis and Prism. Turn it on for the
site you're on with **View › Spoof Mode for This Site** (`⌥⌘S`), the switch
in the site card (click the tab you're on), or the theater masks in the
address bar's panel (the site settings button at the end of the address
bar). The page
reloads in the new mode. **Settings › Spoof Mode** lists the websites (each
optionally with its subdomains), every feature switch, and the identity.
Feature changes apply to open pages at once, frames included, without a reload.

| Feature | What websites see |
| --- | --- |
| Focus & document visibility | The page is always visible and focused; blur/focus, visibility and the pointer leaving the page are hidden. |
| Fullscreen lock | The page always reports fullscreen. While the tab is screen sharing, it is laid out at your display's full-screen size and drawn scaled to fit the window (letterboxed), so screen, window, viewport and root-element sizes match a full-screen browser and never change, and resize events are hidden. Real fullscreen requests still work. |
| Resolution lock (with Fullscreen lock; off by default) | As in oasis, the page is held that way all the time, not only while sharing, in or out of full screen. The display is taken when the page is first locked and kept, through a share too, until Spoof Mode or its settings change. |
| Selective keyboard listener filtering | Plain keys reach the page, in text boxes or not (typing, Space, the arrows, a player's own keys); shortcuts held with ⌘, ⌃ or ⌥, a modifier on its own and the function keys stay hidden. |
| Clipboard event protection | Copy, cut and paste events are hidden from page scripts. |
| Force enable right-click menu | Pages cannot block the context menu. |
| Text selection protection | Selection works everywhere; selection APIs report an empty selection. |
| Screenshare surface spoofing | `getDisplayMedia` on an HTTPS page shares **this tab** or an **entire screen**, reported as a Full screen or a Single tab. |
| Screenshare cursor containment | When the pointer leaves a shared tab, the stream shows it parked ~1 cm inside that edge. |
| DRM capability spoofing | EME reports the chosen browser's key systems; ones WebKit really plays (FairPlay) still work. |
| OS & platform / Browser identity | Windows 11, Linux or macOS; Chrome, Edge, Firefox or Safari: User-Agent header, navigator fields, `userAgentData` and `window.chrome` agree. |

How it is built, in `Sources/Search/Savannah/`: `Spoof.swift` (the websites, the
per-navigation User-Agent, each tab's frames), `SpoofMode.swift` (the page
script), `SpoofSharing.swift` (sharing), `SpoofSettingsPage.swift`. The page
script is part of each navigation's script list (`Tab.arm`), so Search's
re-arming on every navigation never drops it. `python3 Tests/savannah/spoof_mode.py`
checks it end to end in a hidden probe, cross-origin frame included.

Spoof Mode runs in WebKit. Client Hints headers are not sent, and
the fullscreen lock scales the page with WebKit's page zoom, so its real CSS
layout can be a pixel off the display's size (what scripts read is exact).
`python3 Tests/savannah/spoof_lock_share.py` checks the lock and a real tab share on an
HTTPS page. Spoof Mode is best effort.

### Type Clipboard

**Edit › Type Clipboard** (`⌃⌘V`) types the clipboard into the focused field one
character at a time, on any website, Spoof Mode on for it or not. With the
default shortcut, press `⌘9` or `⌃⌘9` in a page field to start or end typing.
Outside the field, `⌘9` keeps its tab or space action. Any other key or click,
or the field losing focus, pauses typing. While it runs, a row above the space
buttons at the sidebar's foot shows how far it has got, with Pause or Resume
and an X that ends it; Resume brings the tab back, focuses the field and goes
on where it stopped. Set the speed on the slider in Settings › Spoof Mode
(Slow, Normal, Fast and Faster marked, anything between); it applies while
typing too. In OneNote the text goes in all at once to keep it in order when
the editor resets its caret.

### New tab

`⌘T` raises oasis's search overlay over the page, on the Mac's own Liquid
Glass from macOS 26 (dark glass before it); the tab is made only when you
press Return or pick a suggestion. Settings › Spaces & Pins › Opening and
starting can turn the floating field off.

### The address, as Zen opens it

A click on the address bar, or `⌘L`, opens the floating field right where
the bar is, wider than it and on the same glass, with the page's address
chosen to type over and the suggestions under it; Return goes there in the
same tab and Escape or a click on the page puts it away. **Settings › Appearance › Window ›
Clicking the address opens the floating field** turns it off, and the
address is edited where it stands again.
