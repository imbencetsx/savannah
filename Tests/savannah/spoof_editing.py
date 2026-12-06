#!/usr/bin/env python3
"""Typing, deleting and scrolling on a page Spoof Mode is on for.

Build first (`./build.sh`), then `python3 Tests/savannah/spoof_editing.py`.
The app is started hidden in a world of its own, driven through ./bench's
socket with real key presses and trackpad scrolls, and quit.

Editors such as ChatGPT's read the page's selection to know where the caret
is: each letter goes in there, and Backspace deletes the one before it. Text
boxes in React apps put the caret back where `selectionStart` says after
every letter. Spoof Mode's Text selection hides what is selected from the
page, but never the caret of a box being typed in. Each part is run with
Spoof Mode off, as the control, and on:
- the caret and the selection in a text box, a text area and an editable
  element read where they are while typing;
- an editor that keeps its own text and caret, as ChatGPT's does, gets the
  words in order, and Backspace deletes;
- a React-style text box gets the words in order;
- selected text that isn't being edited still reads as nothing selected;
- the page scrolls with two fingers on the trackpad.
No page error is raised by any of it.
"""
import json
import sys
import threading
import time
from http.server import ThreadingHTTPServer, BaseHTTPRequestHandler
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent.parent))
import split_view as sv  # noqa: E402

sv.use("spoof-editing-tests")

PAGE_BODY = b"""<!doctype html><title>spoof editing probe</title>
<style>body { font: 14px system-ui; } #tall { height: 6000px; }</style>
<script>
window.__errors = [];
addEventListener('error', e => __errors.push(String(e.message)));
addEventListener('unhandledrejection', e => __errors.push('rejection: ' + String(e.reason)));

// The caret as an editor reads it: from the page's selection, or null when
// the page is told there is none.
function caretIn(el) {
  const s = getSelection();
  if (!s || s.rangeCount === 0 || !s.anchorNode || !el.contains(s.anchorNode)) return null;
  const r = document.createRange();
  r.selectNodeContents(el);
  r.setEnd(s.anchorNode, s.anchorOffset);
  return r.toString().length;
}
function placeCaret(el, at) {
  const t = el.firstChild;
  const r = document.createRange();
  if (t) r.setStart(t, Math.min(at, t.length)); else r.setStart(el, 0);
  r.collapse(true);
  const s = getSelection();
  s.removeAllRanges();
  s.addRange(r);
}

addEventListener('DOMContentLoaded', () => {
  // An editor that keeps its own text and caret, as ChatGPT's (ProseMirror)
  // and Lexical do: it learns the caret from selectionchange and the
  // selection, applies each key itself and draws the text again.
  const ed = document.getElementById('ed');
  window.__ed = { text: '', caret: 0 };
  document.addEventListener('selectionchange', () => {
    const at = caretIn(ed);
    if (at !== null) __ed.caret = at;
  });
  ed.addEventListener('beforeinput', e => {
    e.preventDefault();
    const at = caretIn(ed);
    const caret = at === null ? 0 : at;
    const { text } = __ed;
    if (e.inputType === 'insertText' && e.data) {
      __ed.text = text.slice(0, caret) + e.data + text.slice(caret);
      __ed.caret = caret + e.data.length;
    } else if (e.inputType === 'deleteContentBackward') {
      if (at === null || caret === 0) return;
      __ed.text = text.slice(0, caret - 1) + text.slice(caret);
      __ed.caret = caret - 1;
    } else return;
    ed.textContent = __ed.text;
    placeCaret(ed, __ed.caret);
  });

  // A React-style controlled text box: after each letter its value is set
  // again and the caret put back where selectionStart said it was.
  const ctl = document.getElementById('ctl');
  ctl.addEventListener('input', () => {
    const at = ctl.selectionStart;
    const value = ctl.value;
    ctl.value = '';
    ctl.value = value;
    ctl.setSelectionRange(at, at);
  });
});
</script>
<input id=box>
<textarea id=area></textarea>
<div id=plain contenteditable></div>
<div id=ed contenteditable></div>
<input id=ctl>
<p id=text>Some words on the page to select.</p>
<div id=tall></div>"""


