//! The windows, their tabs and what each tab is showing: Browser.swift,
//! Browsers.swift and Tab.swift, the part a bare browser needs. A window
//! keeps its tabs when it closes, as the Mac's does, so a window that comes
//! back comes back whole. A tab is a page only once it is looked at: one
//! brought back from last time, or a new one with nothing typed in it yet,
//! holds no page until then (Tab.built). The shell owns the widgets; this
//! owns what they mean, so both shells behave and answer the bench alike.

use std::cell::RefCell;
use std::path::PathBuf;
use std::rc::{Rc, Weak};

use savannah_address::typed::url_from;
use savannah_bench::{Request, random};
use savannah_engine::{
    Answer, Ask, DataStore, DialogAnswer, Engine, LoadError, LoadStage, Navigate, PageEvent, PageHost, PageId, Policy, Script, World,
};
use serde_json::{Map, Value, json};

use crate::commands::Command;
use crate::session::{self, Entry, Shape};

pub type WindowId = u64;

/// One row of the column.
#[derive(Clone, Debug, PartialEq)]
pub struct Row {
    pub id: String,
    pub title: String,
    pub url: String,
    pub active: bool,
    pub loading: bool,
    pub private: bool,
    pub bench: bool,
}

/// What a window shows, handed to the shell to draw.
#[derive(Debug)]
pub struct View<'a, P> {
    pub open: bool,
    pub rows: Vec<Row>,
    /// The tab in front's page; none for a tab with nothing in it yet.
    pub page: Option<&'a P>,
    pub address: String,
    pub title: String,
    pub can_back: bool,
    pub can_forward: bool,
    pub loading: bool,
    pub private: bool,
}

/// What the browser needs of the windows it is drawn in.
pub trait Shell<P> {
    /// A tab's page is made: it goes in `window`, out of sight until shown.
    fn placed(&self, window: WindowId, page: &P);
    fn removed(&self, page: &P);
    /// Draw `window` as `view` says, making it the first time.
    fn redraw(&self, window: WindowId, view: &View<P>);
    /// The field, for typing an address into.
    fn focus_field(&self, window: WindowId);
    /// `then`, on this thread, `seconds` from now; never before returning.
    fn later(&self, seconds: f64, then: Box<dyn FnOnce()>);
    fn quit(&self);
}

#[derive(Debug)]
pub struct Tab<P> {
    /// A UUID, as Tab.id's `uuidString`; the bench names a tab by its start.
    pub id: String,
    pub window: WindowId,
    pub page: Option<P>,
    /// Where it is, once it has been somewhere.
    pub address: Option<String>,
    pub title: String,
    pub loading: bool,
    /// What went wrong, said over the page instead of it.
    pub failure: Option<String>,
    pub can_back: bool,
    pub can_forward: bool,
    pub bench: bool,
    pub private: bool,
    /// Where its page goes once it is made.
    wanted: Option<String>,
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct Window {
    pub id: WindowId,
    pub open: bool,
    pub active: Option<String>,
}

pub struct Browser<E: Engine> {
    engine: E,
    shell: Rc<dyn Shell<E::Page>>,
    tabs: Vec<Tab<E::Page>>,
    windows: Vec<Window>,
    front: WindowId,
    next_window: WindowId,
    testing: bool,
    /// Where the session is kept; none keeps nothing.
    dir: Option<PathBuf>,
    saving: bool,
    me: Weak<RefCell<Browser<E>>>,
}

impl<E: Engine> std::fmt::Debug for Browser<E> {
    fn fmt(&self, f: &mut std::fmt::Formatter<'_>) -> std::fmt::Result {
        f.debug_struct("Browser").field("engine", &self.engine.name()).field("tabs", &self.tabs.len()).finish()
    }
}

/// A random UUID, version 4, written as Foundation writes one.
fn uuid() -> String {
    let hex = random::hex(16).unwrap_or_else(|_| format!("{:032x}", std::time::UNIX_EPOCH.elapsed().unwrap_or_default().as_nanos()));
    let mut b: Vec<char> = hex.to_uppercase().chars().collect();
    b[12] = '4';
    b[16] = ['8', '9', 'A', 'B'][usize::from_str_radix(&b[16].to_string(), 16).unwrap_or(0) & 3];
    let s: String = b.into_iter().collect();
    format!("{}-{}-{}-{}-{}", &s[..8], &s[8..12], &s[12..16], &s[16..20], &s[20..])
}

fn short(id: &str) -> String {
    id[..8].to_lowercase()
}

/// A failed load as the Mac's page says it, from NSURLError's words; a
/// load stopped for another is no failure.
fn said(error: &LoadError) -> Option<String> {
    Some(match error {
        LoadError::Cancelled => return None,
        LoadError::NameNotResolved => "A server with the specified hostname could not be found.".into(),
        LoadError::CannotConnect => "Could not connect to the server.".into(),
        LoadError::TimedOut => "The request timed out.".into(),
        LoadError::Certificate => "The certificate for this server is invalid.".into(),
        LoadError::Blocked => "The page was blocked.".into(),
        LoadError::Other(text) => text.clone(),
    })
}

impl<E: Engine + 'static> Browser<E> {
    pub fn new(engine: E, shell: Rc<dyn Shell<E::Page>>, testing: bool, dir: Option<PathBuf>) -> Rc<RefCell<Self>> {
        Rc::new_cyclic(|me| {
            RefCell::new(Browser {
                engine,
                shell,
                tabs: Vec::new(),
                windows: Vec::new(),
                front: 0,
                next_window: 1,
                testing,
                dir,
                saving: false,
                me: me.clone(),
            })
        })
    }

