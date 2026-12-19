//! Ardia's folder palette, copied from crates/ardia-ui/src/sidebar/group_list/folder_art.rs
//! (lines 21-327) with FolderStyle as a bool, for savannah's ArdiaFolderTests.
//! Copyright 2026 Mantra Patel, Apache License 2.0 (Ardia's LICENSE.Apache-2.0).
use ardia_theme::RgbaColor;
use ardia_theme::color::{from_oklab, oklab};
use ardia_theme::tokens::SPECULAR;
use ardia_theme::tokens::group_palette::{FOLDER_FACE_DARK, FOLDER_INSIDE_DARK, FOLDER_NEUTRAL_LIGHT};

type Rgb = [f64; 3];

pub const FOLDER_OUTLINE_CONTRAST: f64 = 3.3;
const OUTLINE_STEP: f64 = 0.01;

#[derive(Clone, Copy)]
struct InkSide {
    outline_start: f64,
    outline_end: f64,
    outline_chroma: f64,
    pastel_chroma: f64,
    pastel_chroma_max: f64,
    face: f64,
    face_chroma: f64,
    face_chroma_max: f64,
    inside_top: f64,
    inside_bottom: f64,
}

const LIGHT_INK: InkSide = InkSide {
    outline_start: 0.62,
    outline_end: 0.2,
    outline_chroma: 1.0,
    pastel_chroma: 2.0,
    pastel_chroma_max: 0.1,
    face: 0.94,
    face_chroma: 0.6,
    face_chroma_max: 0.05,
    inside_top: 0.3,
    inside_bottom: 0.55,
};

const DARK_INK: InkSide = InkSide {
    outline_start: 0.8,
    outline_end: 0.98,
    outline_chroma: 0.75,
    pastel_chroma: 0.0,
    pastel_chroma_max: 0.0,
    face: 0.32,
    face_chroma: 0.5,
    face_chroma_max: 0.05,
    inside_top: 0.45,
    inside_bottom: 0.2,
};

fn ink(dark: bool) -> InkSide {
    if dark { DARK_INK } else { LIGHT_INK }
}

#[derive(Clone, Copy, Debug, PartialEq)]
pub struct FolderPalette {
    pub stroke: RgbaColor,
    pub face: RgbaColor,
    pub inside_top: RgbaColor,
    pub inside_bottom: RgbaColor,
}

fn quantize(rgb: Rgb) -> Rgb {
    rgb.map(|v| (v.clamp(0.0, 1.0) * 255.0).round() / 255.0)
}

fn of(color: RgbaColor) -> Rgb {
    quantize([f64::from(color.r), f64::from(color.g), f64::from(color.b)])
}

fn color(rgb: Rgb) -> RgbaColor {
    RgbaColor::from(quantize(rgb).map(|channel| channel as f32))
}

fn mix(a: Rgb, b: Rgb, t: f64) -> Rgb {
    quantize([0, 1, 2].map(|i| a[i] + (b[i] - a[i]) * t))
}

fn luminance(rgb: Rgb) -> f64 {
    let channel = |s: f64| {
        if s <= 0.039_28 {
            s / 12.92
        } else {
            ((s + 0.055) / 1.055).powf(2.4)
        }
    };
    0.2126 * channel(rgb[0]) + 0.7152 * channel(rgb[1]) + 0.0722 * channel(rgb[2])
}

fn contrast(a: Rgb, b: Rgb) -> f64 {
    let (la, lb) = (luminance(a), luminance(b));
    (la.max(lb) + 0.05) / (la.min(lb) + 0.05)
}

#[derive(Clone, Copy)]
struct Lch {
    l: f64,
    c: f64,
    h: f64,
}

fn lch(rgb: Rgb) -> Lch {
    let [l, a, b] = oklab(rgb);
    Lch {
        l,
        c: a.hypot(b),
        h: b.atan2(a),
    }
}

fn in_gamut(rgb: Rgb) -> bool {
    rgb.iter().all(|v| *v >= -1e-4 && *v <= 1.0 + 1e-4)
}

fn lch_rgb(Lch { l, c, h }: Lch) -> Rgb {
    let at = |chroma: f64| from_oklab([l, chroma * h.cos(), chroma * h.sin()]);
    let (mut low, mut high) = (0.0, c);
    if in_gamut(at(c)) {
        low = c;
    } else {
        for _ in 0..16 {
            let mid = (low + high) / 2.0;
            if in_gamut(at(mid)) {
                low = mid;
            } else {
                high = mid;
            }
        }
    }
    quantize(at(low))
}

fn worst_contrast(rgb: Rgb, backdrops: &[Rgb]) -> f64 {
    backdrops
        .iter()
        .map(|b| contrast(rgb, *b))
        .fold(f64::INFINITY, f64::min)
}

fn outline_chroma(tint: Lch, side: InkSide) -> f64 {
    (tint.c * side.outline_chroma).max((tint.c * side.pastel_chroma).min(side.pastel_chroma_max))
}

fn outline_start(tint: Lch, dark: bool) -> f64 {
    if dark {
        tint.l.max(DARK_INK.outline_start)
    } else {
        tint.l.min(LIGHT_INK.outline_start)
    }
}

struct Outline {
    dark: bool,
    stroke: Rgb,
    contrast: f64,
}

