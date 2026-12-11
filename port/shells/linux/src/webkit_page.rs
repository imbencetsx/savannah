//! A page on WebKitGTK 6, under the engine seam (crates/engine), and the
//! window around it. Ports, for now, the part of Tab.swift's `Web` that
//! goes places, says where it is and runs a script; the rest of `PageView`
//! comes with milestone 2.

use std::cell::{Cell, OnceCell, RefCell};
use std::collections::HashMap;
use std::path::PathBuf;
use std::process::ExitCode;
use std::rc::{Rc, Weak};

use adw::prelude::*;
use savannah_bench::{Job, Server, World as Place};
use savannah_core::commands::{KEYS, accelerator};
use savannah_core::{Browser, Command, Shell, View, WindowId};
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
        // No hyperlink-auditing pings and no guessing at names a page only
        // mentions (README, Privacy).
        let settings = webkit::Settings::builder().enable_hyperlink_auditing(false).enable_dns_prefetching(false).build();
        let view = webkit::WebView::builder().network_session(&session).settings(&settings).build();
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
        // Whether back and forward go anywhere, for their buttons.
        if let Some(list) = view.back_forward_list() {
            let (h, v) = (host.clone(), view.downgrade());
            // The binding leaves "changed" out (its list argument has no
            // type it can name); its arguments aren't needed here.
            list.connect_local("changed", false, move |_| {
                if let Some(v) = v.upgrade() {
                    h.event(id, PageEvent::History { back: v.can_go_back(), forward: v.can_go_forward() });
                }
                None
            });
        }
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

/// One window's widgets: the column of tabs on the left, the toolbar with
/// the field over the page, and the pages themselves in a stack, only the
/// tab in front's showing.
struct Chrome {
    window: adw::ApplicationWindow,
    stack: gtk::Stack,
    blank: gtk::Box,
    column: gtk::ListBox,
    field: gtk::Entry,
    back: gtk::Button,
    forward: gtk::Button,
    /// The rows as last drawn, so an unchanged column isn't drawn again.
    drawn: RefCell<Vec<savannah_core::Row>>,
}

type Kept = Weak<RefCell<Browser<WebKit>>>;

/// Something you did, handed to the browser; dropped if the browser is in
/// the middle of drawing, which is what set the widget off.
fn act(browser: &Kept, f: impl FnOnce(&mut Browser<WebKit>)) {
    if let Some(b) = browser.upgrade()
        && let Ok(mut b) = b.try_borrow_mut()
    {
        f(&mut b);
    }
}

/// The windows. On a test run none is put on a screen, as a hidden probe's
/// aren't on the Mac: their pages still load and lay out.
struct Screen {
    app: adw::Application,
    testing: bool,
    windows: RefCell<HashMap<WindowId, Rc<Chrome>>>,
    browser: OnceCell<Kept>,
    exit_after_load: bool,
    loaded: Rc<Cell<bool>>,
}

impl Screen {
    fn browser(&self) -> Kept {
        self.browser.get().cloned().unwrap_or_default()
    }

    fn chrome(&self, w: WindowId) -> Rc<Chrome> {
        if let Some(c) = self.windows.borrow().get(&w) {
            return c.clone();
        }
        let c = Rc::new(self.make(w));
        self.windows.borrow_mut().insert(w, c.clone());
        c
    }

