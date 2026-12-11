//! A page on WebKitGTK 6, under the engine seam (crates/engine), and the
//! window around it. Ports, for now, the part of Tab.swift's `Web` that
//! goes places and says where it is; the rest of `PageView` comes with
//! milestone 2.

use std::cell::{Cell, RefCell};
use std::collections::HashMap;
use std::process::ExitCode;
use std::rc::Rc;

use adw::prelude::*;
use savannah_engine::{
    Answer, Ask, DataStore, Engine, LoadError, LoadStage, Modifiers, Navigate, Navigation, PageEvent, PageHost, PageId,
    Policy,
};
use webkit::prelude::*;

const APP_ID: &str = "io.github.imbencetsx.savannah";
const NAME: &str = "[savannah]";

/// The engine: one network session per data store, as Search keeps one
/// WKWebsiteDataStore per profile.
pub struct WebKit {
    sessions: HashMap<DataStore, webkit::NetworkSession>,
    next: u64,
}

impl WebKit {
    fn new() -> Self {
        WebKit { sessions: HashMap::new(), next: 0 }
    }

    fn session(&mut self, store: &DataStore) -> webkit::NetworkSession {
        self.sessions
            .entry(store.clone())
            .or_insert_with(|| match store {
                DataStore::Private(_) => webkit::NetworkSession::new_ephemeral(),
                DataStore::Profile(name) => {
                    let data = gtk::glib::user_data_dir().join("savannah").join("profiles").join(name);
                    let cache = gtk::glib::user_cache_dir().join("savannah").join("profiles").join(name);
                    webkit::NetworkSession::new(data.to_str(), cache.to_str())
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

/// Milestone 0's stand-in for `core`: lets every navigation through, names
/// the window after the page, and says what loaded.
struct Smoke {
    window: RefCell<Option<adw::ApplicationWindow>>,
    page: RefCell<Option<Rc<WebKitPage>>>,
    exit_after_load: bool,
    loaded: Cell<bool>,
}

impl PageHost for Smoke {
    fn event(&self, page: PageId, event: PageEvent) {
        match &event {
            PageEvent::Title(title) => {
                if let Some(w) = self.window.borrow().as_ref() {
                    w.set_title(Some(if title.is_empty() { NAME } else { title }));
                }
            }
            PageEvent::Load(LoadStage::Finished) => {
                let p = self.page.borrow().clone();
                let (url, title) = p.map(|p| (p.url(), p.title())).unwrap_or_default();
                println!("loaded\t{}\t{}", url.unwrap_or_default(), title.unwrap_or_default());
                self.loaded.set(true);
                if self.exit_after_load
                    && let Some(w) = self.window.borrow().as_ref()
                {
                    w.close();
                }
            }
            PageEvent::Failed { url, error } => eprintln!("failed\t{url}\t{error:?}"),
            _ => {}
        }
        let _ = page;
    }

    fn ask(&self, _page: PageId, ask: Ask) {
        if let Ask::Navigate(_, answer) = ask {
            answer.give(Policy::Allow);
        }
    }
}

pub fn run() -> ExitCode {
    let mut url = "https://example.com/".to_string();
    let mut exit_after_load = false;
    for arg in std::env::args().skip(1) {
        match arg.as_str() {
            "--exit-after-load" => exit_after_load = true,
            other => url = other.to_string(),
        }
    }

    let app = adw::Application::builder().application_id(APP_ID).flags(gtk::gio::ApplicationFlags::NON_UNIQUE).build();
    let smoke = Rc::new(Smoke {
        window: RefCell::new(None),
        page: RefCell::new(None),
        exit_after_load,
        loaded: Cell::new(false),
    });
    let host = smoke.clone();
    app.connect_activate(move |app| {
        let mut engine = WebKit::new();
        let page = Rc::new(engine.open(&DataStore::Profile("Personal".into()), host.clone()));
        let toolbar = adw::ToolbarView::new();
        toolbar.add_top_bar(&adw::HeaderBar::new());
        toolbar.set_content(Some(&page.view));
        let window = adw::ApplicationWindow::builder()
            .application(app)
            .title(NAME)
            .default_width(1100)
            .default_height(760)
            .content(&toolbar)
            .build();
        *host.window.borrow_mut() = Some(window.clone());
        *host.page.borrow_mut() = Some(page.clone());
        page.load(&url);
        window.present();
    });
    // GTK would read our switches as its own: it gets the program's name only.
    let code = app.run_with_args(&[std::env::args().next().unwrap_or_default()]);
    if exit_after_load && !smoke.loaded.get() {
        return ExitCode::FAILURE;
    }
    if code == gtk::glib::ExitCode::SUCCESS { ExitCode::SUCCESS } else { ExitCode::FAILURE }
}
