//! The seam between the browser and its web engine: what `core` asks of a
//! page, and what a page tells `core`. Search talks to WKWebView directly;
//! this is the port's WKWebView, cut so WebKitGTK 6 (Linux) and WebView2
//! (Windows) both fit under it. Each item says what it is on each engine,
//! so a method neither has never gets in.
//!
//! Ports the WKWebView surface of `Tab.swift` (`Web`, one view per tab),
//! `Dialogs.swift`, `Fetching.swift`, `HTTPAuthentication.swift`,
//! `ClientCertificates.swift`, `WebProcess.swift`, `Stuck.swift`,
//! `SessionCookies.swift`, `Profiles.swift` (a data store per profile),
//! `Shield.swift` (handing the rule lists over) and every `WKUserScript`.
//!
//! One thread, on purpose: GTK and Win32 both keep their views on the
//! thread that made them, so nothing here is `Send`, and an answer the
//! engine waits for is a closure called once, now or later.

#![forbid(unsafe_code)]

use std::fmt;
use std::path::PathBuf;
use std::rc::Rc;

/// A page the browser holds, the same number for the page's whole life.
#[derive(Clone, Copy, Debug, PartialEq, Eq, Hash, PartialOrd, Ord)]
pub struct PageId(pub u64);

/// Whose cookies, cache and storage a page uses: a profile's, kept on
/// disk, or a private window's, kept in memory and gone when it closes.
///
/// WebKitGTK: a `WebKitNetworkSession`, `new(data_dir, cache_dir)` or
/// `new_ephemeral()`. WebView2: a `CoreWebView2Profile`, named by
/// `ProfileName`, with `IsInPrivateModeEnabled` for a private one.
#[derive(Clone, Debug, PartialEq, Eq, Hash)]
pub enum DataStore {
    Profile(String),
    Private(u64),
}

/// Where a script runs. Search keeps its own scripts in a world the page's
/// scripts can't see or tamper with (`Web.world`, a `WKContentWorld`).
///
/// WebKitGTK: a real isolated world (`UserScript::new_for_world`,
/// `evaluate_javascript(world_name)`). WebView2: a host script has no
/// isolated world, so `Own` runs in the page's world hardened (intrinsics
/// captured before the page runs, everything inside one closure, a channel
/// name the page can't guess); FEASIBILITY.md says what that does and
/// doesn't keep out.
#[derive(Clone, Copy, Debug, PartialEq, Eq, Hash)]
pub enum World {
    Page,
    Own,
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum InjectAt {
    DocumentStart,
    DocumentEnd,
}

/// A script put into every matching document, as a `WKUserScript` is.
/// WebKitGTK: `UserContentManager::add_script`. WebView2:
/// `AddScriptToExecuteOnDocumentCreated`, wrapped so it runs only where
/// `only` matches and at `at`.
#[derive(Clone, Debug)]
pub struct UserScript {
    pub name: String,
    pub source: String,
    pub world: World,
    pub at: InjectAt,
    pub all_frames: bool,
    /// URL patterns it runs on; empty means everywhere.
    pub only: Vec<String>,
}

/// What a page script sent the browser over a named channel.
/// WebKitGTK: `register_script_message_handler(channel, world)`.
/// WebView2: `WebMessageReceived` on the page and on each
/// `CoreWebView2Frame`, the channel in the envelope the bridge script adds.
#[derive(Clone, Debug)]
pub struct ScriptMessage {
    pub channel: String,
    /// JSON.
    pub body: String,
    pub world: World,
    pub frame_url: String,
    pub main_frame: bool,
}

/// Shield's rules, in the form each engine takes them.
#[derive(Clone)]
pub enum ContentRules {
    /// WebKit content-blocker JSON, compiled by `UserContentFilterStore`
    /// on Linux exactly as `WKContentRuleListStore` compiles it on the Mac.
    WebKitJson { identifier: String, json: String },
    /// A matcher asked about each request in `WebResourceRequested` on
    /// Windows, plus the cosmetic rules as a stylesheet.
    Matcher { filter: Rc<dyn RequestFilter>, css: String },
}

impl fmt::Debug for ContentRules {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        match self {
            ContentRules::WebKitJson { identifier, json } => f
                .debug_struct("WebKitJson")
                .field("identifier", identifier)
                .field("bytes", &json.len())
                .finish(),
            ContentRules::Matcher { css, .. } => f.debug_struct("Matcher").field("css_bytes", &css.len()).finish(),
        }
    }
}

