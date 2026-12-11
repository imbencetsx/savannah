//! A page on WebView2, under the engine seam (crates/engine), and the
//! Win32 window around it. Ports, for now, the part of Tab.swift's `Web`
//! that goes places, says where it is and runs a script; the rest of
//! `PageView` comes with milestone 2.

use std::cell::{Cell, RefCell};
use std::collections::{HashMap, VecDeque};
use std::path::Path;
use std::process::ExitCode;
use std::rc::Rc;
use std::sync::atomic::{AtomicIsize, Ordering};
use std::sync::{Mutex, mpsc};

use savannah_bench::{Job, Server, World as Place};
use serde_json::{Value, json};
use savannah_core::{Browser, Shell, Tab};
use savannah_engine::{
    Answer, Ask, DataStore, Engine, LoadError, LoadStage, Modifiers, Navigate, Navigation, PageEvent, PageHost, PageId,
    Policy, Script, World,
};
use webview2_com::Microsoft::Web::WebView2::Win32::*;
use webview2_com::*;
use windows::Win32::Foundation::*;
use windows::Win32::Graphics::Gdi::{COLOR_WINDOW, HBRUSH};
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

/// The window's handle, for the bench's thread to knock on.
static WINDOW: AtomicIsize = AtomicIsize::new(0);
/// Requests from the bench, waiting for the window's thread.
static JOBS: Mutex<VecDeque<Job>> = Mutex::new(VecDeque::new());
/// A knock: the bench has a job waiting.
const WM_BENCH: u32 = WM_APP + 1;

type Dispatch = Box<dyn Fn(Job)>;
type Soon = Box<dyn FnOnce()>;

thread_local! {
    // The window procedure has no other way to reach the page it sizes.
    static CONTROLLER: RefCell<Option<ICoreWebView2Controller>> = const { RefCell::new(None) };
    static BENCH: RefCell<Option<Dispatch>> = const { RefCell::new(None) };
    /// Whether the browser is in the middle of something: WebView2 runs
    /// the message loop while it makes a page, and what comes in then
    /// waits for it to finish.
    static BUSY: RefCell<Option<Rc<dyn Fn() -> bool>>> = const { RefCell::new(None) };
    static LATER: RefCell<HashMap<usize, Soon>> = RefCell::new(HashMap::new());
    static NEXT: Cell<usize> = const { Cell::new(1) };
}

fn window_handle() -> HWND {
    HWND(WINDOW.load(Ordering::SeqCst) as *mut _)
}

/// `then`, `seconds` from now, on the window's thread.
fn later(seconds: f64, then: Soon) {
    let id = NEXT.with(|n| n.replace(n.get() + 1));
    LATER.with(|l| l.borrow_mut().insert(id, then));
    let ms = (seconds.max(0.0) * 1000.0).round() as u32;
    unsafe { SetTimer(Some(window_handle()), id, ms, None) };
}

/// `then` now, or once the browser is free.
fn when_free(then: Soon) {
    if BUSY.with(|b| b.borrow().as_ref().is_some_and(|busy| busy())) {
        later(0.01, then);
    } else {
        then();
    }
}

/// The window: your tab's page fills it; the bench's pages are made in it
/// and kept hidden, alive and loading.
struct Window {
    window: HWND,
    exit_after_load: bool,
    loaded: Cell<bool>,
}

impl Shell<WebView2Page> for Window {
    fn placed(&self, page: &WebView2Page, shown: bool) {
        unsafe {
            let mut bounds = RECT::default();
            let _ = GetClientRect(self.window, &mut bounds);
            let _ = page.controller.SetBounds(bounds);
            let _ = page.controller.SetIsVisible(shown);
        }
        if shown {
            CONTROLLER.with(|c| *c.borrow_mut() = Some(page.controller.clone()));
        }
    }

    fn removed(&self, page: &WebView2Page) {
        let _ = unsafe { page.controller.Close() };
    }

    fn changed(&self, tab: &Tab<WebView2Page>, active: bool) {
        if !active {
            return;
        }
        let title = if tab.title.is_empty() { NAME } else { &tab.title };
        let _ = unsafe { SetWindowTextW(self.window, &HSTRING::from(title)) };
        if !tab.loading && tab.address.is_some() && !self.loaded.replace(true) {
            // The page's title as it is now: its own event may be a turn behind.
            println!("loaded\t{}\t{}", tab.address.as_deref().unwrap_or_default(), tab.page.title().unwrap_or_default());
            if let Some(failure) = &tab.failure {
                eprintln!("failed\t{failure}");
            }
            if self.exit_after_load {
                self.quit();
            }
        }
    }