# Laid out as ChatGPT is: the page itself never scrolls; a panel filling it
# holds the conversation and scrolls, with the composer under it.
CHAT_BODY = b"""<!doctype html><title>spoof chat probe</title>
<style>
html, body { height: 100%; margin: 0; overflow: hidden; font: 14px system-ui; }
body { display: flex; flex-direction: column; }
main { flex: 1; overflow-y: auto; }
.turn { height: 160px; border-bottom: 1px solid #ccc; }
#prompt { min-height: 40px; border-top: 1px solid #999; }
</style>
<main id=thread></main>
<div id=prompt contenteditable></div>
<script>
const thread = document.getElementById('thread');
for (let i = 0; i < 60; i++) { const t = document.createElement('div'); t.className = 'turn'; t.textContent = 'turn ' + i; thread.append(t); }
</script>"""


class Page(BaseHTTPRequestHandler):
    def do_GET(self):
        body = (PAGE_BODY if self.path.startswith("/page") else CHAT_BODY if self.path.startswith("/chat")
                else b"<!doctype html><title>other</title>")
        self.send_response(200)
        self.send_header("Content-Type", "text/html")
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def log_message(self, *a):
        pass


server = ThreadingHTTPServer(("127.0.0.1", 0), Page)
threading.Thread(target=server.serve_forever, daemon=True).start()
PAGE = f"http://127.0.0.1:{server.server_port}/page"

failures = []


def check(name, ok, detail=""):
    print(("ok   " if ok else "FAIL ") + name + (f"  ({detail})" if detail and not ok else ""))
    if not ok:
        failures.append(name)


def ev(tab, js):
    return sv.cmd({"do": "eval", "id": tab, "js": js}).get("value")


def wait(tab):
    sv.cmd({"do": "wait", "id": tab, "seconds": 20})
    time.sleep(0.8)


def reloaded(tab, before):
    for _ in range(100):
        try:
            if ev(tab, "window.__mark") != before:
                break
        except Exception:
            pass
        time.sleep(0.1)
    wait(tab)


def focus(tab, element):
    ev(tab, f"(() => {{ const e = document.getElementById('{element}'); e.focus(); "
            f"if (e.isContentEditable) placeCaret(e, (e.textContent || '').length); return true; }})()")


def type_text(tab, text):
    sv.cmd({"do": "key", "id": tab, "text": text})
    time.sleep(0.3)


def backspace(tab):
    sv.cmd({"do": "key", "id": tab, "code": 51, "text": "\x7f"})
    time.sleep(0.3)


WORDS = "this is the test"


def run(tab, mode):
    ev(tab, "window.scrollTo(0, 0); true")

    # The caret where it is, read by the page as an editor reads it.
    focus(tab, "box")
    type_text(tab, "abc")
    check(f"{mode}: text box caret after typing", ev(tab, "document.getElementById('box').selectionStart") == 3,
          str(ev(tab, "document.getElementById('box').selectionStart")))
    focus(tab, "area")
    type_text(tab, "abcd")
    check(f"{mode}: text area caret after typing", ev(tab, "document.getElementById('area').selectionEnd") == 4,
          str(ev(tab, "document.getElementById('area').selectionEnd")))
    focus(tab, "plain")
    type_text(tab, "hello")
    check(f"{mode}: editable caret read from the selection", ev(tab, "caretIn(document.getElementById('plain'))") == 5,
          str(ev(tab, "caretIn(document.getElementById('plain'))")))
    check(f"{mode}: editable selection has its range",
          ev(tab, "getSelection().rangeCount === 1 && getSelection().isCollapsed && getSelection().type === 'Caret'") is True,
          str(ev(tab, "JSON.stringify([getSelection().rangeCount, getSelection().type])")))

    # An editor that keeps its own caret, as ChatGPT's does.
    focus(tab, "ed")
    type_text(tab, WORDS)
    got = ev(tab, "document.getElementById('ed').textContent")
    check(f"{mode}: editor gets the words in order", got == WORDS, repr(got))
    backspace(tab)
    backspace(tab)
    got = ev(tab, "document.getElementById('ed').textContent")
    check(f"{mode}: Backspace deletes in the editor", got == WORDS[:-2], repr(got))

    # A React-style text box.
    focus(tab, "ctl")
    type_text(tab, WORDS)
    got = ev(tab, "document.getElementById('ctl').value")
    check(f"{mode}: controlled text box gets the words in order", got == WORDS, repr(got))
    backspace(tab)
    got = ev(tab, "document.getElementById('ctl').value")
    check(f"{mode}: Backspace deletes in the text box", got == WORDS[:-1], repr(got))

    # Scrolling: focus out of the boxes, then two fingers down.
    ev(tab, "document.activeElement && document.activeElement.blur(); getSelection().removeAllRanges(); scrollTo(0, 0); true")
    time.sleep(0.3)
    sv.cmd({"do": "wheel", "id": tab, "dy": -1500, "steps": 15, "ms": 300})
    time.sleep(0.8)
    y = ev(tab, "scrollY")
    check(f"{mode}: the page scrolls", isinstance(y, (int, float)) and y > 200, str(y))
    ev(tab, "scrollTo(0, 0); true")
    time.sleep(0.3)


