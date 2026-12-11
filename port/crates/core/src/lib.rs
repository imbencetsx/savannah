//! The browser's model, both shells' and the same on each: windows, tabs, spaces, pins and pin folders, tab groups, profiles, the session, sleep, closing and the archive.
//!
//! Ports, in part or whole (PARITY.md has each one's row):
//!
//! - `Search/Archive.swift`
//! - `Search/AtRest.swift`
//! - `Search/BlockedPopups.swift`
//! - `Search/Browser.swift`
//! - `Search/BrowserPinFolders.swift`
//! - `Search/CaptivePortal.swift`
//! - `Search/Closing.swift`
//! - `Search/DNSRetry.swift`
//! - `Search/Design.swift`
//! - `Search/Dialogs.swift`
//! - `Search/EmailTypo.swift`
//! - `Search/Fetching.swift`
//! - `Search/Find.swift`
//! - `Search/Fold.swift`
//! - `Search/HTTPAuthentication.swift`
//! - `Search/Icons.swift`
//! - `Search/InternalPages.swift`
//! - `Search/LinkChooser.swift`
//! - `Search/LiveFolders.swift`
//! - `Search/LoadTurns.swift`
//! - `Search/LocalText.swift`
//! - `Search/ModernKeys.swift`
//! - `Search/MovePicked.swift`
//! - `Search/Omnibox.swift`
//! - `Search/OneWindow.swift`
//! - `Search/OptIn.swift`
//! - `Search/Peek.swift`
//! - `Search/PinDrop.swift`
//! - `Search/PinFolders.swift`
//! - `Search/PinIconHome.swift`
//! - `Search/Pins.swift`
//! - `Search/PopUnders.swift`
//! - `Search/PopupGesture.swift`
//! - `Search/Profiles.swift`
//! - `Search/Savannah/Brand.swift`
//! - `Search/Savannah/ConnectionErrorPage.swift`
//! - `Search/Savannah/ConnectionWarnings.swift`
//! - `Search/Savannah/FloatingAddress.swift`
//! - `Search/Savannah/OasisOmnibox.swift`
//! - `Search/Savannah/ReloadEvery.swift`
//! - `Search/Session.swift`
//! - `Search/SessionCookies.swift`
//! - `Search/Shortcuts.swift`
//! - `Search/Sleep.swift`
//! - `Search/SpaceGradient.swift`
//! - `Search/SpaceRoutes.swift`
//! - `Search/Spaces.swift`
//! - `Search/Split.swift`
//! - `Search/Tab.swift`
//! - `Search/TabGroup.swift`
//! - `Search/TabJumps.swift`
//! - `Search/TabSwitcher.swift`
//! - `Search/Twins.swift`
//! - `Search/UnreadBadge.swift`
//! - `Search/Webmail.swift`
//! - `Search/Windows.swift`

#![forbid(unsafe_code)]

pub mod browser;
pub mod commands;
pub mod session;

pub use browser::{Browser, Row, Shell, Tab, View, WindowId};
pub use commands::{Command, Key};
