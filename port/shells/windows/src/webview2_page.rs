//! A page on WebView2, under the engine seam (crates/engine), and the
//! Win32 window around it. Ports, for now, the part of Tab.swift's `Web`
//! that goes places, says where it is and runs a script; the rest of
//! `PageView` comes with milestone 2.

use std::cell::{Cell, RefCell};
use std::collections::{HashMap, VecDeque};
use std::path::Path;
use std::process::ExitCode;
use std::rc::{Rc, Weak};
use std::sync::atomic::{AtomicIsize, Ordering};
use std::sync::{Mutex, mpsc};

use savannah_bench::{Job, Server, World as Place};
use serde_json::{Value, json};
use savannah_core::{Browser, Command, Key, Shell, View, WindowId, commands::command_for};
use savannah_engine::{
    Answer, Ask, DataStore, Engine, LoadError, LoadStage, Modifiers, Navigate, Navigation, PageEvent, PageHost, PageId,
    Policy, Script, World,
};
use webview2_com::Microsoft::Web::WebView2::Win32::*;
use webview2_com::*;
use windows::Win32::Foundation::*;
use windows::Win32::Graphics::Dwm::{DWMWA_USE_IMMERSIVE_DARK_MODE, DwmSetWindowAttribute};
use windows::Win32::Graphics::Gdi::{COLOR_WINDOW, DEFAULT_GUI_FONT, GetStockObject, HBRUSH};
use windows::Win32::System::Registry::{HKEY_CURRENT_USER, RRF_RT_REG_DWORD, RegGetValueW};
use windows::Win32::System::Diagnostics::Debug::MessageBeep;
use windows::Win32::UI::Controls::EM_SETSEL;
use windows::Win32::UI::Input::KeyboardAndMouse::*;
use windows::Win32::System::Com::{COINIT_APARTMENTTHREADED, CoInitializeEx};
use windows::Win32::System::LibraryLoader::GetModuleHandleW;
use windows::Win32::UI::HiDpi::{DPI_AWARENESS_CONTEXT_PER_MONITOR_AWARE_V2, SetProcessDpiAwarenessContext};
use windows::Win32::UI::WindowsAndMessaging::*;
use windows::core::{BOOL, HSTRING, Interface, PCWSTR, PWSTR, w};

const NAME: &str = "[savannah]";

/// The engine: one WebView2 environment, its user data in the world's
/// folder, and a WebView2 profile per data store, as Search keeps one
/// WKWebsiteDataStore per profile.
pub struct WebView2 {
    environment: ICoreWebView2Environment,
    window: HWND,
    next: u64,
}

impl WebView2 {
    fn new(window: HWND, data: &Path) -> windows::core::Result<Self> {
        let data = data.to_string_lossy().into_owned();
        let options = CoreWebView2EnvironmentOptions::default();
        // Crash dumps stay on this machine instead of going to Microsoft,
        // and Chromium's own traffic that no page asked for is off: its
        // background fetches, component updates, domain reliability
        // reports and hyperlink-auditing pings (README, Privacy).
        unsafe {
            options.set_is_custom_crash_reporting_enabled(true);
            options.set_additional_browser_arguments(
                "--disable-background-networking --disable-component-update --disable-domain-reliability --no-pings".into(),
            );
        }
        let options: ICoreWebView2EnvironmentOptions = options.into();
        let (tx, rx) = mpsc::channel();
        CreateCoreWebView2EnvironmentCompletedHandler::wait_for_async_operation(
            Box::new(move |handler| unsafe {
                CreateCoreWebView2EnvironmentWithOptions(PCWSTR::null(), &HSTRING::from(data), &options, &handler)
                    .map_err(webview2_com::Error::WindowsError)
            }),
            Box::new(move |result, environment| {
                result?;
                tx.send(environment.ok_or_else(|| windows::core::Error::from(E_POINTER))).expect("the receiver waits");
                Ok(())
            }),
        )
        .map_err(to_windows)?;
        let environment = rx.recv().map_err(|_| windows::core::Error::from(E_FAIL))??;
        Ok(WebView2 { environment, window, next: 0 })
    }

    fn controller(&self, store: &DataStore) -> windows::core::Result<ICoreWebView2Controller> {
        let environment = self.environment.cast::<ICoreWebView2Environment10>()?;
        let options = unsafe { environment.CreateCoreWebView2ControllerOptions()? };
        let (name, private) = match store {
            DataStore::Profile(name) => (name.clone(), false),
            DataStore::Private(n) => (format!("private-{n}"), true),
        };
        unsafe {
            options.SetProfileName(&HSTRING::from(name))?;
            options.SetIsInPrivateModeEnabled(private)?;
        }
        let window = self.window;
        let (tx, rx) = mpsc::channel();
        CreateCoreWebView2ControllerCompletedHandler::wait_for_async_operation(
            Box::new(move |handler| unsafe {
                environment
                    .CreateCoreWebView2ControllerWithOptions(window, &options, &handler)
                    .map_err(webview2_com::Error::WindowsError)
            }),
            Box::new(move |result, controller| {
                result?;
                tx.send(controller.ok_or_else(|| windows::core::Error::from(E_POINTER))).expect("the receiver waits");
                Ok(())
            }),
        )
        .map_err(to_windows)?;
        rx.recv().map_err(|_| windows::core::Error::from(E_FAIL))?
    }
}

