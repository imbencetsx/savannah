# savannah changelog

What savannah adds to Search, and changes in it, newest first. Search's own
changes are in [CHANGELOG.md](CHANGELOG.md), which stays exactly as Search
writes it, so merging a new Search never conflicts there. Every line here is
a patch listed in [PATCHES.md](PATCHES.md).

## Unreleased

### Added

- A downloads button always at the foot of the sidebar, by the page's
  corner. Its circle fills as files come in. It opens a small Liquid Glass
  card pointing at it: what is downloading, with Pause and Cancel, and the
  newest files with their size, time and site. Click one to open it, drag it
  out, or show it in the Finder; View all downloads (or ⇧⌘J) lists the rest.
  Settings → Downloads → Open Downloads still has the other places.

- The `savannah` command and MCP server, for a terminal or a coding agent
  (Settings → About → Developer → Install CLI, then `savannah mcp install`).
  `savannah browse` drives Chromium pages: clicks, forms, uploads,
  downloads, screenshots, video, PDF, requests, cookies, performance and any
  DevTools command, with a JavaScript REPL. `tabs`, `groups`, `history`,
  `config`, `run`, `events` and `hooks` work the browser itself. One answer in the
  window covers an agent until Stop or an idle hour, and only “Control my
  tabs, look and history” lets it past the tabs it opened. Built on Ardia's
  open source CLI. See [CLI/README.md](CLI/README.md).

- savannah has a homepage (site/): a working window on real websites, its
  glass drawn in Rust and WebAssembly.

- Calls in Chromium tabs: a page asking for the microphone or the camera
  (Instagram's calls, Meet, Discord) is asked on the same card as in
  WebKit, and the answer is kept for the site in both engines. Sharing
  your screen is asked on the screen card, every time; Chromium shares
  the whole screen, so the card offers Share Your Screen and no window.
  Chromium used to refuse all of these without asking, so Instagram said
  the microphone wasn't allowed and screen sharing failed.

- Several downloads from one page in Chromium tabs, as in WebKit: every
  file after the first used to be dropped without a word.

- Intel Macs: every release has a disk image for Intel beside Apple
  silicon's, and Intel Macs update themselves from it. The Intel app's
  Chromium helpers were built for Apple silicon, so its Chromium engine
  couldn't start; they're Intel now, and the release checks every program
  in each app is for its chip. `./savannah.sh test-intel` builds the Intel
  app and runs savannah's tests for Intel under Rosetta.

- `./savannah.sh copy Play` makes a second savannah, "[savannah] Play", to
  try settings in beside the one you use: its own settings (yours to start
  with), sign-ins, tabs and data folder, and it never updates itself.

- Glass is a page of its own in Settings, and sets the glass of one space
  at a time: a Space menu over the pictures (the one you're in first), so
  each space keeps its own Smoky or not and its own Transparency, and
  Settings never seems to do nothing because a space had its own already.
  For a Smoky space, Transparency is how little of its colour shows. Off,
  and Frosted or Liquid Glass, stay the window's, for every space.
- Tab groups as Ardia's, with the Ardia look: each heading a folder in the
  group's colour with its name and a chevron, a row tall, an x on hover that
  closes the group, and its tabs set in under it; no box round it, the
  colour is the folder's alone. Folded, it keeps showing every page you went
  to while it was folded, as Ardia's does; a press puts those away (the page
  you're on stays), the next opens the group.
- Settings opens in a window of its own, a native Mac one like System
  Settings: a sidebar of sections with Find a setting at the top, plain
  icons, the page's title in the toolbar, Mac switches, and ⌘W or Escape to
  close it. It remembers where it was put.
- Send Feedback opens an issue on savannah's GitHub, with the version, build
  and macOS filled in, instead of writing to Search's makers.

- Settings in Ardia's manner: each section's icon in the sidebar,
  the one open filled in the Mac's accent colour, a bold title, bold
  headings over grouped cards on a soft pane, rows without icons, and every
  choice marked in the accent colour. Glass has a group of its own on
  Appearance, picked by live pictures (Off, Frosted, Liquid Glass, Smoky)
  with Transparency, Glass tuning (its looks as pictures too), Glass in the
  sidebar and Glass on pinned squares under them. The tab you're on (Grey,
  Liquid Glass, Glow) and Space around the page are pictures too.
- savannah updates itself from its GitHub releases: it looks at launch and
  every hour, downloads the newest disk image, checks it against a file
  signed with savannah's release key and swaps the new build in; Restart to
  Update finishes it. `./savannah.sh release` makes and publishes a release
  (Apple silicon; Intel too when asked for). Downloads stop at the size signed for,
  and the new build goes in by one exchange, never leaving no app behind.
- Quicker spaces and closes. Resting the pointer on a space's button
  loads the page it opens on, so it is drawn by the click. A space a click
  or a key brings in is taken as its rows come to rest (0.15 s), while
  nothing moves, not 0.8 s later or as you reach for a tab, when its work
  held up the hover and the click; spaces of more than 60 tabs keep the
  wait. Rows close up after ⌘W on a 0.16 s ease-out, not a half-second
  spring: a close keeps the main thread busy 155 ms, not 217 (50 tabs).
- Smoky glass, from Ardia's own code: the window's glass as the Mac's blur
  in Ardia's material (its private dark one, the HUD's in light mode), a
  smoky base, the space's colours as much as its Intensity and
  Pass-through blur say, set in the space's colour picker by Ardia's
  numbers, then grain. Settings › Glass › Smoky glass sets it for every
  space; a space's Colour… has a Glass switch, Smoky or the Glass style
  (Liquid or Frosted), for that space alone.
- Space around the page (Settings): the page's card from the window's
  edges and the sidebar at Search's 8 points, 5 or 3; its corners follow.
