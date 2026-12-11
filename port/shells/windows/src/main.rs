//! savannah on Windows: a Win32 window drawn with windows-rs, WebView2
//! (Chromium) drawing the page. The shell only draws, wires the engine
//! into `core` and speaks to Windows; everything both shells need lives in
//! a crate.
//!
//! Milestone 1: one window, your tab in it and the bench's tabs hidden
//! beside it, `core`'s model of them, and the bench on a test run
//! (`SEARCH_PROBE`), over a named pipe. `savannah-windows [URL]
//! [--exit-after-load]` prints the first load and, with the switch, quits
//! once the page has loaded.
#![cfg_attr(windows, windows_subsystem = "console")]

#[cfg(windows)]
mod webview2_page;

#[cfg(windows)]
fn main() -> std::process::ExitCode {
    webview2_page::run()
}

#[cfg(not(windows))]
fn main() -> std::process::ExitCode {
    eprintln!("savannah-windows is the Windows shell: build it on Windows (cargo check --target x86_64-pc-windows-msvc elsewhere).");
    std::process::ExitCode::FAILURE
}
