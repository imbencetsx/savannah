"""Sol's round-8 scenarios on the hidden harness, a superset of round 7's: python3 Tests/savannah/review/address_round8.py OUT [target_edges|held_cycle|fast_reopen_repeat|focus_repeat|peek_paths|...]. Run from the repo root."""
import sys
import time
import threading
from pathlib import Path

sys.path.insert(0, str(Path.cwd() / "Tests/savannah/review"))
import address_round6 as r
import workers  # noqa: E402

cmd, split, press, say = r.cmd, r.split, r.press, r.say
resize, open_tab, replace = r.resize, r.open_tab, r.replace
p = r.p
if len(sys.argv) < 3:
    sys.exit(__doc__ + "\nName at least one scenario.")
out = Path(sys.argv[1]).resolve()
out.mkdir(parents=True, exist_ok=True)

def capture(label, window=1, picture=True):
    s = cmd("suggest", window=window)
    b = cmd("probe", window=window)
    tabs = cmd("tabs", window=window)["tabs"]
    say(label, {"suggest": {k: s[k] for k in ("editing", "inline", "typed", "completed")},
                "probe": {k: b.get(k) for k in ("responder", "responderIsAddress", "fieldFrame", "fieldName", "fieldText", "peekShown", "peekFrame", "lights", "lightsHidden", "ownLights", "cards", "settings", "sheet", "tabRenaming", "tabNames", "key")},
                "page": {k: b.get("pageActivity", {}).get(k) for k in ("hasKeys", "windowResponder")},
                "tabs": [[t["id"], t["active"], t["url"]] for t in tabs],
                "visible": [w["title"] for w in b["windows"] if w["visible"]]})
    if picture:
        say(label, cmd("picture", window=window, path=str(out / f"{label}.png")))

def key(code, chars, *mods, **opts):
    return cmd("press", code=code, chars=chars, mods=list(mods), letgo=bool(mods), **opts)

def peek(base):
    for stays in (False, True):
        for style in ("plain", "split"):
            if cmd("probe")["peekShown"]:
                cmd("peek", url="close")
            root = open_tab(base + f"/bright-peek-source-{stays}-{style}")
            if style == "split":
                right = open_tab(base + f"/dark-partner-{stays}")
                split("enabled", on=True)
                split("pair", id=right, **{"with": root}, side="right")
                split("focus", id=root)
            cmd("ui", peekstays=stays)
            cmd("peek", url=base.replace("127.0.0.1", "localhost") + "/dark-peek")
            time.sleep(.65)
            cmd("peek", focus=True)
            label = f"peek-{stays}-{style}"
            press("t", "cmd")
            capture(label + "-open")
            replace("draft for the next new tab")
            press("escape")
            capture(label + "-escape")
            press("t", "cmd")
            capture(label + "-draft-on-reopen", picture=False)
            press("t", "cmd")
            capture(label + "-toggle-off", picture=False)
            press("t", "cmd")
            replace(base + f"/bright-committed-{stays}-{style}")
            press("return")
            time.sleep(.6)
            capture(label + "-return")
            split("select", id=root)
            time.sleep(.4)
            capture(label + "-back-to-source")
    cmd("peek", url="close")

def chips(base):
    left = open_tab(base + "/bright-split")
    split("enabled", on=True)
    split("start")
    replace("wikipedia")
    press("tab")
    replace("local fox")
    capture("blank-before-click-with-chip")
    cmd("ui", inline=True)
    time.sleep(.9)
    capture("blank-after-click-with-chip")
    say("site", cmd("sitesearch"))
    for width in (200, 145, 130, 110, 82):
        cmd("settings", set="sidebar.size.width", value=width)
        time.sleep(.35)
        capture("chip-width-" + str(width))
    key(7, "x")
    capture("chip-narrow-after-x")

