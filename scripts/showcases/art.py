"""Landscapes drawn from noise: the wallpaper and the made-up sites' photos
in Settings' pictures (take.py). savannah's own, so no one's photo is in the
app."""
import numpy as np
from PIL import Image, ImageFilter

SCENES = {
    # sky from top to horizon, the sun (x, y, colour), the farthest ridge and the nearest
    "dawn": (["#3b3f7a", "#8a6aa8", "#f0a08a", "#ffd9a6"], (0.68, 0.50, "#fff2cf"), "#d99aa0", "#231f3d", 7),
    "lagoon": (["#1f6f9c", "#58b0c4", "#bfe6dc", "#f4f3dc"], (0.30, 0.40, "#ffffff"), "#a7d3cd", "#0f3c47", 8),
    "dune": (["#5a86b5", "#a9c6d8", "#f6dcb8", "#ffcf96"], (0.42, 0.36, "#fff6dc"), "#f0b987", "#7a2f22", 3),
    "night": (["#070b1f", "#14204a", "#2f3f7d", "#6a6aa6"], (0.74, 0.24, "#f2f0ff"), "#4c5590", "#070a18", 11),
    "forest": (["#9fc0b4", "#c9dccb", "#eaeed8", "#f7f3df"], (0.55, 0.34, "#fffdf0"), "#a9c3ae", "#142c22", 14),
    "rose": (["#7c4b8c", "#d0709a", "#f7a99b", "#ffe0c2"], (0.24, 0.46, "#fff4e0"), "#e79aa4", "#3a1836", 21),
}


def rgb(text):
    return np.array([int(text[i:i + 2], 16) for i in (1, 3, 5)], float)


def ridge(width, rng, rough):
    x = np.linspace(0, 1, width)
    y = np.zeros(width)
    for octave in range(9):
        n = 2 ** octave + 2
        points = rng.uniform(-1, 1, n + 1)
        at = x * (n - 1)
        i = at.astype(int)
        t = at - i
        t = t * t * (3 - 2 * t)
        y += (points[i] * (1 - t) + points[i + 1] * t) * rough ** octave
    return y


def scene(name, width, height):
    sky, (sx, sy, sun), far, near, seed = SCENES[name]
    rng = np.random.default_rng(seed)
    v = np.linspace(0, 1, height)
    stops = np.linspace(0, 0.72, len(sky))
    column = np.stack([np.interp(v, stops, [rgb(c)[k] for c in sky]) for k in range(3)], 1)
    image = np.repeat(column[:, None, :], width, 1)
    ys, xs = np.mgrid[0:height, 0:width]
    away = np.hypot((xs / width - sx) * width / height, ys / height - sy)
    glow = np.exp(-(away / 0.34) ** 1.4)[..., None] * 0.55
    disc = np.clip((0.046 - away) * height / 2, 0, 1)[..., None]
    image = image * (1 - glow) + rgb(sun) * glow
    if name == "night":
        stars = rng.random((height, width)) > 0.9994
        image += (stars * rng.uniform(60, 190, (height, width)))[..., None] * (1 - v[:, None, None])
    image = image * (1 - disc) + rgb(sun) * disc
    layers = 7
    for n in range(layers):
        t = n / (layers - 1)
        top = (0.50 + 0.43 * t ** 1.15 + ridge(width, rng, 0.50 - 0.05 * t) * (0.085 - 0.02 * t)) * height
        colour = rgb(far) * (1 - t) ** 1.2 + rgb(near) * (1 - (1 - t) ** 1.2)
        depth = np.clip((ys - top[None, :]) / (height * 0.26), 0, 1)[..., None]
        haze = rgb(sky[-1]) * 0.45 + rgb(far) * 0.55
        body = colour * (1 - depth * 0.55 * (1 - t)) + haze * depth * 0.55 * (1 - t)
        cover = np.clip(ys - top[None, :] + 0.5, 0, 1)[..., None]
        image = image * (1 - cover) + body * cover
    image += rng.normal(0, 1.6, (height, width, 1))
    return Image.fromarray(np.clip(image, 0, 255).astype("uint8"))


def icon(colour, letter, size=128):
    """A site's icon: its letter on its colour."""
    from PIL import ImageDraw, ImageFont
    big = Image.new("RGBA", (size * 4, size * 4), (0, 0, 0, 0))
    pen = ImageDraw.Draw(big)
    pen.rounded_rectangle((0, 0, size * 4 - 1, size * 4 - 1), size, fill=colour)
    font = ImageFont.truetype("/System/Library/Fonts/SFNSRounded.ttf", int(size * 2.9))
    try:
        font.set_variation_by_axes([700])
    except Exception:
        pass
    pen.text((size * 2, size * 2), letter, font=font, fill="white", anchor="mm")
    return big.resize((size, size), Image.LANCZOS)


if __name__ == "__main__":
    import sys
    for name in SCENES:
        scene(name, 960, 600).save(f"{sys.argv[1]}/{name}.png")