    /// Last time's windows, each tab waiting to be looked at but the one in
    /// front; then `url`, if one was given, in a tab of its own in front.
    pub fn start(&mut self, url: Option<&str>) {
        let shapes = self.dir.as_deref().map(session::read).unwrap_or_default();
        for shape in &shapes {
            let w = self.add_window();
            for entry in &shape.tabs {
                let id = uuid();
                self.tabs.push(Tab {
                    id,
                    window: w,
                    page: None,
                    address: Some(entry.url.clone()),
                    title: entry.title.clone(),
                    loading: false,
                    failure: None,
                    can_back: false,
                    can_forward: false,
                    bench: false,
                    private: false,
                    wanted: Some(entry.url.clone()),
                });
            }
            let ids = self.ids_in(w);
            if let Some(active) = ids.get(shape.active).or(ids.first()).cloned() {
                self.select(&active);
            }
        }
        match (url, shapes.is_empty()) {
            (Some(url), true) => {
                let w = self.add_window();
                self.open(w, url, true, false, false);
            }
            (Some(url), false) => {
                self.open(self.front, url, true, false, false);
            }
            (None, true) => {
                self.new_window();
            }
            (None, false) => {}
        }
    }

    pub fn tabs(&self) -> &[Tab<E::Page>] {
        &self.tabs
    }

    pub fn windows_list(&self) -> &[Window] {
        &self.windows
    }

    pub fn front(&self) -> WindowId {
        self.front
    }

    pub fn open_windows(&self) -> usize {
        self.windows.iter().filter(|w| w.open).count()
    }

    fn add_window(&mut self) -> WindowId {
        let id = self.next_window;
        self.next_window += 1;
        self.windows.push(Window { id, open: true, active: None });
        self.front = id;
        id
    }

    /// A window with a new tab in it, in front, waiting for an address.
    pub fn new_window(&mut self) -> WindowId {
        let w = self.add_window();
        self.new_tab(w);
        w
    }

    /// Closed, not gone: its tabs stay for when it comes back.
    pub fn close_window(&mut self, w: WindowId) {
        if let Some(window) = self.windows.iter_mut().find(|x| x.id == w) {
            window.open = false;
        }
        if self.front == w
            && let Some(other) = self.windows.iter().rev().find(|x| x.open)
        {
            self.front = other.id;
        }
        self.redraw(w);
        self.touch();
    }

    pub fn set_front(&mut self, w: WindowId) {
        if self.windows.iter().any(|x| x.id == w) {
            self.front = w;
        }
    }

    /// A window brought back, as it was.
    fn reopen(&mut self, w: WindowId) {
        if let Some(window) = self.windows.iter_mut().find(|x| x.id == w)
            && !window.open
        {
            window.open = true;
            self.redraw(w);
        }
    }

    fn ids_in(&self, w: WindowId) -> Vec<String> {
        self.tabs.iter().filter(|t| t.window == w).map(|t| t.id.clone()).collect()
    }

    fn tab(&self, id: &str) -> Option<&Tab<E::Page>> {
        self.tabs.iter().find(|t| t.id == id)
    }

    fn tab_mut(&mut self, id: &str) -> Option<&mut Tab<E::Page>> {
        self.tabs.iter_mut().find(|t| t.id == id)
    }

    fn push_tab(&mut self, w: WindowId, private: bool, bench: bool, wanted: Option<String>) -> String {
        let id = uuid();
        self.tabs.push(Tab {
            id: id.clone(),
            window: w,
            page: None,
            address: None,
            title: String::new(),
            loading: false,
            failure: None,
            can_back: false,
            can_forward: false,
            bench,
            private,
            wanted,
        });
        id
    }

    /// A new tab with nothing in it, in front, the field up.
    pub fn new_tab(&mut self, w: WindowId) -> String {
        self.reopen(w);
        let id = self.push_tab(w, false, false, None);
        self.select(&id);
        self.shell.focus_field(w);
        id
    }