def focus(base):
    resize(1020)
    tab = open_tab(base + "/bright-focus")
    cmd("settings", set="address.floats", value=False)
    for reason in ("page", "find", "rename", "settings", "sheet", "second-window"):
        cmd("select", id=tab, window=1)
        if cmd("suggest", window=1)["editing"]:
            cmd("suggest", action="esc", window=1)
        if reason == "sheet":
            cmd("pin", id=tab, window=1)
        if reason == "second-window":
            say("new hidden window", cmd("windows", action="new"))
            cmd("windows", action="front", n=1)
        cmd("ui", inline=True, window=1)
        time.sleep(.22)
        capture(reason + "-inline-start", picture=False)
        if reason == "page":
            cmd("eval", id=tab, js="document.querySelector('input').focus(); document.activeElement.tagName")
            def samples():
                for j in range(5):
                    capture(f"page-sample-{j}", picture=False)
                    time.sleep(.105)
            sampler = workers.Worker(target=samples)
            sampler.start()
            say("page key", cmd("key", id=tab, text="p", code=35))
            sampler.join()
            say("page input", cmd("eval", id=tab, js="({t:document.activeElement.tagName, value:document.querySelector('input').value})"))
        if reason == "find":
            key(3, "f", "cmd", window=1)
        if reason in ("rename", "sheet"):
            cmd("ui", renametab=True, window=1)
        if reason == "settings":
            key(43, ",", "cmd", window=1)
            key(3, "f", "cmd", window=1)
        if reason == "second-window":
            worker = workers.Worker(target=lambda: cmd("windows", action="front", n=2))
            worker.start()
            key(37, "l", "cmd", window=2)
            worker.join()
            capture("second-window-field", window=2)
        time.sleep(.65)
        capture(reason + "-after-settle")
        if reason == "page":
            key(7, "x")
            capture("page-after-x")
            say("page input after x", cmd("eval", id=tab, js="({t:document.activeElement.tagName, value:document.querySelector('input').value})"))
        if reason in ("find", "rename"):
            key(7, "x")
            capture(reason + "-after-x")
        if reason == "settings":
            cmd("ui", settings=False, window=1)
        if reason == "sheet":
            key(53, "\x1b", sheet=True, window=1)
            cmd("pin", id=tab, off=True, window=1)
        if reason == "second-window":
            cmd("windows", action="close", n=2)
        for _ in range(2):
            key(53, "\x1b", window=1)

def fullscreen(base, prefix="toolbar"):
    resize(640, 500)
    open_tab(base + "/bright-fullscreen-toolbar")
    cmd("settings", set="sidebar.size.width", value=440)
    cmd("ui", look="dark")
    for mode in ("left", "right"):
        cmd("ui", side=mode)
        for fullscreen, own, reveal, fold in ((False, False, 0, False),
                                             (True, False, 0, False),
                                             (True, True, 0, False),
                                             (True, True, 35, False),
                                             (True, False, 0, True),
                                             (False, False, 0, True)):
            label = f"{prefix}-{mode}-fs{fullscreen}-own{own}-reveal{reveal}-fold{fold}"
            cmd("settings", set="window.lightsFullScreen", value=own)
            cmd("ui", fullscreen=fullscreen, folded=fold, reveal=reveal, peek=False)
            time.sleep(.45)
            capture(label + "-rest")
            press("l", "cmd")
            capture(label + "-field")
            press("escape")

def modes(base):
    resize(660, 500)
    tab = open_tab(base + "/bright-chrome")
    other = split("open", url=base + "/dark-another", foreground=False)["resultID"]
    for arc, layout in ((False, "top"), (False, "left"), (True, "left"), (True, "top")):
        cmd("settings", set="tabs.layout", value=layout)
        cmd("settings", set="look.arc", value=arc)
        liquid = (SCENARIO == "modeson")
        cmd("ui", glass=liquid)
        for look in ("light", "dark"):
            cmd("ui", look=look)
            time.sleep(.65)
            label = f"matrix-arc{arc}-{layout}-glass{liquid}-{look}"
            capture(label + "-rest")
            press("l", "cmd")
            capture(label + "-address")
            press("escape")

modeson = modes
modesoff = modes


