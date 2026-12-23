//! Draws the landscape and the glass over it, only when something changes.
use std::collections::HashMap;
use wasm_bindgen::{JsCast, JsValue};
use web_sys::{HtmlCanvasElement, HtmlImageElement, WebGl2RenderingContext as Gl, WebGlFramebuffer, WebGlProgram, WebGlTexture, WebGlUniformLocation};

const QUAD: &str = include_str!("shaders/quad.vert");
const SCENE: &str = include_str!("shaders/scene.frag");
const GLASS: &str = include_str!("shaders/glass.glsl");
const WINDOW: &str = include_str!("shaders/window.frag");
const PANE: &str = include_str!("shaders/pane.frag");

pub type Rect = [f32; 4];

/// "#RRGGBB" as the shaders take it.
pub fn hex(s: &str) -> [f32; 3] {
    let n = u32::from_str_radix(&s[1..], 16).unwrap_or(0);
    [16, 8, 0].map(|by| (n >> by & 255) as f32 / 255.)
}

struct Program { gl: Gl, id: WebGlProgram, at: HashMap<String, Option<WebGlUniformLocation>> }

impl Program {
    fn new(gl: &Gl, fragment: &str) -> Result<Self, JsValue> {
        let id = gl.create_program().ok_or("no program")?;
        for (kind, source) in [(Gl::VERTEX_SHADER, QUAD), (Gl::FRAGMENT_SHADER, fragment)] {
            let s = gl.create_shader(kind).ok_or("no shader")?;
            gl.shader_source(&s, source);
            gl.compile_shader(&s);
            if !gl.get_shader_parameter(&s, Gl::COMPILE_STATUS).is_truthy() {
                return Err(gl.get_shader_info_log(&s).unwrap_or_default().into());
            }
            gl.attach_shader(&id, &s);
        }
        gl.link_program(&id);
        if !gl.get_program_parameter(&id, Gl::LINK_STATUS).is_truthy() {
            return Err(gl.get_program_info_log(&id).unwrap_or_default().into());
        }
        Ok(Program { gl: gl.clone(), id, at: HashMap::new() })
    }
    fn on(&self) { self.gl.use_program(Some(&self.id)); }
    fn at(&mut self, name: &str) -> Option<WebGlUniformLocation> {
        if let Some(found) = self.at.get(name) { return found.clone(); }
        let found = self.gl.get_uniform_location(&self.id, name);
        self.at.insert(name.into(), found.clone());
        found
    }
    fn f(&mut self, name: &str, v: f32) { let at = self.at(name); self.gl.uniform1f(at.as_ref(), v); }
    fn i(&mut self, name: &str, v: i32) { let at = self.at(name); self.gl.uniform1i(at.as_ref(), v); }
    fn v2(&mut self, name: &str, v: [f32; 2]) { let at = self.at(name); self.gl.uniform2f(at.as_ref(), v[0], v[1]); }
    fn v3(&mut self, name: &str, v: [f32; 3]) { let at = self.at(name); self.gl.uniform3f(at.as_ref(), v[0], v[1], v[2]); }
    fn v4(&mut self, name: &str, v: Rect) { let at = self.at(name); self.gl.uniform4f(at.as_ref(), v[0], v[1], v[2], v[3]); }
}

struct Layer { texture: WebGlTexture, into: WebGlFramebuffer }

#[derive(Clone, Copy, Default, PartialEq, Debug)]
pub struct Scene {
    pub size: [f32; 2], pub sun: Rect, pub horizon: f32, pub span: f32, pub shift: f32, pub time: f32,
    /// top, low, the sun's two, far dune, ground, rim, tree
    pub colours: [[f32; 3]; 8],
}

#[derive(Clone, Default)]
pub struct Window {
    pub frame: Rect, pub radius: f32,
    pub cards: Vec<(Rect, String, f32)>, pub bits: Vec<Rect>, pub lit: Rect,
    pub ground: [f32; 3],
    pub pane: Rect, pub show: f32,
}

pub struct Painter {
    gl: Gl, canvas: HtmlCanvasElement,
    scene: Program, window: Option<Program>, pane: Option<Program>,
    layers: Vec<Layer>, sized: (i32, i32), drawn: Option<Scene>,
    pages: HashMap<String, (WebGlTexture, f32)>, blank: WebGlTexture,
    pub px: f32,
}

