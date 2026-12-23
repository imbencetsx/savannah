//! savannah's homepage: the working window at the top (demo.rs), what it
//! stands in (gl.rs) and the rest of the page (page.rs).
#[cfg_attr(not(target_arch = "wasm32"), allow(dead_code))]
mod news;
#[cfg(target_arch = "wasm32")]
mod dom;
#[cfg(target_arch = "wasm32")]
mod gl;
#[cfg(target_arch = "wasm32")]
mod page;
#[cfg(target_arch = "wasm32")]
mod demo;

#[cfg(target_arch = "wasm32")]
#[wasm_bindgen::prelude::wasm_bindgen(start)]
pub fn start() {
    demo::start();
    page::start();
}