def immediate(base):
    resize(1040)
    tab = open_tab(base + "/bright-before")
    for mode in ("left", "top"):
        cmd("settings", set="tabs.layout", value=mode)
        for delay in (.015, .065, .18, .34, .6, .9):
            cmd("select", id=tab)
            cmd("tiles", action="newtab")
            thread = workers.Worker(target=lambda: key(37, "l", "cmd"))
            thread.start()
            time.sleep(delay)
            key(7, "x")
            thread.join()
            time.sleep(.25)
            capture(f"immediate-{mode}-{delay}")
            cmd("suggest", action="esc")

def reopen(base):
    resize(1400)
    r.pair(base)
    press("t", "cmd")
    replace("local fox")
    resize(970)
    capture("roomy-shrunk")
    press("escape")
    press("t", "cmd")
    capture("reopen-cramped")
    replace("small draft")
    resize(1400)
    key(7, "x")
    capture("cramped-grown")
    press("escape")
    press("t", "cmd")
    capture("reopen-roomy")
    press("escape")
    resize(970)
    capture("closed-at-970", picture=False)
    press("t", "cmd")
    capture("reopen-cramped-after-closed-resize")

def peek_transfer(base):
    resize(1020)
    open_tab(base + "/bright-root")
    for carry in (False, True):
        cmd("peek", url=base.replace("127.0.0.1", "localhost") + "/dark-peek")
        time.sleep(.65)
        cmd("peek", focus=True)
        if carry:
            press("l", "cmd")
            replace("draft typed for Peek")
        press("t", "cmd")
        replace("new-tab draft" if not carry else "new-tab draft from Peek")
        capture(f"peek-transfer-{carry}-open")
        cmd("peek", url="close")
        time.sleep(.5)
        capture(f"peek-transfer-{carry}-peek-closed")
        if cmd("suggest")["editing"]:
            press("x")
            capture(f"peek-transfer-{carry}-first-key")
            press("escape")
        press("t", "cmd")
        capture(f"peek-transfer-{carry}-reopened")
        press("escape")


def peek_blank(base):
    resize(1020)
    root = open_tab(base + "/bright-root")
    split("enabled", on=True)
    split("start")
    blank = next(t for t in split("state")["splits"][0]["tabs"] if t != root)
    split("focus", id=root)
    cmd("ui", peekstays=True)
    cmd("peek", url=base.replace("127.0.0.1", "localhost") + "/dark-peek")
    time.sleep(.65)
    split("focus", id=blank)
    capture("peek-over-blank-pane")
    press("t", "cmd")
    capture("peek-blank-command-t")
    press("x")
    capture("peek-blank-first-key")
    press("escape")
    capture("peek-blank-escape")

def second_window(base):
    resize(1020)
    open_tab(base + "/bright-window-1")
    cmd("settings", set="tabs.privateWindow", value=True)
    split("private", url=base + "/dark-window-2")
    w2 = cmd("tabs", window=2)["tabs"][0]["id"]
    cmd("wait", id=w2, window=2, seconds=4)
    cmd("settings", set="address.floats", value=False)
    cmd("windows", action="front", n=1)
    cmd("ui", inline=True, window=1)
    worker = workers.Worker(target=lambda: cmd("windows", action="front", n=2))
    worker.start()
    cmd("ui", inline=True, window=2)
    key(7, "x", window=2)
    worker.join()
    capture("private-window-2-keys", window=2)
    capture("private-window-1-state", window=1)


def fullscreen_top(base):
    cmd("settings", set="tabs.layout", value="top")
    fullscreen(base, prefix="top")


def burst(base):
    resize(1040)
    tab = open_tab(base + "/bright-burst")
    offsets = [(0.025,0,"a"),(.24,11,"b"),(.49,8,"c"),(.62,2,"d"),(.73,14,"e"),(.9,3,"f")]
    for mode in ("left", "top"):
        cmd("settings", set="tabs.layout", value=mode)
        for n in range(4):
            cmd("select", id=tab)
            cmd("tiles", action="newtab")
            jobs = [workers.Worker(target=lambda: key(37, "l", "cmd"))]
            jobs[0].start()
            for delay, code, char in offsets:
                job = workers.Timer(delay, key, args=(code, char))
                job.start()
                jobs.append(job)
            workers.drain(jobs)
            capture(f"burst-{mode}-{n}")
            cmd("suggest", action="esc")

