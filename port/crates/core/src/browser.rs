//! The tabs and what each one is showing, the start of Browser.swift and
//! Tab.swift: enough for a window with one page and the bench's tabs
//! beside it. The shell owns the widgets; this owns what they mean, so both
//! shells answer the bench the same way.

use std::cell::RefCell;
use std::rc::{Rc, Weak};

use savannah_bench::random;
use savannah_engine::{Answer, Ask, DataStore, DialogAnswer, Engine, LoadError, LoadStage, Navigate, PageEvent, PageHost, PageId, Policy, Script, World};
use serde_json::{Map, Value, json};

/// What the browser needs of the window it is in.
pub trait Shell<P> {
    /// A new tab's page: in the window when `shown`, otherwise kept alive
    /// off screen, as the Mac keeps a bench tab in its room.
    fn placed(&self, page: &P, shown: bool);
    fn removed(&self, page: &P);
    /// Something the window shows of a tab changed.
    fn changed(&self, tab: &Tab<P>, active: bool);
    /// `then`, on this thread, `seconds` from now; never before returning.
    fn later(&self, seconds: f64, then: Box<dyn FnOnce()>);
    fn quit(&self);
}

#[derive(Debug)]
pub struct Tab<P> {
    /// A UUID, as Tab.id's `uuidString`; the bench names a tab by its start.
    pub id: String,
    pub page: P,
    /// Where it is, once it has been somewhere.
    pub address: Option<String>,
    pub title: String,
    pub loading: bool,
    /// What went wrong, said over the page instead of it.
    pub failure: Option<String>,
    pub bench: bool,
    pub private: bool,
}

pub struct Browser<E: Engine> {
    engine: E,
    shell: Rc<dyn Shell<E::Page>>,
    tabs: Vec<Tab<E::Page>>,
    active: Option<String>,
    testing: bool,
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
    pub fn new(engine: E, shell: Rc<dyn Shell<E::Page>>, testing: bool) -> Rc<RefCell<Self>> {
        Rc::new_cyclic(|me| RefCell::new(Browser { engine, shell, tabs: Vec::new(), active: None, testing, me: me.clone() }))
    }

    pub fn tabs(&self) -> &[Tab<E::Page>] {
        &self.tabs
    }

    /// A tab at `url`: yours, in front, or the bench's.
    pub fn open_tab(&mut self, url: &str, private: bool, bench: bool, shown: bool) -> String {
        // A private tab's data is kept in memory, shared by the private
        // tabs and gone with them.
        let store = if private { DataStore::Private(1) } else { DataStore::Profile("Personal".into()) };
        let host: Rc<dyn PageHost> = Rc::new(Host { browser: self.me.clone(), shell: self.shell.clone() });
        let page = self.engine.open(&store, host);
        let id = uuid();
        self.shell.placed(&page, shown);
        self.tabs.push(Tab { id: id.clone(), page, address: None, title: String::new(), loading: true, failure: None, bench, private });
        if !bench {
            self.active = Some(id.clone());
        }
        // Loaded once it is in the list, so what the page says finds it.
        if let Some(tab) = self.tabs.last() {
            tab.page.load(url);
        }
        id
    }

    fn tab(&self, id: &str) -> Option<&Tab<E::Page>> {
        self.tabs.iter().find(|t| t.id == id)
    }

