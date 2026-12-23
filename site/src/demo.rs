//! The working window: savannah's own layout over real sites, on real glass.
use crate::dom::*;
use crate::gl::{hex, Painter, Rect, Scene, Window};
use std::cell::RefCell;
use wasm_bindgen::{closure::Closure, JsCast};
use web_sys::{Element, Event, HtmlElement, HtmlImageElement, HtmlInputElement, KeyboardEvent, PointerEvent, WheelEvent};

/// A site in the window: its key, title, address and what it answers to in the field.
pub struct Site { key: &'static str, title: &'static str, host: &'static str, icon: &'static str }
const SITES: [Site; 6] = [
    Site { key: "nasa", title: "Earth - NASA Science", host: "science.nasa.gov", icon: "nasa" },
    Site { key: "met", title: "Claude Monet - Bridge over a Pond of Water Lilies", host: "metmuseum.org", icon: "" },
    Site { key: "savanna", title: "Savanna - Wikipedia", host: "en.wikipedia.org", icon: "wikipedia" },
    Site { key: "github", title: "imbencetsx/savannah", host: "github.com", icon: "github" },
    Site { key: "mdn", title: "backdrop-filter CSS property", host: "developer.mozilla.org", icon: "mdn" },
    Site { key: "rust", title: "Rust Programming Language", host: "rust-lang.org", icon: "rust" },
];

/// The landscape's: top, low, sun, sun low, far dune, the page's ground, rim, tree.
pub const DAY: [&str; 8] = ["#FFEC8E", "#FBB04A", "#EDB43C", "#F2603C", "#E07A35", "#FFF1DE", "#FFF0A8", "#7A3413"];

struct Spring { at: f32, to: f32, speed: f32, stiff: f32 }
impl Spring {
    fn new(at: f32, stiff: f32) -> Self { Spring { at, to: at, speed: 0., stiff } }
    fn step(&mut self, dt: f32) -> bool {
        // Critically damped: it arrives, and doesn't swing past.
        let w = self.stiff;
        let gone = self.at - self.to;
        let k = (self.speed + w * gone) * dt;
        let e = (-w * dt).exp();
        self.speed = (self.speed - w * k) * e;
        self.at = self.to + (gone + k) * e;
        if (self.at - self.to).abs() < 0.0008 && self.speed.abs() < 0.004 { self.at = self.to; self.speed = 0.; return false; }
        true
    }
}

pub struct Demo {
    painter: Option<Painter>, win: HtmlElement, hero: HtmlElement, field: HtmlElement,
    tab: &'static str, beside: Option<&'static str>,
    scroll: [Spring; 2], lean: Spring, awake: bool,
    rise: Spring, show: Spring,
    frame: Rect, cards: Vec<Rect>, bits: Vec<Rect>, wide: f32, size: [f32; 2],
    /// The lit tab's glass, from the window's corner: it slides to the next one.
    lit: [Spring; 4], placed: bool, moving: f64,
    asked: Vec<String>, seen: bool, going: bool, last: f64, still: bool,
}

thread_local! { static DEMO: RefCell<Option<Demo>> = const { RefCell::new(None) }; }

fn with<R>(f: impl FnOnce(&mut Demo) -> R) -> Option<R> { DEMO.with(|d| d.try_borrow_mut().ok()?.as_mut().map(f)) }
fn site(key: &str) -> &'static Site { SITES.iter().find(|s| s.key == key).unwrap_or(&SITES[0]) }

impl Demo {
    fn page(&self, key: &str) -> String {
        let narrow = self.beside.is_some() || self.wide < 640.;
        // rust-lang.org has the one appearance.
        let look = if key == "rust" { "light" } else { "dark" };
        format!("{key}-{}-{look}", if narrow { "n" } else { "w" })
    }