def chipwide(base):
    open_tab(base + "/bright-inline-chip")
    cmd("settings", set="address.floats", value=False)
    press("l", "cmd")
    replace("wikipedia")
    press("tab")
    replace("local fox")
    for w in (440, 320, 260, 232, 175, 120):
        cmd("settings", set="sidebar.size.width", value=w)
        time.sleep(.4)
        capture(f"inline-chip-wide-{w}")


def burst_repeat(base):
    resize(1040)
    tab = open_tab(base + "/bright-burst-repeat")
    offsets = [(0.025,0,"a"),(.24,11,"b"),(.49,8,"c"),(.62,2,"d"),(.73,14,"e"),(.9,3,"f")]
    for n in range(10):
        cmd("select", id=tab)
        cmd("tiles", action="newtab")
        started = time.monotonic()
        jobs = [workers.Worker(target=lambda: key(37, "l", "cmd"))]
        jobs[0].start()
        def send(delay, code, char):
            say("burst-send", [n, char, round(time.monotonic()-started, 3)])
            key(code, char)
        for delay, code, char in offsets:
            job = workers.Timer(delay, send, args=(delay, code, char))
            job.start()
            jobs.append(job)
        workers.drain(jobs)
        capture(f"burst-repeat-{n}", picture=cmd("suggest")["typed"] != "abcdef")
        cmd("suggest", action="esc")

def narrow_cross(base):
    resize(1400)
    r.pair(base)
    press("t", "cmd")
    replace("wikipedia")
    press("tab")
    replace("words for the site")
    cmd("ui", look="light")
    capture("harsh-cross-roomy")
    resize(640, 500)
    capture("harsh-cross-cramped")
    press("x")
    capture("harsh-cross-first-key")

def focus_routes(base):
    for fullscreen in (False, True):
        for floats, route in ((False, "baseline"), (False, "handoff"), (True, "handoff"), (True, "overlay")):
            cmd("ui", fullscreen=fullscreen)
            tab = open_tab(base + f"/bright-routes-{floats}-{route}-{fullscreen}")
            cmd("settings", set="address.floats", value=floats)
            if route == "handoff":
                cmd("ui", inline=True)
            elif route == "overlay":
                press("l", "cmd")
                press("escape")
            label = f"routes-{fullscreen}-{floats}-{route}"
            say(label+" DOM setup", cmd("eval", id=tab, js="""const box=document.querySelector('input'); box.focus();
            window.events=[]; for (const kind of ['keydown','input','focusin','focusout']) document.addEventListener(kind, e=>events.push([kind,e.key||e.data||''])); document.activeElement.tagName"""))
            js = "({value:box.value,active:document.activeElement.tagName,events})"
            worker = workers.Worker(target=lambda: say(label+" direct-p", cmd("key", id=tab, text="p", code=35)))
            worker.start()
            for i in range(5):
                b = cmd("probe")
                say(label+" sample", [i,b["responder"],b.get("responderIsAddress"),b.get("key")])
                time.sleep(.14)
            worker.join()
            time.sleep(.25)
            capture(label+"-before-press", picture=False)
            key(7,"x")
            capture(label+"-after-press")
            say(label+" after queued-x",cmd("eval", id=tab, js=js))
            say(label+" direct-x",cmd("key", id=tab, text="x", code=7))
            capture(label+"-after-direct")
            say(label+" after direct-x",cmd("eval", id=tab, js=js))
            if cmd("suggest")["editing"]:
                cmd("suggest",action="esc")