fn to_windows(e: webview2_com::Error) -> windows::core::Error {
    match e {
        webview2_com::Error::WindowsError(e) => e,
        _ => windows::core::Error::from(E_FAIL),
    }
}

impl Engine for WebView2 {
    type Page = WebView2Page;

    fn open(&mut self, store: &DataStore, host: Rc<dyn PageHost>) -> WebView2Page {
        self.next += 1;
        let controller = self.controller(store).expect("WebView2 makes a page for a live window");
        WebView2Page::wire(PageId(self.next), controller, host).expect("WebView2 takes its handlers")
    }

    fn clear(&mut self, _store: &DataStore, _since_unix: Option<u64>) {
        // Milestone 3 (History › Clear…): the profile's ClearBrowsingData.
    }

    fn name(&self) -> &'static str {
        "WebView2"
    }
}

pub struct WebView2Page {
    id: PageId,
    controller: ICoreWebView2Controller,
    view: ICoreWebView2,
}

fn text(p: PWSTR) -> String {
    take_pwstr(p)
}

// WebView2's getters fill an out-parameter: these read one.
fn string(get: impl FnOnce(*mut PWSTR) -> windows::core::Result<()>) -> windows::core::Result<String> {
    let mut p = PWSTR::null();
    get(&mut p)?;
    Ok(text(p))
}

fn flag(get: impl FnOnce(*mut BOOL) -> windows::core::Result<()>) -> windows::core::Result<bool> {
    let mut b = BOOL::default();
    get(&mut b)?;
    Ok(b.as_bool())
}

