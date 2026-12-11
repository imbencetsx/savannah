//! What was open last time (Session.swift): a list of addresses and their
//! names, and which one you were looking at; nothing else, because
//! everything else is on the page or in the history next door. The shape
//! is the Mac's, so a probe that reads `session.json` reads the same keys.

use std::path::Path;

use serde_json::{Value, json};

#[derive(Clone, Debug, Default, PartialEq)]
pub struct Entry {
    pub url: String,
    pub title: String,
}

/// One window's tabs and the one in front.
#[derive(Clone, Debug, Default, PartialEq)]
pub struct Shape {
    pub tabs: Vec<Entry>,
    pub active: usize,
}

impl Shape {
    pub fn to_json(&self) -> Value {
        let tabs: Vec<Value> = self.tabs.iter().map(|e| json!({ "url": e.url, "title": e.title, "muted": false })).collect();
        json!({ "tabs": tabs, "active": self.active })
    }

    /// A shape from what a file held; what isn't one is nothing, never a
    /// reason not to start.
    pub fn from_json(value: &Value) -> Option<Shape> {
        let tabs = value
            .get("tabs")?
            .as_array()?
            .iter()
            .filter_map(|t| {
                let url = t.get("url")?.as_str()?.to_owned();
                let title = t.get("title").and_then(Value::as_str).unwrap_or("").to_owned();
                Some(Entry { url, title })
            })
            .collect::<Vec<_>>();
        let active = value.get("active").and_then(Value::as_u64).unwrap_or(0) as usize;
        Some(Shape { active: active.min(tabs.len().saturating_sub(1)), tabs })
    }
}

/// The first window's tabs in `session.json`, as on the Mac; the port's
/// other windows in `session-windows.json`, a list of the same shapes.
pub fn write(dir: &Path, windows: &[Shape]) -> std::io::Result<()> {
    std::fs::create_dir_all(dir)?;
    let first = windows.first().cloned().unwrap_or_default();
    replace(&dir.join("session.json"), &first.to_json())?;
    let rest: Vec<Value> = windows.iter().skip(1).map(Shape::to_json).collect();
    replace(&dir.join("session-windows.json"), &Value::Array(rest))
}

pub fn read(dir: &Path) -> Vec<Shape> {
    let load = |name: &str| std::fs::read(dir.join(name)).ok().and_then(|b| serde_json::from_slice::<Value>(&b).ok());
    let mut windows: Vec<Shape> = load("session.json").and_then(|v| Shape::from_json(&v)).into_iter().collect();
    if let Some(Value::Array(rest)) = load("session-windows.json") {
        windows.extend(rest.iter().filter_map(Shape::from_json).filter(|s| !s.tabs.is_empty()));
    }
    windows.retain(|s| !s.tabs.is_empty());
    windows
}

/// Written whole beside the old one and moved over it, so a quit halfway
/// through leaves the last session, never half of this one.
fn replace(file: &Path, value: &Value) -> std::io::Result<()> {
    let part = file.with_extension("json.part");
    std::fs::write(&part, serde_json::to_vec(value)?)?;
    std::fs::rename(part, file)
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn a_session_comes_back_as_it_went() {
        let dir = std::env::temp_dir().join(format!("savannah-session-{}", std::process::id()));
        let a = Shape { tabs: vec![Entry { url: "https://a/".into(), title: "A".into() }, Entry { url: "https://b/".into(), title: "".into() }], active: 1 };
        let b = Shape { tabs: vec![Entry { url: "https://c/".into(), title: "C".into() }], active: 0 };
        write(&dir, &[a.clone(), b.clone()]).unwrap();
        assert_eq!(read(&dir), vec![a, b]);
        std::fs::write(dir.join("session.json"), b"{not json").unwrap();
        assert_eq!(read(&dir).len(), 1, "a broken file is no session, not a failure");
        let _ = std::fs::remove_dir_all(dir);
    }

    #[test]
    fn the_shape_is_the_macs() {
        let v = Shape { tabs: vec![Entry { url: "u".into(), title: "t".into() }], active: 0 }.to_json();
        assert_eq!(v, json!({"tabs": [{"url": "u", "title": "t", "muted": false}], "active": 0}));
        assert_eq!(Shape::from_json(&json!({"tabs": [], "active": 4})).unwrap().active, 0);
    }
}