def peek_paths(base):
    resize(1020)
    root = open_tab(base + "/bright-root-paths")
    peek_url = base.replace("127.0.0.1","localhost") + "/dark-peek-paths"
    for stays in (False,True):
        cmd("select", id=root)
        cmd("ui", peekstays=stays)
        cmd("peek", url=peek_url)
        time.sleep(.6)
        cmd("peek", focus=True)
        for keypath in ("l-return","l-take","t-take"):
            label=f"paths-{stays}-{keypath}"
            press(keypath[0],"cmd")
            capture(label+"-open")
            target=(peek_url if keypath[0]=="l" else base+"/bright-root-paths")+f"-{stays}-{keypath}"
            replace(target)
            if keypath.endswith("return"):
                press("return")
            else:
                replace("local fox " + label)
                say(label+" offers", cmd("suggest")["offers"])
                say(label+" pick", cmd("suggest",action="take",index=0))
            time.sleep(.6)
            capture(label+"-done")
            if keypath[0]=="l":
                say(label+" peek URL", cmd("peek",js="location.href"))
        cmd("select",id=root)
        capture(f"paths-{stays}-root-again")
        if cmd("probe")["peekShown"]:
            cmd("peek",url="close")

def held_cycle(base):
    resize(1020)
    open_tab(base + "/bright-root-cycle")
    peek_url=base.replace("127.0.0.1","localhost")+"/dark-peek-cycle"
    press("t","cmd")
    capture("cycle-base")
    press("escape")
    for mode in ("left","top"):
        cmd("settings",set="tabs.layout",value=mode)
        for w in (1020,640):
            resize(w,500 if w==640 else 670)
            for look in ("light","dark"):
                cmd("ui",look=look)
                tag=f"cycle-{mode}-{w}-{look}"
                cmd("peek",url=peek_url)
                time.sleep(.55)
                cmd("peek",focus=True)
                press("t","cmd")
                replace("draft for another tab")
                capture(tag+"-peek")
                cmd("peek",url="close")
                time.sleep(.44)
                capture(tag+"-closed")
                press("x")
                capture(tag+"-firstkey")
                press("escape")
                press("t","cmd")
                capture(tag+"-reopen")
                press("escape")

def short_height(base):
    open_tab(base+"/bright-short")
    for h in (500,420):
        resize(640,h)
        for over in (False,True):
            tag=f"short-{h}-{over}"
            if over:
                cmd("peek",url=base.replace("127.0.0.1","localhost")+"/dark-short")
                time.sleep(.55)
                cmd("peek",focus=True)
            press("t","cmd")
            replace("wikipedia")
            press("tab")
            replace("local fox")
            capture(tag)
            press("escape")
            if over:
                cmd("peek",url="close")

def find_settings_early(base):
    from concurrent.futures import ThreadPoolExecutor
    tab = open_tab(base + "/bright-early")
    cmd("settings", set="address.floats", value=False)
    for reason in ("find","rename","settings","sheet","second","fullscreen"):
        if reason == "sheet":
            cmd("pin",id=tab)
        if reason == "second":
            cmd("windows",action="new")
            cmd("windows",action="front",n=1)
        if reason == "fullscreen":
            cmd("ui",fullscreen=True)
        cmd("ui",inline=True)
        if reason == "find":
            key(3,"f","cmd")
        elif reason in ("rename","sheet"):
            cmd("ui",renametab=True)
        elif reason == "settings":
            key(43,",","cmd")
            key(3,"f","cmd")
        elif reason == "second":
            with ThreadPoolExecutor() as pool:
                front = pool.submit(cmd,"windows",action="front",n=2)
                key(37,"l","cmd",window=2)
                front.result()
        time.sleep(.95)
        capture("early-"+reason, window=2 if reason=="second" else 1)
        if reason in ("find","rename","settings","second","fullscreen"):
            key(7,"x",window=2 if reason=="second" else 1)
            capture("early-"+reason+"-x",window=2 if reason=="second" else 1)
        if reason=="sheet":
            key(53,"\x1b",sheet=True)
            cmd("pin",id=tab,off=True)
        if reason=="second":
            cmd("windows",action="close",n=2)
        for _ in range(2):
            key(53,"\x1b")
        cmd("select",id=tab)