    /// A private tab in the front window, in front: with `url` there, or
    /// with nothing in it yet (⇧⌘N). Its cookies are kept in memory only.
    pub fn open_private(&mut self, url: Option<&str>) -> String {
        let w = self.front;
        self.reopen(w);
        // A window holding only an empty tab opens on the private tab
        // alone: the empty one was only waiting for an address.
        let lone: Vec<String> = self.ids_in(w);
        let lone_blank = match lone.as_slice() {
            [only] => self.tab(only).filter(|t| !t.private && t.page.is_none() && t.address.is_none() && t.wanted.is_none()).map(|t| t.id.clone()),
            _ => None,
        };
        let id = self.push_tab(w, true, false, url.map(str::to_owned));
        if let Some(blank) = lone_blank {
            self.tabs.retain(|t| t.id != blank);
        }
        self.select(&id);
        if url.is_none() {
            self.shell.focus_field(w);
        }
        id
    }

    /// A tab at `url` in window `w`.
    pub fn open(&mut self, w: WindowId, url: &str, foreground: bool, private: bool, bench: bool) -> String {
        let id = self.push_tab(w, private, bench, Some(url.to_owned()));
        if foreground {
            self.select(&id);
        } else {
            // Out of sight, but loading: a tab opened behind is wanted soon.
            self.build(&id);
            self.redraw(w);
        }
        self.touch();
        id
    }

    /// Makes the tab's page, loading what it was waiting to load.
    fn build(&mut self, id: &str) {
        let Some(at) = self.tabs.iter().position(|t| t.id == id) else { return };
        if self.tabs[at].page.is_some() {
            return;
        }
        // A private tab's data is kept in memory, shared by the private
        // tabs and gone with them.
        let store = if self.tabs[at].private { DataStore::Private(1) } else { DataStore::Profile("Personal".into()) };
        let host: Rc<dyn PageHost> = Rc::new(Host { browser: self.me.clone(), shell: self.shell.clone() });
        let page = self.engine.open(&store, host);
        self.shell.placed(self.tabs[at].window, &page);
        let tab = &mut self.tabs[at];
        tab.page = Some(page);
        if let (Some(url), Some(page)) = (tab.wanted.take(), &tab.page) {
            tab.loading = true;
            page.load(&url);
        }
    }

    pub fn select(&mut self, id: &str) {
        let Some((w, waiting)) = self.tab(id).map(|t| (t.window, t.wanted.is_some())) else { return };
        // A tab with nothing in it yet stays without a page until it has
        // somewhere to go.
        if waiting {
            self.build(id);
        }
        if let Some(window) = self.windows.iter_mut().find(|x| x.id == w) {
            window.active = Some(id.to_owned());
        }
        self.redraw(w);
        self.touch();
    }

    /// The tab goes; the one after it comes to the front, or the one
    /// before; a window never stands empty, it gets a new tab.
    pub fn close_tab(&mut self, id: &str) {
        let Some(at) = self.tabs.iter().position(|t| t.id == id) else { return };
        let w = self.tabs[at].window;
        let order = self.ids_in(w);
        let place = order.iter().position(|x| x == id).unwrap_or(0);
        let tab = self.tabs.remove(at);
        if let Some(page) = &tab.page {
            self.shell.removed(page);
        }
        let was_active = self.windows.iter().any(|x| x.id == w && x.active.as_deref() == Some(id));
        if was_active {
            let rest = self.ids_in(w);
            match rest.get(place).or(rest.last()).cloned() {
                Some(next) => self.select(&next),
                None => {
                    if let Some(window) = self.windows.iter_mut().find(|x| x.id == w) {
                        window.active = None;
                    }
                    self.new_tab(w);
                }
            }
        } else {
            self.redraw(w);
        }
        self.touch();
    }

    fn active_in(&self, w: WindowId) -> Option<String> {
        self.windows.iter().find(|x| x.id == w).and_then(|x| x.active.clone())
    }

    /// What was typed in window `w`'s field: a place, gone to in the tab in
    /// front. Anything else is said to be nothing, as Address.swift says.
    pub fn enter(&mut self, w: WindowId, typed: &str) -> bool {
        let Some(url) = url_from(typed) else { return false };
        match self.active_in(w) {
            Some(id) => self.go_to(&id, &url),
            None => {
                self.open(w, &url, true, false, false);
            }
        }
        true
    }

    fn go_to(&mut self, id: &str, url: &str) {
        let Some(tab) = self.tab_mut(id) else { return };
        match &tab.page {
            Some(page) => page.load(url),
            None => tab.wanted = Some(url.to_owned()),
        }
        self.build(id);
        let w = self.tab(id).map(|t| t.window).unwrap_or(self.front);
        self.redraw(w);
        self.touch();
    }

