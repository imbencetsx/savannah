//! A page on WebKitGTK 6, under the engine seam (crates/engine), and the
//! window around it. Ports, for now, the part of Tab.swift's `Web` that
//! goes places, says where it is and runs a script; the rest of `PageView`
//! comes with milestone 2.

use std::cell::{Cell, RefCell};
use std::collections::HashMap;
use std::path::PathBuf;
use std::process::ExitCode;
use std::rc::Rc;

use adw::prelude::*;
use savannah_bench::{Job, Server, World as Place};
use savannah_core::{Browser, Shell, Tab};
use savannah_engine::{
    Answer, Ask, DataStore, Engine, LoadError, LoadStage, Modifiers, Navigate, Navigation, PageEvent, PageHost, PageId,
    Policy, Script, World,
};
use webkit::prelude::*;

const APP_ID: &str = "io.github.imbencetsx.savannah";
const NAME: &str = "[savannah]";

/// The engine: one network session per data store, as Search keeps one
/// WKWebsiteDataStore per profile.
pub struct WebKit {
    sessions: HashMap<DataStore, webkit::NetworkSession>,
    next: u64,
    data: PathBuf,
    cache: PathBuf,
}

impl WebKit {
    /// Pages' data in the world's folder; a test world's cache too, so
    /// wiping the folder wipes everything the run kept.
    fn new(place: &Place) -> Self {
        let cache = if place.testing() { place.file("cache") } else { gtk::glib::user_cache_dir().join("savannah") };
        WebKit { sessions: HashMap::new(), next: 0, data: place.file("profiles"), cache }
    }

    fn session(&mut self, store: &DataStore) -> webkit::NetworkSession {
        self.sessions
            .entry(store.clone())
            .or_insert_with(|| match store {
                DataStore::Private(_) => webkit::NetworkSession::new_ephemeral(),
                DataStore::Profile(name) => {
                    let (data, cache) = (self.data.join(name), self.cache.join(name));
                    let session = webkit::NetworkSession::new(data.to_str(), cache.to_str());
                    // WebKitGTK keeps cookies in memory unless told where
                    // to keep them; a profile's are kept on disk, as the Mac's.
                    if let (Some(cookies), Some(file)) = (session.cookie_manager(), data.join("cookies.sqlite").to_str()) {
                        cookies.set_persistent_storage(file, webkit::CookiePersistentStorage::Sqlite);
                    }
                    session
                }
            })
            .clone()
    }
}

impl Engine for WebKit {
    type Page = WebKitPage;

    fn open(&mut self, store: &DataStore, host: Rc<dyn PageHost>) -> WebKitPage {
        self.next += 1;
        let session = self.session(store);
        let view = webkit::WebView::builder().network_session(&session).build();
        WebKitPage::wire(PageId(self.next), view, host)
    }

    fn clear(&mut self, store: &DataStore, _since_unix: Option<u64>) {
        // Milestone 3 (History › Clear…); a store nobody opened has nothing.
        let _ = self.sessions.get(store);
    }

    fn name(&self) -> &'static str {
        "WebKitGTK"
    }
}

pub struct WebKitPage {
    id: PageId,
    view: webkit::WebView,
}