/// The request as a blocker sees it.
#[derive(Clone, Debug)]
pub struct Request {
    pub url: String,
    pub page_url: String,
    pub kind: ResourceKind,
    pub third_party: bool,
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum ResourceKind {
    Document,
    Subdocument,
    Script,
    Stylesheet,
    Image,
    Font,
    Media,
    Fetch,
    WebSocket,
    Other,
}

pub trait RequestFilter {
    /// True to stop the request before it is made.
    fn blocks(&self, request: &Request) -> bool;
}

/// What a page tells the browser, without waiting for an answer.
#[derive(Clone, Debug)]
pub enum PageEvent {
    /// The address changed, a load or the page's own pushState.
    /// WebKitGTK: `notify::uri`. WebView2: `SourceChanged`.
    Url(String),
    /// WebKitGTK: `notify::title`. WebView2: `DocumentTitleChanged`.
    Title(String),
    /// A load began, was committed (the first bytes are the new page's),
    /// or ended. WebKitGTK: `load-changed`. WebView2: `NavigationStarting`,
    /// `ContentLoading`, `NavigationCompleted`.
    Load(LoadStage),
    /// 0 to 1. WebKitGTK: `estimated-load-progress`. WebView2 reports no
    /// fraction, so the shell sends 0.1 at start, 0.5 at `ContentLoading`
    /// and 1 at the end; the address glow is drawn from this.
    Progress(f64),
    /// WebKitGTK: the back-forward list's `changed`. WebView2: `HistoryChanged`.
    History { back: bool, forward: bool },
    /// A load that didn't happen. WebKitGTK: `load-failed`. WebView2:
    /// `NavigationCompleted` with `IsSuccess` false and its `WebErrorStatus`.
    Failed { url: String, error: LoadError },
    /// WebKitGTK: `notify::is-playing-audio`, `notify::is-muted`. WebView2:
    /// `IsDocumentPlayingAudioChanged`, `IsMutedChanged`.
    Audio { playing: bool, muted: bool },
    /// The camera, microphone or screen in use. WebKitGTK:
    /// `notify::camera-capture-state` and its siblings. WebView2 tells only
    /// what it was granted (`PermissionRequested`) and the screen share
    /// (`ScreenCaptureStarting`), so the shell keeps the state itself.
    Capture { camera: bool, microphone: bool, screen: bool },
    /// WebKitGTK: `enter-fullscreen` / `leave-fullscreen`. WebView2:
    /// `ContainsFullScreenElementChanged`; the shell full-screens its window.
    FullScreen(bool),
    /// Where the link under the pointer goes. WebKitGTK:
    /// `mouse-target-changed`. WebView2: `StatusBarTextChanged`.
    Hover(Option<String>),
    Message(ScriptMessage),
    /// The page's process went away. WebKitGTK: `web-process-terminated`.
    /// WebView2: `ProcessFailed`.
    ProcessGone { crashed: bool },
    /// The page asked to close (`window.close()`). WebKitGTK: `close`.
    /// WebView2: `WindowCloseRequested`.
    CloseRequested,
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum LoadStage {
    Started,
    Committed,
    Finished,
}

#[derive(Clone, Debug, PartialEq, Eq)]
pub enum LoadError {
    Cancelled,
    NameNotResolved,
    CannotConnect,
    TimedOut,
    Certificate,
    Blocked,
    Other(String),
}

/// An answer the engine is waiting for, given once, now or later.
/// WebKitGTK keeps its decision object (`PolicyDecision`, `ScriptDialog`,
/// `AuthenticationRequest`, `PermissionRequest`) alive until answered;
/// WebView2 takes a deferral (`GetDeferral`) and completes it.
pub struct Answer<T>(Box<dyn FnOnce(T)>);

impl<T> Answer<T> {
    pub fn new(f: impl FnOnce(T) + 'static) -> Self {
        Answer(Box::new(f))
    }
    pub fn give(self, value: T) {
        (self.0)(value)
    }
}

impl<T> fmt::Debug for Answer<T> {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        f.write_str("Answer(..)")
    }
}

#[derive(Clone, Debug)]
pub struct Navigation {
    pub url: String,
    pub main_frame: bool,
    /// A click or key pressed just before (PopupGesture.swift).
    pub user_gesture: bool,
    pub modifiers: Modifiers,
    pub method: String,
}

#[derive(Clone, Copy, Debug, Default, PartialEq, Eq)]
pub struct Modifiers {
    pub ctrl: bool,
    pub shift: bool,
    pub alt: bool,
    pub meta: bool,
    pub middle_button: bool,
}

#[derive(Clone, Debug, PartialEq, Eq)]
pub enum Policy {
    Allow,
    Cancel,
    /// Go elsewhere instead (HTTPS first, a space's route).
    Redirect(String),
    Download,
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Permission {
    Camera,
    Microphone,
    Screen,
    Location,
    Notifications,
    Clipboard,
    PointerLock,
    MidiSysex,
}

#[derive(Clone, Debug)]
pub enum Dialog {
    Alert(String),
    Confirm(String),
    Prompt { message: String, default: String },
    BeforeUnload,
}

#[derive(Clone, Debug, PartialEq, Eq)]
pub enum DialogAnswer {
    Ok,
    Cancel,
    Text(String),
}

#[derive(Clone, Debug)]
pub struct Challenge {
    pub host: String,
    pub port: u16,
    pub realm: Option<String>,
    pub scheme: String,
    pub proxy: bool,
}

#[derive(Clone, Debug, PartialEq, Eq)]
pub struct Credentials {
    pub user: String,
    pub password: String,
}

/// What a page asks the browser and waits on.
///
/// `Navigate` and `NewWindow` are answered before `ask` returns:
/// WebView2's `NavigationStarting` has no deferral, and WebKitGTK's
/// `create` must hand back the new view there and then. The rest may be
/// answered later, from a card the person clicks.
#[derive(Debug)]
pub enum Ask {
    /// WebKitGTK: `decide-policy` (navigation action). WebView2:
    /// `NavigationStarting` and `FrameNavigationStarting`.
    Navigate(Navigation, Answer<Policy>),
    /// `window.open` or a target=_blank link. The answer is the page that
    /// takes it, or none to refuse. WebKitGTK: `create`. WebView2:
    /// `NewWindowRequested`.
    NewWindow(Navigation, Answer<Option<PageId>>),
    /// WebKitGTK: `permission-request`. WebView2: `PermissionRequested`.
    Permission { origin: String, kind: Permission, answer: Answer<bool> },
    /// WebKitGTK: `script-dialog`. WebView2: `ScriptDialogOpening` with the
    /// default dialogs turned off.
    Dialog(Dialog, Answer<DialogAnswer>),
    /// HTTP authentication. WebKitGTK: `authenticate`. WebView2:
    /// `BasicAuthenticationRequested`.
    Auth(Challenge, Answer<Option<Credentials>>),
    /// A certificate the system doesn't trust (ConnectionWarnings.swift):
    /// true goes on. WebKitGTK: `load-failed-with-tls-errors`, then
    /// `allow_tls_certificate_for_host`. WebView2:
    /// `ServerCertificateErrorDetected`.
    Certificate { host: String, problem: String, answer: Answer<bool> },
    /// Where a download goes, or none to cancel. WebKitGTK: the network
    /// session's `download-started`, then `decide-destination`. WebView2:
    /// `DownloadStarting`.
    Download { url: String, suggested: String, answer: Answer<Option<PathBuf>> },
}

/// The browser's side: `core` implements this and each shell calls it.
pub trait PageHost {
    fn event(&self, page: PageId, event: PageEvent);
    fn ask(&self, page: PageId, ask: Ask);
}

/// Going places: the part both shells implement first (milestone 0).
pub trait Navigate {
    fn id(&self) -> PageId;
    /// WebKitGTK: `load_uri`. WebView2: `Navigate`.
    fn load(&self, url: &str);
    /// WebKitGTK: `load_html`. WebView2: `NavigateToString`, or a custom
    /// scheme when a base address is needed.
    fn load_html(&self, html: &str, base: &str);
    /// From origin: WebKitGTK `reload_bypass_cache`; WebView2 has no such
    /// call, so the shell reloads with `Cache-Control: no-cache`.
    fn reload(&self, from_origin: bool);
    fn stop(&self);
    fn back(&self);
    fn forward(&self);
    fn url(&self) -> Option<String>;
    fn title(&self) -> Option<String>;
}

/// Running a script in the page now, as the bench's `eval` and Search's
/// own page reads do.
pub trait Script {
    /// The result as JSON (`null` for undefined), or the page's error.
    /// WebKitGTK: `evaluate_javascript`, its value turned to JSON.
    /// WebView2: `ExecuteScript`, whose result is JSON already; `World::Own`
    /// runs in the page's world there (see `World`).
    fn evaluate(&self, js: &str, world: World, done: Answer<Result<String, String>>);
}

/// Scripts and rules: what Tab.arm sets for every navigation.
pub trait UserContent: Script {
    /// Replaces the page's scripts; applies from the next document.
    fn set_scripts(&self, scripts: &[UserScript]);
    /// Opens a channel pages can post to (`ScriptMessage`).
    fn listen(&self, channel: &str, world: World);
    fn set_rules(&self, rules: &[ContentRules]);
}

/// The page as a thing to look at and listen to.
pub trait PageControls {
    /// Spoof Mode's identity for the next navigation. WebKitGTK: the
    /// view's own `Settings::set_user_agent`. WebView2:
    /// `CoreWebView2Settings.UserAgent`, which applies from the next
    /// request.
    fn set_user_agent(&self, user_agent: Option<&str>);
    /// WebKitGTK: `zoom_level`. WebView2: the controller's `ZoomFactor`.
    fn set_zoom(&self, zoom: f64);
    /// WebKitGTK: `set_is_muted`. WebView2: `IsMuted`.
    fn set_muted(&self, muted: bool);
    /// PNG of what is on screen. WebKitGTK: `snapshot`. WebView2:
    /// `CapturePreview`.
    fn snapshot(&self, done: Answer<Option<Vec<u8>>>);
    /// WebKitGTK: a `PrintOperation` to a PDF file. WebView2: `PrintToPdf`.
    fn print_to_pdf(&self, path: PathBuf, done: Answer<bool>);
    /// WebKitGTK: the view's `WebInspector::show`. WebView2:
    /// `OpenDevToolsWindow`.
    fn inspect(&self);
    /// Out of sight: WebKitGTK throttles an unmapped view itself; WebView2
    /// needs `IsVisible` false, then `TrySuspend` (Sleep.swift).
    fn set_visible(&self, visible: bool);
}

/// Everything a page is. A shell's page implements each part as its
/// milestone comes; `Engine::Page` asks for more as they land.
pub trait PageView: Navigate + UserContent + PageControls {}
impl<T: Navigate + UserContent + PageControls> PageView for T {}

/// A download under way, once its destination is chosen.
pub trait Downloads {
    /// Starts one that no page asked for (Save Link As, an image).
    fn start(&self, url: &str, store: &DataStore);
    fn cancel(&self, id: u64);
}

/// Answers kept per origin, given to the engine so it stops asking.
/// WebKitGTK: `initialize-notification-permissions` and the website
/// data manager. WebView2: `CoreWebView2Profile.SetPermissionState`.
pub trait Permissions {
    fn remember(&self, store: &DataStore, origin: &str, kind: Permission, allowed: Option<bool>);
}

/// One per process: makes pages and owns the data stores.
pub trait Engine {
    /// What a page can do: going places and running a script while the
    /// shells are new; it becomes `PageView` once both implement the rest.
    type Page: Navigate + Script;

