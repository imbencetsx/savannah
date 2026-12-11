//! savannah on Linux: GTK 4 and libadwaita draw the window, WebKitGTK 6
//! (the same engine as Search, so pages behave as they do on the Mac) draws
//! the page. The shell only draws, wires the engine into `core` and speaks
//! to the desktop; everything both shells need lives in a crate.
//!
//! Milestone 2: the bare browser. Windows with the column of tabs, the
//! field and back, forward and reload; last time's tabs brought back; light
//! and dark as the desktop says; the bench on a test run (`SEARCH_PROBE`).
//! `savannah-linux [URL] [--exit-after-load]` prints the first load and,
//! with the switch, quits once the page has loaded: the smoke test CI runs
//! under Xvfb.

#[cfg(target_os = "linux")]
mod webkit_page;

#[cfg(target_os = "linux")]
fn main() -> std::process::ExitCode {
    webkit_page::run()
}

#[cfg(not(target_os = "linux"))]
fn main() -> std::process::ExitCode {
    eprintln!("savannah-linux is the Linux shell: build it on Linux (port/tools/linux.sh from a Mac).");
    std::process::ExitCode::FAILURE
}
