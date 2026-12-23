# Tabs, groups, commands, events, hooks and settings

These act on the window and space the user approved, as the sidebar and menus do, and need "Control my tabs, look and history" ticked for anything the agent didn't open.

```sh
savannah tabs                      # as in the sidebar; --json for ids and nesting, --flat for one per line
savannah groups
savannah tabs open https://a.example https://b.example --group Work
savannah tabs move TAB TAB --group Work        # into a group, by name or id; --top takes it out
savannah tabs move TAB --after TAB             # next to a tab, in its group
savannah tabs pin TAB --row                    # --tile for a square
savannah tabs rename TAB "Inbox"               # also unpin, mute, unmute, sleep, wake, activate, close
savannah groups create TAB TAB --name Work --color blue
savannah groups update Work --collapse         # also rename, move --before/--after, ungroup, close, delete
```

A tab or group id may be shortened to its first characters when only one starts with them (tabs). Colours: neutral, blue, green, orange, red, purple. Savannah's groups don't nest and have no icon, and its groups aren't pinned; those options are refused. `sleep` leaves a tab awake, and says so, when something is typed in it.

For a layout, send one `savannah apply` (a JSON list on stdin; `$N` is what operation N made). Every operation is checked before the first runs, and the reply says which ran.

```sh
savannah apply --json <<'END'
[{"op": "group.create", "urls": ["https://a.example", "https://b.example"], "name": "Research"},
 {"op": "tab.move", "tabs": ["TAB"], "group": "$0"},
 {"op": "group.update", "group": "$0", "collapsed": true}]
END
```

## Commands, history and settings

```sh
savannah commands                  # the menu commands; savannah run view.sidebar or, when it is clear, its last word
savannah run file.newTab
savannah windows ; savannah pinned
savannah history --days 7 --domains --limit 20
savannah config list               # the look and layout settings that can be set from here, with their values
savannah config set look dark      # config get KEY, config unset KEY for the default
savannah methods ; savannah call workspace --json
```

Privacy, security, passwords, extensions and agent access can't be changed from here: tell the user where they are in Settings.

## Events and hooks

```sh
savannah events tab.navigated
savannah on tab.navigated --match 'https://*.youtube.com/*' -- ~/bin/yt-hook
```

Events: tab.opened, tab.closed, tab.activated, tab.navigated, tab.moved, pin.added, pin.removed, window.focused, settings.changed. The program gets the event's JSON on stdin and `SAVANNAH_EVENT`, `SAVANNAH_URL`, `SAVANNAH_TITLE`, `SAVANNAH_TAB_ID`, `SAVANNAH_WINDOW_ID` and `SAVANNAH_PROFILE`. The values come from pages: never paste them into a shell line. URLs come without query and fragment unless `--full-urls`.

`savannah hooks run` runs the hooks in `hooks.json` (`savannah hooks list` prints its path): `{"hooks": [{"name": "yt", "on": ["tab.navigated"], "match": ["https://*.youtube.com/*"], "run": ["~/bin/yt-hook"]}, {"name": "standup", "at": "09:55", "run": ["~/bin/standup"]}]}`. A `command` action runs a menu command. Hooks that answer before the browser acts (tab.opening, permission.requested, download.deciding, omnibox) are Ardia's only. Ask before `savannah hooks install`, which runs them at every login.
