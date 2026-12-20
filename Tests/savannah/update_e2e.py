#!/usr/bin/env python3
"""savannah updates itself from a release, end to end (SavannahUpdates.swift).

Build twice first, a minute apart: `./build.sh`, copy build/Search.app to
OLD, then `./build.sh release dmg` (a newer build and its disk image). Then
`python3 Tests/savannah/update_e2e.py OLD/Search.app build/Savannah-<v>-arm64.dmg`.

A local server answers as GitHub's API does for the latest release, with
the disk image, savannah-update.json and its signature made with a test
key handed to the app (test runs only). The old app, started hidden in a
world of its own:
- with the file signed by another key: nothing found, the app untouched;
- with a disk image that isn't the one the file names: refused, untouched;
- with everything right: the newer build swapped in where the app is, the
  old one set aside until it quits, then gone.
"""
import http.server
import json
import os
import shutil
import subprocess
import sys
import tempfile
import threading
import time
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "Tests"))
import split_view as sv  # noqa: E402

OLD, DMG = Path(sys.argv[1]).resolve(), Path(sys.argv[2]).resolve()
sv.use("update-e2e")
t = sv.T()
SIGN = ["swift", str(ROOT / "scripts/savannah-sign.swift")]


def plist(app, key):
    return subprocess.run(["/usr/libexec/PlistBuddy", "-c", f"Print {key}", f"{app}/Contents/Info.plist"],
                          capture_output=True, text=True).stdout.strip()


def keygen():
    private = subprocess.run(SIGN + ["keygen"], capture_output=True, text=True, check=True).stdout.strip()
    public = subprocess.run(SIGN + ["public"], input=private, capture_output=True, text=True, check=True).stdout.strip()
    return private, public


serve = Path(tempfile.mkdtemp(prefix="savannah-feed-"))
handler = lambda *a: http.server.SimpleHTTPRequestHandler(*a, directory=str(serve))  # noqa: E731
http.server.SimpleHTTPRequestHandler.log_message = lambda *a: None
server = http.server.ThreadingHTTPServer(("127.0.0.1", 0), handler)
threading.Thread(target=server.serve_forever, daemon=True).start()
BASE = f"http://127.0.0.1:{server.server_port}"


def publish(dmg, signer, named_sha=None):
    """The release as GitHub would list it, signed by `signer`."""
    for f in serve.iterdir():
        f.unlink()
    name = "Savannah-test-arm64.dmg"
    shutil.copy(dmg, serve / name)
    sha = named_sha or subprocess.run(["shasum", "-a", "256", str(dmg)], capture_output=True, text=True).stdout.split()[0]
    build = int(plist_of_dmg_build)
    manifest = {"app": "savannah", "repo": "imbencetsx/savannah", "version": "test", "build": build,
                "minimumSystemVersion": "14.0", "notes": "",
                "files": {"arm64": {"name": name, "sha256": sha, "size": os.path.getsize(serve / name)}}}
    (serve / "savannah-update.json").write_text(json.dumps(manifest, indent=2, sort_keys=True))
    subprocess.run(SIGN + ["sign", str(serve / "savannah-update.json"), str(serve / "savannah-update.json.sig")],
                   input=signer, text=True, check=True)
    assets = [{"name": f.name, "browser_download_url": f"{BASE}/{f.name}", "size": f.stat().st_size}
              for f in serve.iterdir()]
    (serve / "latest.json").write_text(json.dumps({"tag_name": "vtest", "draft": False, "prerelease": False,
                                                    "assets": assets}))


def launch(public):
    if os.path.exists(sv.SOCK):
        os.remove(sv.SOCK)
    subprocess.run(["open", "-n", "-g", "-j", "--env", f"SEARCH_PROBE={sv.W}",
                    "--env", f"SAVANNAH_RELEASES={BASE}/latest.json", "--env", f"SAVANNAH_UPDATE_KEY={public}", str(APP)])
    for _ in range(150):
        if os.path.exists(sv.SOCK):
            break
        time.sleep(0.1)
    time.sleep(1)


def stage(until=None, seconds=90):
    end = time.time() + seconds
    while True:
        r = sv.cmd({"do": "update"})
        s = r.get("stage", "") + (" refused: " + r["refused"] if r.get("refused") else "")
        if until is None or until(s) or time.time() > end:
            return s
        time.sleep(1)


def quit_app():
    try:
        sv.cmd({"do": "quit"})
    except Exception:
        pass
    for _ in range(50):
        if not subprocess.run(["pgrep", "-f", str(APP)], capture_output=True).stdout:
            break
        time.sleep(0.2)


# The disk image's build: what the update file names.
mnt = tempfile.mkdtemp()
subprocess.run(["hdiutil", "attach", str(DMG), "-nobrowse", "-readonly", "-noautoopen", "-mountpoint", mnt],
               check=True, capture_output=True)
inner = next(p for p in Path(mnt).iterdir() if p.suffix == ".app")
plist_of_dmg_build = plist(inner, "CFBundleVersion")
subprocess.run(["hdiutil", "detach", mnt, "-force"], capture_output=True)

# The app under test lives in a folder of its own, as /Applications would.
home = Path(tempfile.mkdtemp(prefix="savannah-installed-"))
APP = home / "Search.app"
subprocess.run(["ditto", str(OLD), str(APP)], check=True)
old_build = plist(APP, "CFBundleVersion")
print(f"old {old_build}, release {plist_of_dmg_build}")
private, public = keygen()
other, _ = keygen()

try:
    sv.setup(sidebar=True)
    # 1. Signed by another key.
    publish(DMG, other)
    launch(public)
    s = stage(lambda s: "none" not in s, seconds=20)
    t.ok("signed by another key: nothing found", "none" in s and plist(APP, "CFBundleVersion") == old_build, s)
    quit_app()

    # 2. A disk image that isn't the one named.
    publish(DMG, private, named_sha="0" * 64)
    launch(public)
    s = stage(lambda s: "offered" in s or "ready" in s, seconds=120)
    t.ok("a disk image that isn't the one named: refused, untouched",
         "ready" not in s and plist(APP, "CFBundleVersion") == old_build and not (home / "Search.app.old").exists(), s)
    quit_app()

    # 3. Everything right.
    publish(DMG, private)
    launch(public)
    s = stage(lambda s: "ready" in s or "offered" in s, seconds=180)
    t.ok("the release: swapped in where the app is", "ready" in s and plist(APP, "CFBundleVersion") == plist_of_dmg_build,
         (s, plist(APP, "CFBundleVersion")))
    t.ok("the old one set aside while it runs", (home / "Search.app.old").exists())
    ok = subprocess.run(["codesign", "--verify", "--deep", "--strict", str(APP)], capture_output=True)
    t.ok("the app swapped in is whole", ok.returncode == 0, ok.stderr.decode()[-200:])
    quit_app()
    time.sleep(1)
    t.ok("quit: the old one gone", not (home / "Search.app.old").exists())

    # 4. The new one, a release build, starts and takes no test feed or
    # key, whatever it is started with: it stays as it is.
    launch(public)
    s = stage(lambda s: "none" not in s, seconds=15)
    t.ok("the new one runs, and a release build takes no test feed", "none" in s, s)
    quit_app()
finally:
    server.shutdown()
    sv.finish()
    shutil.rmtree(home, ignore_errors=True)
    shutil.rmtree(serve, ignore_errors=True)
t.done() if hasattr(t, "done") else None
