#!/usr/bin/env python3
"""Capture Savannah UI and exercise its browser chrome from a hidden probe.

Run ./build.sh first, then python3 Tests/savannah/review/browser_ui.py.
PNG evidence and JSON-lines probe output are written to a fresh temp directory.
Run one instance at a time. Fixtures listen only on localhost.
"""
import argparse
import json
import ssl
import subprocess
import sys
import tempfile
import time
from pathlib import Path
from string import ascii_lowercase

TESTS = Path(__file__).resolve().parents[2]
sys.path[:0] = [str(TESTS), str(TESTS / "savannah")]
import connection_failure as connection  # noqa: E402
import split_view as sv  # noqa: E402


def cmd(verb, **fields):
    result = sv.cmd({"do": verb, **fields})
    if result.get("onScreen") and isinstance(result["onScreen"], list):
        raise RuntimeError(f"Bench hid the probe after an activation: {result['onScreen']}")
    return result


def split(action, **fields):
    return cmd("split", action=action, **fields)


def press(code, chars, *mods, letgo=False):
    return cmd("press", code=code, chars=chars, mods=mods, letgo=letgo)


KEY_CODES = dict(zip(ascii_lowercase + " ", (0, 11, 8, 2, 14, 3, 5, 4, 34, 38, 40, 37, 46, 45,
                                               31, 35, 12, 15, 1, 17, 32, 9, 13, 7, 16, 6, 49)))


def tabs():
    return cmd("tabs")["tabs"]


def open_tab(url):
    tab = split("open", url=url)["resultID"]
    cmd("wait", id=tab, seconds=4)
    cmd("select", id=tab)
    return tab


def setting(id, value):
    values = cmd("settings", set=id, value=value)["values"]
    return {key: values[key] for key in ("sidebar.sizes", "window.glass.tune")}


