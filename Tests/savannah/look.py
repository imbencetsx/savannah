#!/usr/bin/env python3
"""Pictures of the whole window, for looking at savannah's design.

Build first (`./build.sh`), then
`python3 Tests/savannah/look.py OUT_DIR [state ...] [--set key=value ...]`.
The app is started hidden in a world of its own, given a column of tabs
(three pinned, one in a folder of sites) on a local server, and pictured
in each state asked for (all when none are), light and dark:
- plain: the window as it starts;
- glass: Liquid Glass on the tabs and pinned squares;
- arc: Arc mode (ArcMode.swift);
- arc-glass: Arc mode with Liquid Glass.
`--set key=value` writes a setting first (true/false, or a number).
Nothing is checked: the PNGs are for a person, or a reviewer, to look at.
"""
import subprocess
import sys
import threading
import time
from http.server import ThreadingHTTPServer, BaseHTTPRequestHandler
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent.parent))
import split_view as sv  # noqa: E402

sv.use("savannah-look")

SITES = [("Mail", "#2f6fde"), ("Calendar", "#e0533d"), ("Music", "#fa2d55"),
         ("Docs", "#1f8f5f"), ("News", "#6b4fd8"), ("Weather", "#f2a33a"), ("Notes", "#d9b300")]

# Each state: the settings written before launch, and the Settings switches
# moved once it is up, as Settings moves them.
STATES = {
    "plain": ({}, {}),
    "glass": ({"tabs.liquid": True, "tabs.liquid.pins": True}, {}),
    "arc": ({}, {"look.arc": True}),
    "arc-glass": ({"tabs.liquid": True, "tabs.liquid.pins": True}, {"look.arc": True}),
}


class Page(BaseHTTPRequestHandler):
    def do_GET(self):
        name = self.path.strip("/").split("?")[0] or "Mail"
        colour = dict(SITES).get(name, "#888")
        body = f"""<!doctype html><title>{name}</title>
<link rel=icon href="data:image/svg+xml,<svg xmlns='http://www.w3.org/2000/svg' viewBox='0 0 16 16'><rect width='16' height='16' rx='4' fill='{colour.replace('#', '%23')}'/></svg>">
<style>body {{ margin: 0; font: 15px system-ui; }} header {{ background: {colour}; color: white; padding: 28px 40px; font-size: 28px; font-weight: 600; }}
p {{ margin: 24px 40px; color: #444; line-height: 1.6; max-width: 640px; }}</style>
<header>{name}</header>
<p>A page of {name.lower()} for looking at the window around it. Lorem ipsum dolor sit amet, consectetur adipiscing elit,
sed do eiusmod tempor incididunt ut labore et dolore magna aliqua.</p>""".encode()
        self.send_response(200)
        self.send_header("Content-Type", "text/html")
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def log_message(self, *a):
        pass


def value(text):
    if text in ("true", "false"):
        return text == "true"
    try:
        return float(text) if "." in text else int(text)
    except ValueError:
        return text


def write(key, v):
    kind = "-bool" if isinstance(v, bool) else "-float" if isinstance(v, float) else "-int" if isinstance(v, int) else "-string"
    subprocess.run(["defaults", "write", sv.SUITE, key, kind, str(v).lower() if isinstance(v, bool) else str(v)])


def main():
    args = sys.argv[1:]
    if not args:
        sys.exit(__doc__)
    out = Path(args.pop(0)).resolve()
    out.mkdir(parents=True, exist_ok=True)
    extra = {}
    # Every key=value after a --set, up to the next state name or --set.
    while "--set" in args:
        i = args.index("--set")
        j = i + 1
        while j < len(args) and "=" in args[j]:
            key, _, v = args[j].partition("=")
            extra[key] = value(v)
            j += 1
        if j == i + 1:
            sys.exit("--set wants key=value after it\n" + __doc__)
        del args[i:j]
    unknown = [a for a in args if a not in STATES]
    if unknown:
        sys.exit(f"not a state: {', '.join(unknown)} (states: {', '.join(STATES)})")
    states = args or list(STATES)

    server = ThreadingHTTPServer(("127.0.0.1", 0), Page)
    threading.Thread(target=server.serve_forever, daemon=True).start()
    base = f"http://127.0.0.1:{server.server_port}"
    try:
        for state in states:
            sv.setup(**{"privacy.httpsFirst": False})
            written, switched = STATES[state]
            for key, v in {**written, **extra}.items():
                write(key, v)
            sv.launch()
            for key, v in switched.items():
                answer = sv.cmd({"do": "settings", "set": key, "value": v})
                if "error" in answer:
                    print(f"{state}: {key}: {answer['error']}")
            tabs = [sv.cmd({"do": "open", "url": f"{base}/{name}"})["id"] for name, _ in SITES]
            for tab in tabs:
                sv.cmd({"do": "wait", "id": tab, "seconds": 10})
            for tab in tabs[:3]:
                sv.cmd({"do": "pin", "id": tab})
            # A page in front, as someone reading it would have.
            sv.cmd({"do": "select", "id": tabs[4]})
            time.sleep(1.5)
            for look in ("light", "dark"):
                sv.cmd({"do": "ui", "look": look})
                time.sleep(1.2)
                path = out / f"{state}-{look}.png"
                answer = sv.cmd({"do": "picture", "path": str(path)})
                print(path if "error" not in answer else f"{state}-{look}: {answer['error']}")
            sv.quit()
    finally:
        sv.finish()


if __name__ == "__main__":
    main()
