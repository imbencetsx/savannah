//! Writes, for many space colours, the lit tab as Ardia's own code works it
//! out (Theme::custom or Theme::preset, then sidebar_ink, as Look builds
//! the sidebar's palette), for savannah's TabGlowTests to match.
use ardia_theme::{LookSource, ProfileColor, ProfileTheme, RgbaColor, Theme, ThemeFamily};
use serde_json::{Value, json};
use std::sync::Arc;

mod folder;

fn hex(c: RgbaColor) -> String {
    let [r, g, b, a] = c.to_u8();
    format!("{r:02X}{g:02X}{b:02X}{a:02X}")
}

/// dark, darkened, sidebar ink white, tint at both ends, fill, title ink,
/// hover, hairline top and bottom, glow colour, glow radius, and a pin
/// folder's art (folder_icon.rs: the sidebar's own colour, the profile's
/// hue, on the sidebar's tint): stroke, face, inside top and bottom.
fn roles(theme: &Theme, first: Option<RgbaColor>) -> Value {
    let ink = theme.sidebar_ink();
    let r = &ink.roles;
    let darkened = match (theme.treatment().custom, first) {
        (Some(c), Some(first)) => c.colors.first().map(|c| hex(*c)) != Some(hex(first)),
        _ => false,
    };
    json!([
        theme.dark(), darkened, r.dark,
        hex(theme.window_tint[0]), hex(theme.window_tint[1]),
        hex(r.tab_selected), hex(ink.row_selected_text), hex(r.tab_hover),
        hex(r.tab_selected_border[0]), hex(r.tab_selected_border[1]),
        hex(r.tab_selected_shadow), r.tab_selected_shadow_radius,
        folder_art(&ink),
    ])
}

fn folder_art(ink: &Theme) -> Value {
    let p = folder::folder_palette(None, ink.roles.dark, ink.power_up_hue(), false, &ink.window_tint);
    json!([hex(p.stroke), hex(p.face), hex(p.inside_top), hex(p.inside_bottom), hex(ink.power_up_hue())])
}

fn main() {
    let mut out = Vec::new();
    // Colours: greys, and hues at several lightnesses and saturations.
    let mut colours: Vec<[f64; 3]> = (0..=10).map(|i| { let v = (i as f64 / 10.0 * 255.0).round() / 255.0; [v, v, v] }).collect();
    for h in 0..12 {
        for &(s, l) in &[(1.0, 0.5), (0.9, 0.7), (0.6, 0.85), (0.8, 0.3), (0.5, 0.5), (1.0, 0.92)] {
            let (r, g, b) = hsl(h as f64 / 12.0, s, l);
            colours.push([r, g, b].map(|v| (v * 255.0).round() / 255.0));
        }
    }
    let looks: Vec<Vec<[f64; 3]>> = colours
        .iter()
        .map(|c| vec![*c])
        .chain(colours.chunks(3).filter(|w| w.len() == 3).map(|w| vec![w[0], w[2]]))
        .chain(colours.chunks(5).filter(|w| w.len() == 5).map(|w| vec![w[0], w[2], w[4]]))
        .collect();
    for stops in &looks {
        for &intensity in &[0.0, 0.6, 1.0] {
            for &translucency in &[0.0, 1.0] {
                for &angle in &[135.0, 200.0] {
                    if stops.len() == 1 && angle != 135.0 { continue; }
                    let first = RgbaColor::new(stops[0][0] as f32, stops[0][1] as f32, stops[0][2] as f32, 1.0);
                    let value = json!({
                        "stops": stops.iter().enumerate().map(|(i, c)| json!({
                            "color": {"r": c[0], "g": c[1], "b": c[2], "a": 1.0},
                            "x": 0.2 + 0.3 * i as f64, "y": 0.5
                        })).collect::<Vec<_>>(),
                        "intensity": intensity, "grain": 0, "texture": "grain",
                        "translucency": translucency, "angle": angle, "mode": "auto"
                    });
                    let theme = Arc::new(ProfileTheme::sanitize(&value).expect("a theme"));
                    for &app_dark in &[true, false] {
                        let t = Theme::custom(&theme, ProfileColor::Neutral, app_dark, LookSource::App, true);
                        let hexes: Vec<String> = stops.iter().map(|c| format!("{:02X}{:02X}{:02X}",
                            (c[0] * 255.0).round() as u8, (c[1] * 255.0).round() as u8, (c[2] * 255.0).round() as u8)).collect();
                        out.push(json!([hexes, angle, intensity, translucency, app_dark, roles(&t, Some(first))]));
                    }
                }
            }
        }
    }
    let mut plain = Vec::new();
    for &app_dark in &[true, false] {
        let t = Theme::preset(ThemeFamily::Preset(ProfileColor::Neutral), app_dark);
        plain.push(json!([app_dark, roles(&t, None)]));
    }
    let neutral: Vec<Value> = [true, false].iter().map(|&dark| {
        let p = folder::folder_palette(None, dark, RgbaColor::WHITE, true, &[]);
        json!([dark, [hex(p.stroke), hex(p.face), hex(p.inside_top), hex(p.inside_bottom)]])
    }).collect();
    println!("{}", serde_json::to_string(&json!({"looks": out, "plain": plain, "neutralFolders": neutral})).unwrap());
}

fn hsl(h: f64, s: f64, l: f64) -> (f64, f64, f64) {
    ardia_theme::color::hsl_to_rgb(h, s, l)
}
