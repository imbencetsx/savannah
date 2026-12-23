//! "New lately": the first lines of savannah's changelog, a sentence each.

pub fn newest(log: &str, many: usize) -> Vec<String> {
    let mut items: Vec<String> = vec![];
    let added = log.split_once("### Added").map_or("", |l| l.1);
    for line in added.lines().take_while(|l| !l.starts_with('#')) {
        if let Some(first) = line.strip_prefix("- ") { items.push(first.trim().into()); }
        else if let Some(last) = items.last_mut() { if !line.trim().is_empty() { last.push(' '); last.push_str(line.trim()); } }
    }
    items.iter().filter_map(|i| sentence(i)).take(many).collect()
}

/// An item's first sentence, or what stands before its colon where that's
/// long; none for what's only for whoever builds savannah.
fn sentence(item: &str) -> Option<String> {
    if [".sh", "Ardia", "homepage"].iter().any(|w| item.split(". ").next().is_some_and(|s| s.contains(w))) { return None; }
    let mut s = item.split(". ").next()?.trim_end_matches('.').replace('`', "");
    if let (Some(a), Some(b)) = (s.find(" (Settings"), s.find(')')) { if a < b { s.replace_range(a..=b, ""); } }
    if s.chars().count() > 135 { s = s.split(": ").next()?.into(); }
    (s.chars().count() <= 135).then_some(s)
}

#[cfg(test)]
mod tests {
    #[test]
    fn reads_the_changelog() {
        let log = "## Unreleased\n\n### Added\n\n- The `savannah` command, for a\n  terminal (Settings → About). More.\n\n- `./savannah.sh copy` makes one.\n- Two\n  lines.\n\n### Changed\n\n- Not this.\n";
        assert_eq!(super::newest(log, 6), ["The savannah command, for a terminal", "Two lines"]);
        assert!(super::newest(include_str!("../../CHANGELOG-savannah.md"), 6).len() == 6);
        assert!(super::newest("", 6).is_empty());
    }
}
