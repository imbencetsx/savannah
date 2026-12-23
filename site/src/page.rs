//! Everything on the page but the window: the headings, the newest release
//! and what's in it, what a site sees, and the sky at the foot.
use crate::demo;
use crate::dom::*;
use crate::gl::{hex, Painter, Scene};
use js_sys::{Array, Reflect};
use std::cell::{Cell, RefCell};
use wasm_bindgen::{closure::Closure, JsCast, JsValue};
use web_sys::{Element, IntersectionObserver, IntersectionObserverEntry};

thread_local! {
    static FOOT: RefCell<Option<Painter>> = const { RefCell::new(None) };
}

/// Each heading puffs up letter by letter as you reach it, on the app's own
/// spring (style.css).
fn letters() {
    for h in all("h1, h2") { let it = h.clone(); seen(&h, move |inside| if inside { class(&it, "in", true); }); }
}

/// The terminal's commands type themselves once you reach them, and each
/// answer follows its own.
fn terminal() {
    let Some(term) = one(".term") else { return };
    if matches("(prefers-reduced-motion: reduce)") { return; }
    let lines = inside(&term, "pre > span");
    for l in &lines { class(l, "wait", true); }
    let done = Cell::new(false);
    seen(&term.clone(), move |inside| if inside && !done.replace(true) {
        let lines = lines.clone();
        wasm_bindgen_futures::spawn_local(async move {
            for l in lines {
                class(&l, "wait", false);
                if l.class_name().contains('u') {
                    let words: Vec<char> = l.text_content().unwrap_or_default().chars().collect();
                    let many = (words.len() / 40).max(1);
                    for n in (1..=words.len()).step_by(many).chain([words.len()]) {
                        l.set_text_content(Some(&words[..n].iter().collect::<String>()));
                        demo::wait(22).await;
                    }
                    demo::wait(420).await;
                } else { demo::wait(650).await; }
            }
        });
    });
}

fn text(css: &str, words: &str) { for e in all(css) { e.set_text_content(Some(words)); } }
fn get(of: &JsValue, name: &str) -> JsValue { Reflect::get(of, &name.into()).unwrap_or(JsValue::UNDEFINED) }

/// The newest release, as the app's own updater finds it. The page is built
/// with the one of its day, so nothing waits on this.
async fn release() -> Option<()> {
    let got = wasm_bindgen_futures::JsFuture::from(window().fetch_with_str("https://api.github.com/repos/imbencetsx/savannah/releases/latest")).await.ok()?;
    let got: web_sys::Response = got.dyn_into().ok()?;
    if !got.ok() { return None; }
    let all_ = wasm_bindgen_futures::JsFuture::from(got.json().ok()?).await.ok()?;
    for a in Array::from(&get(&all_, "assets")).iter() {
        let (name, url) = (get(&a, "name").as_string()?, get(&a, "browser_download_url").as_string()?);
        if !url.starts_with("https://github.com/imbencetsx/savannah/") { continue; }
        for (end, which) in [("-arm64.dmg", "arm"), ("-x86_64.dmg", "intel")] {
            if let Some(version) = name.strip_suffix(end).and_then(|n| n.strip_prefix("Savannah-")) {
                for link in all(&format!("a[data-get={which}]")) { let _ = link.set_attribute("href", &url); }
                if which == "arm" {
                    text("[data-version]", version);
                    if let Some(size) = get(&a, "size").as_f64() { text("[data-size]", &format!("{:.0} MB", size / 1e6)); }
                }
            }
        }
    }
    Some(())
}

/// What's new, from the changelog as it stands on GitHub now.
async fn news() -> Option<()> {
    let got = wasm_bindgen_futures::JsFuture::from(window().fetch_with_str("https://raw.githubusercontent.com/imbencetsx/savannah/main/CHANGELOG-savannah.md")).await.ok()?;
    let got: web_sys::Response = got.dyn_into().ok()?;
    if !got.ok() { return None; }
    let log = wasm_bindgen_futures::JsFuture::from(got.text().ok()?).await.ok()?.as_string()?;
    let list = one("#news")?;
    for line in crate::news::newest(&log, 5) {
        let li = document().create_element("li").ok()?;
        li.set_text_content(Some(&line));
        let _ = list.append_child(&li);
    }
    Some(())
}

pub fn seen(of: &Element, mut f: impl FnMut(bool) + 'static) {
    let f = Closure::<dyn FnMut(Array)>::new(move |list: Array| {
        if let Ok(e) = list.get(list.length() - 1).dyn_into::<IntersectionObserverEntry>() { f(e.is_intersecting()); }
    });
    if let Ok(o) = IntersectionObserver::new(f.as_ref().unchecked_ref()) { o.observe(of); }
    f.forget();
}