- Settings says what each of savannah's looks does, not which browser it
  is like: Page on a card, Roomy sidebar, Soft sidebar, Glass in the
  sidebar, Floating address field, Glow while loading, Grey window
  buttons, Tab card on hover. The looks' pictures at Appearance's top
  (Classic, Card, Roomy) choose a look, so their switches show only in
  Settings' search; the looks, the page's space and the menus' icons sit
  together.
- The tab hover card lies over the page only while it is up: an empty
  layer the window's size had taken the page's hover away.
- Popups (the copy toast, the lines and cards over the page) and the ⌘T
  field wear the window's glass: Liquid Glass on a Liquid Glass window,
  otherwise a thick blur, in the window's smoke with the space's colour as
  much as the window's Transparency gives it, held back (PaneGlass.swift).
  The field and its suggestions are one pane, as Zen's: a search glass,
  the words from the left, a hairline, the list under it. Return submits
  the address. The tab hover card sits in the active window so its
  Liquid Glass and buttons keep their space tint and highlights.
- Playing pins show a smaller outline speaker in the bottom corner. Click it to
  mute or unmute without switching tabs. Chromium media elements report
  playback so their tabs can show the speaker too.
- With Clean look, back, forward and reload sit together at the sidebar's
  far end, with the room between them and the sidebar button by the
  window's buttons.
- In full screen with glass on, the space's colour is as strong as it is on
  the glass in a window, at the space's Transparency, not laid on whole.
- In a dark window a Chromium page no longer flashes white as it loads:
  a new page's view stays under a dark cover until it has painted, and the
  page stays dark until its own background is dark, or, a light page, until
  it has loaded, rather than showing the white a site paints before its own
  styles and theme arrive (ChromiumCanvas.swift, ChromiumVeil.swift).
- A page no longer shows square corners: a redraw of the stage behind the
  pages laid its ground square behind their round cards, and a stage built
  anew under the same card is cut as the card is (CardRemind.swift).
- Glowing tab highlight, every colour as Ardia's own code gives it: the
  lit tab's fill, title, hairline, glow and the hover are Ardia's for the
  space (TabGlowColour.swift, a port of its ardia-theme crate at 0.3.0,
  f32 and f64 as it has them). A pale space on a dark Mac is taken down
  as Ardia takes it; a deep one on a light Mac shows dark; where the
  sidebar wants the other ink, its hover, hairline and glow are the other
  appearance's, as Ardia's; a space with no colour has Ardia's plain
  theme. The sidebar's ink follows Ardia's too, and the window's glass
  shows dark or light, and taken down, as Ardia shows the space. The glow
  spreads as Ardia's renderer spreads it (gpui's shade_shadow).
  Past Ardia, in light mode as in dark: the lit title is always in the
  sidebar's own ink, never a black title among white ones (Ardia's light
  sidebar still mixed them), its fill turned under that ink as Ardia does
  in dark; a fill that reads but hardly shows goes on up until it shows;
  a hover too faint to see is lifted with the ink. Tests/savannah/
  ardia-tab-check runs Ardia's own code over greys, twelve hues at six
  tones and gradients, at three Intensities, two Pass-through blurs, dark
  and light: TabGlowTests matches it to the byte wherever Ardia keeps one
  ink and shows, and holds the rest to one ink, 4.5 : 1 and showing.
  On every sidebar savannah draws (Smoky glass, its own glass, no glass)
  the colours are worked out over what the sidebar really is there, so
  quiet titles, a space's and folder's and group's names and the hover
  card all read in the sidebar's one ink; mid-swipe the ink follows the
  space more than half in sight. Worked out once a sidebar, not a row.