    fn make(&self, w: WindowId) -> Chrome {
        let browser = self.browser();
        let button = |icon: &str, tip: &str, command: Command| {
            let b = gtk::Button::from_icon_name(icon);
            b.set_tooltip_text(Some(tip));
            let k = browser.clone();
            b.connect_clicked(move |_| act(&k, |b| b.command(w, command)));
            b
        };
        let back = button("go-previous-symbolic", "Back", Command::Back);
        let forward = button("go-next-symbolic", "Forward", Command::Forward);
        let reload = button("view-refresh-symbolic", "Reload", Command::Reload);
        let new_tab = button("list-add-symbolic", "New Tab", Command::NewTab);

        let field = gtk::Entry::builder().hexpand(true).placeholder_text("Address").input_purpose(gtk::InputPurpose::Url).build();
        let k = browser.clone();
        field.connect_activate(move |f| {
            let typed = f.text().to_string();
            let mut went = false;
            act(&k, |b| went = b.enter(w, &typed));
            // Not a place: said, and left as typed to put right.
            if went { f.remove_css_class("error") } else { f.add_css_class("error") }
        });
        field.connect_changed(|f| f.remove_css_class("error"));

        let header = adw::HeaderBar::new();
        header.pack_start(&back);
        header.pack_start(&forward);
        header.pack_start(&reload);
        header.set_title_widget(Some(&field));
        header.pack_end(&new_tab);

        let column = gtk::ListBox::new();
        column.add_css_class("navigation-sidebar");
        let k = browser.clone();
        column.connect_row_activated(move |_, row| {
            let id = row.widget_name().to_string();
            act(&k, |b| b.select(&id));
        });
        let side = gtk::ScrolledWindow::builder().child(&column).hscrollbar_policy(gtk::PolicyType::Never).width_request(200).build();

        let stack = gtk::Stack::new();
        let blank = gtk::Box::new(gtk::Orientation::Vertical, 0);
        stack.add_child(&blank);
        let page = adw::ToolbarView::new();
        page.add_top_bar(&header);
        page.set_content(Some(&stack));
        let split = gtk::Paned::builder().start_child(&side).end_child(&page).position(220).shrink_start_child(false).build();

        let window = adw::ApplicationWindow::builder()
            .application(&self.app)
            .title(NAME)
            .default_width(1100)
            .default_height(760)
            .content(&split)
            .build();
        // Every command is the window's action, with its keys (commands.rs).
        for (i, (command, _)) in KEYS.iter().enumerate() {
            let action = gtk::gio::SimpleAction::new(&format!("command-{i}"), None);
            let (k, command) = (browser.clone(), *command);
            action.connect_activate(move |_, _| act(&k, |b| b.command(w, command)));
            window.add_action(&action);
        }
        let k = browser.clone();
        window.connect_is_active_notify(move |win| {
            if win.is_active() {
                act(&k, |b| b.set_front(w));
            }
        });
        // Closing a window keeps its tabs for when it comes back; closing
        // the last one ends the app, as on Linux and Windows apps do.
        let k = browser;
        window.connect_close_request(move |_| {
            act(&k, |b| {
                b.close_window(w);
                if b.open_windows() == 0 {
                    b.quit_app();
                }
            });
            gtk::glib::Propagation::Stop
        });
        Chrome { window, stack, blank, column, field, back, forward, drawn: RefCell::default() }
    }
}

fn row(r: &savannah_core::Row, browser: &Kept) -> gtk::ListBoxRow {
    let words = if !r.title.is_empty() {
        r.title.clone()
    } else if !r.url.is_empty() {
        r.url.clone()
    } else {
        "New Tab".into()
    };
    let label = gtk::Label::builder().label(&words).xalign(0.0).hexpand(true).ellipsize(gtk::pango::EllipsizeMode::End).build();
    let close = gtk::Button::from_icon_name("window-close-symbolic");
    close.add_css_class("flat");
    close.set_tooltip_text(Some("Close Tab"));
    let (k, id) = (browser.clone(), r.id.clone());
    close.connect_clicked(move |_| act(&k, |b| b.close_tab(&id)));
    let line = gtk::Box::new(gtk::Orientation::Horizontal, 6);
    if r.private {
        line.append(&gtk::Image::from_icon_name("security-high-symbolic"));
    }
    line.append(&label);
    line.append(&close);
    let row = gtk::ListBoxRow::builder().child(&line).build();
    row.set_widget_name(&r.id);
    row
}

impl Shell<WebKitPage> for Screen {
    fn placed(&self, window: WindowId, page: &WebKitPage) {
        self.chrome(window).stack.add_child(&page.view);
    }

    fn removed(&self, page: &WebKitPage) {
        if let Some(stack) = page.view.parent().and_downcast::<gtk::Stack>() {
            stack.remove(&page.view);
        }
    }