/// What this page can tell about whoever is reading it, and what it could
/// with Spoof Mode on (savannah's own answers: SAVANNAH.md).
fn spoof() {
    let Some(switch) = one("#spoof") else { return };
    thread_local! { static AWAY: Cell<u32> = const { Cell::new(0) }; static ON: Cell<bool> = const { Cell::new(false) }; }
    fn draw() {
        let on = ON.get();
        let n = window().navigator();
        let agent = n.user_agent().unwrap_or_default();
        let has = |s: &str| agent.contains(s);
        let system = if has("iPhone") { "iPhone" } else if has("iPad") { "iPad" } else if has("Android") { "Android" } else if has("Mac") { "macOS" } else if has("Windows") { "Windows" } else { "Linux" };
        let browser = if has("Edg/") { "Edge" } else if has("Firefox/") { "Firefox" } else if has("Chrome/") || has("CriOS") { "Chrome" } else { "Safari" };
        let away = AWAY.get();
        let front = document().has_focus().unwrap_or(true) && document().visibility_state() == web_sys::VisibilityState::Visible;
        let put = |id: &str, real: &str, fake: &str| if let Some(e) = one(id) { e.set_text_content(Some(if on { fake } else { real })); };
        put("#s-browser", &format!("{browser} on {system}"), "Chrome on Windows");
        put("#s-front", if front { "In front" } else { "Behind something" }, "In front");
        put("#s-away", &match away { 0 => "Not yet. Try another tab".into(), 1 => "Once".to_string(), 2 => "Twice".into(), n => format!("{n} times") }, "Never");
        put("#s-full", if document().fullscreen_element().is_some() { "Yes" } else { "No" }, "Yes");
        put("#s-keys", "Every one, shortcuts too", "Not your shortcuts");
        put("#s-copy", "Each time", "Nothing");
    }
    let s = switch.clone();
    on(&switch, "click", move |_| {
        ON.set(!ON.get());
        flag(&s, "aria-checked", ON.get());
        if let Some(t) = one("#sees") { class(&t, "on", ON.get()); }
        draw();
    });
    on(&window(), "blur", |_| { if !ON.get() { AWAY.set(AWAY.get() + 1); } draw(); });
    on(&window(), "focus", |_| draw());
    on(&document(), "fullscreenchange", |_| draw());
    draw();
}

/// The page ends as the day does.
fn foot() {
    let Some(c) = one("#dusk") else { return };
    FOOT.with(|p| {
        let Ok(mut p) = p.try_borrow_mut() else { return };
        let Some(p) = p.as_mut() else { return };
        let (w, h) = (c.client_width() as f32, c.client_height() as f32);
        if w < 10. { return; }
        // The page's ground is the top of this sky, and the sun goes down
        // under the last of the words, wherever they end.
        let colours = [demo::DAY[5], "#F58A45", "#FFE79A", "#FBB04A", "#A23F1D", "#4A1C10", "#FFE7A6", "#3A150B"].map(hex);
        let horizon = one(".legal").map_or(h * 0.75, |l| l.offset_top() as f32 - 74.);
        let r = (w * 0.11).clamp(74., 150.);
        let scene = Scene { size: [w, h], sun: [w * 0.5, horizon - r * 0.30, r, r / 11.], horizon, span: (h - horizon) * 0.86, shift: 420.,
                            time: if matches("(prefers-reduced-motion: reduce)") { 9. } else { (now() / 100.).floor() as f32 / 10. }, colours };
        let _ = p.paint(&scene, None, window().device_pixel_ratio() as f32);
    });
}

pub fn start() {
    // First what may have changed since the page was built.
    wasm_bindgen_futures::spawn_local(async { let _ = release().await; });
    wasm_bindgen_futures::spawn_local(async { let _ = news().await; });
    letters();
    spoof();
    terminal();
    for b in all("[data-copy]") {
        let it = b.clone();
        on(&b, "click", move |_| {
            let from = data(&it, "copy");
            let words = one(&from).map(|e| e.inner_text()).unwrap_or(from);
            copy(words.trim());
            let was = it.text_content().unwrap_or_default();
            it.set_text_content(Some("Copied"));
            let it = it.clone();
            later(1400, move || it.set_text_content(Some(&was)));
        });
    }
    if let Some(c) = one("#dusk") {
        let made = c.clone();
        let done = Cell::new(false);
        let near = std::rc::Rc::new(Cell::new(false));
        let n = near.clone();
        seen(&c, move |inside| {
            n.set(inside);
            if inside && !done.replace(true) {
                FOOT.with(|p| *p.borrow_mut() = Painter::new(made.clone().unchecked_into(), false).ok());
                foot();
            }
        });
        if !matches("(prefers-reduced-motion: reduce)") { every(100, move || if near.get() { foot(); }); }
        on(&window(), "resize", |_| foot());
    }
    // A Mac app: on anything else the button sends you to it later.
    let agent = window().navigator().user_agent().unwrap_or_default();
    class(&root(), "elsewhere", !agent.contains("Macintosh") || window().navigator().max_touch_points() > 1);
}