impl WebKitPage {
    fn wire(id: PageId, view: webkit::WebView, host: Rc<dyn PageHost>) -> Self {
        let h = host.clone();
        view.connect_uri_notify(move |v| {
            if let Some(uri) = v.uri() {
                h.event(id, PageEvent::Url(uri.into()));
            }
        });
        let h = host.clone();
        view.connect_title_notify(move |v| {
            h.event(id, PageEvent::Title(v.title().map(Into::into).unwrap_or_default()));
        });
        let h = host.clone();
        view.connect_estimated_load_progress_notify(move |v| h.event(id, PageEvent::Progress(v.estimated_load_progress())));
        let h = host.clone();
        view.connect_load_changed(move |_, event| {
            let stage = match event {
                webkit::LoadEvent::Started => LoadStage::Started,
                webkit::LoadEvent::Committed => LoadStage::Committed,
                webkit::LoadEvent::Finished => LoadStage::Finished,
                _ => return,
            };
            h.event(id, PageEvent::Load(stage));
        });
        let h = host.clone();
        view.connect_load_failed(move |_, _, uri, error| {
            let kind = if error.matches(webkit::NetworkError::Cancelled) {
                LoadError::Cancelled
            } else if error.matches(webkit::PolicyError::FrameLoadInterruptedByPolicyChange) {
                LoadError::Blocked
            } else {
                LoadError::Other(error.message().to_string())
            };
            h.event(id, PageEvent::Failed { url: uri.to_string(), error: kind });
            false
        });
        // Every main-frame navigation goes past the browser first. The
        // decision is kept and answered from the closure, which WebKitGTK
        // allows later too; an answer not given counts as Allow, so a host
        // that forgets never leaves a page hanging.
        let h = host;
        view.connect_decide_policy(move |v, decision, kind| {
            if kind != webkit::PolicyDecisionType::NavigationAction {
                return false;
            }
            let Some(nav) = decision.downcast_ref::<webkit::NavigationPolicyDecision>() else { return false };
            let Some(action) = nav.navigation_action() else { return false };
            let url = action.request().and_then(|r| r.uri()).map(String::from).unwrap_or_default();
            let mods = gtk::gdk::ModifierType::from_bits_truncate(action.modifiers());
            let navigation = Navigation {
                url,
                main_frame: true,
                user_gesture: action.is_user_gesture(),
                modifiers: Modifiers {
                    ctrl: mods.contains(gtk::gdk::ModifierType::CONTROL_MASK),
                    shift: mods.contains(gtk::gdk::ModifierType::SHIFT_MASK),
                    alt: mods.contains(gtk::gdk::ModifierType::ALT_MASK),
                    meta: mods.contains(gtk::gdk::ModifierType::SUPER_MASK),
                    middle_button: action.mouse_button() == 2,
                },
                method: action.request().and_then(|r| r.http_method()).map(String::from).unwrap_or_else(|| "GET".into()),
            };
            let answered = Rc::new(Cell::new(false));
            let (d, v, done) = (decision.clone(), v.clone(), answered.clone());
            h.ask(
                id,
                Ask::Navigate(
                    navigation,
                    Answer::new(move |policy| {
                        done.set(true);
                        match policy {
                            Policy::Allow => d.use_(),
                            Policy::Cancel => d.ignore(),
                            Policy::Download => d.download(),
                            Policy::Redirect(to) => {
                                d.ignore();
                                v.load_uri(&to);
                            }
                        }
                    }),
                ),
            );
            if !answered.get() {
                decision.use_();
            }
            true
        });
        WebKitPage { id, view }
    }
}

impl Navigate for WebKitPage {
    fn id(&self) -> PageId {
        self.id
    }
    fn load(&self, url: &str) {
        self.view.load_uri(url);
    }
    fn load_html(&self, html: &str, base: &str) {
        self.view.load_html(html, Some(base));
    }
    fn reload(&self, from_origin: bool) {
        if from_origin { self.view.reload_bypass_cache() } else { self.view.reload() }
    }
    fn stop(&self) {
        self.view.stop_loading();
    }
    fn back(&self) {
        self.view.go_back();
    }
    fn forward(&self) {
        self.view.go_forward();
    }
    fn url(&self) -> Option<String> {
        self.view.uri().map(Into::into)
    }
    fn title(&self) -> Option<String> {
        self.view.title().map(Into::into)
    }
}

impl Script for WebKitPage {
    /// The browser's own world is a script world of its own, named for it,
    /// as Search's is (Web.world).
    fn evaluate(&self, js: &str, world: World, done: Answer<Result<String, String>>) {
        let world = match world {
            World::Page => None,
            World::Own => Some("savannah"),
        };
        self.view.evaluate_javascript(js, world, None, None::<&gtk::gio::Cancellable>, move |result| {
            done.give(match result {
                // undefined has no JSON; the Mac's bench says null for it.
                Ok(value) => Ok(value.to_json(0).map(String::from).unwrap_or_else(|| "null".into())),
                Err(error) => Err(error.message().to_string()),
            })
        });
    }
}

/// The window: your tab in front, the bench's tabs behind it in the same
/// stack, alive and laid out but never shown.
struct Window {
    app: adw::Application,
    window: adw::ApplicationWindow,
    stack: gtk::Stack,
    exit_after_load: bool,
    loaded: Rc<Cell<bool>>,
}

impl Shell<WebKitPage> for Window {
    fn placed(&self, page: &WebKitPage, shown: bool) {
        self.stack.add_child(&page.view);
        if shown {
            self.stack.set_visible_child(&page.view);
        }
    }

    fn removed(&self, page: &WebKitPage) {
        self.stack.remove(&page.view);
    }

