#!/usr/bin/env python3
"""index.html with what the repository knows today: the newest release, and
the headings drawn. build.sh runs it."""
import hashlib
import json
import re
import subprocess
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
site = sys.argv[1] if len(sys.argv) > 1 else "https://github.com/imbencetsx/savannah"
page = (HERE / "index.html").read_text()

release = json.loads(subprocess.run(["gh", "api", "repos/imbencetsx/savannah/releases/latest"], capture_output=True, text=True, check=True).stdout)
found = {}
for a in release["assets"]:
    if m := re.fullmatch(r"Savannah-([\d.]+)-(arm64|x86_64)\.dmg", a["name"]): found[m[2]] = (m[1], a["browser_download_url"], a["size"])

for name, value in {"VERSION": found["arm64"][0], "ARM": found["arm64"][1], "INTEL": found["x86_64"][1],
                    "SIZE": f"{found['arm64'][2] / 1e6:.0f} MB", "SITE": site}.items():
    page = page.replace("{{" + name + "}}", value)
# The headings in the app's own inflated serif: its font, its numbers, its outlines.
root = HERE.parent
serif = (root / "Sources/Search/Savannah/WelcomeSerif.swift").read_text()
inflate, tracking = (re.search(rf"static let {name}: CGFloat = (-?[\d.]+)", serif)[1] for name in ("inflate", "looser"))
tool = HERE / "target/letters"
if not tool.exists() or tool.stat().st_mtime < (HERE / "letters.swift").stat().st_mtime:
    subprocess.run(["swiftc", "-O", "-swift-version", "5", str(HERE / "letters.swift"), "-o", str(tool)], check=True)
heads = re.findall(r"<(h[12])>(.+?)</h[12]>", page)
lines = json.loads(subprocess.run([str(tool), str(root / "Fonts/InstrumentSerif-Regular.ttf"), tracking], input="\n".join(h[1] for h in heads) + "\n",
                                  capture_output=True, text=True, check=True).stdout)
for (tag, text), words in zip(heads, lines):
    drawn, n = "", 0
    for w in words:
        paths = "".join(f'<path style="--n:{n + i}" d="{d}"/>' for i, d in enumerate(w["letters"])); n += len(w["letters"])
        drawn += (f'<span class="word" aria-hidden="true" style="width:{w["wide"] / 1000:.4f}em;margin-right:{w["gap"] / 1000:.4f}em">'
                  f'<svg viewBox="0 -760 {w["wide"]:.1f} 760">{paths}</svg></span>')
    page = page.replace(f"<{tag}>{text}</{tag}>", f'<{tag} style="--inflate:{float(inflate) * 1000:g}"><span class="read">{text}</span>{drawn}</{tag}>')
# Each file by what's in it, so a page never meets another build's styles or code.
for name in ("style.css", "savannah_site.js", "savannah_site_bg.wasm"):
    page = page.replace(name, f"{name}?v={hashlib.sha256((HERE / 'dist' / name).read_bytes()).hexdigest()[:10]}")
(HERE / "dist/index.html").write_text(page)
