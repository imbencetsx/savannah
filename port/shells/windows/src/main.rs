//! savannah on Windows: a Win32 window drawn with windows-rs, WebView2
//! (Chromium) drawing the page. The shell only draws, wires the engine
//! into `core` and speaks to Windows; everything both shells need lives in
//! a crate.
//!
//! Milestone 0: one window, one page, the `Navigate` part of the engine
//! seam. `savannah-windows [URL] [--exit-after-load]` prints each load and,
//! with the switch, quits once the page has loaded.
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