    fn changed(&self, tab: &Tab<WebKitPage>, active: bool) {
        if !active {
            return;
        }
        self.window.set_title(Some(if tab.title.is_empty() { NAME } else { &tab.title }));
        if !tab.loading && tab.address.is_some() && !self.loaded.replace(true) {
            // The page's title as it is now: its own event may be a turn behind.
            println!("loaded\t{}\t{}", tab.address.as_deref().unwrap_or_default(), tab.page.title().unwrap_or_default());
            if let Some(failure) = &tab.failure {
                eprintln!("failed\t{failure}");
            }
            if self.exit_after_load {
                self.app.quit();
            }
        }
    }

    fn later(&self, seconds: f64, then: Box<dyn FnOnce()>) {
        gtk::glib::timeout_add_local_once(std::time::Duration::from_secs_f64(seconds.max(0.0)), then);
    }

    fn quit(&self) {
        self.app.quit();
    }
}

type Dispatch = Box<dyn Fn(Job)>;
/// The browser and its bench, held for the app's life.
type Kept = (Rc<RefCell<Browser<WebKit>>>, Option<Server>);

thread_local! {
    /// The bench's way into the browser, on the thread that owns it.
    static BENCH: RefCell<Option<Dispatch>> = const { RefCell::new(None) };
}

/// Opens the bench on a test run; outside one it waits for its setting.
fn open_bench(place: &Place, browser: &Rc<RefCell<Browser<WebKit>>>) -> Option<Server> {
    if !place.testing() {
        return None;
    }
    let b = browser.clone();
    BENCH.with(|bench| *bench.borrow_mut() = Some(Box::new(move |job| savannah_bench::verbs::dispatch(&b, job))));
    // Every request is run on the main loop's thread, from an idle turn.
    let post = |job: Job| {
        gtk::glib::idle_add_once(move || {
            BENCH.with(|bench| {
                if let Some(dispatch) = bench.borrow().as_ref() {
                    dispatch(job);
                }
            })
        });
    };
    match Server::start(&place.bench_address(), None, true, post) {
        Ok(server) => Some(server),
        Err(error) => {
            eprintln!("bench: {error}");
            None
        }
    }
}

pub fn run() -> ExitCode {
    let place = Place::current();
    // A test world starts on a blank page: a probe opens what it needs,
    // and a run on a machine with no network loads nothing it can't reach.
    let mut url = if place.testing() { "about:blank" } else { "https://example.com/" }.to_string();
    let mut exit_after_load = false;
    for arg in std::env::args().skip(1) {
        match arg.as_str() {
            "--exit-after-load" => exit_after_load = true,
            other => url = other.to_string(),
        }
    }

    let app = adw::Application::builder().application_id(APP_ID).flags(gtk::gio::ApplicationFlags::NON_UNIQUE).build();
    let loaded = Rc::new(Cell::new(false));
    // The browser lives as long as the app; the bench closes with it.
    let kept: Rc<RefCell<Option<Kept>>> = Rc::default();
    let (l, k, p) = (loaded.clone(), kept.clone(), place.clone());
    app.connect_activate(move |app| {
        let stack = gtk::Stack::new();
        let toolbar = adw::ToolbarView::new();
        toolbar.add_top_bar(&adw::HeaderBar::new());
        toolbar.set_content(Some(&stack));
        let window = adw::ApplicationWindow::builder()
            .application(app)
            .title(NAME)
            .default_width(1100)
            .default_height(760)
            .content(&toolbar)
            .build();
        let shell = Rc::new(Window { app: app.clone(), window: window.clone(), stack, exit_after_load, loaded: l.clone() });
        let browser = Browser::new(WebKit::new(&p), shell, p.testing());
        browser.borrow_mut().open_tab(&url, false, false, true);
        let server = open_bench(&p, &browser);
        *k.borrow_mut() = Some((browser, server));
        window.present();
    });
    // GTK would read our switches as its own: it gets the program's name only.
    let code = app.run_with_args(&[std::env::args().next().unwrap_or_default()]);
    // The bench closes with the app, taking its socket with it.
    drop(kept.borrow_mut().take());
    BENCH.with(|bench| bench.borrow_mut().take());
    if exit_after_load && !loaded.get() {
        return ExitCode::FAILURE;
    }
    if code == gtk::glib::ExitCode::SUCCESS { ExitCode::SUCCESS } else { ExitCode::FAILURE }
}