def target_edges(base):
    resize(1020)
    root = open_tab(base+"/bright-edges-root")
    peek_url=base.replace("127.0.0.1","localhost")+"/dark-edges-peek"
    for mode in ("shift-return","internal","switch-to-l","l-inline"):
        cmd("select",id=root)
        cmd("ui",peekstays=False)
        cmd("settings", set="address.floats", value=(mode!="l-inline"))
        cmd("peek",url=peek_url)
        time.sleep(.65)
        cmd("peek",focus=True)
        if mode=="l-inline":
            press("l","cmd")
            capture(mode+"-before")
            replace(peek_url+"-inline-new")
        else:
            press("t","cmd")
            replace("local fox" if mode=="shift-return" else
                    "search://settings" if mode=="internal" else peek_url+"-from-t")
            if mode=="switch-to-l":
                press("l","cmd")
            capture(mode+"-before")
        if mode=="shift-return":
            key(36,"\r","shift")
        else:
            press("return")
        time.sleep(.65)
        capture(mode+"-after")
        if cmd("probe")["peekShown"]:
            say(mode+" peek URL",cmd("peek",js="location.href"))
            cmd("peek",url="close")
        if cmd("suggest")["editing"]:
            cmd("suggest",action="esc")
        cmd("ui",settings=False)
def focus_repeat(base):
    resize(1020)
    tab = open_tab(base + "/bright-focus")
    for mode in ("inline","floating","none"):
        cmd("settings", set="address.floats", value=(mode=="floating"))
        for j in range(5):
            cmd("select", id=tab, window=1)
            if cmd("suggest", window=1)["editing"]:
                cmd("suggest", action="esc", window=1)
            if mode != "none":
                cmd("ui", inline=True, window=1)
            time.sleep(.22)
            label=f"exact-{mode}-{j}"
            capture(label+"-inline-start", picture=False)
            cmd("eval", id=tab, js="""(()=>{const box=document.querySelector('input'); box.value=''; box.focus(); window.events=[]; return document.activeElement.tagName})()""")
            def samples():
                for i in range(5):
                    capture(f"{label}-sample-{i}", picture=False)
                    time.sleep(.105)
            sampler = workers.Worker(target=samples)
            sampler.start()
            say(label+" page key",cmd("key", id=tab, text="p", code=35))
            sampler.join()
            say(label+" input-p",cmd("eval", id=tab, js="document.querySelector('input').value"))
            time.sleep(.65)
            capture(label+"-after-settle",picture=False)
            key(7,"x")
            b=cmd("probe")
            value = cmd("eval",id=tab, js="document.querySelector('input').value")["value"]
            say(label+" queued", [value,b["responder"],b["responderIsAddress"],b.get("pageActivity",{}).get("hasKeys"),cmd("suggest")["typed"]])
            if value!="px":
                capture(label+"-miss")
            cmd("key",id=tab,text="x",code=7)
            b=cmd("probe")
            say(label+" direct", [cmd("eval",id=tab,js="document.querySelector('input').value")["value"],b["responder"],b["responderIsAddress"]])
            if value!="px":
                capture(label+"-direct")
def focus_picture(base):
    resize(1020)
    tab=open_tab(base+"/bright-picture-focus")
    for mode in ("none","inline","floating"):
        cmd("settings", set="address.floats", value=(mode=="floating"))
        for picture in (False,True):
            label=f"picture-{mode}-{picture}"
            if mode != "none":
                cmd("ui",inline=True)
            time.sleep(.22)
            cmd("eval",id=tab,js="document.querySelector('input').value=''; document.querySelector('input').focus()")
            cmd("key",id=tab,text="p",code=35)
            time.sleep(.66)
            def status():
                p=cmd("probe")
                return [p["responder"],p["responderIsAddress"],p["pageActivity"]["hasKeys"],cmd("eval",id=tab,js="document.querySelector('input').value")["value"],cmd("suggest")["typed"]]
            say(label+" before-picture",status())
            if picture:
                say(label+" saved",cmd("picture",path=str(out/(label+".png"))))
            say(label+" before-key",status())
            key(7,"x")
            say(label+" queued",status())
            cmd("key",id=tab,text="x",code=7)
            say(label+" direct",status())
            if cmd("suggest")["editing"]:
                cmd("suggest",action="esc")