    fn event(&mut self, page: PageId, event: PageEvent) {
        let Some(at) = self.tabs.iter().position(|t| t.page.id() == page) else { return };
        let tab = &mut self.tabs[at];
        match event {
            PageEvent::Url(url) => tab.address = Some(url),
            PageEvent::Title(title) => tab.title = title,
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
        let tab = &self.tabs[at];
        self.shell.changed(tab, self.active.as_deref() == Some(tab.id.as_str()));
    }

    pub fn close_tab(&mut self, id: &str) {
        if let Some(at) = self.tabs.iter().position(|t| t.id == id) {
            let tab = self.tabs.remove(at);
            self.shell.removed(&tab.page);
            if self.active.as_deref() == Some(id) {
                self.active = None;
            }
        }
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
        self.tabs.iter().map(|t| t.id.clone()).collect()
    }
    fn describe(&self, id: &str) -> Map<String, Value> {
        let Some(t) = self.tab(id) else { return Map::new() };
        // Only what the port knows of a tab; the Mac's other keys come
        // with the features they describe.
        let about = json!({
            "id": t.id[..8].to_lowercase(),
            "url": t.address.clone().unwrap_or_default(),
            // No internal pages, names or groups yet: none of them is set.
            "internal": "",
            "name": "",
            "group": "",
            "title": t.title,
            "loading": t.loading,
            "failure": t.failure.clone().unwrap_or_default(),
            "view": t.page.url().unwrap_or_default(),
            "bench": t.bench,
            "active": self.active.as_deref() == Some(id),
            "shy": t.private,
        });
        about.as_object().cloned().unwrap_or_default()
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
        // In the room or out of it, a bench tab is off screen here.
        self.open_tab(url, private, true, false)
    }
    fn go(&mut self, id: &str, url: &str) {
        if let Some(t) = self.tab(id) {
            t.page.load(url);
        }
    }
    fn close(&mut self, id: &str) {
        self.close_tab(id);
    }
    fn evaluate(&self, id: &str, js: &str, own_world: bool, done: Box<dyn FnOnce(Result<Value, String>)>) {
        let Some(t) = self.tab(id) else { return done(Err("the tab closed".into())) };
        let world = if own_world { World::Own } else { World::Page };
        t.page.evaluate(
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
        self.shell.quit();
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use savannah_bench::Browser as _;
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

    #[derive(Default)]
    struct Window {
        soon: RefCell<Vec<Box<dyn FnOnce()>>>,
        shown: Cell<usize>,
        hidden: Cell<usize>,
    }

    impl Shell<Page> for Window {
        fn placed(&self, _: &Page, shown: bool) {
            let c = if shown { &self.shown } else { &self.hidden };
            c.set(c.get() + 1);
        }
        fn removed(&self, _: &Page) {
            self.hidden.set(self.hidden.get() - 1);
        }
        fn changed(&self, _: &Tab<Page>, _: bool) {}
        fn later(&self, _: f64, then: Box<dyn FnOnce()>) {
            self.soon.borrow_mut().push(then);
        }
        fn quit(&self) {}
    }

    fn pump(w: &Window) {
        loop {
            let next: Vec<_> = w.soon.borrow_mut().drain(..).collect();
            if next.is_empty() {
                break;
            }
            next.into_iter().for_each(|f| f());
        }
    }

    #[test]
    fn what_a_page_says_while_the_browser_is_busy_waits_a_turn() {
        let window = Rc::new(Window::default());
        let b = Browser::new(Fake::default(), window.clone(), true);
        let yours = b.borrow_mut().open_tab("https://a.org/", false, false, true);
        assert_eq!(b.borrow().tabs()[0].address, None);
        pump(&window);
        let b = b.borrow();
        assert_eq!(b.tabs()[0].address.as_deref(), Some("https://a.org/"));
        assert!(b.describe(&yours)["active"].as_bool().unwrap());
        assert_eq!(b.describe(&yours)["id"].as_str().unwrap().len(), 8);
        assert_eq!(window.shown.get(), 1);
    }

    #[test]
    fn the_bench_drives_it() {
        let window = Rc::new(Window::default());
        let b = Browser::new(Fake::default(), window.clone(), true);
        b.borrow_mut().open_tab("https://a.org/", false, false, true);
        let (to, from) = std::sync::mpsc::channel();
        let ask = |request: Value| {
            let job = savannah_bench::Job { request: request.as_object().cloned().unwrap(), reply: savannah_bench::Reply::new(to.clone()) };
            savannah_bench::verbs::dispatch(&b, job);
            pump(&window);
            from.try_recv().unwrap()
        };
        let opened = ask(json!({"do": "open", "url": "b.org"}));
        assert_eq!((opened["bench"].clone(), opened["active"].clone()), (json!(true), json!(false)));
        assert_eq!(window.hidden.get(), 1);
        let id = opened["id"].as_str().unwrap().to_owned();
        assert_eq!(ask(json!({"do": "eval", "id": id, "js": "2+2"})), json!({"value": 4}));
        assert_eq!(ask(json!({"do": "eval", "id": id, "js": "x"})), json!({"value": {"a": [1]}}));
        assert_eq!(ask(json!({"do": "close", "id": "all"})), json!({"closed": 1}));
        assert_eq!(window.hidden.get(), 0);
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
