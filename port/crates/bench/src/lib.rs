//! The bench and AgentControl: the same JSON lines Bench.swift speaks, over a Unix socket on Linux and a named pipe on Windows, so the probes drive the port as they are.
//!
//! Milestone 1 brings the transport, the token, test worlds and the verbs
//! a bare browser can answer (`tabs`, `open`, `go`, `close`, `wait`, `text`,
//! `eval`, `quit`); every other verb answers "unknown" until the feature it
//! drives is ported. Unsafe code lives only where the operating system is
//! asked something: the socket's other end (`peer`), the named pipe and the
//! system's random numbers.
//!
//! Ports, in part or whole (PARITY.md has each one's row):
//!
//! - `Search/AgentControl.swift`
//! - `Search/AgentTrust.swift`
//! - `Search/Bench.swift`
//! - `Search/BenchSeams.swift`
//! - `Search/FoldFrames.swift`
//! - `Search/PaceFrames.swift`
//! - `Search/PageHands.swift`
//! - `Search/PerfLog.swift`
//! - `Search/Savannah/SavannahBench.swift`
//! - `Search/ScrollFrames.swift`

pub mod protocol;
pub mod random;
pub mod server;
pub mod verbs;
pub mod world;

#[cfg(unix)]
mod peer;

pub use protocol::{Job, Reply, Request};
pub use server::Server;
pub use verbs::Browser;
pub use world::World;
