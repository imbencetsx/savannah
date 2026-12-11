//! The address field's thinking: what typed words mean (an address, a search, a keyword, a command), fuzzy matching, site search, the engine's suggestions and clean links.
//!
//! Ports, in part or whole (PARITY.md has each one's row):
//!
//! - `Search/Address.swift`
//! - `Search/AddressCommands.swift`
//! - `Search/CleanLink.swift`
//! - `Search/Engine.swift`
//! - `Search/EngineSuggest.swift`
//! - `Search/Fuzzy.swift`
//! - `Search/GoToSelection.swift`
//! - `Search/Keyword.swift`
//! - `Search/Registrable.swift`
//! - `Search/Savannah/Copying.swift`
//! - `Search/SiteSearch.swift`
//! - `Search/TabOffers.swift`

#![forbid(unsafe_code)]

pub mod typed;
