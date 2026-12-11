//! The AI add-on: OpenAI-compatible chat completions first, then Anthropic and Gemini behind one Provider trait, OpenRouter sign-in, and the on-device engine with every check AIEngine.swift makes.
//!
//! Ports, in part or whole (PARITY.md has each one's row):
//!
//! - `Engine/`
//! - `Search/AI.swift`
//! - `Search/AIAssist.swift`
//! - `Search/AIClient.swift`
//! - `Search/AIEngine.swift`
//! - `Search/AIPage.swift`
//! - `Search/AISignIn.swift`
//! - `Search/TidyTitles.swift`
//! - `Search/Translate.swift`

#![forbid(unsafe_code)]