    /// Where everything is, from the page's own layout.
    fn measure(&mut self) {
        let h = self.hero.get_bounding_client_rect();
        self.size = [h.width() as f32, h.height() as f32];
        let small = self.size[0] < 760.;
        class(&self.win, "icons", small);
        let w = self.win.get_bounding_client_rect();
        let rect = |e: &Element| { let r = e.get_bounding_client_rect(); [(r.left() - h.left()) as f32, (r.top() - h.top()) as f32, r.width() as f32, r.height() as f32] };
        self.frame = [(w.left() - h.left()) as f32, (w.top() - h.top()) as f32, w.width() as f32, w.height() as f32];
        let [x, y, ww, wh] = self.frame;
        let side = if small { 62. } else { 248. };
        let room = ww - side - 5.;
        self.wide = room;
        let from = x + 5.;
        self.cards = if self.beside.is_some() {
            let half = (room - 5.) / 2.;
            vec![[from, y + 5., half, wh - 10.], [from + half + 5., y + 5., half, wh - 10.]]
        } else { vec![[from, y + 5., room, wh - 10.]] };
        self.bits = inside(&self.win, ".addr, .pin").iter().map(|e| rect(e)).filter(|r| r[2] > 1.).collect();
        if let Some(e) = inside(&self.win, "[data-tab][aria-current=true]").first() {
            let r = rect(e);
            for (s, to) in self.lit.iter_mut().zip([r[0] - x, r[1] - y, r[2], r[3]]) { s.to = to; if !self.placed { s.at = to; } }
            self.placed = true;
        }
        self.ask();
    }

    fn ask(&mut self) { self.awake = true; if !self.going { self.going = true; self.last = now(); frame(); } }

    fn shows(&self) -> Vec<&'static str> { std::iter::once(self.tab).chain(self.beside).collect() }

    fn tell(&self) {
        for b in inside(&self.win, "[data-tab]") {
            let k = data(&b, "tab");
            flag(&b, "aria-current", k == self.tab);
            class(&b, "pair", self.beside.is_some_and(|x| x == k));
        }
        if let Some(a) = inside(&self.win, ".addr span").first() { a.set_text_content(Some(site(self.tab).host)); }
    }

    fn step(&mut self) -> bool {
        let t = now();
        let dt = (((t - self.last) / 1000.) as f32).clamp(0.001, 0.05);
        self.last = t;
        if self.still { for s in [&mut self.rise, &mut self.lean, &mut self.show].into_iter().chain(&mut self.lit) { s.at = s.to; s.speed = 0.; } }
        let mut more = false;
        for s in [&mut self.rise, &mut self.lean, &mut self.show].into_iter().chain(&mut self.lit) { more |= s.step(dt); }
        for s in &mut self.scroll { if self.still { s.at = s.to; } more |= s.step(dt); }
        self.awake = false;
        // The glass keeps up with a folder as it folds.
        if t < self.moving { self.measure(); }
        self.paint();
        more || self.awake
    }

    fn paint(&mut self) {
        let [x, y, w, h] = self.frame;
        if w < 10. || self.painter.is_none() { return; }
        // Where the words run under it, a smaller sun, lower, that clears them.
        let tight = self.size[0] < 1280.;
        let r = if tight { (w * 0.175).clamp(76., 104.) } else { (w * 0.165).min(200.) };
        let middle = x + w / 2.;
        let horizon = y + h * 0.56;
        let scene = Scene {
            size: self.size, horizon, span: self.size[1] - horizon - 40.,
            sun: [middle + w * if tight { 0.36 } else { 0.395 }, y + r * if tight { 0.26 } else { -0.42 } + (1. - self.rise.at) * h * 0.6, r, r / 11.],
            shift: self.lean.at, time: if self.still { 9. } else { (now() / 100.).floor() as f32 / 10. }, colours: DAY.map(hex),
        };
        let f = self.field.get_bounding_client_rect();
        let hero = self.hero.get_bounding_client_rect();
        let pop = 0.965 + 0.035 * self.show.at;
        let (fw, fh) = (f.width() as f32 / pop, f.height() as f32 / pop);
        let _ = self.field.style().set_property("transform", &format!("scale({pop})"));
        let _ = self.field.style().set_property("opacity", &format!("{}", self.show.at));
        let pane = [(f.left() - hero.left()) as f32, (f.top() - hero.top()) as f32, fw * pop, fh * pop];
        let window = Window {
            frame: self.frame, radius: 26.,
            cards: self.cards.iter().zip(self.shows()).enumerate().map(|(n, (c, k))| (*c, self.page(k), self.scroll[n].at)).collect(),
            bits: self.bits.clone(), lit: [x + self.lit[0].at, y + self.lit[1].at, self.lit[2].at, self.lit[3].at],
            ground: [0.09, 0.09, 0.10], pane, show: self.show.at,
        };
        let need: Vec<String> = window.cards.iter().map(|c| c.1.clone()).collect();
        let ratio = web_sys::window().unwrap().device_pixel_ratio() as f32;
        let painter = self.painter.as_mut().unwrap();
        if let Err(e) = painter.paint(&scene, Some(&window), ratio) { web_sys::console::error_1(&e); }
        for name in need { self.fetch(name); }
    }

