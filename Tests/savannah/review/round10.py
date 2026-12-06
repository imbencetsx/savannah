"""Sol's round 10, checked: Settings in a narrow tab, the Spoof website
switch flipped twice with Space, the pinned squares as the sidebar widens,
and a split on one line in a narrow sidebar.

    python3 Tests/savannah/review/round10.py OUT

Hidden windows only, the build in build/, never the installed app."""
import sys
import time
from pathlib import Path

root = Path.cwd()
sys.path[:0] = [str(root / 'Tests/savannah/review'), str(root / 'Tests/savannah')]
import look
import address_flow as f

sv = f.sv
cmd, press, say, split = f.cmd, f.press, f.say, f.split
out = Path(sys.argv[1]).resolve()
out.mkdir(parents=True, exist_ok=True)


def picture(name):
    cmd('picture', page=False, path=str(out / f'{name}.png'))


def setting(key, value):
    return cmd('settings', set=key, value=value)


sv.use('r10-check')
try:
    sv.setup(sidebar=True, **{'address.shown': True, 'sidebar.sizing.on': True, 'sidebar.narrowIcons': True,
                              'privacy.httpsFirst': False})
    for key in ('tabs.dropOnto', 'tabs.splitRow', 'newtab.floating'):
        look.write(key, True)
    look.write('address.place', 'side')
    sv.launch()
    cmd('suggest', on=False)

    # The Subdomains switch, flipped twice with Space, at the width where
    # the row used to change its layout under it.
    cmd('resize', width=760, height=700, steps=1)
    setting('sidebar.size.width', 120)
    setting('look.arc', True)
    cmd('spoof', site='example.test')
    cmd('ui', show='search://settings/spoof', look='light')
    time.sleep(.8)
    press('tab')
    press('tab')
    picture('switch-before')
    def subdomains():
        rule = [s['subdomains'] for s in cmd('spoof')['sites'] if s['host'] == 'example.test']
        if not rule:
            raise SystemExit('FAIL: no Spoof Mode rule for example.test')
        return rule[0]
    start = subdomains()
    states = [start]
    for n in range(2):
        cmd('press', code=49, chars=' ')
        time.sleep(.4)
        picture(f'switch-space-{n + 1}')
        states.append(subdomains())
    say('subdomains: start, then after each Space', states)
    # The first press turns it over, the second back.
    if states[1] == start or states[2] != start:
        raise SystemExit(f'FAIL: Space on the Subdomains switch: {states}')

    # Settings in a 640 window with a wide sidebar: the sections in a menu.
    cmd('resize', width=640, height=650, steps=1)
    for width in (220, 330, 440):
        setting('sidebar.size.width', width)
        time.sleep(.5)
        picture(f'settings-640-sidebar-{width}')

    # A split on one line in a narrow sidebar.
    cmd('resize', width=1140, height=740, steps=1)
    left = f.open_tab(sv.BASE + '/Left-demo')
    right = f.open_tab(sv.BASE + '/Right-demo')
    split('enabled', on=True)
    split('pair', id=right, **{'with': left}, side='right')
    split('focus', id=right)
    for arc_on in (True, False):
        setting('look.arc', arc_on)
        for width in (120, 144, 232):
            setting('sidebar.size.width', width)
            for icon in (12, 22):
                setting('sidebar.size.tabIcon', icon)
                time.sleep(.35)
                picture(f'half-{arc_on}-{width}-{icon}')
    setting('sidebar.size.tabIcon', 16)

    # Three pins as the sidebar widens a point at a time past the cap.
    setting('look.arc', True)
    loose = f.open_tab(sv.BASE + '/Regular-tab')
    for i in range(1, 4):
        cmd('pin', id=f.open_tab(sv.BASE + f'/pin-{i}'))
    cmd('select', id=loose)
    for width in (300, 344, 345, 347, 380, 381, 440):
        setting('sidebar.size.width', width)
        time.sleep(.45)
        picture(f'pins-{width}')
finally:
    sv.finish()
