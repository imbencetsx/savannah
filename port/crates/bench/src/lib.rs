//! The bench and AgentControl: the same JSON lines Bench.swift speaks, over a Unix socket on Linux and a named pipe on Windows, so the probes drive the port as they are.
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

#![forbid(unsafe_code)]