    fn fetch(&mut self, name: String) {
        if self.asked.contains(&name) { return; }
        self.asked.push(name.clone());
        let Ok(image) = HtmlImageElement::new() else { return };
        image.set_src(&format!("assets/pages/{name}.webp"));
        // Decoded first, so a large page doesn't stop the one you're reading.
        wasm_bindgen_futures::spawn_local(async move {
            if wasm_bindgen_futures::JsFuture::from(image.decode()).await.is_err() { return; }
            with(|d| {
                if let Some(p) = d.painter.as_mut() { if let Err(e) = p.add(&name, &image) { web_sys::console::error_1(&e); } }
                d.ask();
            });
        });
    }

    fn reach(&self, n: usize) -> f32 {
        let c = self.cards[n.min(self.cards.len() - 1)];
        let tall = self.painter.as_ref().and_then(|p| p.tall(&self.page(self.shows()[n]))).unwrap_or(1.);
        (c[2] * tall - c[3]).max(0.)
    }

    fn go(&mut self, key: &str) {
        let key = site(key).key;
        if self.beside == Some(key) { self.beside = Some(self.tab); }
        self.tab = key;
        for g in &mut self.scroll { *g = Spring::new(0., 3.2); }
        self.tell(); self.measure();
    }

    fn split(&mut self, with: Option<&'static str>) {
        self.beside = with;
        for g in &mut self.scroll { *g = Spring::new(0., 3.2); }
        self.tell(); self.measure();
    }
}

fn frame() {
    let f = Closure::once_into_js(|| {
        if with(|d| { let more = d.step(); d.going = more; more }).unwrap_or(false) { frame(); }
    });
    let _ = window().request_animation_frame(f.unchecked_ref());
}

/// The field's answers: the sites here, then the search a real one would make.
fn answers(text: &str) {
    let Some(list) = one("#answers") else { return };
    list.set_inner_html("");
    let t = text.trim().to_lowercase();
    let mut found: Vec<&Site> = SITES.iter().filter(|s| t.is_empty() || s.title.to_lowercase().contains(&t) || s.host.contains(&t)).collect();
    found.truncate(if t.is_empty() { 4 } else { 3 });
    let add = |icon: &str, title: &str, note: &str, key: &str| {
        let Ok(b) = document().create_element("button") else { return };
        let _ = b.set_attribute("type", "button");
        if !key.is_empty() { let _ = b.set_attribute("data-go", key); }
        b.set_inner_html(&match icon {
            "" => "<i class=\"m\">M</i>".into(), "?" => "<svg><use href=\"#i-find\"/></svg>".into(),
            n => format!("<img src=\"assets/fav/{n}.png\" alt=\"\" width=\"16\" height=\"16\">"),
        });
        for (tag, words) in [("b", title), ("span", note)] {
            if let Ok(e) = document().create_element(tag) { e.set_text_content(Some(words)); let _ = b.append_child(&e); }
        }
        let _ = list.append_child(&b);
    };
    for s in &found { add(s.icon, s.title, s.host, s.key); }
    if !t.is_empty() { add("?", text.trim(), "Google", ""); }
    if let Some(first) = inside(&list, "button").first() { first.set_class_name("on"); }
}

fn open_field(on: bool, typing: bool) {
    let Some(input) = one("#ask").and_then(|e| e.dyn_into::<HtmlInputElement>().ok()) else { return };
    if on { input.set_value(""); answers(""); }
    let was = with(|d| {
        let was = d.show.to > 0.5;
        d.show.stiff = if on { 22. } else { 34. };
        d.show.to = if on { 1. } else { 0. };
        class(&d.field, "open", on);
        d.ask();
        was
    }).unwrap_or(false);
    if on && typing { let o = web_sys::FocusOptions::new(); o.set_prevent_scroll(true); let _ = input.focus_with_options(&o); }
    else if was && !on { let _ = input.blur(); }
}

fn key_of(e: &Event, css: &str, name: &str) -> Option<String> {
    let el = e.target()?.dyn_into::<Element>().ok()?.closest(css).ok()??;
    Some(data(&el, name))
}

thread_local! { static TOURING: std::cell::Cell<bool> = const { std::cell::Cell::new(true) }; }