impl WebView2Page {
    fn wire(id: PageId, controller: ICoreWebView2Controller, host: Rc<dyn PageHost>) -> windows::core::Result<Self> {
        let view = unsafe { controller.CoreWebView2()? };
        let mut token = Default::default();
        unsafe {
            // SmartScreen sends the addresses you visit to Microsoft.
            if let Ok(settings) = view.Settings().and_then(|s| s.cast::<ICoreWebView2Settings8>()) {
                let _ = settings.SetIsReputationCheckingRequired(false);
                // Forms and passwords are the port's own (passwords crate).
                let _ = settings.SetIsGeneralAutofillEnabled(false);
                let _ = settings.SetIsPasswordAutosaveEnabled(false);
            }
            let h = host.clone();
            view.add_HistoryChanged(
                &HistoryChangedEventHandler::create(Box::new(move |sender, _| {
                    if let Some(sender) = sender {
                        let (back, forward) = (flag(|b| sender.CanGoBack(b))?, flag(|b| sender.CanGoForward(b))?);
                        h.event(id, PageEvent::History { back, forward });
                        // WebView2 can say it a beat before its list has the
                        // new entry: asked again once it has settled.
                        let h = h.clone();
                        later(0.2, Box::new(move || {
                            if let (Ok(back), Ok(forward)) = (flag(|b| sender.CanGoBack(b)), flag(|b| sender.CanGoForward(b))) {
                                h.event(id, PageEvent::History { back, forward });
                            }
                        }));
                    }
                    Ok(())
                })),
                &mut token,
            )?;
            // The browser's keys, while the page has the keyboard: WebView2
            // asks before the page sees them.
            controller.add_AcceleratorKeyPressed(
                &AcceleratorKeyPressedEventHandler::create(Box::new(move |sender, args| {
                    let (Some(sender), Some(args)) = (sender, args) else { return Ok(()) };
                    let mut kind = COREWEBVIEW2_KEY_EVENT_KIND::default();
                    args.KeyEventKind(&mut kind)?;
                    if kind != COREWEBVIEW2_KEY_EVENT_KIND_KEY_DOWN && kind != COREWEBVIEW2_KEY_EVENT_KIND_SYSTEM_KEY_DOWN {
                        return Ok(());
                    }
                    let mut vk = 0u32;
                    args.VirtualKey(&mut vk)?;
                    let mut parent = HWND::default();
                    sender.ParentWindow(&mut parent)?;
                    if let (Some(command), Some(w)) = (pressed(vk), window_of(parent)) {
                        args.SetHandled(true)?;
                        // After WebView2's own event, never inside it.
                        later(0.0, Box::new(move || act(|b| b.command(w, command))));
                    }
                    Ok(())
                })),
                &mut token,
            )?;
            let h = host.clone();
            view.add_DocumentTitleChanged(
                &DocumentTitleChangedEventHandler::create(Box::new(move |sender, _| {
                    if let Some(sender) = sender {
                        h.event(id, PageEvent::Title(string(|p| sender.DocumentTitle(p))?));
                    }
                    Ok(())
                })),
                &mut token,
            )?;
            let h = host.clone();
            view.add_SourceChanged(
                &SourceChangedEventHandler::create(Box::new(move |sender, _| {
                    if let Some(sender) = sender {
                        h.event(id, PageEvent::Url(string(|p| sender.Source(p))?));
                    }
                    Ok(())
                })),
                &mut token,
            )?;
            let h = host.clone();
            view.add_ContentLoading(
                &ContentLoadingEventHandler::create(Box::new(move |_, _| {
                    h.event(id, PageEvent::Load(LoadStage::Committed));
                    h.event(id, PageEvent::Progress(0.5));
                    Ok(())
                })),
                &mut token,
            )?;
            // WebView2 leaves Source empty for some pages (a data: URL's);
            // then the page is where its navigation said it was going.
            let going = Rc::new(RefCell::new(String::new()));
            let h = host.clone();
            let went = going.clone();
            view.add_NavigationCompleted(
                &NavigationCompletedEventHandler::create(Box::new(move |sender, args| {
                    let Some(args) = args else { return Ok(()) };
                    // HistoryChanged can come before the list has the new
                    // entry; a finished navigation says it for certain.
                    if let Some(s) = &sender {
                        let (back, forward) = (flag(|b| s.CanGoBack(b))?, flag(|b| s.CanGoForward(b))?);
                        h.event(id, PageEvent::History { back, forward });
                    }
                    if flag(|b| args.IsSuccess(b))? {
                        let source = sender.map(|s| string(|p| s.Source(p))).transpose()?.unwrap_or_default();
                        if source.is_empty() {
                            h.event(id, PageEvent::Url(went.borrow().clone()));
                        }
                        h.event(id, PageEvent::Progress(1.0));
                        h.event(id, PageEvent::Load(LoadStage::Finished));
                    } else {
                        let url = sender.map(|s| string(|p| s.Source(p))).transpose()?.unwrap_or_default();
                        let mut status = COREWEBVIEW2_WEB_ERROR_STATUS::default();
                        args.WebErrorStatus(&mut status)?;
                        let error = match status {
                            COREWEBVIEW2_WEB_ERROR_STATUS_OPERATION_CANCELED => LoadError::Cancelled,
                            COREWEBVIEW2_WEB_ERROR_STATUS_HOST_NAME_NOT_RESOLVED => LoadError::NameNotResolved,
                            COREWEBVIEW2_WEB_ERROR_STATUS_CANNOT_CONNECT => LoadError::CannotConnect,
                            COREWEBVIEW2_WEB_ERROR_STATUS_TIMEOUT => LoadError::TimedOut,
                            status => LoadError::Other(format!("WebErrorStatus {}", status.0)),
                        };
                        h.event(id, PageEvent::Failed { url, error });
                    }
                    Ok(())
                })),
                &mut token,
            )?;
            // NavigationStarting has no deferral, so the browser answers on
            // the spot (see `Ask`); an answer not given counts as Allow, so
            // a host that forgets never leaves a page hanging.
            let h = host;
            view.add_NavigationStarting(
                &NavigationStartingEventHandler::create(Box::new(move |sender, args| {
                    let Some(args) = args else { return Ok(()) };
                    let url = string(|p| args.Uri(p))?;
                    *going.borrow_mut() = url.clone();
                    let navigation = Navigation {
                        url,
                        main_frame: true,
                        user_gesture: flag(|b| args.IsUserInitiated(b))?,
                        modifiers: Modifiers::default(),
                        method: "GET".into(),
                    };
                    h.event(id, PageEvent::Load(LoadStage::Started));
                    h.event(id, PageEvent::Progress(0.1));
                    let answer = Rc::new(RefCell::new(None));
                    let into = answer.clone();
                    h.ask(id, Ask::Navigate(navigation, Answer::new(move |p| *into.borrow_mut() = Some(p))));
                    let decided = answer.borrow_mut().take();
                    match decided {
                        None | Some(Policy::Allow) => {}
                        Some(Policy::Cancel) | Some(Policy::Download) => args.SetCancel(true)?,
                        Some(Policy::Redirect(to)) => {
                            args.SetCancel(true)?;
                            if let Some(sender) = sender {
                                sender.Navigate(&HSTRING::from(to))?;
                            }
                        }
                    }
                    Ok(())
                })),
                &mut token,
            )?;
        }
        Ok(WebView2Page { id, controller, view })
    }
}

