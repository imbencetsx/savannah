//! savannah on Windows: a Win32 window drawn with windows-rs, WebView2
//! (Chromium) drawing the page. The shell only draws, wires the engine
//! into `core` and speaks to Windows; everything both shells need lives in
//! a crate.
//!
//! Milestone 2: the bare browser. Windows with the column of tabs, the
//! field and back, forward and reload; last time's tabs brought back; the
//! title bar light or dark as Windows says; the bench on a test run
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
