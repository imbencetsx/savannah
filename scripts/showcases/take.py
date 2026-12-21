#!/usr/bin/env python3
"""Takes the pictures Settings shows: the app itself, in a test world of its
own, over savannah's own wallpaper and made-up sites. Run it after a change
to how the window looks:

    ./build.sh && python3 scripts/showcases/take.py [light|dark] [NAME…]

It needs Screen Recording for the terminal, macOS 26 for Liquid Glass and a
2x screen. A window comes up behind yours while it runs; nothing of yours is
in a picture (studio.swift's filter names the only windows it may hold), and
nothing of yours is read. With names, only those pictures are taken. They go
to Showcases/ as NAME-light.heic and NAME-dark.heic, which build.sh copies
into the app.
"""
import json
import plistlib
import subprocess
import sys
import tempfile
import time
from pathlib import Path

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[1]
sys.path[:0] = [str(HERE), str(ROOT / "Tests")]
import art
import sites
import split_view as sv

OUT = ROOT / "Showcases"
WORK = Path(tempfile.gettempdir()) / "savannah-showcases"

# savannah's own defaults (Defaults.swift), which a test world starts without.
BASE = {
    "bench": True, "welcomed": True, "address.shown": True, "newtab.floating": True, "address.floats": True,
    "window.glass": True, "window.glass.style": "liquid", "window.glass.clear": 0.6, "window.glass.grain": 0.22,
    "look.ardia": True, "look.ardia.applied": True, "look.ardia.glass": True, "tabs.highlight.glow": True, "look.clean": True,
    "sidebar": True, "sidebar.position": "right", "sidebar.glass": True, "sidebar.width": 248.0, "sidebar.foldButton": True,
    "layout.cards": True, "address.place": "side", "tabs.highContrast": True, "tabs.liquid.pins": True, "pins.colours": False,
    "foot.bookmarks.hidden": True, "foot.extensions.hidden": True, "foot.profile.hidden": True,
    "spaces": True, "spaces.buttons": True, "spaces.dots": True, "window.card.gap": 5.0, "bookmarks.bar": False,
    "home.theme": "off", "sidebar.hides": False, "tabs.memory": False, "window.lights.grey": False, "tabs.lazy": False, "motion.instant": True, "start.fresh": False,
}


# The first space's glass as it ships, but which kind: that's each picture's.
BASE["spaces.glass"] = json.dumps({sv.FIRST_SPACE: {"intensity": 0.09, "clear": 0.62, "passThrough": 0.95, "controlOpacity": 0.49}}).encode()


def write(values):
    """Into the test world's own settings."""
    file = WORK / "settings.plist"
    now = subprocess.run(["defaults", "export", sv.SUITE, "-"], capture_output=True).stdout
    now = plistlib.loads(now) if now else {}
    now.update(values)
    file.write_bytes(plistlib.dumps(now))
    subprocess.run(["defaults", "import", sv.SUITE, str(file)], check=True)


class Studio:
    def __init__(self, wallpaper, pid):
        self.run = subprocess.Popen([str(WORK / "studio"), str(wallpaper), str(pid)], stdin=subprocess.PIPE, stdout=subprocess.PIPE, text=True)
        _, self.width, self.height = self.run.stdout.readline().split()

    def say(self, line):
        self.run.stdin.write(line + "\n"); self.run.stdin.flush()
        answer = self.run.stdout.readline().strip()
        if answer.startswith("error") or not answer: raise RuntimeError(answer or "the studio stopped")
        return answer

    def windows(self):
        return [w.split(",") for w in self.say("windows").split()[1:]]

    def shoot(self, name, box):
        file = WORK / f"{name}.png"
        self.say(f"{file} " + " ".join(str(n) for n in box))
        return file

    def close(self):
        self.run.stdin.close(); self.run.wait(5)


def launch(values):
    write(values)
    before = sv.running()
    Path(sv.SOCK).unlink(missing_ok=True)
    subprocess.run(["open", "-n", "-g", "--env", f"SEARCH_PROBE={sv.W}", "--env", "SEARCH_PROBE_SHOWN=1", sv.APP], check=True)
    for _ in range(200):
        if Path(sv.SOCK).exists(): break
        time.sleep(0.1)
    time.sleep(2.5)
    sv.started.update((sv.running() - before) & sv.holding())


def main_pid():
    return int(sorted(sv.pids(), key=int)[0])


def tabs():
    return sv.cmd({"do": "tabs"})["tabs"]


