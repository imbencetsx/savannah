//! The bare browser's commands and their keys (Shortcuts.swift's table, the
//! part milestone 2 brings): Ctrl where the Mac has ⌘, with the same
//! letters, and each platform's own keys beside them (README's Keyboard).
//! Both shells read this one table, so a key means the same on each.

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Command {
    Field,
    NewTab,
    CloseTab,
    NewWindow,
    PrivateTab,
    Back,
    Forward,
    Reload,
    ReloadFromOrigin,
    PreviousTab,
    NextTab,
    /// Ctrl+1–8 the tab at that place, Ctrl+9 the last, as on the Mac.
    Tab(u8),
    Quit,
}

/// A key as the shells name it: GTK's key names ("t", "Left", "F5",
/// "Page_Up", "Tab", "bracketleft").
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct Key {
    pub ctrl: bool,
    pub shift: bool,
    pub alt: bool,
    pub name: &'static str,
}

const fn ctrl(name: &'static str) -> Key {
    Key { ctrl: true, shift: false, alt: false, name }
}
const fn ctrl_shift(name: &'static str) -> Key {
    Key { ctrl: true, shift: true, alt: false, name }
}
const fn alt(name: &'static str) -> Key {
    Key { ctrl: false, shift: false, alt: true, name }
}
const fn bare(name: &'static str) -> Key {
    Key { ctrl: false, shift: false, alt: false, name }
}

pub const KEYS: &[(Command, &[Key])] = &[
    (Command::Field, &[ctrl("l"), alt("d"), bare("F6")]),
    (Command::NewTab, &[ctrl("t")]),
    (Command::CloseTab, &[ctrl("w"), ctrl("F4")]),
    (Command::NewWindow, &[ctrl("n")]),
    (Command::PrivateTab, &[ctrl_shift("n")]),
    (Command::Back, &[alt("Left"), ctrl("bracketleft")]),
    (Command::Forward, &[alt("Right"), ctrl("bracketright")]),
    (Command::Reload, &[bare("F5"), ctrl("r")]),
    (Command::ReloadFromOrigin, &[ctrl("F5"), ctrl_shift("r")]),
    (Command::PreviousTab, &[ctrl("Page_Up"), ctrl_shift("Tab")]),
    (Command::NextTab, &[ctrl("Page_Down"), ctrl("Tab")]),
    (Command::Tab(1), &[ctrl("1")]),
    (Command::Tab(2), &[ctrl("2")]),
    (Command::Tab(3), &[ctrl("3")]),
    (Command::Tab(4), &[ctrl("4")]),
    (Command::Tab(5), &[ctrl("5")]),
    (Command::Tab(6), &[ctrl("6")]),
    (Command::Tab(7), &[ctrl("7")]),
    (Command::Tab(8), &[ctrl("8")]),
    (Command::Tab(9), &[ctrl("9")]),
    (Command::Quit, &[ctrl("q")]),
];

/// The command a key pressed means, if any.
pub fn command_for(key: Key) -> Option<Command> {
    let same = |k: &Key| k.ctrl == key.ctrl && k.shift == key.shift && k.alt == key.alt && k.name.eq_ignore_ascii_case(key.name);
    KEYS.iter().find(|(_, keys)| keys.iter().any(same)).map(|(c, _)| *c)
}

/// A key as GTK writes an accelerator: `<Control><Shift>t`.
pub fn accelerator(key: &Key) -> String {
    let mut out = String::new();
    if key.ctrl {
        out.push_str("<Control>");
    }
    if key.shift {
        out.push_str("<Shift>");
    }
    if key.alt {
        out.push_str("<Alt>");
    }
    out.push_str(key.name);
    out
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn no_key_means_two_things() {
        let all: Vec<&Key> = KEYS.iter().flat_map(|(_, k)| k.iter()).collect();
        for (i, a) in all.iter().enumerate() {
            assert!(!all[i + 1..].contains(a), "{a:?} is taken twice");
        }
    }

    #[test]
    fn keys_find_their_commands() {
        assert_eq!(command_for(ctrl("T")), Some(Command::NewTab));
        assert_eq!(command_for(ctrl_shift("n")), Some(Command::PrivateTab));
        assert_eq!(command_for(ctrl("9")), Some(Command::Tab(9)));
        assert_eq!(command_for(bare("t")), None);
        assert_eq!(accelerator(&ctrl_shift("r")), "<Control><Shift>r");
    }
}