impl Navigate for WebView2Page {
    fn id(&self) -> PageId {
        self.id
    }
    fn load(&self, url: &str) {
        let _ = unsafe { self.view.Navigate(&HSTRING::from(url)) };
    }
    fn load_html(&self, html: &str, _base: &str) {
        // A base address needs the custom scheme of milestone 2.
        let _ = unsafe { self.view.NavigateToString(&HSTRING::from(html)) };
    }
    fn reload(&self, _from_origin: bool) {
        // From origin: milestone 2 reloads with Cache-Control: no-cache.
        let _ = unsafe { self.view.Reload() };
    }
    fn stop(&self) {
        let _ = unsafe { self.view.Stop() };
    }
    fn back(&self) {
        let _ = unsafe { self.view.GoBack() };
    }
    fn forward(&self) {
        let _ = unsafe { self.view.GoForward() };
    }
    fn url(&self) -> Option<String> {
        string(|p| unsafe { self.view.Source(p) }).ok()
    }
    fn title(&self) -> Option<String> {
        string(|p| unsafe { self.view.DocumentTitle(p) }).ok()
    }
}

impl Script for WebView2Page {
    /// Through the DevTools protocol, which WebView2 lets its host speak:
    /// ExecuteScript runs only in the page's world and says nothing of an
    /// exception, where `Page.createIsolatedWorld` gives the browser a
    /// world of its own, as Search's is (Web.world), and `Runtime.evaluate`
    /// says when a script threw.
    fn evaluate(&self, js: &str, world: World, done: Answer<std::result::Result<String, String>>) {
        let js = js.to_owned();
        match world {
            World::Page => evaluate_in(&self.view, &js, None, done),
            World::Own => {
                let view = self.view.clone();
                cdp(&self.view, "Page.getFrameTree", json!({}), move |tree| {
                    let frame = match tree.and_then(|t| text_at(&t, "/frameTree/frame/id")) {
                        Ok(frame) => frame,
                        Err(e) => return done.give(Err(e)),
                    };
                    let again = view.clone();
                    let params = json!({ "frameId": frame, "worldName": "savannah" });
                    cdp(&view, "Page.createIsolatedWorld", params, move |made| {
                        match made.and_then(|m| m.pointer("/executionContextId").cloned().ok_or_else(|| "no world".into())) {
                            Ok(context) => evaluate_in(&again, &js, Some(context), done),
                            Err(e) => done.give(Err(e)),
                        }
                    });
                });
            }
        }
    }
}

fn text_at(value: &Value, at: &str) -> std::result::Result<String, String> {
    value.pointer(at).and_then(Value::as_str).map(str::to_owned).ok_or_else(|| format!("no {at}"))
}

/// One DevTools call, its answer parsed.
fn cdp(view: &ICoreWebView2, method: &str, params: Value, then: impl FnOnce(std::result::Result<Value, String>) + 'static) {
    let handler = CallDevToolsProtocolMethodCompletedHandler::create(Box::new(move |result, json| {
        then(result.map_err(|e| e.message()).and_then(|()| serde_json::from_str(&json).map_err(|e| e.to_string())));
        Ok(())
    }));
    let _ = unsafe { view.CallDevToolsProtocolMethod(&HSTRING::from(method), &HSTRING::from(params.to_string()), &handler) };
}

/// The script's value as JSON, in the page's world or in `context`.
fn evaluate_in(view: &ICoreWebView2, js: &str, context: Option<Value>, done: Answer<std::result::Result<String, String>>) {
    let mut params = json!({ "expression": js, "returnByValue": true });
    if let Some(context) = context {
        params["contextId"] = context;
    }
    cdp(view, "Runtime.evaluate", params, move |answer| {
        done.give(answer.and_then(|a| {
            if let Some(thrown) = a.get("exceptionDetails") {
                let said = thrown.pointer("/exception/description").or_else(|| thrown.get("text"));
                return Err(said.and_then(Value::as_str).unwrap_or("A JavaScript exception occurred").to_owned());
            }
            // undefined has no value; the Mac's bench says null for it.
            Ok(a.pointer("/result/value").map_or_else(|| "null".into(), Value::to_string))
        }))
    });
}

/// The hidden window that runs the bench's messages and timers, and where
/// a page waits before it is placed in a window of its own.
static ROOM: AtomicIsize = AtomicIsize::new(0);
/// Requests from the bench, waiting for the window's thread.
static JOBS: Mutex<VecDeque<Job>> = Mutex::new(VecDeque::new());
/// A knock: the bench has a job waiting.
const WM_BENCH: u32 = WM_APP + 1;

const BACK: i32 = 101;
const FORWARD: i32 = 102;
const RELOAD: i32 = 103;
const NEW_TAB: i32 = 104;
const COLUMN: i32 = 110;
const FIELD: i32 = 111;
/// The column's width and the toolbar's height, in pixels.
const SIDE: i32 = 220;
const BAR: i32 = 36;

type Dispatch = Box<dyn Fn(Job)>;
type Soon = Box<dyn FnOnce()>;

/// One window's controls: the column of tabs, the field and its buttons,
/// and the page in front, the only one of the window's pages it shows.
struct Chrome {
    window: HWND,
    column: HWND,
    field: HWND,
    back: HWND,
    forward: HWND,
    reload: HWND,
    new_tab: HWND,
    rows: RefCell<Vec<savannah_core::Row>>,
    shown: RefCell<Option<ICoreWebView2Controller>>,
}