    fn later(&self, seconds: f64, then: Box<dyn FnOnce()>) {
        later(seconds, then);
    }

    fn quit(&self) {
        let _ = unsafe { PostMessageW(Some(self.window), WM_CLOSE, WPARAM(0), LPARAM(0)) };
    }
}

unsafe extern "system" fn procedure(window: HWND, message: u32, w: WPARAM, l: LPARAM) -> LRESULT {
    match message {
        WM_SIZE => {
            CONTROLLER.with(|c| {
                if let Some(c) = c.borrow().as_ref() {
                    let mut bounds = RECT::default();
                    if unsafe { GetClientRect(window, &mut bounds) }.is_ok() {
                        let _ = unsafe { c.SetBounds(bounds) };
                    }
                }
            });
            LRESULT(0)
        }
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
        WM_DESTROY => {
            unsafe { PostQuitMessage(0) };
            LRESULT(0)
        }
        _ => unsafe { DefWindowProcW(window, message, w, l) },
    }
}

fn window() -> windows::core::Result<HWND> {
    unsafe {
        let instance = GetModuleHandleW(None)?;
        let class = WNDCLASSW {
            lpfnWndProc: Some(procedure),
            hInstance: instance.into(),
            lpszClassName: w!("savannah"),
            hCursor: LoadCursorW(None, IDC_ARROW)?,
            hbrBackground: HBRUSH((COLOR_WINDOW.0 + 1) as isize as _),
            ..Default::default()
        };
        RegisterClassW(&class);
        CreateWindowExW(
            WINDOW_EX_STYLE::default(),
            w!("savannah"),
            &HSTRING::from(NAME),
            WS_OVERLAPPEDWINDOW,
            CW_USEDEFAULT,
            CW_USEDEFAULT,
            1100,
            760,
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
        let window = HWND(WINDOW.load(Ordering::SeqCst) as *mut _);
        let _ = unsafe { PostMessageW(Some(window), WM_BENCH, WPARAM(0), LPARAM(0)) };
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
    // A test world starts on a blank page: a probe opens what it needs.
    let mut url = if place.testing() { "about:blank" } else { "https://example.com/" }.to_string();
    let mut exit_after_load = false;
    for arg in std::env::args().skip(1) {
        match arg.as_str() {
            "--exit-after-load" => exit_after_load = true,
            other => url = other.to_string(),
        }
    }
    match start(&place, &url, exit_after_load) {
        Ok(true) => ExitCode::SUCCESS,
        Ok(false) => ExitCode::FAILURE,
        Err(e) => {
            eprintln!("savannah-windows: {e}");
            ExitCode::FAILURE
        }
    }
}

fn start(place: &Place, url: &str, exit_after_load: bool) -> windows::core::Result<bool> {
    unsafe {
        CoInitializeEx(None, COINIT_APARTMENTTHREADED).ok()?;
        let _ = SetProcessDpiAwarenessContext(DPI_AWARENESS_CONTEXT_PER_MONITOR_AWARE_V2);
    }
    let hwnd = window()?;
    WINDOW.store(hwnd.0 as isize, Ordering::SeqCst);
    let shell = Rc::new(Window { window: hwnd, exit_after_load, loaded: Cell::new(false) });
    let engine = WebView2::new(hwnd, &place.file("WebView2"))?;
    let browser = Browser::new(engine, shell.clone(), place.testing());
    let b = browser.clone();
    BUSY.with(|busy| *busy.borrow_mut() = Some(Rc::new(move || b.try_borrow_mut().is_err())));
    browser.borrow_mut().open_tab(url, false, false, true);
    let server = open_bench(place, &browser);
    unsafe {
        let _ = ShowWindow(hwnd, SW_SHOW);
        let mut message = MSG::default();
        while GetMessageW(&mut message, None, 0, 0).as_bool() {
            let _ = TranslateMessage(&message);
            DispatchMessageW(&message);
        }
    }
    // The bench closes with the app, taking its pipe with it.
    drop(server);
    BENCH.with(|b| b.borrow_mut().take());
    BUSY.with(|b| b.borrow_mut().take());
    LATER.with(|l| l.borrow_mut().clear());
    CONTROLLER.with(|c| *c.borrow_mut() = None);
    drop(browser);
    Ok(!exit_after_load || shell.loaded.get())
}