class Review:
    def __init__(self, path):
        self.path = path
        self.log = path / "probe.jsonl"

    def record(self, name, data):
        with self.log.open("a") as log:
            print(json.dumps({"step": name, "result": data}), file=log)
        print(name, flush=True)

    def picture(self, name, **options):
        time.sleep(0.35)
        self.record(name, cmd("picture", path=str(self.path / f"{name}.png"), **options))

    def hub(self, name, *, hub=True, security=False):
        self.record(name, cmd("site", hub=hub, security=security, path=str(self.path / f"{name}.png")))

    def browser(self):
        cmd("resize", width=1040, height=670, steps=1)
        cmd("suggest", on=False)
        cmd("space", action="new", name="Fieldwork")
        page = open_tab(f"{sv.BASE}/Research%20overview")
        cmd("pin", id=page)
        pinned = open_tab(f"{sv.BASE}/Field%20notes")
        cmd("pinfolder", action="on")
        cmd("pinfolder", action="pin", id=pinned)
        self.record("pin folder", cmd("pinfolder", action="new", name="Project materials", id=pinned))
        group = open_tab(f"{sv.BASE}/Current%20draft")
        cmd("group", id=group, name="In progress", new=True)
        other = open_tab(f"{sv.BASE}/Reference")
        self.record("unload ordinary tab", cmd("unload", id=group))
        self.record("unload square pin", cmd("unload", id=page))
        for look in ("light", "dark"):
            cmd("ui", look=look)
            self.hub(f"site-hub-http-{look}")
            for glass in (False, True):
                cmd("ui", glass=glass)
                for width in (120, 400):
                    setting("sidebar.size.width", width)
                    self.picture(f"sidebar-{look}-glass-{int(glass)}-{width}")
            press(17, "t", "cmd", letgo=True)
            if cmd("suggest")["typed"]:
                press(51, "\x7f")
            self.record(f"command T {look}", cmd("suggest"))
            self.picture(f"omnibox-empty-{look}")
            self.record(f"omnibox field {look}", cmd("field", text="Research"))
            self.picture(f"omnibox-suggestions-{look}")
            press(53, "\x1b")
            self.record(f"Escape {look}", cmd("suggest"))

        before = len(tabs())
        press(17, "t", "cmd", letgo=True)
        press(0, "a", "cmd")
        cmd("field", text=f"{sv.BASE}/New%20reading")
        press(36, "\r")
        self.record("Return from floating new tab", {"before": before, "tabs": tabs()})
        for look in ("light", "dark"):
            cmd("ui", look=look)
            for _ in range(3):
                press(48, "\t", "ctrl")
                switcher = cmd("switcher")
                if switcher["visible"]:
                    break
            self.record(f"switcher {look}", switcher)
            self.picture(f"switcher-{look}")
            press(53, "\x1b", "ctrl", letgo=True)
            self.record(f"switcher after Escape {look}", cmd("switcher"))
        for look in ("light", "dark"):
            cmd("ui", look=look)
            self.record(f"copy address {look}", cmd("copyaddress"))
            self.picture(f"copy-address-{look}")

        cmd("select", id=other)
        cmd("ui", shield=False, dusk=False)
        self.hub("site-hub-no-settings-dark")
        cmd("ui", shield=True, look="light", glass=False)
        for key, value in {"width": 120, "inset": 24, "topBar": 32, "lightsLeft": 60,
                           "lightsTop": 40, "navigationButton": 36,
                           "addressButton": 36, "addressText": 20}.items():
            setting(f"sidebar.size.{key}", value)
        self.record("extreme sidebar and lights", cmd("probe"))
        self.picture("sidebar-extreme-light")
        self.record("reset sidebar", setting("sidebar.size.reset", True))
        self.picture("sidebar-reset-light")

    def settings(self):
        cmd("spoof", site="example.test", subdomains=True)
        cmd("spoof", site="a-much-longer-website-name-for-the-layout-review.example.test")
        self.record("Spoof Mode settings search", cmd("settings", find="fullscreen lock")["found"])
        self.record("Spoof Mode fullscreen disabled", cmd("spoof", settings={"fullscreen": False})["settings"]["fullscreen"])
        self.record("Spoof Mode search while disabled", cmd("settings", find="fullscreen lock")["found"])
        cmd("spoof", settings={"fullscreen": True})
        cmd("resize", width=1140, height=1300, steps=1)
        setting("sidebar.size.width", 180)
        for look in ("light", "dark"):
            cmd("ui", look=look, show="search://settings/spoof")
            self.picture(f"settings-spoof-{look}", page=False)
            cmd("ui", glass=True, show="search://settings/appearance")
            self.picture(f"settings-appearance-{look}", page=False)
            cmd("ui", glass=False)
            self.picture(f"settings-appearance-glass-off-{look}", page=False)
        cmd("ui", glass=True)
        for query in ("glass tuning", "sidebar sizing", "fullscreen lock"):
            for tab in tabs():
                if tab["internal"].startswith("search://settings"):
                    split("close", id=tab["id"])
            cmd("ui", show="search://settings/appearance")
            time.sleep(0.5)
            if query == "fullscreen lock":
                cmd("spoof", settings={"fullscreen": False})
            for char in query:
                press(KEY_CODES[char], char)
            for look in ("light", "dark"):
                cmd("ui", look=look)
                self.picture(f"settings-search-{query.replace(' ', '-')}-{look}", page=False)
        for knob, value in {"blur": 0.3, "saturation": 0.1, "brightness": 0.8, "tintAmount": 0.5}.items():
            setting(f"window.glass.tune.{knob}", value)
        self.record("changed glass settings", cmd("glasstune"))
        self.record("reset glass tuning", setting("window.glass.tune.reset", True))
        self.record("reset glass report", cmd("glasstune"))

    def spoof(self):
        cmd("spoof", site="localhost", subdomains=True)
        tab = open_tab(f"http://review.localhost:{sv.srv.server_port}/inherited-rule")
        self.record("active spoof subdomain", next(page for page in tabs() if page["id"] == tab))
        self.record("spoof rules before child toggle", cmd("spoof")["sites"])
        self.picture("spoof-inherited-rule-before")
        press(1, "s", "opt", "shift", "cmd", letgo=True)
        self.record("spoof rules after child toggle", cmd("spoof")["sites"])
        self.picture("spoof-inherited-rule-after")

    @staticmethod
    def reached(read, done, what):
        """connection.until's last answer, only once it is the one waited for:
        at its deadline it hands back the last, which pictures under this
        state's name would mislabel."""
        last = connection.until(read, done)
        if not done(last):
            raise SystemExit(f"FAIL: never reached {what}: {last}")
        return last

    def warnings(self):
        cmd("resize", width=1000, height=600, steps=1)
        http = open_tab(sv.BASE.replace("http:", "https:", 1) + "/plain-http")
        status = lambda: cmd("connectionfailure", id=http)
        self.record("no HTTPS on local HTTP server", self.reached(status, lambda state: state["warning"] == "http", "the HTTP warning"))
        for look in ("light", "dark"):
            cmd("ui", look=look)
            self.picture(f"connection-http-{look}", page=False)
        with tempfile.TemporaryDirectory() as cert_home:
            cert = Path(cert_home) / "cert.pem"
            key = Path(cert_home) / "key.pem"
            subprocess.run(
                ["/usr/bin/openssl", "req", "-x509", "-nodes", "-newkey", "rsa:2048",
                 "-days", "1", "-subj", "/CN=Savannah connection review",
                 "-keyout", str(key), "-out", str(cert)],
                check=True, capture_output=True,
            )
            tls = ssl.SSLContext(ssl.PROTOCOL_TLS_SERVER)
            tls.load_cert_chain(cert, key)
            with connection.TLSServer(("127.0.0.1", 0), tls) as server:
                connection.start(server)
                try:
                    url = f"https://localhost.:{server.server_port}/page"
                    tab = open_tab(url)
                    status = lambda: cmd("connectionfailure", id=tab)
                    self.record("untrusted certificate", self.reached(status, lambda state: state["warning"] == "certificate", "the certificate warning"))
                    for look in ("light", "dark"):
                        cmd("ui", look=look)
                        self.picture(f"connection-certificate-{look}", page=False)
                        self.hub(f"site-hub-certificate-blocked-{look}")
                    cmd("connectionfailure", id=tab, proceed=True)
                    arrived = lambda: next(page for page in tabs() if page["id"] == tab)
                    self.record("certificate exception accepted", self.reached(arrived, lambda page: page["title"] == "connection probe" and not page["failure"], "the page past the exception"))
                    for look in ("light", "dark"):
                        cmd("ui", look=look)
                        self.hub(f"site-hub-certificate-exception-{look}")
                        self.hub(f"site-card-certificate-exception-{look}", hub=False, security=True)
                finally:
                    server.shutdown()

    def empty(self):
        cmd("ui", look="dark", glass=False)
        last = open_tab(f"{sv.BASE}/last-page")
        for tab in tabs():
            if tab["id"] != last:
                cmd("pin", id=tab["id"], off=True)
                split("close", id=tab["id"])
        self.record("before closing the last page", tabs())
        press(13, "w", "cmd", letgo=True)
        self.record("last tab closed", tabs())
        for look in ("light", "dark"):
            cmd("ui", look=look)
            self.picture(f"last-tab-closed-{look}")
        press(17, "t", "cmd", letgo=True)
        for look in ("light", "dark"):
            cmd("ui", look=look)
            self.picture(f"empty-window-omnibox-{look}")
        press(53, "\x1b")
        self.record("empty window after Escape", {"tabs": tabs(), "suggest": cmd("suggest")})
        self.picture("empty-window-after-escape")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--section", choices=("all", "browser", "settings", "warnings", "spoof", "empty"), default="all")
    parser.add_argument("--liquid-off", action="store_true", help="Use a frosted window and disable Liquid Glass tabs and pins")
    args = parser.parse_args()
    path = Path(tempfile.mkdtemp(prefix="savannah-ui-"))
    print(f"Evidence directory {path}", flush=True)
    sv.use(f"ui-review-{args.section}-{int(args.liquid_off)}")
    try:
        sv.setup(sidebar=True, spaces=True, **{"sidebar.sizing.on": True, "window.glass.tuning.on": True,
                                             "tabs.liquid": not args.liquid_off, "tabs.liquid.pins": not args.liquid_off})
        if args.section in ("spoof", "all"):
            # A user-assigned chord travels through the window's local keyboard
            # handler. The default menu equivalent needs a key window.
            shortcuts = {"view.spoof": {"key": {"key": "s", "command": True, "option": True,
                                              "shift": True, "control": False}}}
            subprocess.run(["defaults", "write", sv.SUITE, "shortcuts", "-data",
                            json.dumps(shortcuts).encode().hex()], check=True)
        material = "frosted" if args.liquid_off else "liquid"
        subprocess.run(["defaults", "write", sv.SUITE, "window.glass.style", "-string", material], check=True)
        sv.launch()
        review = Review(path)
        for section in ("browser", "settings", "warnings", "spoof", "empty"):
            if args.section in ("all", section):
                getattr(review, section)()
    finally:
        sv.finish()


if __name__ == "__main__":
    main()