def open_page(host, **how):
    made = sv.cmd({"do": "open", "url": f"https://{host}/", **how})["id"] if how else sv.sp("open", url=f"https://{host}/")["resultID"]
    for _ in range(30):
        time.sleep(0.1)
        if sv.cmd({"do": "connectionfailure", "id": made})["warning"] == "certificate": break
    sv.cmd({"do": "connectionfailure", "id": made, "proceed": True})
    time.sleep(0.5)
    return made


def furnish():
    """The window's tabs, once: pins, a group and a few more."""
    blank = [t["id"] for t in tabs()]
    ids = {host: open_page(host) for host in ["paperweight.example", "supper.example", "lowtide.example", "fernhill.example",
                                              "nightsky.example", "cabins.example", "farther.example", "slowroads.example"]}
    for id in blank: sv.sp("close", id=id)
    for host in ["paperweight.example", "supper.example", "lowtide.example"]:
        sv.cmd({"do": "pin", "id": ids[host]})
    sv.cmd({"do": "group", "id": ids["farther.example"], "new": True, "name": "Autumn trip"})
    sv.cmd({"do": "group", "id": ids["cabins.example"], "name": "Autumn trip"})
    return ids


# What's taken: the pictures by name, each with the settings it differs in,
# what's done in the window first, and the part of it kept, in points from
# the window's top left (negative: the wallpaper over or beside it).
W, H = 1100, 700
ALL = (-60, -130, W + 120, 580)            # the window and the sky over it
SIDE = (W - 680, -96, 760, 362)            # the column, life size
CHOICE = (W - 420, -34, 460, 288)          # the column and the page's corner
ROWS = (W - 262, 86, 276, 172)             # a few tabs, close
WHOLE = (-30, -30, W + 60, 725)            # the window, whole
CORNER = (W - 360, -8, 208, 130)          # where the page meets the edges




def put(id, value): sv.cmd({"do": "settings", "set": id, "value": value})
def ui(**what): sv.cmd({"do": "ui", **what})


def layout(name): return lambda: put("tabs.layout", name), lambda: put("tabs.layout", "right")
def cards(on): return lambda: (front("Tonight"), ui(cards=on)), lambda: (ui(cards=True), front("Four days"))
def gap(points): return lambda: (front("Tonight"), put("window.card.gap", points)), lambda: (put("window.card.gap", 5.0), front("Four days"))


def glass(style):
    """The glass, as its picture in Settings chooses it."""
    def act():
        ui(glass=style != "off")
        put("look.ardia.glass", style == "smoky")
        write({"window.glass.style": "frosted" if style == "frosted" else "liquid"})  # read again as it lands
    def back():
        ui(glass=True); put("look.ardia.glass", True); write({"window.glass.style": "liquid"})
    return act, back


def lit(name):
    """The tab you're on."""
    def act():
        put("tabs.highlight.glow", name == "glow"); write({"tabs.liquid": name == "glass"})
    def back():
        write({"tabs.liquid": False}); put("tabs.highlight.glow", True)
    return act, back


def field(text):
    """The address field over the page, as ⌘T has it, and words in it."""
    def act():
        write({"address.floatingOnCommand": True}); time.sleep(0.4)
        sv.cmd({"do": "field", "text": text}); time.sleep(1.2)
    def back():
        front("Four days"); write({"address.floatingOnCommand": False})
    return act, back


def front(start): sv.sp("select", id=next(t["id"] for t in tabs() if t["title"].startswith(start)))


def visiting(start):
    """Another of the tabs in front."""
    return lambda: front(start), lambda: front("Four days")


def new_page(host, **how):
    """A page of its own for the picture, closed after."""
    made = []
    def act():
        made.append(open_page(host, **how)); sv.sp("select", id=made[-1]); time.sleep(0.4)
    def back():
        sv.sp("close", id=made.pop()); front("Four days")
    return act, back


def split():
    def act():
        ids = {t["title"]: t["id"] for t in tabs()}
        left = next(i for n, i in ids.items() if n.startswith("Four days"))
        right = next(i for n, i in ids.items() if n.startswith("Tonight"))
        sv.sp("pair", id=right, **{"with": left}, side="right"); time.sleep(0.8)
    def back():
        sv.sp("leave", id=next(t["id"] for t in tabs() if t["title"].startswith("Tonight")))
        front("Four days")
    return act, back


def tinted(colours):
    def act():
        glass("liquid")[0](); sv.cmd({"do": "space", "action": "gradient", "colours": colours, "angle": 150})
    def back():
        sv.cmd({"do": "space", "action": "gradient", "colours": []}); glass("smoky")[1]()
    return act, back