def caret_hold(base):
    resize(1020)
    root=open_tab(base+"/bright-caret-root")
    for mode in ("plain","split"):
        if mode=="split":
            other=open_tab(base+"/dark-caret-secondary")
            split("enabled",on=True)
            split("pair",id=other,**{"with":root},side="right")
            split("focus",id=root)
        for carry in (False,True):
            label=f"caret-{mode}-{carry}"
            cmd("peek",url=base.replace("127.0.0.1","localhost")+"/dark-caret-peek")
            time.sleep(.65)
            cmd("peek",focus=True)
            if carry:
                press("l","cmd")
                replace("draft typed for Peek")
            press("t","cmd")
            replace("abcdef")
            key(123,"\uf702","arrow")
            key(123,"\uf702","arrow")
            capture(label+"-before")
            cmd("peek",url="close")
            time.sleep(.55)
            key(7,"x")
            capture(label+"-after")
            press("escape")
def fast_reopen(base):
    resize(1020)
    open_tab(base+"/bright-fast-reopen")
    for delta in (.005,.015,.04,.08):
        cmd("peek",url=base.replace("127.0.0.1","localhost")+"/dark-fast-reopen")
        time.sleep(.6)
        cmd("peek",focus=True)
        press("t","cmd")
        replace("draft for the next new tab")
        cmd("peek",url="close")
        time.sleep(.5)
        first=workers.Worker(target=lambda: key(53,"\x1b"))
        first.start()
        time.sleep(delta)
        key(17,"t","cmd")
        first.join()
        capture(f"fast-reopen-{delta}")
        press("escape")
def fast_reopen_repeat(base):
    resize(1020)
    open_tab(base+"/bright-fast-reopen")
    for i,delta in enumerate([.005]*8+[.015]*4):
        cmd("peek",url=base.replace("127.0.0.1","localhost")+"/dark-fast-reopen")
        time.sleep(.6)
        cmd("peek",focus=True)
        press("t","cmd")
        replace("draft for the next new tab")
        cmd("peek",url="close")
        time.sleep(.5)
        first=workers.Worker(target=lambda: key(53,"\x1b"))
        first.start()
        time.sleep(delta)
        key(17,"t","cmd")
        first.join()
        capture(f"fast-reopen-{i}-{delta}")
        press("escape")

with p.sv.ThreadingHTTPServer(("127.0.0.1", 0), p.Page) as server:
    p.sv.threading.Thread(target=server.serve_forever, daemon=True).start()
    base = f"http://127.0.0.1:{server.server_port}"
    for name in sys.argv[2:]:
        SCENARIO = name
        p.sv.use("sol-r8-" + name.replace("_", ""))
        try:
            p.sv.setup(sidebar=True, **{"privacy.httpsFirst": False, "address.shown": True, "sidebar.sizing.on": True})
            for k, v in {"search.engine": "custom", "search.custom": base + "/search?q=%s",
                         "newtab.floating": True, "pages.dusk": False,
                         "address.place": "page" if name == "fullscreen" else "side"}.items():
                p.look.write(k, v)
            if name == "target_edges":
                p.look.write("search.shift", "custom")
                p.look.write("search.shiftCustom", base + "/shift?q=%s")
            if name in ("modeson", "modesoff"):
                for k in ("window.glass", "tabs.liquid", "tabs.liquid.pins"):
                    p.look.write(k, name == "modeson")
                p.look.write("window.glass.style", "liquid" if name == "modeson" else "frosted")
            p.sv.launch()
            cmd("suggest", on=False)
            globals()[name](base)
        finally:
            p.sv.finish()