fn folder_outline(tint_rgb: Rgb, dark: bool, backdrops: &[Rgb]) -> Outline {
    let side = ink(dark);
    let tint = lch(tint_rgb);
    let c = outline_chroma(tint, side);
    let start = outline_start(tint, dark);
    let mut l = start;
    let mut stroke = if start == tint.l {
        tint_rgb
    } else {
        lch_rgb(Lch { l, c, h: tint.h })
    };
    let mut contrast = if backdrops.is_empty() {
        f64::INFINITY
    } else {
        worst_contrast(stroke, backdrops)
    };
    while contrast < FOLDER_OUTLINE_CONTRAST
        && (if dark {
            l < side.outline_end
        } else {
            l > side.outline_end
        })
    {
        l += if dark { OUTLINE_STEP } else { -OUTLINE_STEP };
        stroke = lch_rgb(Lch { l, c, h: tint.h });
        contrast = worst_contrast(stroke, backdrops);
    }
    Outline {
        dark,
        stroke,
        contrast,
    }
}

fn face_is_dark(l: f64) -> bool {
    l >= (LIGHT_INK.outline_start + DARK_INK.outline_start) / 2.0
}

fn nearest_legible_outline(tint_rgb: Rgb, dark: bool, backdrops: &[Rgb]) -> Option<Outline> {
    let tint = lch(tint_rgb);
    let start = outline_start(tint, dark);
    let c = outline_chroma(tint, ink(dark));
    let mut k = 1;
    while f64::from(k) * OUTLINE_STEP <= 1.0 {
        for l in [
            start - f64::from(k) * OUTLINE_STEP,
            start + f64::from(k) * OUTLINE_STEP,
        ] {
            if !(0.0..=1.0).contains(&l) {
                continue;
            }
            let stroke = lch_rgb(Lch { l, c, h: tint.h });
            let contrast = worst_contrast(stroke, backdrops);
            if contrast >= FOLDER_OUTLINE_CONTRAST {
                return Some(Outline {
                    dark: face_is_dark(l),
                    stroke,
                    contrast,
                });
            }
        }
        k += 1;
    }
    let mut greys: Vec<(Rgb, f64)> = (0..=255)
        .map(|v| {
            let g = f64::from(v) / 255.0;
            let rgb = [g, g, g];
            (rgb, lch(rgb).l)
        })
        .collect();
    greys.sort_by(|a, b| (a.1 - start).abs().total_cmp(&(b.1 - start).abs()));
    greys.into_iter().find_map(|(rgb, l)| {
        let contrast = worst_contrast(rgb, backdrops);
        (contrast >= FOLDER_OUTLINE_CONTRAST).then_some(Outline {
            dark: face_is_dark(l),
            stroke: rgb,
            contrast,
        })
    })
}

fn legible_outline(tint: Rgb, dark: bool, backdrops: &[Rgb]) -> Outline {
    let preferred = folder_outline(tint, dark, backdrops);
    if preferred.contrast >= FOLDER_OUTLINE_CONTRAST {
        return preferred;
    }
    let opposite = folder_outline(tint, !dark, backdrops);
    if opposite.contrast >= FOLDER_OUTLINE_CONTRAST {
        return opposite;
    }
    if let Some(nearest) = nearest_legible_outline(tint, dark, backdrops) {
        return nearest;
    }
    if opposite.contrast > preferred.contrast {
        opposite
    } else {
        preferred
    }
}

fn neutral_palette(dark: bool) -> FolderPalette {
    let white = of(SPECULAR);
    let palette = if dark {
        let tint = white;
        [
            mix(white, tint, 0.64),
            mix(of(FOLDER_FACE_DARK), tint, 0.12),
            mix(of(FOLDER_FACE_DARK), tint, 0.4),
            mix(of(FOLDER_INSIDE_DARK), tint, 0.24),
        ]
    } else {
        let tint = of(FOLDER_NEUTRAL_LIGHT);
        [
            tint,
            mix(white, tint, 0.06),
            mix(white, tint, 0.34),
            mix(white, tint, 0.64),
        ]
    };
    FolderPalette {
        stroke: color(palette[0]),
        face: color(palette[1]),
        inside_top: color(palette[2]),
        inside_bottom: color(palette[3]),
    }
}

pub fn folder_palette(
    group_tint: Option<RgbaColor>,
    dark: bool,
    profile_tint: RgbaColor,
    neutral: bool,
    backdrops: &[RgbaColor],
) -> FolderPalette {
    if group_tint.is_none() && neutral {
        return neutral_palette(dark);
    }
    let tint_rgb = of(group_tint.unwrap_or(profile_tint));
    let backdrops: Vec<Rgb> = backdrops.iter().map(|b| of(*b)).collect();
    let tint = lch(tint_rgb);
    let outline = legible_outline(tint_rgb, dark, &backdrops);
    let side = ink(outline.dark);
    let face = lch_rgb(Lch {
        l: side.face,
        c: (tint.c * side.face_chroma).min(side.face_chroma_max),
        h: tint.h,
    });
    FolderPalette {
        stroke: color(outline.stroke),
        face: color(face),
        inside_top: color(mix(face, outline.stroke, side.inside_top)),
        inside_bottom: color(mix(face, outline.stroke, side.inside_bottom)),
    }
}