def run_chat(tab, mode):
    """The conversation scrolls, before and after typing in the composer."""
    def scrolled():
        ev(tab, "document.getElementById('thread').scrollTop = 0; true")
        time.sleep(0.3)
        sv.cmd({"do": "wheel", "id": tab, "dy": -1500, "steps": 15, "ms": 300})
        time.sleep(0.8)
        return ev(tab, "document.getElementById('thread').scrollTop")
    y = scrolled()
    check(f"{mode}: the conversation scrolls", isinstance(y, (int, float)) and y > 200, str(y))
    ev(tab, "(() => { const p = document.getElementById('prompt'); p.focus(); return true; })()")
    type_text(tab, WORDS)
    got = ev(tab, "document.getElementById('prompt').textContent")
    check(f"{mode}: the composer gets the words", got == WORDS, repr(got))
    y = scrolled()
    check(f"{mode}: the conversation scrolls while typing in the composer", isinstance(y, (int, float)) and y > 200, str(y))


try:
    sv.setup(**{"privacy.httpsFirst": False})
    sv.launch()
    sv.cmd({"do": "spoof", "site": "127.0.0.1", "on": False})
    tab = sv.cmd({"do": "open", "url": PAGE})["id"]
    wait(tab)

    run(tab, "off")
    check("off: nothing patched", ev(tab, "!!window.__oasisActivityPrivacy_v2") is False)

    ev(tab, "window.__mark = 'off'; true")
    state = sv.cmd({"do": "spoof", "site": "127.0.0.1", "on": True})
    reloaded(tab, "off")
    check("on: patched, Text selection on", ev(tab, "!!window.__oasisActivityPrivacy_v2") is True
          and state["settings"].get("selection") is True, json.dumps(state.get("settings")))
    run(tab, "on")

    # What Text selection is for: text selected on the page, not in a box
    # being typed in, still reads as nothing selected.
    ev(tab, """(() => { const p = document.getElementById('text'); const r = document.createRange();
              r.selectNodeContents(p); const s = getSelection(); s.removeAllRanges(); s.addRange(r); return true; })()""")
    check("on: selected page text still hidden",
          ev(tab, "getSelection().toString() === '' && getSelection().rangeCount === 0") is True,
          str(ev(tab, "JSON.stringify([getSelection().toString(), getSelection().rangeCount])")))

    errors = ev(tab, "JSON.stringify(window.__errors)")
    check("no page errors while spoofed", errors == "[]", errors)

    # A page laid out as ChatGPT's, off and on.
    sv.cmd({"do": "spoof", "site": "localhost", "on": False})
    chat = sv.cmd({"do": "open", "url": f"http://localhost:{server.server_port}/chat"})["id"]
    wait(chat)
    run_chat(chat, "chat off")
    ev(chat, "window.__mark = 'off'; true")
    sv.cmd({"do": "spoof", "site": "localhost", "on": True})
    reloaded(chat, "off")
    check("chat on: patched", ev(chat, "!!window.__oasisActivityPrivacy_v2") is True)
    run_chat(chat, "chat on")
finally:
    sv.finish()

print()
print(f"{len(failures)} failed" if failures else "all passed")
sys.exit(1 if failures else 0)