thread_local! {
    static BENCH: RefCell<Option<Dispatch>> = const { RefCell::new(None) };
    static BROWSER: RefCell<Weak<RefCell<Browser<WebView2>>>> = const { RefCell::new(Weak::new()) };
    static CHROME: RefCell<HashMap<WindowId, Rc<Chrome>>> = RefCell::new(HashMap::new());
    static LATER: RefCell<HashMap<usize, Soon>> = RefCell::new(HashMap::new());
    static NEXT: Cell<usize> = const { Cell::new(1) };
}

fn room() -> HWND {
    HWND(ROOM.load(Ordering::SeqCst) as *mut _)
}

/// `then`, `seconds` from now, on the window's thread.
fn later(seconds: f64, then: Soon) {
    let id = NEXT.with(|n| n.replace(n.get() + 1));
    LATER.with(|l| l.borrow_mut().insert(id, then));
    let ms = (seconds.max(0.0) * 1000.0).round() as u32;
    unsafe { SetTimer(Some(room()), id, ms, None) };
}

fn busy() -> bool {
    BROWSER.with(|b| b.borrow().upgrade().is_some_and(|b| b.try_borrow_mut().is_err()))
}

/// `then` now, or once the browser is free: WebView2 runs the message loop
/// while it makes a page, and what comes in then waits for it to finish.
fn when_free(then: Soon) {
    if busy() { later(0.01, then) } else { then() }
}

/// Something you did, handed to the browser.
fn act(f: impl FnOnce(&mut Browser<WebView2>)) {
    let Some(b) = BROWSER.with(|b| b.borrow().upgrade()) else { return };
    if let Ok(mut b) = b.try_borrow_mut() {
        f(&mut b);
    }
}

fn chrome(w: WindowId) -> Option<Rc<Chrome>> {
    CHROME.with(|c| c.borrow().get(&w).cloned())
}

fn window_of(hwnd: HWND) -> Option<WindowId> {
    let top = unsafe { GetAncestor(hwnd, GA_ROOT) };
    CHROME.with(|c| c.borrow().iter().find(|(_, x)| x.window == top || x.window == hwnd).map(|(w, _)| *w))
}

/// GTK's name for a virtual key, the names commands.rs uses.
fn key_name(vk: u32) -> Option<&'static str> {
    const LETTERS: [&str; 26] =
        ["a", "b", "c", "d", "e", "f", "g", "h", "i", "j", "k", "l", "m", "n", "o", "p", "q", "r", "s", "t", "u", "v", "w", "x", "y", "z"];
    const DIGITS: [&str; 10] = ["0", "1", "2", "3", "4", "5", "6", "7", "8", "9"];
    let vk16 = VIRTUAL_KEY(vk as u16);
    Some(match vk {
        0x41..=0x5A => LETTERS[(vk - 0x41) as usize],
        0x30..=0x39 => DIGITS[(vk - 0x30) as usize],
        _ if vk16 == VK_LEFT => "Left",
        _ if vk16 == VK_RIGHT => "Right",
        _ if vk16 == VK_F4 => "F4",
        _ if vk16 == VK_F5 => "F5",
        _ if vk16 == VK_F6 => "F6",
        _ if vk16 == VK_PRIOR => "Page_Up",
        _ if vk16 == VK_NEXT => "Page_Down",
        _ if vk16 == VK_TAB => "Tab",
        _ if vk16 == VK_OEM_4 => "bracketleft",
        _ if vk16 == VK_OEM_6 => "bracketright",
        _ => return None,
    })
}

/// The command the key going down now means, with the modifiers held.
fn pressed(vk: u32) -> Option<Command> {
    let held = |k: VIRTUAL_KEY| unsafe { GetKeyState(k.0 as i32) } < 0;
    command_for(Key { ctrl: held(VK_CONTROL), shift: held(VK_SHIFT), alt: held(VK_MENU), name: key_name(vk)? })
}

/// Light or dark as Windows says for apps; the title bar follows it. The
/// pages follow it by themselves (WebView2's PreferredColorScheme, Auto).
fn follow_theme(window: HWND) {
    let mut light = 1u32;
    let mut size = std::mem::size_of::<u32>() as u32;
    let _ = unsafe {
        RegGetValueW(
            HKEY_CURRENT_USER,
            w!("Software\\Microsoft\\Windows\\CurrentVersion\\Themes\\Personalize"),
            w!("AppsUseLightTheme"),
            RRF_RT_REG_DWORD,
            None,
            Some((&raw mut light).cast()),
            Some(&mut size),
        )
    };
    let dark = BOOL::from(light == 0);
    let _ = unsafe {
        DwmSetWindowAttribute(window, DWMWA_USE_IMMERSIVE_DARK_MODE, (&raw const dark).cast(), std::mem::size_of::<BOOL>() as u32)
    };
}

fn page_bounds(window: HWND) -> RECT {
    let mut r = RECT::default();
    let _ = unsafe { GetClientRect(window, &mut r) };
    RECT { left: SIDE, top: BAR, right: r.right.max(SIDE), bottom: r.bottom.max(BAR) }
}