    fn redraw(&self, w: WindowId, view: &View<WebKitPage>) {
        let c = self.chrome(w);
        match view.page {
            Some(page) => c.stack.set_visible_child(&page.view),
            None => c.stack.set_visible_child(&c.blank),
        }
        if *c.drawn.borrow() != view.rows {
            while let Some(child) = c.column.first_child() {
                c.column.remove(&child);
            }
            for r in &view.rows {
                let line = row(r, &self.browser());
                c.column.append(&line);
                if r.active {
                    c.column.select_row(Some(&line));
                }
            }
            *c.drawn.borrow_mut() = view.rows.clone();
        }
        // What you are typing stays until you go or leave the field.
        if !c.field.has_focus() || view.address.is_empty() {
            c.field.set_text(&view.address);
        }
        c.back.set_sensitive(view.can_back);
        c.forward.set_sensitive(view.can_forward);
        c.window.set_title(Some(if view.title.is_empty() { NAME } else { &view.title }));
        if !view.open {
            c.window.set_visible(false);
        } else if !self.testing && !c.window.is_visible() {
            c.window.present();
        }
        if !view.loading && !view.address.is_empty() && view.page.is_some() && !self.loaded.replace(true) {
            // The page's title as it is now: its own event may be a turn behind.
            let title = view.page.and_then(|p| p.title()).unwrap_or_default();
            println!("loaded\t{}\t{title}", view.address);
            if self.exit_after_load {
                self.app.quit();
            }
        }
    }

    fn focus_field(&self, w: WindowId) {
        let c = self.chrome(w);
        c.field.grab_focus();
        c.field.select_region(0, -1);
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
type Running = (Rc<RefCell<Browser<WebKit>>>, Option<Server>);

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
    let mut url = None;
    let mut exit_after_load = false;
    for arg in std::env::args().skip(1) {
        match arg.as_str() {
            "--exit-after-load" => exit_after_load = true,
            other => url = Some(other.to_string()),
        }
    }

    let app = adw::Application::builder().application_id(APP_ID).flags(gtk::gio::ApplicationFlags::NON_UNIQUE).build();
    // Each command's keys, for every window's action of it.
    for (i, (_, keys)) in KEYS.iter().enumerate() {
        let accels: Vec<String> = keys.iter().map(accelerator).collect();
        let accels: Vec<&str> = accels.iter().map(String::as_str).collect();
        app.set_accels_for_action(&format!("win.command-{i}"), &accels);
    }
    let loaded = Rc::new(Cell::new(false));
    // The browser lives as long as the app; the bench closes with it.
    let kept: Rc<RefCell<Option<Running>>> = Rc::default();
    let (l, k, p) = (loaded.clone(), kept.clone(), place.clone());
    app.connect_activate(move |app| {
        if k.borrow().is_some() {
            return;
        }
        let screen = Rc::new(Screen {
            app: app.clone(),
            testing: p.testing(),
            windows: RefCell::default(),
            browser: OnceCell::new(),
            exit_after_load,
            loaded: l.clone(),
        });
        let browser = Browser::new(WebKit::new(&p), screen.clone(), p.testing(), Some(p.dir.clone()));
        let _ = screen.browser.set(Rc::downgrade(&browser));
        // Hidden windows don't keep an app running by themselves.
        std::mem::forget(app.hold());
        browser.borrow_mut().start(url.as_deref());
        let server = open_bench(&p, &browser);
        *k.borrow_mut() = Some((browser, server));
    });
    // GTK would read our switches as its own: it gets the program's name only.
    let code = app.run_with_args(&[std::env::args().next().unwrap_or_default()]);
    drop(kept.borrow_mut().take());
    BENCH.with(|bench| bench.borrow_mut().take());
    if exit_after_load && !loaded.get() {
        return ExitCode::FAILURE;
    }
    if code == gtk::glib::ExitCode::SUCCESS { ExitCode::SUCCESS } else { ExitCode::FAILURE }
}