    /// A command from a key or a button, in window `w`.
    pub fn command(&mut self, w: WindowId, command: Command) {
        self.set_front(w);
        let active = self.active_in(w);
        let page = active.as_deref().and_then(|id| self.tab(id)).and_then(|t| t.page.as_ref());
        match command {
            Command::Field => self.shell.focus_field(w),
            Command::NewTab => {
                self.new_tab(w);
            }
            Command::CloseTab => {
                if let Some(id) = active {
                    self.close_tab(&id);
                }
            }
            Command::NewWindow => {
                self.new_window();
            }
            Command::PrivateTab => {
                self.open_private(None);
            }
            Command::Back => page.into_iter().for_each(|p| p.back()),
            Command::Forward => page.into_iter().for_each(|p| p.forward()),
            Command::Reload => page.into_iter().for_each(|p| p.reload(false)),
            Command::ReloadFromOrigin => page.into_iter().for_each(|p| p.reload(true)),
            Command::PreviousTab | Command::NextTab | Command::Tab(_) => {
                let ids = self.ids_in(w);
                let here = active.and_then(|a| ids.iter().position(|x| *x == a)).unwrap_or(0);
                let to = match command {
                    Command::PreviousTab => (here + ids.len().saturating_sub(1)) % ids.len().max(1),
                    Command::NextTab => (here + 1) % ids.len().max(1),
                    Command::Tab(9) => ids.len().saturating_sub(1),
                    Command::Tab(n) => usize::from(n) - 1,
                    _ => here,
                };
                if let Some(id) = ids.get(to).cloned() {
                    self.select(&id);
                }
            }
            Command::Quit => self.quit_app(),
        }
    }

    /// Saves, then ends the app.
    pub fn quit_app(&mut self) {
        self.save();
        self.shell.quit();
    }

    /// The session as it is now; written a second after the last change,
    /// and at quit.
    pub fn save(&self) {
        let Some(dir) = &self.dir else { return };
        let shapes: Vec<Shape> = self
            .windows
            .iter()
            .map(|w| {
                // Neither the bench's tabs nor private ones are kept.
                let kept: Vec<&Tab<E::Page>> =
                    self.tabs.iter().filter(|t| t.window == w.id && !t.bench && !t.private && t.address.is_some()).collect();
                let active = kept.iter().position(|t| w.active.as_deref() == Some(t.id.as_str())).unwrap_or(0);
                let tabs = kept
                    .iter()
                    .map(|t| Entry { url: t.address.clone().unwrap_or_default(), title: t.title.clone() })
                    .collect();
                Shape { tabs, active }
            })
            .filter(|s| !s.tabs.is_empty())
            .collect();
        if let Err(error) = session::write(dir, &shapes) {
            eprintln!("session: {error}");
        }
    }

    fn touch(&mut self) {
        if self.saving || self.dir.is_none() {
            return;
        }
        self.saving = true;
        let me = self.me.clone();
        self.shell.later(
            1.0,
            Box::new(move || {
                if let Some(b) = me.upgrade()
                    && let Ok(mut b) = b.try_borrow_mut()
                {
                    b.saving = false;
                    b.save();
                }
            }),
        );
    }

    fn redraw(&self, w: WindowId) {
        let Some(window) = self.windows.iter().find(|x| x.id == w) else { return };
        let active = window.active.as_deref().and_then(|id| self.tab(id));
        let rows = self
            .tabs
            .iter()
            .filter(|t| t.window == w)
            .map(|t| Row {
                id: t.id.clone(),
                title: t.title.clone(),
                url: t.address.clone().unwrap_or_default(),
                active: window.active.as_deref() == Some(t.id.as_str()),
                loading: t.loading,
                private: t.private,
                bench: t.bench,
            })
            .collect();
        let view = View {
            open: window.open,
            rows,
            page: active.and_then(|t| t.page.as_ref()),
            address: active.and_then(|t| t.address.clone()).unwrap_or_default(),
            title: active.map(|t| t.title.clone()).unwrap_or_default(),
            can_back: active.is_some_and(|t| t.can_back),
            can_forward: active.is_some_and(|t| t.can_forward),
            loading: active.is_some_and(|t| t.loading),
            private: active.is_some_and(|t| t.private),
        };
        self.shell.redraw(w, &view);
    }

