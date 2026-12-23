//! Small helpers over web-sys.
use wasm_bindgen::{closure::Closure, JsCast};
use web_sys::{AddEventListenerOptions, Document, Element, Event, EventTarget, HtmlElement, Window};

pub fn window() -> Window { web_sys::window().unwrap() }
pub fn document() -> Document { window().document().unwrap() }
pub fn one(css: &str) -> Option<HtmlElement> { document().query_selector(css).ok()??.dyn_into().ok() }
pub fn all(css: &str) -> Vec<HtmlElement> { inside(&document().document_element().unwrap(), css) }
pub fn inside(of: &Element, css: &str) -> Vec<HtmlElement> {
    let Ok(list) = of.query_selector_all(css) else { return vec![] };
    (0..list.length()).filter_map(|i| list.get(i)?.dyn_into().ok()).collect()
}
pub fn on(at: &EventTarget, what: &str, f: impl FnMut(Event) + 'static) { listen(at, what, true, f) }
/// PASSIVE false where the handler may stop the page scrolling.
pub fn listen(at: &EventTarget, what: &str, passive: bool, f: impl FnMut(Event) + 'static) {
    let f = Closure::<dyn FnMut(Event)>::new(f);
    let how = AddEventListenerOptions::new();
    how.set_passive(passive);
    let _ = at.add_event_listener_with_callback_and_add_event_listener_options(what, f.as_ref().unchecked_ref(), &how);
    f.forget();
}
pub fn root() -> HtmlElement { document().document_element().unwrap().dyn_into().unwrap() }
pub fn data(of: &Element, name: &str) -> String { of.get_attribute(&format!("data-{name}")).unwrap_or_default() }
pub fn flag(of: &Element, name: &str, on: bool) { let _ = of.set_attribute(name, if on { "true" } else { "false" }); }
pub fn class(of: &Element, name: &str, on: bool) { let _ = of.class_list().toggle_with_force(name, on); }
pub fn now() -> f64 { window().performance().map_or(0., |p| p.now()) }
pub fn matches(query: &str) -> bool { window().match_media(query).ok().flatten().is_some_and(|m| m.matches()) }
pub fn later(ms: i32, f: impl FnOnce() + 'static) {
    let f = Closure::once_into_js(f);
    let _ = window().set_timeout_with_callback_and_timeout_and_arguments_0(f.unchecked_ref(), ms);
}
pub fn every(ms: i32, f: impl FnMut() + 'static) {
    let f = Closure::<dyn FnMut()>::new(f);
    let _ = window().set_interval_with_callback_and_timeout_and_arguments_0(f.as_ref().unchecked_ref(), ms);
    f.forget();
}
pub fn copy(text: &str) { let _ = window().navigator().clipboard().write_text(text); }