/// The tour ends for good the moment you take the window yourself.
fn stop_tour(stop: bool) {
    TOURING.set(!stop);
    if let Some(p) = one("#hand") { class(&p, "out", stop); }
    if let Some(b) = one("#tour") { b.set_text_content(Some(if stop { "Play the tour" } else { "Pause the tour" })); }
    if !stop { with(|d| class(&d.win, "used", false)); }
}

pub async fn wait(ms: i32) {
    let p = js_sys::Promise::new(&mut |done, _| { let _ = window().set_timeout_with_callback_and_timeout_and_arguments_0(&done, ms); });
    let _ = wasm_bindgen_futures::JsFuture::from(p).await;
}

/// Until the tour may go on: playing, and the window in sight.
async fn turn(ms: i32) {
    wait(ms).await;
    while !(TOURING.get() && with(|d| d.seen).unwrap_or(false) && document().visibility_state() == web_sys::VisibilityState::Visible) { wait(400).await; }
}

/// The pointer goes to something in the window and presses it.
async fn press(css: &str) {
    let (Some(hand), Some(win), Some(at)) = (one("#hand"), one("#win"), one(css)) else { return };
    let (w, r) = (win.get_bounding_client_rect(), at.get_bounding_client_rect());
    let _ = hand.style().set_property("transform", &format!("translate({:.0}px,{:.0}px)", r.left() - w.left() + r.width() * 0.42, r.top() - w.top() + r.height() * 0.55));
    wait(780).await;
    class(&hand, "down", true); wait(110).await; class(&hand, "down", false);
}

async fn tour() {
    let go = |k: &'static str| { with(|d| { d.beside = None; d.go(k); }); };
    let read = |by: f32| { with(|d| { d.scroll[0].to = by.min(d.reach(0)); d.ask(); }); };
    turn(3200).await;
    stop_tour(!TOURING.get());
    loop {
        press("#win [data-tab=met]").await; turn(0).await; go("met"); turn(500).await; read(300.); turn(2700).await;
        press("#win .new").await; turn(0).await;
        open_field(true, false); turn(500).await;
        for n in 1..=5 {
            if let Some(i) = one("#ask") { i.unchecked_ref::<HtmlInputElement>().set_value(&"savan"[..n]); }
            answers(&"savan"[..n]); with(|d| d.ask()); turn(150).await;
        }
        turn(1100).await; open_field(false, false); go("savanna"); turn(1500).await; read(420.); turn(2800).await;
        press("#win [data-tab=mdn]").await; turn(0).await; go("mdn"); turn(1400).await; read(260.); turn(2200).await;
        with(|d| d.split(Some("met"))); turn(3400).await;
        press("#win [data-tab=rust]").await; turn(0).await; go("rust"); turn(1200).await; read(520.); turn(2400).await;
        press("#win [data-tab=nasa]").await; turn(0).await; go("nasa"); turn(1600).await; read(300.); turn(3000).await;
    }
}

