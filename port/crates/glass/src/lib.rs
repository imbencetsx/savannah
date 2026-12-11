//! Liquid Glass, as the port draws it: the material savannah puts under
//! its field, its popups, the column's rows and pinned squares, copied as
//! closely as each platform lets rather than swapped for a flat fill.
//!
//! What macOS 26's glass is made of, and so what this crate will hold as
//! numbers and one shader source both shells compile: a blur of what is
//! behind the shape (the page included), a lens that bends it near the rim,
//! a specular edge that catches the light, a tint and a lift in saturation,
//! in two kinds, regular and clear, light and dark. Linux draws it with GSK
//! over the page's own render node; Windows with D3D11 over the page as a
//! DirectComposition visual (FEASIBILITY.md, "Liquid Glass, accurately").
//!
//! Ports, in part or whole (PARITY.md has each one's row):
//!
//! - `Search/Glass.swift`
//! - `Search/LiquidTab.swift`
//! - `Search/Savannah/GlassTune.swift`
//! - `Search/Savannah/SideGlass.swift`
//! - `Search/Savannah/SpaceGlass.swift`
//! - `Search/Savannah/Squircle.swift`
//! - `Search/Savannah/ToastGlass.swift`

#![forbid(unsafe_code)]