fn layout(c: &Chrome) {
    let mut r = RECT::default();
    let _ = unsafe { GetClientRect(c.window, &mut r) };
    let place = |h: HWND, x: i32, y: i32, wide: i32, high: i32| unsafe {
        let _ = MoveWindow(h, x, y, wide, high, true);
    };
    place(c.column, 0, 0, SIDE, r.bottom);
    let mut x = SIDE + 4;
    for b in [c.back, c.forward, c.reload] {
        place(b, x, 4, 32, BAR - 8);
        x += 34;
    }
    place(c.new_tab, r.right - 36, 4, 32, BAR - 8);
    place(c.field, x + 4, 6, (r.right - 44 - x).max(40), BAR - 12);
    if let Some(shown) = c.shown.borrow().as_ref() {
        let _ = unsafe { shown.SetBounds(page_bounds(c.window)) };
    }
}

fn wide(text: &str) -> HSTRING {
    HSTRING::from(text)
}

fn make(w: WindowId) -> windows::core::Result<Rc<Chrome>> {
    unsafe {
        let instance = GetModuleHandleW(None)?;
        let window = CreateWindowExW(
            WINDOW_EX_STYLE::default(),
            w!("savannah"),
            &wide(NAME),
            WS_OVERLAPPEDWINDOW | WS_CLIPCHILDREN,
            CW_USEDEFAULT,
            CW_USEDEFAULT,
            1100,
            760,
            None,
            None,
            Some(instance.into()),
            None,
        )?;
        let font = GetStockObject(DEFAULT_GUI_FONT);
        let child = |class: PCWSTR, text: &str, style: u32, id: i32| -> windows::core::Result<HWND> {
            let h = CreateWindowExW(
                WINDOW_EX_STYLE::default(),
                class,
                &wide(text),
                WS_CHILD | WS_VISIBLE | WINDOW_STYLE(style),
                0,
                0,
                0,
                0,
                Some(window),
                Some(HMENU(id as isize as *mut _)),
                Some(instance.into()),
                None,
            )?;
            SendMessageW(h, WM_SETFONT, Some(WPARAM(font.0 as usize)), Some(LPARAM(1)));
            Ok(h)
        };
        let button = BS_PUSHBUTTON as u32;
        let c = Chrome {
            window,
            column: child(w!("LISTBOX"), "", (LBS_NOTIFY as u32) | WS_VSCROLL.0 | WS_BORDER.0 | (LBS_NOINTEGRALHEIGHT as u32), COLUMN)?,
            field: child(w!("EDIT"), "", (ES_AUTOHSCROLL as u32) | WS_BORDER.0 | WS_TABSTOP.0, FIELD)?,
            back: child(w!("BUTTON"), "\u{2190}", button, BACK)?,
            forward: child(w!("BUTTON"), "\u{2192}", button, FORWARD)?,
            reload: child(w!("BUTTON"), "\u{21BB}", button, RELOAD)?,
            new_tab: child(w!("BUTTON"), "+", button, NEW_TAB)?,
            rows: RefCell::default(),
            shown: RefCell::default(),
        };
        follow_theme(window);
        layout(&c);
        let c = Rc::new(c);
        CHROME.with(|all| all.borrow_mut().insert(w, c.clone()));
        Ok(c)
    }
}

fn ensure(w: WindowId) -> Option<Rc<Chrome>> {
    chrome(w).or_else(|| make(w).inspect_err(|e| eprintln!("window: {e}")).ok())
}

/// The windows. On a test run none is put on a screen, as a hidden probe's
/// aren't on the Mac: their pages still load and lay out.
struct Screen {
    testing: bool,
    exit_after_load: bool,
    loaded: Cell<bool>,
}

impl Shell<WebView2Page> for Screen {
    fn placed(&self, window: WindowId, page: &WebView2Page) {
        if let Some(c) = ensure(window) {
            unsafe {
                let _ = page.controller.SetParentWindow(c.window);
                let _ = page.controller.SetIsVisible(false);
            }
        }
    }

    fn removed(&self, page: &WebView2Page) {
        CHROME.with(|all| {
            for c in all.borrow().values() {
                let mut shown = c.shown.borrow_mut();
                if shown.as_ref() == Some(&page.controller) {
                    *shown = None;
                }
            }
        });
        let _ = unsafe { page.controller.Close() };
    }