pub fn start() {
    let (Some(win), Some(hero), Some(field), Some(sky)) = (one("#win"), one("#top"), one("#finder"), one("#sky")) else { return };
    let painter = match Painter::new(sky.unchecked_into(), true) {
        Ok(p) => Some(p),
        // Without WebGL 2 the window is the page's own CSS (style.css, .flat).
        Err(e) => { web_sys::console::warn_1(&e); class(&root(), "flat", true); None }
    };
    let still = matches("(prefers-reduced-motion: reduce)");
    let mut d = Demo {
        painter, win: win.clone(), hero, field: field.clone(), tab: "nasa", beside: None,
        scroll: [Spring::new(0., 3.2), Spring::new(0., 3.2)], lean: Spring::new(0., 2.6), awake: false,
        rise: Spring::new(if still { 1. } else { 0. }, 2.6), show: Spring::new(0., 22.),
        frame: [0.; 4], cards: vec![], bits: vec![], wide: 900., size: [0.; 2], lit: std::array::from_fn(|_| Spring::new(0., 17.)), placed: false, moving: 0.,
        asked: vec![], seen: true, going: false, last: now(), still,
    };
    d.rise.to = 1.;
    d.tell(); d.measure();
    DEMO.with(|s| *s.borrow_mut() = Some(d));
    class(&root(), "live", true);

    on(&window(), "resize", |_| { with(|d| d.measure()); });
    if let Ok(ready) = js_sys::Reflect::get(&document(), &"fonts".into()).and_then(|f| js_sys::Reflect::get(&f, &"ready".into())) {
        wasm_bindgen_futures::spawn_local(async move {
            let _ = wasm_bindgen_futures::JsFuture::from(ready.unchecked_into::<js_sys::Promise>()).await;
            with(|d| d.measure());
        });
    }

    on(&win, "click", |e| {
        if let Some(k) = key_of(&e, "[data-tab]", "tab") { with(|d| d.go(&k)); }
        else if key_of(&e, "[data-new]", "new").is_some() { open_field(true, true); }
        else if key_of(&e, ".folder", "x").is_some() {
            if let Some(f) = one("#win .folder") { let open = f.get_attribute("aria-expanded").as_deref() != Some("true"); flag(&f, "aria-expanded", open); with(|d| { d.moving = now() + 280.; d.ask(); }); }
        }
        else if let Some(k) = key_of(&e, "[data-go]", "go") { with(|d| d.go(&k)); open_field(false, false); }
        else if key_of(&e, "#answers button", "go").is_some() { open_field(false, false); }
        else if key_of(&e, "#finder", "x").is_none() { open_field(false, false); }
    });
    if let Some(input) = one("#ask") {
        let it: HtmlInputElement = input.clone().unchecked_into();
        on(&input, "input", move |_| { answers(&it.value()); with(|d| d.ask()); });
        on(&input, "keydown", |e| {
            let key = e.unchecked_ref::<KeyboardEvent>().key();
            let Some(list) = one("#answers") else { return };
            let rows = inside(&list, "button");
            let at = rows.iter().position(|r| r.class_name() == "on").unwrap_or(0);
            match key.as_str() {
                "Escape" => open_field(false, false),
                "Enter" => if let Some(r) = rows.get(at) { r.click() },
                "ArrowDown" | "ArrowUp" if !rows.is_empty() => {
                    e.prevent_default();
                    let to = if key == "ArrowDown" { (at + 1) % rows.len() } else { (at + rows.len() - 1) % rows.len() };
                    for (n, r) in rows.iter().enumerate() { r.set_class_name(if n == to { "on" } else { "" }); }
                }
                _ => {}
            }
        });
    }

    // Scrolling over the page scrolls the site, until it has no more to give.
    listen(&win, "wheel", false, |e| {
        let w = e.unchecked_ref::<WheelEvent>();
        let moved = with(|d| {
            let hero = d.hero.get_bounding_client_rect();
            let (x, y) = ((w.client_x() as f64 - hero.left()) as f32, (w.client_y() as f64 - hero.top()) as f32);
            let Some(n) = d.cards.iter().position(|c| x > c[0] && x < c[0] + c[2] && y > c[1] && y < c[1] + c[3]) else { return false };
            if !d.win.class_list().contains("used") { return false; }
            let by = w.delta_y() as f32 * if w.delta_mode() == 1 { 16. } else { 1. };
            let to = (d.scroll[n].at + by).clamp(0., d.reach(n));
            if (to - d.scroll[n].at).abs() < 0.5 { return false; }
            d.scroll[n] = Spring::new(to, 3.2); d.ask(); true
        }).unwrap_or(false);
        if moved { e.prevent_default(); }
    });
    on(&win, "pointerdown", |_| { with(|d| class(&d.win, "used", true)); stop_tour(true); });

    // The dunes lean a little after the pointer, the far ones least.
    on(&window(), "pointermove", |e| {
        let x = e.unchecked_ref::<PointerEvent>().client_x() as f32;
        with(|d| if !d.still {
            let to = (x / d.size[0].max(1.) - 0.5) * 90.;
            if (to - d.lean.to).abs() > 3. { d.lean.to = to; if d.seen { d.ask(); } }
        });
    });
    crate::page::seen(&one("#top").unwrap(), |inside| { with(|d| { d.seen = inside; if inside { d.ask(); } }); });
    if !still {
        // The sky moves ten steps a second, as drawn things do; nothing
        // while it's out of sight.
        every(100, || { with(|d| if d.seen { d.ask(); }); });
        wasm_bindgen_futures::spawn_local(tour());
    }
    if let Some(b) = one("#tour") {
        if still { b.set_hidden(true); }
        on(&b, "click", |_| stop_tour(TOURING.get()));
    }
    // The other sites, once the first is up, so a click shows them at once.
    later(2500, || { with(|d| for k in ["met", "savanna", "github", "mdn", "rust"] { let n = d.page(k); d.fetch(n); }); });
}