# The part of the window kept, in points from its top left (negative: the
# wallpaper over or beside it).
W, H = 1100, 700
ALL = (-60, -130, W + 120, 580)            # the window and the sky over it
SIDE = (W - 680, -96, 760, 362)            # the column, life size
CHOICE = (W - 420, -34, 460, 288)          # the column and the page's corner
ROWS = (W - 262, 256, 276, 172)            # a few tabs, close
WHOLE = (-30, -30, W + 60, 725)            # the window, whole
CORNER = (W - 360, -8, 208, 130)          # where the page meets the edges
AS_IS = (lambda: None, lambda: None)

# What's taken: each picture's name, what's done in the window for it and
# how that's undone, and the part kept.
SHOTS = {
    "general": (AS_IS, ALL), "tabs": (AS_IS, SIDE), "glass": (glass("liquid"), SIDE), "look": (AS_IS, CHOICE),
    **{f"glass-{g}": (glass(g), CHOICE) for g in ("off", "frosted", "liquid", "smoky")},
    **{f"lit-{t}": (lit(t), ROWS) for t in ("grey", "glass", "glow")},
    **{f"layout-{l}": (layout(l), WHOLE) for l in ("left", "right", "top", "icons")},
    "card-on": (cards(True), CORNER), "card-off": (cards(False), CORNER),
    **{f"gap-{g}": (gap(float(g)), CORNER) for g in (8, 5, 3)},
    "spaces": (tinted(["#FF9A8B", "#A06CD5"]), SIDE), "browsing": (split(), ALL),
    "appearance": (visiting("What to cook"), ALL), 
    "passwords": (new_page("orchard.example"), ALL), "privacy": (new_page("cabins.example", private=True), ALL),
    "keyboard": (field("four"), ALL),
    "hello": (tinted(["#F7B267", "#E4572E"]), ALL),
}


def shoot(look, names):
    sv.use(f"showcases-{look}"); sv.setup()
    sites.draw()
    base = dict(BASE, look=look)
    base["network.proxy"] = json.dumps(dict(mode="http", host="127.0.0.1", port=str(sites.serve(WORK / look)), username="")).encode()
    studio = None
    try:
        launch(base)
        sv.cmd({"do": "resize", "width": W, "height": H, "steps": 1})
        furnish()
        studio = Studio(WORK / f"wall-{look}.png", main_pid())
        def where():
            """The window's corner, once it has one and stays there: the
            desktop swiped across mid-picture carries it along."""
            seen = None
            for _ in range(60):
                now = next(((int(w[0]), int(w[1])) for w in studio.windows() if int(w[2]) == W), None)
                if now and now == seen: return now
                seen = now; time.sleep(0.1)
            raise RuntimeError("the window never settled")

        for name in names:
            (act, back), box = SHOTS[name]
            act(); time.sleep(0.9)
            print(name, look, flush=True)
            for _ in range(5):
                place = where()
                studio.shoot(f"{name}-{look}", (place[0] + box[0], place[1] + box[1], box[2], box[3]))
                if where() == place: break
            else: raise RuntimeError(f"{name}: the window kept moving")
            back()
    finally:
        if studio: studio.close()
        sv.quit()


def main():
    given = sys.argv[1:]
    looks = [given.pop(0)] if given[:1] in (["light"], ["dark"]) else ["light", "dark"]
    names = given or list(SHOTS)
    WORK.mkdir(exist_ok=True); OUT.mkdir(exist_ok=True)
    tool = HERE / "studio.swift"
    if not (WORK / "studio").exists() or (WORK / "studio").stat().st_mtime < tool.stat().st_mtime:
        subprocess.run(["swiftc", "-O", "-swift-version", "5", str(tool), "-o", str(WORK / "studio")], check=True, capture_output=True)
    for look, scene in [("light", "lagoon"), ("dark", "night")]:
        if not (WORK / f"wall-{look}.png").exists(): art.scene(scene, 2560, 1608).save(WORK / f"wall-{look}.png")
    for look in looks:
        (WORK / look).mkdir(exist_ok=True)
        shoot(look, names)
        for name in names:
            subprocess.run(["sips", "-s", "format", "heic", "-s", "formatOptions", "90", str(WORK / f"{name}-{look}.png"),
                            "--out", str(OUT / f"{name}-{look}.heic")], check=True, capture_output=True)


if __name__ == "__main__":
    main()
