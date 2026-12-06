"""Sol's round 11, checked: Settings pages in a 192-point pane, Find a
setting keeping the keys as the rail comes and goes, a four-page split on
one line in a narrow sidebar, and ⌘T's field over a narrow page.

    python3 Tests/savannah/review/round11.py OUT

Hidden windows only, the build in build/, never the installed app."""
import sys
import time
from pathlib import Path

root = Path.cwd()
sys.path[:0] = [str(root / 'Tests/savannah/review'), str(root / 'Tests/savannah')]
import look
import address_flow as f

sv = f.sv
cmd, split, say = f.cmd, f.split, f.say
out = Path(sys.argv[1]).resolve()
out.mkdir(parents=True, exist_ok=True)
keys = dict(zip('abcdefghijklmnopqrstuvwxyz ', (0, 11, 8, 2, 14, 3, 5, 4, 34, 38, 40, 37, 46, 45, 31, 35, 12, 15, 1, 17, 32, 9, 13, 7, 16, 6, 49)))


def settings(k, v): return cmd('settings', set=k, value=v, find='')['values']
def resize(w, h=760): cmd('resize', width=w, height=h, steps=1)
def shot(name): cmd('picture', page=False, path=str(out / f'{name}.png'))
def key(c): cmd('press', code=keys[c], chars=c)
def find(): cmd('press', code=3, chars='f', mods=['cmd'], letgo=True)


def caret(label):
    try:
        p = cmd('caret')
        say(label, {k: p.get(k) for k in ('text', 'field', 'class')})
        return p.get('text')
    except RuntimeError as err:
        say(label, str(err))


def close_settings():
    for t in split('state')['tabs']:
        if t['url'].startswith('search://settings'):
            split('close', id=t['id'])


def view(section):
    close_settings()
    cmd('ui', show=f'search://settings/{section}')
    time.sleep(.8)


sv.use('round11-check')
try:
    sv.setup(sidebar=True, **{'address.shown': True, 'sidebar.sizing.on': True, 'privacy.httpsFirst': False})
    for k in ('tabs.dropOnto', 'tabs.splitRow', 'newtab.floating'):
        look.write(k, True)
    look.write('search.engine', 'custom')
    look.write('search.custom', sv.BASE + '/search?q=%s')
    sv.launch()
    cmd('suggest', on=False)
    settings('look.arc', True)
    cmd('ui', look='light')

    # Settings in a 192- and a 302-point pane.
    resize(640)
    for width in (440, 330):
        settings('sidebar.size.width', width)
        for section in ('appearance', 'tabs', 'extensions'):
            view(section)
            shot(f'settings-{width}-{section}')

    # Find keeps its words and the keys across the rail's breakpoint.
    settings('sidebar.size.width', 220)
    for source, dest in ((760, 850), (850, 760)):
        resize(source)
        view('privacy')
        find()
        for c in 'arc':
            key(c)
        before = caret(f'557 {source}>{dest} before')
        resize(dest)
        time.sleep(.5)
        key('s')
        after = caret(f'557 {source}>{dest} after key')
        say(f'kept the keys {source}>{dest}', after == (before or '') + 's')
        shot(f'find-{source}-to-{dest}')
    close_settings()

    # ⌘T over a narrow page: the window's field, high up.
    resize(640, 500)
    for w in (440, 220):
        settings('sidebar.size.width', w)
        f.open_tab(sv.BASE + '/Demo')
        f.press('t', 'cmd')
        for c in 'local':
            key(c)
        p = cmd('probe')
        say(f'cmd-t {w}', {'field': p.get('fieldFrame'), 'text': p.get('fieldText')})
        shot(f'cmd-t-{w}')
        f.press('escape')

    # A four-page split on one line.
    resize(1140)
    ids = []
    for name in ('Apple', 'Birch', 'Cedar', 'Drift'):
        page = out / f'{name}.html'
        page.write_text(f'<!doctype html><meta charset="utf-8"><title>{name}</title><p>{name}</p>')
        ids.append(f.open_tab(page.as_uri()))
    split('enabled', on=True)
    for i in range(1, len(ids)):
        split('pair', id=ids[i], **{'with': ids[i - 1]}, side='right')
    for arc in (False, True):
        settings('look.arc', arc)
        for w in (120, 144, 176):
            settings('sidebar.size.width', w)
            for icon in (12, 16, 22):
                settings('sidebar.size.tabIcon', icon)
                time.sleep(.45)
                shot(f'split4-arc{int(arc)}-{w}-{icon}')
finally:
    sv.finish()