    fn open(&mut self, store: &DataStore, host: Rc<dyn PageHost>) -> Self::Page;
    /// Forget a store's cookies, cache and storage (History › Clear…).
    fn clear(&mut self, store: &DataStore, since_unix: Option<u64>);
    fn name(&self) -> &'static str;
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::cell::RefCell;

    // An engine of nothing, to show the seam holds a host that answers
    // later, the way WebKitGTK's kept decisions and WebView2's deferrals do.
    struct Paper {
        next: u64,
        log: Rc<RefCell<Vec<String>>>,
    }

    struct Sheet {
        id: PageId,
        host: Rc<dyn PageHost>,
        url: RefCell<Option<String>>,
    }

    impl Navigate for Sheet {
        fn id(&self) -> PageId {
            self.id
        }
        fn load(&self, url: &str) {
            let wanted = url.to_string();
            let id = self.id;
            let host = self.host.clone();
            let landed = Rc::new(RefCell::new(None::<String>));
            let into = landed.clone();
            let nav = Navigation {
                url: wanted.clone(),
                main_frame: true,
                user_gesture: false,
                modifiers: Modifiers::default(),
                method: "GET".into(),
            };
            host.ask(
                id,
                Ask::Navigate(
                    nav,
                    Answer::new(move |policy| {
                        *into.borrow_mut() = match policy {
                            Policy::Allow => Some(wanted),
                            Policy::Redirect(to) => Some(to),
                            _ => None,
                        }
                    }),
                ),
            );
            if let Some(url) = landed.borrow().clone() {
                *self.url.borrow_mut() = Some(url.clone());
                host.event(id, PageEvent::Url(url));
                host.event(id, PageEvent::Load(LoadStage::Finished));
            }
        }
        fn load_html(&self, _html: &str, base: &str) {
            self.load(base)
        }
        fn reload(&self, _from_origin: bool) {}
        fn stop(&self) {}
        fn back(&self) {}
        fn forward(&self) {}
        fn url(&self) -> Option<String> {
            self.url.borrow().clone()
        }
        fn title(&self) -> Option<String> {
            None
        }
    }

