//! Where this run keeps everything, and whether it is a test run: Store.swift's
//! `testing` and its folder, as the bench and the probes need them. A test
//! world is named by `SEARCH_PROBE` and kept apart from yours, in a folder
//! of its own that a probe wipes by removing it.

use std::path::{Path, PathBuf};

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct World {
    /// The test world's name, `None` for yours.
    pub name: Option<String>,
    /// Everything this run keeps: settings, pages' data, caches, the bench.
    pub dir: PathBuf,
}

impl World {
    /// The world this process was started in.
    pub fn current() -> World {
        let name = std::env::var("SEARCH_PROBE").ok().filter(|n| !n.is_empty());
        World::named(name, &base())
    }

    /// The world `name` (yours for `None`) under `base`. A name that could
    /// leave the folder is not a name.
    pub fn named(name: Option<String>, base: &Path) -> World {
        let name = name.map(|n| n.chars().map(|c| if c == '/' || c == '\\' || c.is_control() { '-' } else { c }).collect::<String>());
        let folder = match &name {
            Some(n) => format!("savannah ({n})"),
            None => "savannah".to_string(),
        };
        World { dir: base.join(folder), name }
    }

    pub fn testing(&self) -> bool {
        self.name.is_some()
    }

    pub fn file(&self, name: &str) -> PathBuf {
        self.dir.join(name)
    }

    /// Where the bench listens: a socket in the folder, or on Windows a
    /// named pipe, which lives in no folder, named for the world or user.
    pub fn bench_address(&self) -> PathBuf {
        if cfg!(windows) {
            let who = match &self.name {
                Some(n) => n.clone(),
                None => std::env::var("USERNAME").unwrap_or_default(),
            };
            let who: String = who.chars().map(|c| if c.is_ascii_alphanumeric() || c == '-' || c == '_' { c } else { '-' }).collect();
            PathBuf::from(format!(r"\\.\pipe\savannah-bench-{who}"))
        } else {
            self.file("bench.sock")
        }
    }
}

/// The folder each platform keeps an app's own data in.
fn base() -> PathBuf {
    let var = |k: &str| std::env::var_os(k).filter(|v| !v.is_empty()).map(PathBuf::from);
    let home = var("HOME").unwrap_or_else(|| PathBuf::from("."));
    if cfg!(windows) {
        var("LOCALAPPDATA").unwrap_or_else(|| home.join("AppData").join("Local"))
    } else if cfg!(target_os = "macos") {
        home.join("Library").join("Application Support")
    } else {
        var("XDG_DATA_HOME").unwrap_or_else(|| home.join(".local").join("share"))
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn a_test_world_is_a_folder_of_its_own() {
        let mine = World::named(None, Path::new("/data"));
        let test = World::named(Some("tabs-1a2b3c4d".into()), Path::new("/data"));
        assert!(!mine.testing() && test.testing());
        assert_eq!(mine.dir, Path::new("/data/savannah"));
        assert_eq!(test.dir, Path::new("/data/savannah (tabs-1a2b3c4d)"));
        assert_eq!(World::named(Some("../x".into()), Path::new("/d")).dir, Path::new("/d/savannah (..-x)"));
    }
}