- Pin folders as Ardia's, with the glowing highlight (ArdiaFolder.swift,
  a port of Ardia 0.3.0's folder_art.rs and group_list.rs): its own
  drawn folder, back and front leaning open over 200 ms, ajar while
  folded with the page you are on under it; its colours from the space's
  hue, its outline toned until it reads at 3.3 : 1 on the sidebar (to the
  byte as Ardia's code gives them, for every look in ardia-tab-check);
  the name in full ink, a half-ink chevron after it turning on the fold;
  the pointer over a folder or its pins lights a box round them all, and
  a folder with pages up shows a minus that works as Ardia's: the pages
  behind put to sleep and the folder folded, then the page on screen put
  down (its chevron raised from Ardia's half ink until it reads). A press on a
  folded folder still showing the page you are on puts that page away
  first, as Ardia's; picked again, it shows again. Pins in folders are
  set in 16 points a level. The lit title is always the sidebar's ink,
  even on a black-to-white gradient: its fill is turned until it reads.
- Glowing tab highlight (Settings, on with Soft sidebar): the tab you're
  on lit as Ardia lights it, a soft white with a half-point hairline and
  a faint glow under it, gliding from tab to tab, in place of the Liquid
  Glass tab's pane and the grey (TabGlow.swift). The glow is drawn at its
  own strength, outside the row, as Ardia's box shadow; a row under the
  pointer takes Ardia's plain white wash, and the tab hover card the
  sidebar's frosted ground rather than Liquid Glass. The light is one, under
  the rows, as Ardia's indicator, and glides to the tab you pick, up or
  down, in Ardia's 150 ms ease-out.
- The tab you're on says its title, not its address, whenever the address
  bar is in sight, in any look (before, only in Arc mode): the bar says
  the address already. A page that isn't secure still says so.
- The tab hover card no longer stops coming up after a space's colour
  changes or a tab opens: a row going, or giving its tab to the next,
  took back only what it had said, not another row's place.
- From one space to another, by a swipe or ⌃1–⌃9, the sidebar's address
  bar slides with its space's tabs, the next space's bar coming in beside
  it (SpaceAddressSlide.swift).
- The tab hover card comes up again after a switch of spaces: a row taking
  the other space's tab said nothing of where it was.
- In a grey space, or one with no colour, the hover card and the sidebar's
  hover wear a plain white, not the Mac's blue accent.
- With Clean look, back, forward and reload stay at the sidebar's far end
  however wide the sidebar is dragged.
- A double-click in the sidebar's empty space no longer opens a new tab.
- The address bar's loading glow is the space's accent colour, whitened
  and softened so even a deep colour shows: a gradient glows in the colour
  at its middle. `swift test --filter AddressGlow`
- Google no longer says cookies are off after signing in with Chromium:
  a site's own (host) cookie carried from WebKit is set in Chromium as a
  host cookie, not as a second cookie of the same name for every
  subdomain, and `__Host-` cookies are carried too. Invalid `__Host-` domain cookies from earlier
  builds are removed from both engines.
  `python3 Tests/savannah/chromium_cookies.py`
- The sidebar's New Tab row uses the same text and icon colour as regular tabs.

- Glass opacity in the space colour picker fades the entire glass surface,
  including the rim and shine, on pins, tab rows and the address bar.
  Icons and text stay at full strength.
- Backdrop blur is directly adjustable in the space colour picker, with a higher maximum and a softer Ardia-inspired preset.

- The space colour picker is a colour wheel (hue round it, white at its
  middle) with a Shade slider for each colour, from black to the colour, and a hand-picked row
  of 14 colours and 8 gradients.
- A space's colour is drawn exactly as picked, in light or dark: no
  strength, band or grey backing washes it out. On glass it tints the glass
  as much as Transparency says (solid at nought, 30% at one), over
  the space's Glass tuning rather than under it; without
  glass it is solid. Where the colour is most of the sidebar, its text turns
  light on a deep colour and dark on a pale one.
- Ardia's tab hover card: rest the pointer on a sidebar tab for 0.8 s and a
  card beside the sidebar shows its icon, title and site, with Pin, Bookmark
  and Split (Split left off the tab you're on and off pins, as Ardia does).
  It fades in over a tenth of a second, follows the pointer down the rows
  while up, and goes 0.16 s after the pointer leaves it and the row. Settings
  › Tab hover card; it takes the place of Preview every tab on hover for
  rows. The card uses the space's Liquid Glass tint, and its actions use
  interactive Liquid Glass on macOS 26 and later. `Tests/savannah/hover_card.py` checks it.
- Ardia look (Settings › Appearance, on): Ardia's glass, a new Ardia look in
  Glass tuning (blurred hard, toned down and smoky, the desktop's colours
  soft through it); Ardia's row sizes in Sidebar sizing (rows 34 tall, 3
  apart, 16-point icons, 41-point tiles, 9-point margins); titles not in
  front at 78 % ink; long titles fading out over 24 points instead of an
  ellipsis; and Ardia's press springs on tabs. Its glass and sizes go in
  once and stay yours to change.
- Glass tint for the Liquid Glass sidebar, as Ardia's: how much tint lies on
  its panes of glass, off to 100 %, 80 % as it comes.

- Looks for Glass tuning, one click each, in Settings and in a space's own
  tuning: Mac (the glass untouched), Smoky (dark, frosted and almost solid,
  as Ardia's sidebar), Frosted and Clear. A look only sets the knobs; move
  one after and it's your own. `swift test --filter GlassLooksTests`
- Your extensions work in Chromium tabs too. Chromium gets its own copy of
  each, made from the Chrome Web Store's package under the same id, so
  content scripts, blocking rules (uBlock Origin Lite), popups (Dark
  Reader) and buttons that act on the page (WhatFont) work as in Chrome.
  A popup's or click's "active tab" is the Chromium tab you're on. An
  extension added, turned off or on, or removed in Settings › Extensions
  is so in Chromium at once. A side panel opens beside the tab as a tall
  popover. A button that acts on the page it's pressed on (activeTab) may
  act on any page in Chromium, since only Chrome's own toolbar grants a
  page on the press. `swift test --filter ChromiumExtensionsTests`,
  `Tests/savannah/chromium_extensions.py`
- The welcome's headings are set in Instrument Serif, inflated: drawn from
  the font's outlines with a round stroke under the fill and set tight, so
  the letters are heavy and soft. Each heading puffs up as it comes in,
  from the plain serif to its full weight, swelling a little past it and
  settling; the title does it letter by letter. Not with Reduce Motion.
  The font (SIL Open Font License) is carried in the app.
- Split tabs on Liquid Glass: with Liquid Glass tabs on, the page in
  front in a split wears the same pane of glass as any tab you're on, and
  the glass glides between a split and the rows around it.
- Press ⌘9 or ⌃⌘9 in a focused field on a Spoof Mode site to start or stop typing the clipboard, as in Oasis. OneNote receives the text in one edit to prevent reversed letters.
- The Search button over selected words stays away from a page with its
  own popup over a selection, as Claude's and Medium's: one the page puts up
  beside the words while they are chosen, at once or a moment later, or
  shows by a class on its container, and the button doesn't come, or goes. `python3 Tests/savannah/selection_popup.py`

- Settings › Spaces › Other spaces as dots is plainer: every dot the same
  grey, the space you're in a small icon without its colour, and the dot
  you point at magnified as the Dock does, its neighbours a little less.
  The + after them is drawn as two fine strokes, magnifies with the row,
  and pointed at turns a quarter on a soft round ground. `swift test --filter SpaceDotsLookTests`
- Each space can have its own Glass tuning: blur, saturation, brightness
  and a colour over the glass, under Glass tuning in the space's colour
  picker (with the window as glass). A space without its own wears
  Settings' tuning; Use Settings' gives it back. A space's own tuning
  counts with Settings' Glass tuning switch off too.
  `swift test --filter SpaceGlassTests`
- ⌘Q twice to quit, as in Chrome: the first ⌘Q puts up "Press ⌘Q again to
  quit" and a second while it is up quits. Holding ⌘Q down doesn't count;
  Quit from the menu or the Dock still quits at once. Settings › General ›
  Press ⌘Q twice to quit, on by default. `swift test --filter
  QuitAgainTests`, `Tests/savannah/quit_again.py`

- Choose Chromium (Beta) or WebKit in Settings › General, then relaunch.
  Chromium runs inside Savannah with separate site data. View › Open Copy in
  WebKit keeps the original tab open for sites that need WebKit features.
  Sign-ins stay alike in WebKit and Chromium, both ways, all the time
  (each space's store with its own Chromium profile): a cookie made,
  changed or taken away on either side is on the other within seconds,
  and before a tab moves engine. Chromium keeps its session cookies over
  a relaunch, as WebKit does. `python3 Tests/savannah/chromium_cookies.py`
  The Search button over selected words works on Chromium pages too.
  Closing or putting a Chromium tab to sleep no longer brings the app down,
  and Quit works after it (a closed page that never finished closing kept
  the app open).
  `python3 Tests/savannah/chromium_fixes.py`
  Quitting with Chromium busy (a video playing, tabs asleep or just
  closed, Find up) ends the app in under a second, with no crash report
  and none of Chromium's helpers left running; the sign-in sync stops
  once a quit begins. `python3 Tests/savannah/chromium_quit.py`
  In a dark window a Chromium page that is loading or reloading shows
  WebKit's dark grey, not a white flash; a page with no background of its
  own still gets white under its words (ChromiumCanvas.swift).
  Chromium plays H.264, AAC and HEVC, which most sites' videos need and
  CEF's own builds leave out: savannah bundles a build of the same CEF
  with them, made from source in github.com/imbencetsx/savannah-cef and
  pinned in scripts/savannah-cef.json. A site whose video it still can't
  play reopens in WebKit, which plays it, and opens there from then on
  (kept in `savannah.chromium.webKitSites`). Sites with Spoof Mode on open in WebKit
  too, where its fakes are; turning it on moves a Chromium tab over.
  `python3 Tests/savannah/chromium_video.py`

- A popup asked for again replays its pop: ⇧⌘C pressed over and over
  (or any line put up again) springs the one toast up once more, and ⌘F
  with the bar open does the same, never a second one. `swift test
  --filter GroupPolishTests`
- Popups wear the floating field's own glass: in dark mode its smoke,
  in light mode white frost with a soft shadow (the new tab field too),
  the space's colour in either. They pop in at once, from a touch smaller
  with a little spring, where they faded or slid up. `swift test --filter
  GroupPolishTests`
- Every popup is on the copy toast's glass: the site's questions (camera,
  microphone, passwords, cards), ⌘F, the tab offers, the status line, the
  captive portal and extension bars, the AI and agent cards, the link
  chooser, the panels (bookmarks, passwords, archive) and the popovers are
  Liquid Glass tinted the space's colour, not Search's white with a shadow.
  ⌘F stays where it was. `swift test --filter GroupPolishTests`
- savannah's dark glass is lighter: the floating address field and the
  Search button over selected words carry one shade of black (`DarkGlass`,
  0.42 where it was 0.6), so the page shows through them like smoke.
  `swift test --filter SelectionSearchTests`
- Squircles, not pills, all through the app: every capsule, Search's and
  savannah's, is a rounded rectangle with Apple's continuous corners, its
  corners a share of its height (small dots and bars stay round). The
  floating address field is one, and the Search button over selected words
  is bigger and one too. `swift test --filter SquircleTests`
- Select words on a page and a small Search button comes up over them, on
  the dark Liquid Glass of the floating new tab field, as Dia and Arc offer
  it; a click searches them in a new tab. It goes with the selection, or on
  a click, a key or a scroll, and leaves words in a field alone. Settings ›
  Links › Search button on selected words. `swift test --filter SelectionSearchTests`
- The tab column keeps fewer offscreen rows mounted when scrolling large
  tab lists or switching spaces.
- No more asks for Search's iPhone beta: not under the version in About, in
  Help, on a blank tab, as the welcome's last page, or in What's New.
  (Settings › About keeps its field, in case you want it.)
- The welcome is Search's own plain monochrome one again by default: its
  ground, mark, name, dots and greys. The stage (evening lights, rising
  icon, glass panes) is still there, on with
  `defaults write <bundle id> welcome.stage -bool true`.
  `swift test --filter WelcomeStyleTests`
- Each space keeps its own Transparency and Grain: moving them in one
  space's Colour picker leaves the other spaces as they are. A space you
  haven't set wears Settings' (the default for every space).
  `swift test --filter SpaceGlassTests`
- Real Liquid Glass in place of drawn glass: the welcome's pane, its
  Continue and Back, and its look cards; the tab groups' cards; and the
  popups, lighter tinted and answering the pointer.
- The welcome's evening is in oranges and greens: the savanna's sun and
  its grass.
- The welcome is a stage: a savanna's evening of slow-drifting lights
  under a fine grain behind its pane of glass, the icon rising in with a
  breathing glow, the name set down a letter at a time, and the page
  you're on a longer dot. Make it yours has a colour for the first space,
  and the lights turn to it. Still with Reduce Motion.
  `swift test --filter WelcomeStageTests`
- Tab groups lie among the tabs, under the dashed line and over the New
  Tab row, not up with the pins; Clear still keeps them. Each is set apart
  by a soft card, a rail down its tabs in its colour and a dot by its
  name; folded, it shows its tabs' icons and how many; under the pointer,
  a + opens a new tab in it. Settings › Appearance › Tabs › Tab groups
  among the tabs puts them back above the line.
- A tab playing sound shows three little bars rising and falling where
  the speaker was; the speaker comes back under the pointer, to mute it.
- Every popup, ⇧⌘C's, the line at the bottom, the small window's and the
  hiding mode's hint, is on Liquid Glass tinted the space's colour, with
  rounded corners. `swift test --filter GroupPolishTests`
- Small things done as Dia does them:
  - ⇧⌘C and Copy as Markdown Link leave out what only tracks a click
    (utm_source, fbclid and the like), and the line says "Copied a clean
    link, without trackers" when they did. Settings › Browsing › Links ›
    Copy links without trackers turns it off.
  - Copy Address from a right-click menu says "Next time, ⇧⌘C", the first
    three times.
  - Tabs picked together: Copy as Markdown Links, one linked title a line.
  - A tab's menu has Reload Every: 1, 5, 15 or 30 minutes, or an hour. A
    page asleep, still loading or with something typed into it is left
    alone. `swift test --filter "CopyingTests|ReloadEveryTests"`
- While a page loads, a refresh as much as a link, the address bar's
  foot, the straight edge between its curves, fills from the left as far
  as the page has come, in the space's colour and a whitened tint of it
  flowing along with a white glint (white and greys in a dark window
  with no colour, a soft dark line in a light one); once the page is in, the
  light runs to the end and fades. Still with Reduce Motion. `swift test --filter "AddressGlowTests|LoadProgressTests"`

### Changed

- The speaker on a pinned square playing sound is a third larger.
- The tab hover card and its buttons are the Mac's own Liquid Glass with the
  glowing tab highlight too, clear enough for the page to show through.
- Large headings are in the welcome's inflated Instrument Serif: each
  section of Settings, What's New, History and the other panels, and the
  name in About.
- What's New tells of savannah's own releases, not Search's: the card after
  an update, Settings › What's New and every version's notes
  (SavannahNews.swift). Its card comes once for each savannah release,
  though the version number stays Search's. The first release says hello,
  over a picture of its own.
- Settings shows the browser itself. General, Appearance, Glass, Tabs,
  Browsing, Spaces & Pins, Passwords, Privacy and Keyboard open with a large
  picture of the app that blurs and fades away at the top, under the
  toolbar. The choices of how the window looks (light and dark, glass, the
  tab you're on, where the tabs go, the page as a card, the space around it)
  are made on photographs of each, two or three to a line, in light and in
  dark. They are taken by `scripts/showcases/take.py`, over a wallpaper and
  sites of savannah's own.
- Settings uses the Mac's own controls throughout, in its window and in a
  tab: switches, segmented controls, buttons and steppers, on grouped cards
  with no outline, the page scrolling up under a clear toolbar.
- The pill at the foot of the screen that says a site is sharing your
  screen (or an extension is recording) is on Liquid Glass in the front
  window's colour, as savannah's other popups are, not a flat dark card.
- The sidebar's text follows what really shows through the glass. A light
  space colour (white, say) on Liquid Glass turned up to Transparency, over
  a light desktop picture, gave a light grey sidebar under white text;
  the text now goes black there, and the now-playing row takes the
  sidebar's readable text colour instead of a faint grey.

- One look, Roomy: the Classic, Card and Roomy pictures are gone from
  Settings › Appearance and the welcome, and so are the Page on a card and
  Roomy sidebar switches. Roomy is the default and stays on.

- A new savannah starts as its maker's is set up: Ardia's look and glass,
  Liquid Glass as clear as it goes, the first space Smoky, the sidebar on the
  right at 248 points, the clean look's sizes (now the ones set by hand in
  Sidebar sizing, which starts off), new tabs on top, videos in the Mac's own
  picture in picture. A choice already made stands.

- A folded pin folder keeps showing every page you went to while it was
  folded, as Ardia's does, until a press on it puts them away. Leaving a page
  in a folded folder, for a new tab say, took it out of the column, as if
  it had closed.
- No tab called New Tab with nothing in it: ⌘T's empty field no longer
  offers Open Blank Tab (Return there does nothing), a new window or space
  with nothing in it is left empty with its field in the middle, and a blank
  tab left from before doesn't come back at launch.

- savannah says its own name where Search said "Search": the update notice,
  the updater's steps, the keychain, the archive, spaces, bookmarks and the
  launcher.
- Settings no longer offers News by email or the iPhone beta, which signed
  people up to Search's makers' lists.
- No Sync with iCloud: it needs a paid Apple developer account. The welcome,
  What's New and Settings leave it out; Handoff stays, under Other devices.
- Type Clipboard (⌘9, ⌃⌘V) works on any website, not only with Spoof Mode,
  in Chromium tabs as in WebKit's.
  A key, a click or the field losing focus pauses it rather than ending it,
  and a row above the space buttons in the sidebar shows its progress, with
  Pause or Resume and an X to end it. Its speed is a slider, Slow, Normal,
  Fast and Faster marked and anything between, and applies while typing.
- Spoof Mode's Resolution lock is always listed, set in under Fullscreen
  lock, and greyed out while Fullscreen lock is off.
- Search 1.0.29 merged in, with savannah's patches kept: Search's shared
  sign-ins across spaces, verification codes from Messages, Markdown
  pages, the corner speaker that grows under the pointer, Show only the
  site with a row per split page, back, forward and reload spread out,
  settings exported to a file, and Clear Site Data and Reload. With Show
  only the site off, savannah's address bar is as it was.
- The README is savannah's: what savannah adds, what it doesn't do, its
  keys, how to build it and how it's kept on top of Search. It links to
  Search's own README on GitHub for what Search does.
- Dark welcome pages use brighter text and a deeper glass pane for the import, iCloud, and setup controls.
- The space colour picker's dots each have VoiceOver controls (their
  hue round in steps, more or less colour), and Grain no longer changes a
  plain colour into a gradient or misses VoiceOver's steps.
- Close Duplicate Tabs closes grouped duplicates too, rather than putting
  them away, and ⇧⌘T brings them back.
- Choosing the Clean look with Arc mode also on lays the column out again;
  ⌘T's field centred on the window keeps clear of the column by its own
  width.
- Search 1.0.26 merged in, with savannah's patches kept: Search's sleep
  moon shows on a tab unloaded by hand too, Bold is a fourth strength in
  the space colour picker, Split View's pinned pair and the icons column's
  titles keep Sidebar sizing's sizes, the field over a split's pane is cut
  to the page's rounded corners, and a swipe between spaces carries the
  colour on savannah's glass as well.
- A space's Colour… is a picker you can see: a field of the colours
  themselves, one dot a colour (+ for a gradient of two or three), how
  strongly it shows above it, the colours and ready-made gradients in a
  row, grain on a wave, the gradient's way on a dial and, on glass, the
  transparency. It opens where its menu was opened, on dark glass.
- The ⌘T and ⌘L field and its list are dark glass, white type, whatever
  the page behind: a white page no longer washes them out.
- Clean look's New Tab chevron opens Search Tabs…, Open Tabs and Recently
  Closed lists, New Tab, Window and Private Tab, Close Duplicate Tabs
  and Close All Tabs, each with its icon. Pictures SwiftUI gives menu
  items show on macOS 27 too.
- The pinned square you're on, on Liquid Glass, has the same corners as
  the others.
- A private window, or a window showing a private tab, has a dashed line
  round its edge, on its corners, so it is told apart at a glance.
- savannah starts with its own look: the Clean look on Liquid Glass, with
  Sidebar sizing's tuned sizes, the window's glass tuned darker and
  clearer, the column's foot without bookmarks, extensions or profile, tabs
  in high contrast with new ones on top, Spaces on, the loading line with
  the column folded, fading scroll bars, animated downloads, and the Mac's
  own picture in picture. The sidebar stays on the left. A choice already
  made stands; every one can still be changed in Settings.
- The traffic lights are the Mac's own again, in colour while the window
  is in front. The grey ones are a switch now, off unless turned on
  (Settings › Appearance › Grey traffic lights).
- With the Liquid Glass sidebar, the favourite you're on is glass slightly
  tinted with its own favicon's colour, and every favicon is at full
  strength again, not dimmed while you're not on it.
- Sidebar sizing has Navigation icon size: back, forward, reload and the
  sidebar's button, whose width now follows Navigation button width too.
- A right-click on the sidebar moves it to the window's other side (Move
  Sidebar to the Right, or Left).
- Settings › Appearance opens with the three looks side by side,
  [savannah], Arc mode and Clean look, each a small picture of the window;
  a click puts one on.
- The welcome is cleaner: each page on one pane of Liquid Glass, a
  one-line hello, and a Make it yours page with the three looks, light or
  dark (each its own picture) and where the tabs go. The long list of
  shortcuts is folded under one line.
- Clean look (Settings › Appearance): one switch for a roomy, plain
  sidebar. The window's buttons sit 25 in and 23.5 down with the sidebar's
  button beside them, and back, forward and reload are chevrons at the far
  end. The address bar is 34 tall and shows the site alone in semibold,
  with its buttons only under the pointer. The pinned tiles are 40 tall
  with 6 between them, then a dashed line, then New Tab on top with a menu
  of the other ways to open one. The column is 240 wide, on Liquid Glass
  where the window is. Turning it off puts back what it changed.
- Right-click menus have a symbol beside each item: the tabs', the pins',
  the sidebar's and the page's. On unless turned off (Settings ›
  Appearance › Icons in right-click menus). On macOS 27, which hides menu
  pictures unless asked, each item asks.
- Find on Page (⌘F) sits centred at the top of the page, on the Mac's own
  Liquid Glass (SwiftUI's glass, as the Mac's own controls are). Every match
  is marked down the page's right edge, the one you're on larger and
  orange, and each step brings that match to the middle of the screen and
  flashes it.
- With the sidebar closed (⌘S), the page stays a card: its gap all round
  and its rounded corners, as in Zen and Arc, rather than edge to edge
  with square corners.
- In Arc mode, with the address bar in sight, the tab you're on shows its
  title, not the address again, in the column and in a split's row alike; a
  page that isn't secure still says so. A port is shown whole or not at all.
- savannah is kept as patches on Search: what is only savannah's lives in
  `Sources/Search/Savannah/`, `Tests/SearchTests/Savannah/` and
  `Tests/savannah/`, and Search's own files carry only short hooks into it,
  each marked `[savannah]`. `./savannah.sh` shows how much of Search it
  touches, finds a change left unmarked, and merges a new Search.
  PATCHES.md lists every patch, its hooks and where it overlaps Search;
  README.md is Search's again, and savannah's own page is SAVANNAH.md.
- Search 1.0.25 merged. Its Liquid Glass on pinned squares (Settings ›
  Glass on pinned squares) replaces savannah's own glass on the live pin:
  the same thing, gliding from square to square. Back, forward and reload
  go down to a row of their own under 176 points, as in Search, sized by
  Sidebar sizing.

### Added

- Settings › Appearance › Tabs › Liquid Glass sidebar, on unless turned off:
  the address bar, each pinned square and the tab you're on stand on the
  Mac's own Liquid Glass (SwiftUI) instead of grey. The address bar and the
  pinned squares are the same clear glass, a square you're not on with its
  icon quieter; the square and the tab you're on are the regular glass, more
  there with only a breath of white, gliding from tab to tab. Only while the window
  is Liquid Glass, with titles in the column. `swift test --filter SideGlassTests`
- A click on the address bar, or ⌘L, opens the floating field right where
  the bar is, as Zen's does: wider than the bar, on glass, the address
  chosen to type over and the suggestions under it, the bar's own words
  stepping aside beneath it (Settings › Window ›
  Clicking the address opens the floating field, on unless turned off).
  `swift test --filter FloatingAddressTests`,
  `python3 Tests/savannah/floating_address.py OUT`
- The field in the middle says where Return goes, This tab or New tab,
  while there are words in it.
- The floating field and its suggestions are the Mac's own Liquid Glass
  from macOS 26, in the window's light or dark.
- Arc mode (Settings › Window): the window drawn as Arc, Zen and Dia draw
  theirs. Turned on, the tabs go into a column on the left and the page onto
  a card; turned off, what was there comes back. While it is on, the tab
  you're on is raised off the column, the pinned tabs are tiles, the rows
  are roomier, the card is rounder with a shadow, and a space with no colour
  is washed with a soft gradient (a regular window's only: a private one
  keeps its own look). With Liquid Glass on, the rows and tiles are glass.
  Two pages side by side are lifted too, turning it off puts back the side
  and the icons the column had, and the pinned squares follow Bigger pinned
  squares. The tab you're on has a fine edge, the pinned squares keep one
  size from row to row, and the dimmer text reads at 4.5:1 on the colour.
  `swift test --filter ArcModeTests`; `Tests/savannah/look.py` pictures the
  window in each state.
- Spoof Mode › Stay active, off until you turn it on: the page moves the pointer a little now and then on spoofed websites, and while the Mac is idle the app moves it into the page in the window in front, to help Teams and similar sites keep showing you available. `swift test --filter SpoofStayActiveTests`, `python3 Tests/savannah/spoof_presence.py`
- Settings › Appearance › Window › Glass tuning (Experimental), off unless turned on: the glass's own blur and saturation, its brightness, and a colour of your own over it, Frosted or Liquid Glass. `swift test --filter GlassTuneTests`
- Settings › Appearance › Tabs › Sidebar sizing (Experimental), off unless turned on: the column's rows, gaps, icons, address bar and top bar in points, and where the traffic lights sit. `swift test --filter SidebarLightsTests`
- Closing the last tab goes to a pin, or leaves the window empty, rather than a tab called New tab. `swift test --filter LastTabNewTabTests`
- The window's buttons show their colours under the pointer, and the address bar's placeholder reads on glass.
- Links from other apps open as a full tab in the window you were in.
- Default browser: any copy of the app counts as savannah, and the copy that
  asks is the one links go to.
- ⌃Tab switcher on Liquid Glass, as the Mac's ⌘Tab.
- Spoof Mode lets plain keys reach the page, so a video player's own keys work.
- The address bar's panel: the site's switches, its extensions and quick
  actions in a popover of Liquid Glass (SiteHub).
- Spoof Mode, per website, with tab and screen sharing; Type Clipboard
  (`⌃⌘V`); oasis's ⌘T field over the page. See SAVANNAH.md.

### Fixed

- The sidebar moved to the window's other side (or back) keeps its glass:
  the opening Search cuts in the glass under the page stayed where the page
  had been, and the bare desktop showed through the sidebar.
- Spoof Mode's Resolution lock (Settings › Spoof Mode, under Fullscreen
  lock; off by default) works as in oasis: the page is held at the
  display's full-screen resolution and shape all the time it is on, not
  only while sharing, and stays so going in and out of full screen. A
  share under it has the display's shape and shows the whole page at any
  window size, with the sidebar or without, and keeps its last frame while
  the page is refitted, so no jump, crop or empty corner is seen.
  `python3 Tests/savannah/spoof_lock_share.py`
- savannah builds with the macOS 26 SDK and Swift 6.3 (Xcode for Tahoe),
  on Intel Macs too: its menu icons ask for their pictures through Search's
  `showImageAlways()`, which leaves out the macOS 27 API where the SDK
  hasn't it, and the window's long modifier chain is in two
  (WindowLooks.swift, now with the lit tab, hover accent and popup glass
  too), short enough for Swift 6.3 to type-check. The lit tab's colours
  call `Self.lit` where a local of the same name hid it from Swift 6.3.
- Savannah checks cookies before switching engines and verifies transfers before propagating sign-outs. A renewed sign-in can survive a shorter expiry, and Sign out of everything clears the paired Chromium cookies even if Chromium is off at the time.
- Spoof Mode keeps a consistent browser identity through Microsoft sign-in.
- Tab selection updates on press across the sidebar, pinned tiles and top strip. Switching back to the previous live Chromium tab reuses its hidden view.
- Concurrent extension downloads reuse the same network session when they start together.

- Chromium extension popups now draw directly inside the macOS popover and grow to fit their content, fixing the blank white panel.

- Settings in a tab under 500 points wide: the pictures in Appearance wrap
  onto a second line instead of running off the edge, and every line under
  a row stacks its control under its words. ⌘T's floating field over a
  narrow page fits it, and says "Peek" when it will open in the peek.
- A peek's floating field keeps the address under the page it was opened
  over, as wide as that page, on a page Settings or History draws too.
- The split line in a narrow sidebar: a page that plays or loads shows that
  in the mark's place, and the cross takes the mark's place on hover.
- Review fixes (PR #18): a bookmark row saves only what was changed in it;
  the pairing code field is reachable with VoiceOver; tabs moved to another
  window keep their order and aren't swallowed as blanks; form filling
  skips hidden fields; a space swipe that another one overtook no longer
  glides; History's spread opens the page it lists; full-screen honours
  Reduce Motion; PDF exports wait their turn and keep the side scroll;
  connection warnings clear with the page; the grey lights follow the
  window becoming key; the navigation buttons under the lights fit a narrow
  column; scripts for subframes run in subframes; a YouTube video paused
  at its start, or after a stall, stays paused; an agent's session asking
  for a space that is gone is refused before it is admitted.
- A user script that waits for the page to load runs only if the page is
  still at the address it was checked on (one moved to an excluded path
  first doesn't get it); a release's feed replaces the last one only once
  it is signed; a native host's helper found as its connection ended is
  still stopped if Search quits first.
- More from the review of #18: a camera or microphone yes held while the
  tab has them paused is refused if the site was blocked meanwhile, and
  a location or notification yes is never held; an agent asking for a
  space its window can't go to is refused; a bookmark row saves only the
  field you edited; a file's tab going from a window of pins leaves the
  window open; Spoof Mode off for a site a parent's rule covers opens
  Settings, with the card closed first; the address bar panel's Secure
  is the page's on screen; the floating field from the address bar hides
  the page when set to, says "New tab" from ⌘K, and keeps its colours on
  selected words; Arc mode off puts back icons ⌘S made, and is put back
  the same way when turned off from outside; each switch beside a label
  says its own name; a script's @match keeps its query as written; a
  release's feed goes with its own payloads, and publish.sh checks them.
- A password typed into a sign-in the page then hides and sends by itself
  is offered as it was typed while it showed, never read from the hidden
  box; "Always allow" for an agent is remembered only once it has reached
  its space; a private window's camera yes, held while paused, waits too.
- Settings in a very narrow tab puts each row's control under its words,
  which broke a letter to a line beside a picker; the sections' menu and
  Find a setting stay inside the tab, whatever the section's width, and
  Find keeps its words and the keys as the tab narrows or widens past the
  list of sections.
- The switches in Extensions say their names to VoiceOver too.
- ⌘T's floating field over a page too narrow for it (a wide sidebar in a
  small window) is the window's, high up, as in a narrow split's pane.
- A four-page split on one line in a narrow sidebar keeps every icon, each
  in the middle of its share.
- Arc mode keeps no empty places beside a row of pinned squares alone, so
  widening the sidebar never halves a lone pin.

- Settings in a tab too narrow for its section list beside it (a wide
  sidebar in a small window) has the sections in a menu above the page,
  beside Find a setting, rather than the list taking the whole tab.
- Every switch in Settings says its setting's name to VoiceOver.
- A Spoof Mode website's Subdomains switch keeps the keys when it's
  flipped with Space: the row lays out by the name's widest, so switching
  never moves it, and it's the same switch whichever way the row is laid.
- Widening the sidebar in Arc mode never shrinks the pinned squares: they
  stop at 2.4 times their height and the room left goes at the row's end.
- A split on one line in a narrow sidebar shows each page's icon alone,
  its cross in the icon's place under the pointer, never running under
  the page.

- Settings' switches are switches to VoiceOver (a toggle, On or Off) and
  to the keyboard (Space flips one), and the site panel's symbol tiles say
  what they do.
- Spoof Mode's websites in a narrow Settings window: the name has its own
  line and the controls keep together under it, never a word at a time.
- Arc mode: a private window keeps Search's greys (no raised rows, no live
  row's edge), pinned squares in a wide column stay squares with the spare
  room at the rows' end, a split's focused half has the live row's edge
  and Sidebar sizing's icon size, and Copy Address and Site Settings read
  at 3:1 on a Vivid wash.
- Sidebar width in Settings starts at 120, the narrowest the column with
  its titles is drawn.
- ⌘T's field over a peek keeps its width when the peek is closed under it.

- Shift-Return over a peek searches in the peek, as Return goes there,
  rather than in the tab behind it; so does a suggestion clicked there.
- The field opened from the address bar goes to the bar in sight: after
  the tabs move to the top or the column to the other side it no longer
  opens where the bar was. Above the page it stays clear of the window's
  buttons on either side of it, and where that leaves too little room it
  opens under them.
- A click beside that field puts it away, a locked site with it, where
  Escape lets go of the site first.
- A blank tab's address bar, clicked, is edited in the bar, not in the
  field in the middle, with what was typed there, and a locked site shows
  in the bar too. ⌘L straight after opening a blank tab no longer leaves
  the keys with the window; they are given back only while the window
  itself holds them, never taken from a page or another field.
- ⌘T in a split's pane too narrow for the field opens it over the window,
  decided as it opens: resizing the window while typing no longer moves it
  and selects what was typed.
- ⌘T with a peek in front opens the floating field over the peek, not a
  blank tab under it. Return opens the new tab and puts the peek away, as
  choosing another tab does (unless Peek stays with its tab), Shift-Return
  too, and closing the peek while typing leaves the field and its words
  where they are. ⌘L after ⌘T there edits the peek, and the field keeps
  clear of the peek's buttons beside it.
- The window no longer redraws its content twice per step of a sidebar
  drag while the field is closed.
- A site chip in a narrow field no longer leaves the words no room: its
  name gives way first.
- The picked suggestion's second line reads on the light selection.
- The address bar's panel no longer says Secure for a page whose certificate
  was let through under Advanced, and leaves out its Settings heading when
  the site has no switch to show.
- Spoof Mode for This Site no longer takes Spoof Mode off every subdomain of
  a parent domain's rule: it opens Settings › Spoof Mode, where that rule is.
- Settings' find field shows Spoof Mode's switches as they stand, not as
  Always on.
- ⌘T in a window left empty is the floating field; Escape leaves the window
  empty rather than with a blank tab.
- In a narrow column the address keeps its room (Copy Address steps aside;
  ⇧⌘C still copies), and Sidebar sizing keeps the window's buttons inside the
  top bar, off back, forward and reload.
- Typing works on pages Spoof Mode is on for. Text selection hid the caret of
  the box being typed in too, so editors such as ChatGPT's put each letter at
  the start and Backspace deleted nothing. A page now sees the caret where you
  type; text selected elsewhere on the page stays hidden from it
  (`Tests/savannah/spoof_editing.py`).
- Failed loads show a full-page error with retry and Back. Eligible insecure connections offer a certificate-specific exception or a one-time HTTP retry under Advanced.
- The folded sidebar keeps its Liquid Glass surface when it hovers over a page, follows the window's corner radius, and shades the page beneath the glass with a fade past its inner edge.
- The address bar opens short hosts with a port and IP addresses directly over HTTP. A bare short name such as `lab-02` still searches.
- YouTube's unread count stays out of the tab bar and sidebar. Instagram uses a compact badge beside its title.
- The window buttons keep their native shape and shading in gray until the pointer reaches them.
- Closing the last regular tab selects a pinned tab if one is available, or leaves the window empty when there are no tabs left. Putting away the last open pin leaves the pins available in the sidebar.