    impl Script for Sheet {
        fn evaluate(&self, js: &str, _world: World, done: Answer<Result<String, String>>) {
            done.give(if js == "1 + 1" { Ok("2".into()) } else { Err("paper runs no scripts".into()) })
        }
    }

    impl Engine for Paper {
        type Page = Sheet;
        fn open(&mut self, _store: &DataStore, host: Rc<dyn PageHost>) -> Sheet {
            self.next += 1;
            self.log.borrow_mut().push(format!("open {}", self.next));
            Sheet { id: PageId(self.next), host, url: RefCell::new(None) }
        }
        fn clear(&mut self, _store: &DataStore, _since: Option<u64>) {}
        fn name(&self) -> &'static str {
            "paper"
        }
    }

    // HTTPS first, as Privacy.swift's HTTPSFirst does it.
    struct Upgrader(Rc<RefCell<Vec<String>>>);
    impl PageHost for Upgrader {
        fn event(&self, _page: PageId, event: PageEvent) {
            self.0.borrow_mut().push(format!("{event:?}"));
        }
        fn ask(&self, _page: PageId, ask: Ask) {
            if let Ask::Navigate(nav, answer) = ask {
                match nav.url.strip_prefix("http://") {
                    Some(rest) => answer.give(Policy::Redirect(format!("https://{rest}"))),
                    None => answer.give(Policy::Allow),
                }
            }
        }
    }

    #[test]
    fn a_host_decides_where_a_page_goes() {
        let log = Rc::new(RefCell::new(Vec::new()));
        let mut engine = Paper { next: 0, log: log.clone() };
        let page = engine.open(&DataStore::Profile("Personal".into()), Rc::new(Upgrader(log.clone())));
        page.load("http://example.com/");
        assert_eq!(page.url().as_deref(), Some("https://example.com/"));
        assert!(log.borrow().iter().any(|l| l.contains("Finished")));
    }

    #[test]
    fn the_host_and_requests_are_objects() {
        // Both shells keep hosts and filters as trait objects.
        struct Never;
        impl RequestFilter for Never {
            fn blocks(&self, _r: &Request) -> bool {
                false
            }
        }
        let rules = ContentRules::Matcher { filter: Rc::new(Never), css: String::new() };
        assert!(format!("{rules:?}").contains("Matcher"));
    }
}