    fn redraw(&self, w: WindowId, view: &View<WebView2Page>) {
        let Some(c) = ensure(w) else { return };
        let next = view.page.map(|p| p.controller.clone());
        if *c.shown.borrow() != next {
            unsafe {
                if let Some(old) = c.shown.borrow().as_ref() {
                    let _ = old.SetIsVisible(false);
                }
                if let Some(new) = &next {
                    let _ = new.SetBounds(page_bounds(c.window));
                    let _ = new.SetIsVisible(true);
                }
            }
            *c.shown.borrow_mut() = next;
        }
        if *c.rows.borrow() != view.rows {
            unsafe {
                SendMessageW(c.column, LB_RESETCONTENT, None, None);
                for (i, r) in view.rows.iter().enumerate() {
                    let words = if !r.title.is_empty() {
                        r.title.clone()
                    } else if !r.url.is_empty() {
                        r.url.clone()
                    } else {
                        "New Tab".into()
                    };
                    let words = if r.private { format!("\u{1F512} {words}") } else { words };
                    let text = wide(&words);
                    SendMessageW(c.column, LB_ADDSTRING, None, Some(LPARAM(text.as_ptr() as isize)));
                    if r.active {
                        SendMessageW(c.column, LB_SETCURSEL, Some(WPARAM(i)), None);
                    }
                }
            }
            *c.rows.borrow_mut() = view.rows.clone();
        }
        unsafe {
            // What you are typing stays until you go or leave the field.
            if GetFocus() != c.field || view.address.is_empty() {
                let _ = SetWindowTextW(c.field, &wide(&view.address));
            }
            let _ = EnableWindow(c.back, view.can_back);
            let _ = EnableWindow(c.forward, view.can_forward);
            let _ = SetWindowTextW(c.window, &wide(if view.title.is_empty() { NAME } else { &view.title }));
            if !view.open {
                let _ = ShowWindow(c.window, SW_HIDE);
            } else if !self.testing && !IsWindowVisible(c.window).as_bool() {
                let _ = ShowWindow(c.window, SW_SHOW);
            }
        }
        if !view.loading && !view.address.is_empty() && view.page.is_some() && !self.loaded.replace(true) {
            // The page's title as it is now: its own event may be a turn behind.
            let title = view.page.and_then(|p| p.title()).unwrap_or_default();
            println!("loaded\t{}\t{title}", view.address);
            if self.exit_after_load {
                self.quit();
            }
        }
    }

    fn focus_field(&self, w: WindowId) {
        if let Some(c) = ensure(w) {
            unsafe {
                let _ = SetFocus(Some(c.field));
                SendMessageW(c.field, EM_SETSEL, Some(WPARAM(0)), Some(LPARAM(-1)));
            }
        }
    }

    fn later(&self, seconds: f64, then: Box<dyn FnOnce()>) {
        later(seconds, then);
    }

    fn quit(&self) {
        unsafe { PostQuitMessage(0) };
    }
}

/// A window's messages: its controls, its size, its closing.
unsafe extern "system" fn procedure(window: HWND, message: u32, w: WPARAM, l: LPARAM) -> LRESULT {
    let id = window_of(window);
    match (message, id) {
        (WM_SIZE, Some(id)) => {
            if let Some(c) = chrome(id) {
                layout(&c);
            }
            LRESULT(0)
        }
        (WM_COMMAND, Some(id)) => {
            let (control, note) = ((w.0 & 0xFFFF) as i32, ((w.0 >> 16) & 0xFFFF) as u32);
            let command = match control {
                BACK => Some(Command::Back),
                FORWARD => Some(Command::Forward),
                RELOAD => Some(Command::Reload),
                NEW_TAB => Some(Command::NewTab),
                _ => None,
            };
            if let Some(command) = command {
                act(|b| b.command(id, command));
            } else if control == COLUMN && note == LBN_SELCHANGE {
                let picked = chrome(id).and_then(|c| {
                    let i = unsafe { SendMessageW(c.column, LB_GETCURSEL, None, None) }.0;
                    c.rows.borrow().get(usize::try_from(i).ok()?).map(|r| r.id.clone())
                });
                if let Some(tab) = picked {
                    act(|b| b.select(&tab));
                }
            }
            LRESULT(0)
        }
        (WM_ACTIVATE, Some(id)) => {
            if (w.0 & 0xFFFF) as u32 != WA_INACTIVE {
                act(|b| b.set_front(id));
            }
            LRESULT(0)
        }
        (WM_SETTINGCHANGE, _) => {
            follow_theme(window);
            unsafe { DefWindowProcW(window, message, w, l) }
        }
        // Closing a window keeps its tabs for when it comes back; closing
        // the last one ends the app, as Windows apps do.
        (WM_CLOSE, Some(id)) => {
            act(|b| {
                b.close_window(id);
                if b.open_windows() == 0 {
                    b.quit_app();
                }
            });
            LRESULT(0)
        }
        _ => unsafe { DefWindowProcW(window, message, w, l) },
    }
}