    fn event(&mut self, page: PageId, event: PageEvent) {
        let Some(at) = self.tabs.iter().position(|t| t.page.as_ref().is_some_and(|p| p.id() == page)) else { return };
        let tab = &mut self.tabs[at];
        match event {
            PageEvent::Url(url) => tab.address = Some(url),
            PageEvent::Title(title) => tab.title = title,
            PageEvent::History { back, forward } => {
                tab.can_back = back;
                tab.can_forward = forward;
            }
            PageEvent::Load(LoadStage::Started) => {
                tab.loading = true;
                tab.failure = None;
            }
            PageEvent::Load(LoadStage::Finished) => tab.loading = false,
            PageEvent::Failed { error, .. } => {
                if let Some(failure) = said(&error) {
                    tab.failure = Some(failure);
                    tab.loading = false;
                }
            }
            PageEvent::ProcessGone { .. } => {
                tab.loading = false;
                tab.failure = Some("The web page stopped.".into());
            }
            PageEvent::CloseRequested => {
                // window.close() closes only what a page opened; for now
                // that is the bench's tabs.
                if tab.bench {
                    let id = tab.id.clone();
                    self.close_tab(&id);
                }
                return;
            }
            _ => return,
        }
        let (w, saves) = (tab.window, !tab.bench && !tab.private);
        self.redraw(w);
        if saves {
            self.touch();
        }
    }

    fn describe_tab(&self, t: &Tab<E::Page>) -> Map<String, Value> {
        let active = self.active_in(t.window).as_deref() == Some(t.id.as_str());
        // Only what the port knows of a tab; the Mac's other keys come
        // with the features they describe.
        let about = json!({
            "id": short(&t.id),
            "url": t.address.clone().unwrap_or_default(),
            // No internal pages, names or groups yet: none of them is set.
            "internal": "",
            "name": "",
            "group": "",
            "title": t.title,
            "loading": t.loading,
            "failure": t.failure.clone().unwrap_or_default(),
            "view": t.page.as_ref().and_then(|p| p.url()).unwrap_or_default(),
            "bench": t.bench,
            "active": active,
            "shy": t.private,
            "blank": t.address.is_none() && t.wanted.is_none(),
            "built": t.page.is_some(),
            "inWindow": t.page.is_some(),
            "canBack": t.can_back,
            "canForward": t.can_forward,
        });
        about.as_object().cloned().unwrap_or_default()
    }
}

/// How a page reaches the browser that holds it. A page may speak while
/// the browser is busy with something that made it speak (a load can say
/// where it is at once); then what it said waits a turn.
struct Host<E: Engine> {
    browser: Weak<RefCell<Browser<E>>>,
    shell: Rc<dyn Shell<E::Page>>,
}

impl<E: Engine + 'static> PageHost for Host<E> {
    fn event(&self, page: PageId, event: PageEvent) {
        let Some(browser) = self.browser.upgrade() else { return };
        match browser.try_borrow_mut() {
            Ok(mut b) => b.event(page, event),
            Err(_) => {
                let later = self.browser.clone();
                self.shell.later(
                    0.0,
                    Box::new(move || {
                        if let Some(b) = later.upgrade() {
                            b.borrow_mut().event(page, event);
                        }
                    }),
                );
            }
        }
    }

    /// Until the features that answer them are ported, every question has
    /// the answer that asks nothing of you: pages go where they go, nothing
    /// is granted, a dialog is dismissed.
    fn ask(&self, _page: PageId, ask: Ask) {
        match ask {
            Ask::Navigate(_, answer) => answer.give(Policy::Allow),
            Ask::NewWindow(_, answer) => answer.give(None),
            Ask::Permission { answer, .. } | Ask::Certificate { answer, .. } => answer.give(false),
            Ask::Dialog(_, answer) => answer.give(DialogAnswer::Cancel),
            Ask::Auth(_, answer) => answer.give(None),
            Ask::Download { answer, .. } => answer.give(None),
        }
    }
}

