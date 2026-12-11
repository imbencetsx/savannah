# Dependencies

Search's rule is no new dependencies. The port can't keep it whole: there is
no GTK, WebKitGTK or WebView2 in Rust's standard library. So each crate is
written down here with why, and one that would save fewer than about two
hundred lines of our own doesn't go in.

## In use

| Crate | Used by | Why |
|---|---|---|
| `gtk4` 0.11, `libadwaita` 0.9, `webkit6` 0.6 | `shells/linux` | The window, its widgets and the engine itself: GTK 4.14, libadwaita 1.5, WebKitGTK 6 (Ubuntu 24.04's). There is no other way to reach them from Rust short of writing the bindings. Linux only. |
| `windows` 0.62, `windows-core` 0.62 | `shells/windows` | Win32, COM and DirectComposition, Microsoft's own bindings. Windows only. |
| `webview2-com` 0.39 | `shells/windows` | The WebView2 COM interfaces and their callback handlers, generated from Microsoft's SDK; thousands of lines to write by hand. Windows only. |
| `serde_json` 1 | `bench`, `core`, `shells/windows` | The bench speaks JSON lines, and WebView2's DevTools calls answer in JSON. A parser and writer that round-trips every value is well past two hundred lines; `serde` itself comes in with `store`. |
| `windows` 0.62 | `bench` | The named pipe, its owner-only security and the system's random numbers. Windows only. |

Unix sockets, the peer's uid and `/dev/urandom` are the standard library's or a few lines of FFI.

## Expected, each added only when its milestone needs it

| Crate | For | Why |
|---|---|---|
| `serde` | `store`, `sync`, `prefs` | Search's files and Sync's records are JSON; Sync's shapes must match the Mac's byte for byte. |
| `rusqlite` (bundled SQLite) | `store`, `importers` | History and the other stores, and every Chromium and Firefox profile the importers read. |
| `directories` | `store` | Where each platform keeps an app's data, config and cache. |
| `keyring` | `passwords` | Secret Service on Linux, Credential Manager on Windows. |
| `reqwest` with rustls | `ai`, `updater` | The AI add-on's own client (no cookies, no cache, no redirects) and the signed feed. |
| `zbus` | `shells/linux` | MPRIS, the portals (notifications, GlobalShortcuts, ScreenCast) and the D-Bus scripting interface. |
| `adblock` (Brave's) | `shield`, Windows | A request matcher fast enough for every request; or Search's rules compiled into our own, measured against it in M3. |
| a signature crate (`ed25519-dalek` or `ring`) | `updater`, `extensions` | The signed feed, and CRX3's signatures. |