impl Painter {
    pub fn new(canvas: HtmlCanvasElement, glass: bool) -> Result<Self, JsValue> {
        let how = js_sys::JSON::parse(r#"{"alpha":false,"antialias":false,"depth":false,"powerPreference":"low-power"}"#)?;
        let gl: Gl = canvas.get_context_with_context_options("webgl2", &how)?.ok_or("no WebGL 2")?.dyn_into()?;
        let scene = Program::new(&gl, SCENE)?;
        let (window, pane) = if glass {
            (Some(Program::new(&gl, &format!("{GLASS}\n{WINDOW}"))?), Some(Program::new(&gl, &format!("{GLASS}\n{PANE}"))?))
        } else { (None, None) };
        let blank = gl.create_texture().ok_or("no texture")?;
        gl.bind_texture(Gl::TEXTURE_2D, Some(&blank));
        gl.tex_image_2d_with_i32_and_i32_and_i32_and_format_and_type_and_opt_u8_array(Gl::TEXTURE_2D, 0, Gl::RGBA as i32, 1, 1, 0, Gl::RGBA, Gl::UNSIGNED_BYTE, Some(&[255; 4]))?;
        Ok(Painter { gl, canvas, scene, window, pane, layers: vec![], sized: (0, 0), drawn: None, pages: HashMap::new(), blank, px: 1. })
    }

    pub fn add(&mut self, name: &str, image: &HtmlImageElement) -> Result<(), JsValue> {
        let gl = &self.gl;
        let t = gl.create_texture().ok_or("no texture")?;
        gl.active_texture(Gl::TEXTURE0);
        gl.bind_texture(Gl::TEXTURE_2D, Some(&t));
        gl.tex_image_2d_with_u32_and_u32_and_html_image_element(Gl::TEXTURE_2D, 0, Gl::RGBA as i32, Gl::RGBA, Gl::UNSIGNED_BYTE, image)?;
        gl.generate_mipmap(Gl::TEXTURE_2D);
        for (k, v) in [(Gl::TEXTURE_MIN_FILTER, Gl::LINEAR_MIPMAP_LINEAR), (Gl::TEXTURE_WRAP_S, Gl::CLAMP_TO_EDGE), (Gl::TEXTURE_WRAP_T, Gl::CLAMP_TO_EDGE)] {
            gl.tex_parameteri(Gl::TEXTURE_2D, k, v as i32);
        }
        self.pages.insert(name.into(), (t, image.natural_height() as f32 / image.natural_width().max(1) as f32));
        Ok(())
    }

    /// The page's height over its width, once it's here.
    pub fn tall(&self, name: &str) -> Option<f32> { self.pages.get(name).map(|p| p.1) }

    fn fit(&mut self, size: [f32; 2], ratio: f32) -> Result<(), JsValue> {
        // Never more than seven million pixels: past that a laptop's battery pays for what no one sees.
        self.px = ratio.min((7.0e6 / (size[0] * size[1]).max(1.)).sqrt()).max(0.75);
        let want = ((size[0] * self.px).round() as i32, (size[1] * self.px).round() as i32);
        if want == self.sized { return Ok(()); }
        self.sized = want;
        self.drawn = None;
        self.canvas.set_width(want.0 as u32);
        self.canvas.set_height(want.1 as u32);
        let gl = &self.gl;
        for l in self.layers.drain(..) { gl.delete_texture(Some(&l.texture)); gl.delete_framebuffer(Some(&l.into)); }
        if self.window.is_none() { return Ok(()); }
        for _ in 0..2 {
            let texture = gl.create_texture().ok_or("no texture")?;
            gl.active_texture(Gl::TEXTURE0);
            gl.bind_texture(Gl::TEXTURE_2D, Some(&texture));
            let levels = (want.0.max(want.1) as f32).log2().floor() as i32 + 1;
            gl.tex_storage_2d(Gl::TEXTURE_2D, levels, Gl::RGBA8, want.0, want.1);
            for (k, v) in [(Gl::TEXTURE_MIN_FILTER, Gl::LINEAR_MIPMAP_LINEAR), (Gl::TEXTURE_WRAP_S, Gl::CLAMP_TO_EDGE), (Gl::TEXTURE_WRAP_T, Gl::CLAMP_TO_EDGE)] {
                gl.tex_parameteri(Gl::TEXTURE_2D, k, v as i32);
            }
            let into = gl.create_framebuffer().ok_or("no framebuffer")?;
            gl.bind_framebuffer(Gl::FRAMEBUFFER, Some(&into));
            gl.framebuffer_texture_2d(Gl::FRAMEBUFFER, Gl::COLOR_ATTACHMENT0, Gl::TEXTURE_2D, Some(&texture), 0);
            self.layers.push(Layer { texture, into });
        }
        Ok(())
    }

    fn aim(&self, layer: Option<usize>) {
        self.gl.bind_framebuffer(Gl::FRAMEBUFFER, layer.map(|l| &self.layers[l].into));
        self.gl.viewport(0, 0, self.sized.0, self.sized.1);
    }
    fn draw(&self) { self.gl.draw_arrays(Gl::TRIANGLES, 0, 3); }
    fn under(&self, unit: u32, t: &WebGlTexture) { self.gl.active_texture(Gl::TEXTURE0 + unit); self.gl.bind_texture(Gl::TEXTURE_2D, Some(t)); }

    pub fn paint(&mut self, s: &Scene, w: Option<&Window>, ratio: f32) -> Result<(), JsValue> {
        self.fit(s.size, ratio)?;
        let px = self.sized.0 as f32 / s.size[0];
        if self.drawn != Some(*s) || w.is_none() {
            self.aim(w.map(|_| 0));
            self.scene.on();
            let p = &mut self.scene;
            p.v2("uRes", s.size); p.f("uPx", px); p.v4("uSun", s.sun);
            p.f("uHorizon", s.horizon); p.f("uSpan", s.span); p.f("uShift", s.shift); p.f("uTime", s.time);
            for (name, c) in ["cTop", "cLow", "cSunA", "cSunB", "cFar", "cNear", "cRim", "cTree"].iter().zip(s.colours) { p.v3(name, c); }
            self.draw();
            self.drawn = Some(*s);
            if w.is_some() {
                self.under(0, &self.layers[0].texture);
                self.gl.generate_mipmap(Gl::TEXTURE_2D);
            }
        }
        let Some(w) = w else { return Ok(()) };
        let paned = w.show > 0.;
        self.aim(paned.then_some(1));
        self.under(0, &self.layers[0].texture);
        let mut pages = vec![];
        for n in 0..2 {
            let found = w.cards.get(n).and_then(|c| self.pages.get(&c.1));
            self.under(1 + n as u32, found.map_or(&self.blank, |f| &f.0));
            pages.push(found.map_or(0., |f| f.1));
        }
        let p = self.window.as_mut().unwrap();
        p.on();
        p.v2("uRes", s.size); p.f("uPx", px); p.i("uUnder", 0); p.i("uPageA", 1); p.i("uPageB", 2);
        p.v4("uWin", w.frame); p.f("uRadius", w.radius); p.v4("uLit", w.lit); p.v3("uCardGround", w.ground);
        p.i("uCards", w.cards.len() as i32); p.i("uBits", w.bits.len() as i32);
        for (n, c) in w.cards.iter().enumerate().take(2) {
            p.v4(&format!("uCard[{n}]"), c.0); p.f(&format!("uScroll[{n}]"), c.2); p.v2(&format!("uPage[{n}]"), [1., pages[n]]);
        }
        for (n, b) in w.bits.iter().enumerate().take(6) { p.v4(&format!("uBit[{n}]"), *b); }
        self.draw();
        if paned {
            self.under(0, &self.layers[1].texture);
            self.gl.generate_mipmap(Gl::TEXTURE_2D);
            self.aim(None);
            let p = self.pane.as_mut().unwrap();
            p.on();
            p.v2("uRes", s.size); p.f("uPx", px); p.i("uUnder", 0);
            p.v4("uPane", w.pane); p.f("uShow", w.show);
            self.draw();
        }
        Ok(())
    }
}