/// The room's messages: the bench's knocks and the timers.
unsafe extern "system" fn room_procedure(window: HWND, message: u32, w: WPARAM, l: LPARAM) -> LRESULT {
    match message {
        WM_TIMER => {
            let _ = unsafe { KillTimer(Some(window), w.0) };
            if let Some(then) = LATER.with(|l| l.borrow_mut().remove(&w.0)) {
                when_free(then);
            }
            LRESULT(0)
        }
        WM_BENCH => {
            let jobs: Vec<Job> = JOBS.lock().map(|mut q| q.drain(..).collect()).unwrap_or_default();
            for job in jobs {
                when_free(Box::new(move || {
                    BENCH.with(|b| {
                        if let Some(dispatch) = b.borrow().as_ref() {
                            dispatch(job);
                        }
                    })
                }));
            }
            LRESULT(0)
        }
        _ => unsafe { DefWindowProcW(window, message, w, l) },
    }
}

fn classes() -> windows::core::Result<HWND> {
    unsafe {
        let instance = GetModuleHandleW(None)?;
        let window = WNDCLASSW {
            lpfnWndProc: Some(procedure),
            hInstance: instance.into(),
            lpszClassName: w!("savannah"),
            hCursor: LoadCursorW(None, IDC_ARROW)?,
            hbrBackground: HBRUSH((COLOR_WINDOW.0 + 1) as isize as _),
            ..Default::default()
        };
        RegisterClassW(&window);
        let room = WNDCLASSW { lpfnWndProc: Some(room_procedure), hInstance: instance.into(), lpszClassName: w!("savannah-room"), ..Default::default() };
        RegisterClassW(&room);
        CreateWindowExW(
            WINDOW_EX_STYLE::default(),
            w!("savannah-room"),
            w!(""),
            WS_OVERLAPPED,
            0,
            0,
            800,
            600,
            None,
            None,
            Some(instance.into()),
            None,
        )
    }
}

/// Opens the bench on a test run; outside one it waits for its setting.
fn open_bench(place: &Place, browser: &Rc<RefCell<Browser<WebView2>>>) -> Option<Server> {
    if !place.testing() {
        return None;
    }
    let b = browser.clone();
    BENCH.with(|bench| *bench.borrow_mut() = Some(Box::new(move |job| savannah_bench::verbs::dispatch(&b, job))));
    let post = |job: Job| {
        if let Ok(mut q) = JOBS.lock() {
            q.push_back(job);
        }
        let _ = unsafe { PostMessageW(Some(room()), WM_BENCH, WPARAM(0), LPARAM(0)) };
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
    match start(&place, url.as_deref(), exit_after_load) {
        Ok(true) => ExitCode::SUCCESS,
        Ok(false) => ExitCode::FAILURE,
        Err(e) => {
            eprintln!("savannah-windows: {e}");
            ExitCode::FAILURE
        }
    }
}

/// A key the browser takes before the control with the focus does: its
/// commands, and Enter in the field.
fn intercept(message: &MSG) -> bool {
    if message.message != WM_KEYDOWN && message.message != WM_SYSKEYDOWN {
        return false;
    }
    let Some(w) = window_of(message.hwnd) else { return false };
    let vk = message.wParam.0 as u32;
    if VIRTUAL_KEY(vk as u16) == VK_RETURN && chrome(w).is_some_and(|c| c.field == message.hwnd) {
        let mut buffer = [0u16; 4096];
        let n = unsafe { GetWindowTextW(message.hwnd, &mut buffer) };
        let typed = String::from_utf16_lossy(&buffer[..n.max(0) as usize]);
        let mut went = false;
        act(|b| went = b.enter(w, &typed));
        if !went {
            let _ = unsafe { MessageBeep(MB_ICONWARNING) };
        }
        return true;
    }
    match pressed(vk) {
        Some(command) => {
            act(|b| b.command(w, command));
            true
        }
        None => false,
    }
}

fn start(place: &Place, url: Option<&str>, exit_after_load: bool) -> windows::core::Result<bool> {
    unsafe {
        CoInitializeEx(None, COINIT_APARTMENTTHREADED).ok()?;
        let _ = SetProcessDpiAwarenessContext(DPI_AWARENESS_CONTEXT_PER_MONITOR_AWARE_V2);
    }
    let hidden = classes()?;
    ROOM.store(hidden.0 as isize, Ordering::SeqCst);
    let screen = Rc::new(Screen { testing: place.testing(), exit_after_load, loaded: Cell::new(false) });
    let engine = WebView2::new(hidden, &place.file("WebView2"))?;
    let browser = Browser::new(engine, screen.clone(), place.testing(), Some(place.dir.clone()));
    BROWSER.with(|b| *b.borrow_mut() = Rc::downgrade(&browser));
    browser.borrow_mut().start(url);
    let server = open_bench(place, &browser);
    unsafe {
        let mut message = MSG::default();
        while GetMessageW(&mut message, None, 0, 0).as_bool() {
            if intercept(&message) {
                continue;
            }
            let _ = TranslateMessage(&message);
            DispatchMessageW(&message);
        }
    }
    // The bench closes with the app, taking its pipe with it.
    drop(server);
    BENCH.with(|b| b.borrow_mut().take());
    LATER.with(|l| l.borrow_mut().clear());
    CHROME.with(|c| c.borrow_mut().clear());
    drop(browser);
    Ok(!exit_after_load || screen.loaded.get())
}