impl<E: Engine + 'static> savannah_bench::Browser for Browser<E> {
    fn testing(&self) -> bool {
        self.testing
    }
    fn tab_ids(&self) -> Vec<String> {
        self.ids_in(self.front)
    }
    fn describe(&self, id: &str) -> Map<String, Value> {
        self.tab(id).map(|t| self.describe_tab(t)).unwrap_or_default()
    }
    fn bench_tab(&self, id: &str) -> bool {
        self.tab(id).is_some_and(|t| t.bench)
    }
    fn private_tab(&self, id: &str) -> bool {
        self.tab(id).is_some_and(|t| t.private)
    }
    fn settled(&self, id: &str) -> bool {
        self.tab(id).is_some_and(|t| !t.loading && t.address.is_some())
    }
    fn failure(&self, id: &str) -> Option<String> {
        self.tab(id).and_then(|t| t.failure.clone())
    }
    fn open(&mut self, url: &str, private: bool, _room: bool) -> String {
        Browser::open(self, self.front, url, false, private, true)
    }
    fn go(&mut self, id: &str, url: &str) {
        self.go_to(id, url);
    }
    fn close(&mut self, id: &str) {
        self.close_tab(id);
    }
    fn house(&mut self, id: &str) {
        self.build(id);
    }
    fn evaluate(&self, id: &str, js: &str, own_world: bool, done: Box<dyn FnOnce(Result<Value, String>)>) {
        let Some(page) = self.tab(id).and_then(|t| t.page.as_ref()) else { return done(Err("the tab has no page".into())) };
        let world = if own_world { World::Own } else { World::Page };
        page.evaluate(
            js,
            world,
            Answer::new(move |result: Result<String, String>| {
                done(result.map(|json| serde_json::from_str(&json).unwrap_or(Value::String(json))))
            }),
        );
    }
    fn later(&self, seconds: f64, then: Box<dyn FnOnce()>) {
        self.shell.later(seconds, then);
    }
    fn quit(&self) {
        self.save();
        self.shell.quit();
    }
    fn windows(&self) -> Vec<Map<String, Value>> {
        self.windows
            .iter()
            .enumerate()
            .map(|(i, w)| {
                let tabs: Vec<&Tab<E::Page>> = self.tabs.iter().filter(|t| t.window == w.id).collect();
                let about = json!({
                    "n": i + 1,
                    "front": w.id == self.front,
                    // A test run's windows are never put on a screen, as a
                    // hidden probe's aren't on the Mac.
                    "shown": w.open && !self.testing,
                    "open": w.open,
                    "tabs": tabs.iter().map(|t| t.address.clone().unwrap_or_default()).collect::<Vec<_>>(),
                    "ids": tabs.iter().map(|t| short(&t.id)).collect::<Vec<_>>(),
                });
                about.as_object().cloned().unwrap_or_default()
            })
            .collect()
    }
    fn window_action(&mut self, action: &str, n: Option<usize>) -> Result<(), String> {
        let window = |b: &Self| {
            n.and_then(|n| n.checked_sub(1)).and_then(|i| b.windows.get(i)).map(|w| w.id).ok_or_else(|| {
                format!("no window {}", n.map_or(0, |n| n as i64))
            })
        };
        match action {
            "new" => {
                self.new_window();
            }
            "close" => {
                let w = window(self)?;
                self.close_window(w);
            }
            "front" => {
                let w = window(self)?;
                self.set_front(w);
            }
            "reopen" => {
                if let Some(w) = self.windows.iter().rev().find(|w| !w.open).map(|w| w.id) {
                    self.reopen(w);
                    self.front = w;
                }
            }
            _ => {}
        }
        Ok(())
    }
    fn state(&self) -> Map<String, Value> {
        let tabs: Vec<Value> = self.tabs.iter().filter(|t| t.window == self.front).map(|t| Value::Object(self.describe_tab(t))).collect();
        let active = self.active_in(self.front).map_or(Value::Null, |id| Value::String(short(&id)));
        // Split View and pins aren't ported: there are none of either.
        let about = json!({ "tabs": tabs, "activeID": active, "splits": [], "pins": [] });
        about.as_object().cloned().unwrap_or_default()
    }
    fn split(&mut self, action: &str, request: &Request) -> Result<Map<String, Value>, String> {
        let text = |k: &str| request.get(k).and_then(Value::as_str).map(str::to_owned);
        let named = |b: &Self, k: &str| {
            let wanted = text(k)?.to_lowercase();
            b.tabs.iter().find(|t| !wanted.is_empty() && t.id.to_lowercase().starts_with(&wanted)).map(|t| t.id.clone())
        };
        let result = |id: &str| json!({ "resultID": short(id) }).as_object().cloned().unwrap_or_default();
        match action {
            "state" => Ok(Map::new()),
            "open" => {
                let url = text("url").filter(|u| !u.is_empty()).ok_or("split open needs a URL")?;
                let foreground = request.get("foreground").and_then(Value::as_bool).unwrap_or(true);
                let id = Browser::open(self, self.front, &url, foreground, false, false);
                Ok(result(&id))
            }
            "newTab" => {
                let id = self.new_tab(self.front);
                Ok(result(&id))
            }
            "private" => {
                self.open_private(text("url").as_deref());
                Ok(Map::new())
            }
            "select" => {
                let id = named(self, "id").ok_or("split select needs id")?;
                self.select(&id);
                Ok(Map::new())
            }
            "close" => {
                let id = named(self, "id").ok_or("split close needs id")?;
                self.close_tab(&id);
                Ok(Map::new())
            }
            "save" => {
                self.save();
                Ok(Map::new())
            }
            _ => Err("unknown".into()),
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::cell::Cell;

    struct Page {
        id: PageId,
        host: Rc<dyn PageHost>,
        loaded: RefCell<Vec<String>>,
    }

    impl Navigate for Page {
        fn id(&self) -> PageId {
            self.id
        }
        fn load(&self, url: &str) {
            self.loaded.borrow_mut().push(url.into());
            // Said at once, as a load can: the browser is busy opening.
            self.host.event(self.id, PageEvent::Url(url.into()));
        }
        fn load_html(&self, _: &str, _: &str) {}
        fn reload(&self, _: bool) {}
        fn stop(&self) {}
        fn back(&self) {}
        fn forward(&self) {}
        fn url(&self) -> Option<String> {
            self.loaded.borrow().last().cloned()
        }
        fn title(&self) -> Option<String> {
            None
        }
    }

    impl Script for Page {
        fn evaluate(&self, js: &str, _: World, done: Answer<Result<String, String>>) {
            done.give(Ok(if js == "2+2" { "4".into() } else { "{\"a\":[1]}".into() }));
        }
    }

    #[derive(Default)]
    struct Fake {
        next: u64,
    }

    impl Engine for Fake {
        type Page = Page;
        fn open(&mut self, _: &DataStore, host: Rc<dyn PageHost>) -> Page {
            self.next += 1;
            Page { id: PageId(self.next), host, loaded: RefCell::default() }
        }
        fn clear(&mut self, _: &DataStore, _: Option<u64>) {}
        fn name(&self) -> &'static str {
            "fake"
        }
    }

    type Soon = RefCell<Vec<Box<dyn FnOnce()>>>;

    #[derive(Default)]
    struct Screen {
        soon: Soon,
        pages: Cell<usize>,
        drawn: RefCell<Vec<(WindowId, bool, usize)>>,
        field: Cell<usize>,
    }

    impl Shell<Page> for Screen {
        fn placed(&self, _: WindowId, _: &Page) {
            self.pages.set(self.pages.get() + 1);
        }
        fn removed(&self, _: &Page) {
            self.pages.set(self.pages.get() - 1);
        }
        fn redraw(&self, w: WindowId, view: &View<Page>) {
            self.drawn.borrow_mut().push((w, view.open, view.rows.len()));
        }
        fn focus_field(&self, _: WindowId) {
            self.field.set(self.field.get() + 1);
        }
        fn later(&self, _: f64, then: Box<dyn FnOnce()>) {
            self.soon.borrow_mut().push(then);
        }
        fn quit(&self) {}
    }

    fn pump(s: &Screen) {
        loop {
            let next: Vec<_> = s.soon.borrow_mut().drain(..).collect();
            if next.is_empty() {
                break;
            }
            next.into_iter().for_each(|f| f());
        }
    }

    fn browser(dir: Option<PathBuf>) -> (Rc<RefCell<Browser<Fake>>>, Rc<Screen>) {
        let screen = Rc::new(Screen::default());
        (Browser::new(Fake::default(), screen.clone(), true, dir), screen)
    }

    fn ask(b: &Rc<RefCell<Browser<Fake>>>, s: &Screen, request: Value) -> Value {
        let (to, from) = std::sync::mpsc::channel();
        let job = savannah_bench::Job { request: request.as_object().cloned().unwrap(), reply: savannah_bench::Reply::new(to) };
        savannah_bench::verbs::dispatch(b, job);
        pump(s);
        from.try_recv().unwrap()
    }

    #[test]
    fn a_new_window_waits_for_an_address() {
        let (b, s) = browser(None);
        b.borrow_mut().start(None);
        let st = ask(&b, &s, json!({"do": "split"}));
        assert_eq!(st["tabs"][0]["blank"], true);
        assert_eq!(st["tabs"][0]["built"], false, "nothing typed, no page");
        assert_eq!(s.field.get(), 1);
        let w = b.borrow().front();
        assert!(b.borrow_mut().enter(w, "a.org"));
        pump(&s);
        let st = ask(&b, &s, json!({"do": "split"}));
        assert_eq!((st["tabs"][0]["url"].clone(), st["tabs"][0]["built"].clone()), (json!("https://a.org"), json!(true)));
        assert!(!b.borrow_mut().enter(w, "hello world"));
    }

    #[test]
    fn closing_the_tab_in_front_brings_the_next() {
        let (b, s) = browser(None);
        b.borrow_mut().start(Some("https://a/"));
        let w = b.borrow().front();
        let second = b.borrow_mut().open(w, "https://b/", true, false, false);
        let third = b.borrow_mut().open(w, "https://c/", false, false, false);
        b.borrow_mut().close_tab(&second);
        pump(&s);
        assert_eq!(b.borrow().active_in(w), Some(third.clone()));
        b.borrow_mut().command(w, Command::Tab(1));
        b.borrow_mut().command(w, Command::PreviousTab);
        assert_eq!(b.borrow().active_in(w), Some(third), "wraps round to the last");
        let only: Vec<String> = b.borrow().ids_in(w);
        for id in only {
            b.borrow_mut().close_tab(&id);
        }
        assert_eq!(b.borrow().ids_in(w).len(), 1, "never an empty window");
        assert_eq!(s.pages.get(), 0);
    }

    #[test]
    fn windows_close_and_come_back_whole() {
        let (b, s) = browser(None);
        b.borrow_mut().start(Some("https://a/"));
        let ws = ask(&b, &s, json!({"do": "windows", "action": "new"}));
        assert_eq!(ws["windows"].as_array().unwrap().len(), 2);
        assert_eq!((ws["windows"][1]["front"].clone(), ws["windows"][0]["front"].clone()), (json!(true), json!(false)));
        assert_eq!(ws["windows"][0]["shown"], false, "a test run shows no window");
        ask(&b, &s, json!({"do": "windows", "action": "close", "n": 2}));
        let ws = ask(&b, &s, json!({"do": "windows", "action": "close", "n": 1}));
        assert!(ws["windows"].as_array().unwrap().iter().all(|w| w["open"] == false));
        assert_eq!(ask(&b, &s, json!({"do": "windows", "action": "close", "n": 3})), json!({"error": "no window 3"}));
        let before = ask(&b, &s, json!({"do": "split"}))["tabs"].as_array().unwrap().len();
        let st = ask(&b, &s, json!({"do": "split", "action": "private"}));
        assert_eq!(st["tabs"].as_array().unwrap().len(), before + 1, "a window with a page keeps it");
        let front = st["tabs"].as_array().unwrap().iter().find(|t| t["id"] == st["activeID"]).unwrap().clone();
        assert_eq!((front["shy"].clone(), front["blank"].clone()), (json!(true), json!(true)));
        let ws = ask(&b, &s, json!({"do": "windows"}));
        assert!(ws["windows"].as_array().unwrap().iter().any(|w| w["open"] == true), "its window is back");
    }

    #[test]
    fn a_session_comes_back_lazily() {
        let dir = std::env::temp_dir().join(format!("savannah-lazy-{}", std::process::id()));
        let _ = std::fs::remove_dir_all(&dir);
        {
            let (b, s) = browser(Some(dir.clone()));
            b.borrow_mut().start(Some("https://a/"));
            let w = b.borrow().front();
            b.borrow_mut().open(w, "https://b/", true, false, false);
            b.borrow_mut().open(w, "https://bench/", false, false, true);
            b.borrow_mut().open_private(Some("https://secret/"));
            let second = b.borrow().ids_in(w)[1].clone();
            b.borrow_mut().select(&second);
            pump(&s);
            ask(&b, &s, json!({"do": "split", "action": "save"}));
        }
        let (b, s) = browser(Some(dir.clone()));
        b.borrow_mut().start(None);
        pump(&s);
        let st = ask(&b, &s, json!({"do": "split"}));
        let tabs = st["tabs"].as_array().unwrap();
        let urls: Vec<_> = tabs.iter().map(|t| t["url"].as_str().unwrap()).collect();
        assert_eq!(urls, ["https://a/", "https://b/"], "neither the bench's nor private tabs are kept");
        assert_eq!((tabs[0]["built"].clone(), tabs[1]["built"].clone()), (json!(false), json!(true)), "only the one in front is made");
        assert_eq!(st["activeID"], tabs[1]["id"]);
        assert_eq!(s.pages.get(), 1);
        let first = tabs[0]["id"].as_str().unwrap().to_owned();
        ask(&b, &s, json!({"do": "split", "action": "select", "id": first}));
        assert_eq!(s.pages.get(), 2, "looked at, it is made");
        let _ = std::fs::remove_dir_all(dir);
    }

    #[test]
    fn the_bench_drives_it() {
        let (b, s) = browser(None);
        b.borrow_mut().start(Some("https://a.org/"));
        let opened = ask(&b, &s, json!({"do": "open", "url": "b.org"}));
        assert_eq!((opened["bench"].clone(), opened["active"].clone()), (json!(true), json!(false)));
        let id = opened["id"].as_str().unwrap().to_owned();
        assert_eq!(ask(&b, &s, json!({"do": "eval", "id": id, "js": "2+2"})), json!({"value": 4}));
        assert_eq!(ask(&b, &s, json!({"do": "close", "id": "all"})), json!({"closed": 1}));
        assert_eq!(ask(&b, &s, json!({"do": "split", "action": "open"})), json!({"error": "split open needs a URL"}));
    }

    #[test]
    fn ids_are_version_4_uuids() {
        let id = uuid();
        assert_eq!(id.len(), 36);
        assert_eq!(&id[14..15], "4");
        assert!("89AB".contains(&id[19..20]));
        assert_ne!(id, uuid());
    }
}
