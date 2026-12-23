# Patches

savannah is **Search with patches on top**. Search
([driceroland/Search](https://github.com/driceroland/Search), the `upstream`
remote) is the browser; savannah is the set of changes laid over it. Every
new Search is merged in, so the patches are kept small, kept apart from
Search's own code, and marked where they have to touch it.

## The rule for conflicts

When a merge brings in something from Search that savannah also does, **Search's
code wins only where it does the same thing as savannah's, and does it
better.** Then savannah's patch goes, and the change says so in
CHANGELOG-savannah.md. Where Search's does less, or something different, savannah's
stays, and the overlap is noted in the table below so the next merge looks at
it again.

Merged so far under that rule:

- **Liquid Glass on pinned squares** (Search 1.0.25): Search's
  `LiquidTab.glassOnPin` and its Settings switch, Glass on pinned squares
  (`tabs.liquid.pins`), replaced savannah's own pin glass.
- **The narrow column** (Search 1.0.25): Search's back, forward and reload
  going down under the lights below 176 points is the base; Sidebar sizing
  only sizes it (`SideBar.savannahHelmBelow` and the rest in
  SidebarSizing.swift).

Overlaps kept on savannah's side at Search 1.0.26, to look at again:

- **⌃Tab switcher's glass** (Search's #2092 `PanelGround`): savannah's
  `SwitcherPane` stays, always Liquid Glass and roomier; Search's follows
  Settings › Glass. Same look with savannah's default glass on.
- **⌘L in the floating field** (Search's #2231 `address.floatingOnCommand`):
  savannah's Zen-style floating address (`FloatingAddress`) still decides
  where a click and ⌘L edit; Search's switch, when on, also sends ⌘L to
  the floating field. `Browser.edit(inAddressLine:)` keeps Search's
  signature.
- **The field over a pane** (Search's #2120 rounded cover, #2254 inset):
  carried over to `OasisOmnibox` (`corner`, `squareTop`); the inset is
  nought while the field is anchored over the bar.
- **`Browser.closeGoing`** is no longer private: Close Duplicate Tabs
  closes through it, as Close Tabs Below does.
- **The field's clearance** (#2254): `App.windowFieldInset` asks
  `OasisOmnibox.clearsColumn`, the same rule for savannah's wider field.
- **Settings' section, erased**: `AnyView(content)` in `SettingsPanel.tabbed`;
  with savannah's narrow-tab rows, Swift 6.2 found `body`'s type defined in
  terms of itself. Try without it at the next merge.

Overlaps settled at Search 1.0.29:

- **Show only the site** (Search's #2339, #2394 `address.siteOnly`): off,
  savannah's address bar shows the site alone in ink as ever; on, it is
  Search's line, the site leaning to the window's middle with its own copy
  link (savannah's copy button steps aside). A click still opens
  savannah's floating field; Search's `address.floatingOnClick` has no
  say there. A split page's own line (`AddressLine.tab`) isn't one of
  FloatingAddress's bars.
- **The full-screen zoom**: Search dropped its own animation into and out
  of full screen, and savannah's Reduce Motion line went with it.
- **The corner speaker** (Search's hover and press states, a size per
  mark): savannah's Essentials badge rides on Search's `CornerSpeakerStyle`
  (`badge`), and the icons column draws only savannah's speaker, after
  MiddleClick.
- **Certificates asked once** (Search's #2054 `TrustAnswers`): a page
  shown as savannah's error page answers the question for every
  connection waiting on it.
- **Find's centring** (Search's `centers`): Search's centre where it asks;
  otherwise savannah's match in the middle of the screen, as before.
- **`Browser.closeGoing`**: Search no longer remembers a group closed
  whole there; still not private, for Close Duplicate Tabs.
- **Doors spread in full screen** (Search's #2335): savannah's doors
  shrink to 18, so the sidebar button still fits at 120 and 135 and the
  doors stay together there; `NarrowColumnTests` asks the fit rule rather
  than Search's widths.

## Where savannah's code goes

| What | Where |
| --- | --- |
| Anything Search doesn't have | `Sources/Search/Savannah/` |
| Its unit tests | `Tests/SearchTests/Savannah/` |
| Its probes (Python, against a built app) | `Tests/savannah/` |
| Its notes | `README.md`, `SAVANNAH.md`, `CHANGELOG-savannah.md`, this file |
| Search's README | not kept here: `README.md` is savannah's, in one marked block; at a merge, keep savannah's and read Search's diff for anything the README should say |
| Its icon | `Icon/AppIcon.icon`, `Icon/AppIcon.icns` |

Search's own files (everything else) keep Search's code and comments. Where
savannah has to change one, it hooks in as briefly as it can and marks the
hook:

- `// [savannah]` at the end of a line savannah wrote or changed, with a few
  words on why where it isn't obvious (`# [savannah]` in shell and Python,
  `<!-- [savannah] -->` in XML and Markdown).
- `// [savannah] begin: what` … `// [savannah] end` around a block.
- Where savannah takes Search's line out, a marker comment stays in its
  place saying what Search had (`// [savannah] Search: if activeID == nil { newTab() }`).
- Search's comments stay as Search wrote them. A comment that no longer
  holds for savannah gets a `[savannah]` line after it, not a rewrite.

`./savannah.sh untagged` lists every line changed in Search's files with no
mark of its own or block around it (a mark on the line before doesn't
cover the next), files not yet added to git included; it should say "every change to Search is marked
[savannah]" before anything is committed. `./savannah.sh footprint` shows how
much of Search savannah changes, file by file.

### Ways to hook in, smallest first

1. **An extension in a Savannah file.** A computed property or method on
   Search's type (`extension Tab` in ConnectionWarnings.swift, `extension
   Preferences` in SidebarSizing.swift, `extension PageView` in
   SpoofPageLock.swift). Stored properties and overrides can't go in an
   extension: they stay in the class, in a marked block.
2. **A hook that answers nil for "Search's answer".** Search's function asks
   savannah first, in one line, and goes on as Search wrote it when savannah
   has nothing to say: `SavannahSettings.applies`, `needs`, `apply`;
   `SavannahBench.handles`.
3. **A static that reads savannah's setting.** `SideBar.gap` and
   `SideBar.pinGap` became computed statics reading Sidebar sizing, so the
   forty-odd lines of Search's that use them are untouched.
4. **Words keyed to Search's text.** `SavannahSettings.named` puts savannah's
   name where Search's words mean the app, and `patched` changes the few rows
   savannah says differently, matched on Search's own text: when Search
   rewrites a line, savannah's change falls away instead of conflicting.
5. **A view of savannah's own beside Search's.** Where savannah replaced a
   whole view, Search's stays as Search has it, and savannah's is a separate
   type the call sites switch to with a marked line:

   | Search's | savannah's | What to check at a merge |
   | --- | --- | --- |
   | `Omnibox` | `OasisOmnibox` (OasisOmnibox.swift) | Search's fixes to `Omnibox` don't reach `OasisOmnibox`: read Omnibox.swift's diff and carry over what applies |
   | `Trouble` (Stage.swift) | `ConnectionErrorPage` | the same, for the error page |
   | `RestingLights` (Stage.swift) | `GreyLights` | the same, for the window's buttons while the app is behind; savannah's grey them at rest only with Grey traffic lights on (off by default) |
   | `SiteCard`'s popover | `SiteHub` in `SiteHubPanel` | `SiteCardPanel` hands over to `SiteHubPanel` from marked lines |

6. **Marked lines in place.** For behaviour inside Search's own functions
   (closing the last tab, the connection warnings in Browser's navigation
   delegate, the switcher's glass), there is no way round it: the lines are
   changed where they are, each marked.

## The patches

| Patch | Savannah's files | Hooks in Search's files | Overlap with Search |
| --- | --- | --- | --- |
| Browser CLI and MCP | CLI/ (build-core.sh fetches Ardia's CLI at one pinned revision, patch-core.py and socket.ts are every change to it; developer.py runs it, agent.py is the WebKit side), SavannahDeveloper.swift (DevTools, tab by tab, never Chromium's own target list or `Browser` domain; downloads), SavannahControl.swift (`SavannahGrant`, tabs, groups, events, `SavannahLook`), AgentDialog.swift, AgentTools.swift, Tests/savannah/agent_cli.py and agent_developer.py | build.sh bundles the clients and engine, AgentControl.swift (`developer` in hello, the `devtools` and `control` verbs, Stop revoking the grant), AgentBanner.swift (what the question says for a developer connection), Settings.swift and SettingsIndex.swift (install and copy), PageHands.swift and PageOutline.swift (no option text in select labels) | Search's search-mcp tools and their permissions stay as they are; only a connection that says `developer` has the new verbs. Raising Ardia's revision: change it in build-core.sh, and patch-core.py stops the build where its text has moved |
| Homepage | site/ (index.html, style.css, src/: the Rust that draws the window and its glass; make.py: the release in it; letters.swift: its headings, by WelcomeSerif.swift's numbers, which make.py reads: keep `inflate` and `looser` named so) | none | Search's homepage is its makers' own |
| Optional Chromium engine | ChromiumEngine.swift, SavannahSettings, SavannahBench, scripts/savannah-chromium.sh and scripts/savannah-cef.json | App startup and View menu, Settings › General, Tab navigation and lifecycle, Stage, PaneStage, Little, Browser, Inspector, Sleep, Proxy, Package.swift and build.sh | WebKit stays the default. Keep the app and helper API revisions compatible and sign nested helpers before the outer bundle. |
| Chromium's codecs, and what it can't play going to WebKit | scripts/savannah-cef.json (savannah-cef's archives by URL and SHA-1), scripts/savannah-chromium.sh (fetches them), ChromiumEngine.swift (`SavannahEngine.needsWebKit`, `mediaScript`, the media bridge), Spoof.swift (`sitesChanged` moves a Chromium tab) | none of Search's | CEF's CDN builds leave out H.264 and AAC; savannah-cef builds the same CEF with them. A site still failing, or with Spoof Mode on, is WebKit's |
| Chromium's sign-ins and Search button | EngineCookies.swift (verified copies, per-store salted fingerprints and sign-out, both ways, polled; `persistsSessionCookies`; host cookies set without a domain, invalid host-prefixed domain cookies repaired once), ChromiumEngine.swift (the selection bridge, a closing page's view parked in a hidden window until Chromium has closed it), SelectionSearch.swift (`received(_:over:search:)`, the script's bridge relay, no button beside the page's own selection popup), SavannahBench (`engine` dblclick, js, cookies, webkitcookies, pages) | Tab (before requests), App (quit), SessionCookies (restore), Browser (clear sites) | Search has no Chromium; savannah keeps WebKit's and Chromium's cookies alike |
| Extensions in Chromium tabs | ChromiumExtensions.swift (copies from the store's packages, the helper's host page, the button), ChromiumExtensionScripts.swift (the helper extension and the shim in each copy), ChromiumExtensionPopup.swift (a popup or side panel over the tab), ChromiumEngine.swift (given at start, each profile seen), SavannahBench (`engine` extensions, extpage, extpopup, exthost) | Extensions (`save` tells Chromium the list changed; `press` over a Chromium tab goes to Chromium's copy), Package.swift (CefChromium) | Search's extensions are WebKit's only; savannah's copies leave WebKit's untouched |
| Chromium's canvas in a dark window, and quitting cleanly | ChromiumCanvas.swift (the canvas colour, a page held dark till its ground is dark or it has loaded, and white for a page with no background), ChromiumVeil.swift (a dark cover over a new page's view till it paints), ChromiumEngine.swift (sets it), EngineCookies.swift (no sync once `Browsers.quitting`) | none of Search's | Chromium's canvas is white by default; WebKit's ground in a dark window is dark grey |
| Camera, microphone and screen in Chromium tabs, several downloads from a page | ChromiumCapture.swift (several downloads allowed outright, as WebKit does; a request mapped to Search's cards and CaptureChoices, held for a tab behind, taken back with its page), ChromiumEngine.swift (`decidePermissionFor`, a test run's fake devices unless `savannah.probe.realDevices`) | Browser (`showCaptureCard`, `showScreenCard`, `cancelScreenCard` beside `askedForCapture`; `CaptureAsk.wholeScreen`), PageQuestions (ScreenQuestion offers only Share Your Screen for it) | CefSwift refuses every permission by default; Chromium's own prompt never shows. Chromium given the screen shares the whole of it, with no picker and no way to name a window. Anything else (location, notifications…) is still refused; an agent tab downloads nothing |
| Name and icon | Brand.swift (`BrowserBrand`), `Icon/` | Window and menu titles, About, Settings words (`SavannahSettings.named`), build.sh's `BRAND` and the Info.plist | Search's `Logomark` and `Icon/icon.swift` are left unused |
| A space's colour as picked | SpaceColourPicker.swift (a colour wheel and a shade; a hand-picked palette), ExactColour.swift (the colours untouched; ink by their lightness; in full screen on glass, as much as Transparency says) | Glass (a colour untoned over the glass, as much as Transparency says, no backing under it), SpaceGradient (GradientWash and the picker's preview untoned and whole), Spaces (the plain wash untoned and whole, at `washAmount`), App (sets `washAmount`), Fold (the sidebar's ink by the colour) | Search tones a colour by strength and holds it to a band; savannah draws it as picked, and Subtle/Rich/Vivid/Bold no longer change it |
| Back, forward and reload together at the column's far end (Clean look) | SidebarSizing.swift (`helmGap`: no gap between the three with Clean look) | TabBar (Helm and its stack take a `gap`, Search's 4 otherwise), Side (passes it) | Search spaces the three 4 apart; packed, the room they leave falls between them and the sidebar button |
| Smoky glass | ArdiaGlass.swift (Ardia's material, base and colour layer, by its numbers; Settings' choice); SpaceGlass.swift (`intensity`, `passThrough`, `ardia`: each space's own choice); SpaceColourPicker.swift (`GlassStyleToggle`; Intensity and Pass-through blur in place of Transparency and Glass tuning) | Glass.swift: GlassGround's `ardia` ground, for its space; BehindWindow and GlassPanes take a material and appearance (`dress`); SavannahSettings and its controls (Smoky glass, under Glass) | Search's glass is the under-window material or Liquid Glass with a tint; Ardia's is its own material with a base and a gradient layer |
| Space around the page | CardGap.swift | Design.swift: `Metrics.cardGap` and `cardRadius` computed from it; SavannahSettings and its controls (Space around the page) | Search's card sits a fixed 8 points in |
| A new stage cut to the card | CardRemind.swift | Design.swift: CardClip's Rider keeps its cut per window and finds the stage again once it is taken out; PaneStage.swift: `viewDidMoveToWindow` asks for the window's cut | Search cuts the stage it found once, as the card changes; a stage built under an unchanged card kept square corners |
| Glowing tab highlight | TabGlow.swift (Ardia's fill, hairline, glow, hover and glide, by its numbers; the setting); TabGlowColour.swift (a port of Ardia 0.3.0's theme: the lit tab's every colour, one ink in light mode as in dark, the sidebar's ink and whether the space shows dark, held to Ardia's own code by Tests/savannah/ardia-tab-check) | Side.swift: SideRow's `ground` says where the lit row is (TabGlow.Spot) and its hover and title's ink; the rows' room draws the one gliding light (`tabGlowLight`); App.swift: the space behind the rows and the app's appearance (`tabGlowBehind`); Fold.swift: the sidebar's ink as Ardia's (ExactInk `ardia`); Glass.swift: Ardia's glass dark or light, and taken down, as Ardia shows the space; TabHoverCard: frosted, not Liquid Glass; SavannahSettings and its controls | Search lights the tab in front with a grey wash or a pane of Liquid Glass |
| The sidebar's ink with the desktop through the glass | DesktopBehind.swift (the desktop picture's mean grey from a thumbnail, never from a folder macOS guards; how much shows through by Transparency); TabGlowColour.swift (`Surface.glass` carries it, `grey` takes it) | Player.swift: PlayerRow and its buttons in the sidebar's quiet ink (`sidebarQuiet`) | Search's wash is held to a band its ink always reads on; savannah's exact colours on clear glass aren't |
| Pin folders as Ardia's | ArdiaFolder.swift (the folder's palette, drawing and opening, the heading, chevron, box and Unload, by Ardia's numbers; `pressPinFolder`, `pinShowing`); TabGlowColour.swift (`Lit.accent`, `folder`) | PinFolderViews.swift: the heading as Ardia's with the glowing highlight (`ardia`), a press through `pressPinFolder`; Side.swift: the pinned rows' boxes (`ArdiaFolder.Lighting`), pins set in by Ardia's indent; BrowserPinFolders.swift: the shown pin is `pinShowing`, the kept ones `foldShown` (PinTree.lines and pinRowLines take `kept`), and folding or opening lets them go (`pinFolderToggled`); Browser.swift: `foldKept`, a tab come to the front kept (`keepInFold`); Fold.swift, TabGroups.swift, TabHoverCard.swift: headings and the card in the sidebar's ink (`sidebarQuiet`) | Search draws a folder with SF Symbols, a chevron before it and a grey wash on hover |
| Updates from savannah's GitHub releases | SavannahUpdates.swift (the signed manifest, the disk image, its checks); scripts/savannah-sign.swift; savannah.sh `release-key`, `release` | Updater.swift: `enabled` with `SavannahUpdates.on`, `fetch` and `Swap.install`/`disk` hand over to it, the lines say `appName`, `Release.dmgSize`, `swap` one exchange (`RENAME_SWAP`) in place of two renames, for Search's releases too; build.sh: `SavannahUpdates` and, for a disk image, `SavannahReleaseBuild` in Info.plist, `SAVANNAH_BUILD`; Bench.swift: `update` says `refused` | Search's updater reads Office Commun's feed and takes only builds with its Developer ID |
| Quicker switches and closes | QuickRows.swift (`Motion.reflow`, `SpaceWarm`, `warmSpace`, `SpaceSwipe.landClicked`) | Side.swift: the column's rows close up on `Motion.reflow`; Spaces.swift: a space button's hover warms its page (`SpaceWarm.hover`); SpaceSwipe.swift: a space a click or key brought is taken 0.15 s after its rows rest (`landSoon(after:)`) | Search's rows settle on a spring for ~0.5 s, a space's page loads from halfway through the slide, and a space is taken 0.8 s after its rows rest, or as the pointer moves |
| Settings in Ardia's manner | SettingsLook.swift (the sections' icons, the pane, the Glass and tab highlight pictures, Space around the page's and Glass tuning's pictures, a test run's `settings go`); SavannahSettings.swift (the Glass group and `placed`, the glass rows moved into it, the rows a picture picks found only); SavannahSettingsControls.swift (the pictures) | Settings.swift: the rail's rows (`SettingsPageTile`, white on the accent), the heading (bold, no icon), the pane, a group's pictures (`SettingsGroupTop`) and no empty card, `GroupBlock`'s heading, `SettingRow` with no icon tile (`textInset` 14, lines a step in), `Pictures` (accent ring, a tick, larger), `Switch` in the accent colour, Advanced's heading, unmet rows named savannah; SettingsIndex.swift: `groups` through `SavannahSettings.placed`; Bench.swift: `settings go`; SettingsIndexTests: Glass on pinned squares a row of its own | Search's Settings: ink on white, icons on every row, small capitals over each group, the glass among the window's rows |
| Glass, a page for each space | SettingsLook.swift (`GlassChoice` for a space, `GlassSpace`, `GlassForSpace`, SettingsGroupTop's `browser`); SavannahSettings.swift (the glass group on `.glass`, titled Behind the window) | Settings.swift: Page's `glass` (its title, icon and place after Appearance, its rows' controls as Appearance's), the group's pictures given the browser, Transparency's slider the space's (`GlassSpace.clear`), the panel watching GlassSpace and SpaceGlass | Search's glass rows are on Appearance and set every space at once |
| Ardia's tab groups | ArdiaGroups.swift (`on`, the heading's height, `tint` for Search's colours, `pressTabGroup`, `groupShowing`); ArdiaFolder.swift (Heading's `tint` and `close`, Unload's symbol) | TabGroups.swift: GroupHeading's `height` a row's and its `ardia` heading; Side.swift: groupBlock without the card and wash, groupRows set in by GROUP_INDENT and GROUP_INSET; Browser.swift: `visible` shows `groupShowing` and the kept (`foldShown`), and folding or opening lets them go (`tabGroupToggled`) | Search's headings, cards and washes stay with the Ardia look off |
| Settings in its own window | SettingsWindow.swift (the window, its sidebar and search, ⌘W and Escape; `SettingsWindow.on` keeps Search's tab for probes and unit tests unless SEARCH_PROBE_SETTINGS_WINDOW is set); SettingsLook.swift (`SettingsPaneGround`, `SettingsDropped`, `NativeSwitch`) | Browser.swift: `settings` opens and closes the window and is true while it's open; Settings.swift: in the window (`settingsInWindow`) no rail or section menu, no heading, the window's background, Mac switches, and its search and page kept with the sidebar's | Search's Settings is a tab; it still is for probes and unit tests |
| What's New is savannah's | SavannahNews.swift (`releases`, `notes`, the card's words; add the release to both before `./savannah.sh release`, and new words for the card; `first` is the first release, which says hello over its own picture); SavannahNewsTests | WhatsNew.swift: `current` and `latest`, the card's title and lines, the notes page's list and heading; Settings.swift: the page's heading, no Worth a look; Bench.swift: `news` draws it | Search's What's New tells of Search's releases and goes by its version number, which savannah keeps between its own. Search's lists stay, unshown, for its tests and merges |
| Settings' photographs | Showcases.swift (`Showcases.hero`, SettingsHero, ChoicePicture, LookShot, BigPictures); `Showcases/` (NAME-light.heic, NAME-dark.heic); scripts/showcases (take.py drives a test run, sites.py and art.py are the made-up sites and drawings, studio.swift takes the picture) | Settings.swift: the picture over a section's rows, the pictures of the look, the layout and the card; `Pictures` is BigPictures in Settings; build.sh copies `Showcases/` | Search draws its pictures small. Without `Showcases/` in the app the drawn ones show. Take them again when the window's look changes; needs Screen Recording and macOS 26 |
| The Mac's controls in Settings | SettingsNative.swift (`settingsNative`, NativeSegmented, NativePill, NativeSteps, NativeCard, SettingsSoftEdge) | Settings.swift: Switch, Segmented, Pill, Steps and Always, and Plate.swift's Card, turn into them inside Settings; the hairlines' inset | Everywhere else, and in a test run's Settings tab, they stay Search's |
| Feedback on GitHub | SavannahFeedback.swift (the issue's URL) | Links.swift: `writeFeedback` opens the issue first; Tests/webmail.py expects it | Search's feedback writes to its makers |
| A second savannah to try things in | SavannahCopy.swift (`name`, `folder`); SavannahUpdates.swift (`on` false in a copy); savannah.sh `copy` | Store.swift: `folder` is the copy's own, and a copy never takes the old Office Browser folder | Search has one app per Mac; a dev build shares the installed app's settings |
| No blank tabs | NoBlankTabs.swift (`on`, `kept`) | Browser.swift: `frontBlank` leaves the window empty (`showNothing`), `restoreSession` brings no blank tab back, ⌘T's empty field offers no Open Blank Tab and picks nothing until ↓; SettingsIndex.swift: Recent places' note says so. Search's probe Tests/newtab_recent.py expects Open Blank Tab and doesn't apply | Search's empty ⌘T field starts on Open Blank Tab, which leaves a tab with nothing in it |
| Not Search's lists, no iCloud | SavannahSettings.swift (`dropped`; `iCloud` false: `applies` hides the iCloud rows, `placed` names the devices group Other devices) | Welcome.swift: no Sync with iCloud choice, and leaving never turns it on; WhatsNew.swift: its switch not shown; SyncDefaultTests, WhatsNewTests expect no iCloud. Search's probes for iCloud (Tests/sync_default.py, Tests/icloud_*.py) don't apply | Search signs people up to its news and iPhone beta, and syncs through its makers' iCloud container, which savannah can't sign for |
| savannah's name | Brand.swift (`BrowserBrand.name`) | UpdateNotice, Settings, Browser, Archive, Spaces, Bookmarks, Launcher: strings saying "Search" say `BrowserBrand.name` | Search's strings name Search |
| The address bar slides with its space | SpaceAddressSlide.swift | Side.swift: the sidebar's AddressLine wears it; AddressLine.swift: `travelling`, a neighbour's bar that doesn't set or forget where Zen's field opens | Search's bar stands still and changes its words as the space lands |
| The stage's ground clear under round cards | — | PaneStage.swift: `updateLayer` leaves the ground clear as `paint()` does | Search's `updateLayer` laid the ground whatever the cards, square behind their round corners |
| Popups on the window's glass, and the field as one pane | PaneGlass.swift (the popups' glass and the picked row), ToastGlass.swift (on it), TabHoverCard.swift (shared glass and space tint for its actions), OasisOmnibox.swift (field and list one pane, Zen's way) | App (sets `popupAmount`, `popupLiquid`), Omnibox (the picked and hovered row on glass: PanePick) | Search's cards were white with a hairline; the toast's own Liquid Glass read thin and grey over a page |
| Spoof Mode | Spoof*.swift, DisplayCapture, WebViewCapture*, WindowCaptureActivity, SpoofCardRows | Tab (scripts per navigation, the page lock block), Browser (User-Agent per navigation, popups), Sleep (reasons to stay awake), Settings (its page), SiteCard (`showsSpoof`), Shortcuts, Bench | none in Search |
| Type Clipboard | ClipboardTyping.swift | Shortcuts (its command, ⌃⌘V), App (⌘9 and ⌃⌘9 in page editors) | none in Search |
| The ⌘T overlay and address field | OasisOmnibox.swift | App, SplitView, AddressLine, HomeGrid, HomeTiles, IPhoneAsk (call sites); Omnibox's `AddressField` (centred placeholder, text colour) | Search's Omnibox; see above |
| The address opened as Zen's | FloatingAddress.swift, OasisOmnibox (`anchor`), SavannahSettings, SavannahSettingsControls | Prefs (`addressFloats`), Browser (`edit`'s `inlineEdit`, `fieldOnWindow`, `take` over a peek, `launch`'s guard), App (the window's field at the bar), AddressLine (the click, where each bar is, the keys settled, the site chip inline), Omnibox (`keysToShown`), Bench (`ui inline`, `suggest`'s `inline`) | Search's ⌘L field over a page is the base; savannah opens it from the address bar too, where Search edits in place. Search's ⌘T under a peek opened a blank tab beneath it; savannah's floats the field over the peek |
| The address bar's panel | SiteHub.swift, SiteHubPanel.swift | AddressLine's button, SiteCard's panel | Search's site card stays for a click on the tab |
| Connection warnings | ConnectionWarnings.swift, ConnectionErrorPage.swift | Tab (`connection`), Browser (`decidePolicyFor`, `fail`), Dialogs (certificates), Privacy (HTTPSFirst's `allowHTTP` and `insecureFallback`) | Search's certificate exceptions (`Dialogs.excused`) are the base; savannah adds going on past a failure, and over HTTP once |
| Addresses | — | Address.swift: every IPv4 and IPv6 literal, and a short host with a port, over HTTP | Search sends only this Mac and the private ranges over HTTP; savannah's does more, so it stays |
| The window left empty | — | Browser (`showNothing`, closing the last tab, ⌘W, Return, the switcher from an empty window), App's field | Search's Leave a new tab when the last tab closes (`tabs.newAfterLast`) is the base; savannah's default is off (Defaults.swift) |
| Unload Tab | — | Sleep (`unload`, `manual`), Tab (`manuallyUnloaded`, kept in the session), TabBar's menu, the marks dimmed and greyed | Search 1.0.25's Put to Sleep does part of it; savannah's also takes a pin, marks the tab and keeps that across launches, so it stays in its place |
| Sidebar sizing | SidebarSizing.swift, SavannahSettings, SavannahSettingsControls | Prefs (stored settings), Side (`gap`, `pinGap`, `inset`, the helm), TabBar (`Helm`'s width, the inset), AddressLine, Lights (`centre` 16 in rather than 26, set by Sidebar sizing; `shift`), Design's `Metrics` | Search's Roomier tabs and the narrow column are the base |
| Arc mode | ArcMode.swift, SavannahSettings, SavannahSettingsControls | Prefs (`arcMode`), Design (`Greys.chrome`: the raised greys), Spaces (`Browser.wash`: the gradient where a space has none), App (the card's corners, its shadow through CardEdge's `lifted`, CardHead's corners), PaneStage (the stage's cards' shadow, `ArcMode.lift`), Toolbar (CardHead's `corner`), Side (the live row's edge, the pinned squares' even grid, kept squares in a wide column, the spare room at the row's end), SplitTabItem (the focused half on the Liquid Glass tab's pane, gliding with the column's rows; readable dim ink, the focused half's edge, Sidebar sizing's icon, a narrow one-line split's mark alone in the middle of its share, its cross in the mark's place) and AtRestLine (the port gives way before the host); sizes through SidebarSizing's defaults | Search's column, cards, space gradients and Liquid Glass are the base; Set Up Like Arc (Arc's habits) is Search's and stays apart |
| The card with the sidebar closed | FoldedCard.swift | App (`edgeToEdge` answers no while `FoldedCard.keeps`); Tests/fold_card.py (folded: a card, gap and corners) | Search goes edge to edge and square with the column folded away; savannah keeps the card, as Zen and Arc do. Square window corners with the column folded away is still Search's setting |
| Find on Page on glass | FindGlass.swift | Find (the pill on SwiftUI's Liquid Glass, centred); App (the bar's overlay centred, the marks' overlay); PaneStage (the bar centred, the marks' strip); PageFind (`marks`/`at` on Result, the page script's `savannahFlash` and `savannahMarks`, the match scrolled to the middle); FindStageTests (centred expectations) | Search puts the bar in the top trailing corner on white and scrolls a match only far enough to show it; savannah centres the bar on the Mac's Liquid Glass, marks every match down the edge, and centres and flashes the current one |
| Liquid Glass sidebar | SideGlass.swift (FaviconTint too) | Prefs (`sideGlass`, read and read again); App (the `sideGlass` environment, and `sideGlassTab` for the pane's favicon colour); AddressLine (the column's address bar on glass); Side (PinSquare: each square a tile of glass, the live one brightest); LiquidTab (LiquidPane: SwiftUI's glass for the tab you're on, the spring's clock from a view of its own); SavannahSettings and its controls (the switch); FollowFileTests, SavannahSettingsTests | Search lays greys under the address bar and pinned squares and a clear AppKit pane under the tab you're on; savannah, with the switch on, puts all three on SwiftUI's Liquid Glass: clear for the address bar and the pins, regular for what you're on, with a breath of white, or the favourite's own favicon colour, slightly |
| Clean look, the sidebar's side | CleanLook.swift (SidebarSide too), SavannahSettings, SavannahSettingsControls | Prefs (`cleanLook`, read and read again, put back as Arc mode is); App (the `cleanLook` environment); Side (back, forward and reload at the lights' row's far end, KeepLine dashed and shown under the pinned squares too, Clean look's New Tab row, Door's larger lighter symbols); TabBar (Helm's chevrons and its symbols' size); ColumnMenu (Move Sidebar to the Right or Left); Side's FoldDoor and `foldDoor` (as wide as back, forward and reload, Navigation icon size); AddressLine (the site in semibold, its buttons under the pointer); sizes through SidebarSizing's defaults; FollowFileTests | Search's column, its New tab position, the fold door and the keep line are the base; savannah's switch sets them the way the newest glass browsers lay out their sidebar, and puts them back |
| Icons in right-click menus | MenuIcons.swift, SavannahSettings, SavannahSettingsControls, SavannahBench (`popmenu`) | Links (started at launch) | none in Search; macOS 27 hides menu pictures unless an item asks, so each item dressed asks |
| One look, Roomy | LookShowcase.swift (`WindowLook`, the welcome's pictures); SavannahSettings.swift (the Card and Roomy switches never apply); WelcomeClean.swift (no picker) | none of Search's: the picker that headed Appearance is gone (20 Dec 2026) | none in Search |
| The serif headings: the welcome's, and the app's large ones | WelcomeSerif.swift (Instrument Serif, inflated; `SerifTitle` for a Settings section, a Plate's title and About's name), WelcomeStage (`WelcomeTitle` glyph by glyph), WelcomeClean (Make it yours.), `Fonts/` (the font and its licence), SavannahBench (`windowshot`) | Welcome (the plain title and `heading`), OptIn (its heading), Plate (its titles), Settings (a section's title in a tab), About (the name), build.sh (copies `Fonts/` into Resources), THIRD_PARTY_NOTICES.md (the font's notice) | Search's headings are the system font at 26, medium |
| The welcome, cleaner | WelcomeClean.swift, SavannahBench (`welcomepage`) | Welcome (the page on one pane of SwiftUI's glass; the first page's line; the third page, Make it yours, in place of Two ways to hold it and Coming from Arc?; the shortcuts folded under one line); Welcome and OptIn (higher contrast text over the welcome's glass); App (the page it opens at, for the bench) | Search's welcome pages are the base; Set Up Like Arc stays in Settings › Spaces & Pins |
| Glass tuning, Transparency's range, the folded column's glass | GlassTune.swift, SavannahSettings | Glass (marked blocks), Prefs, Fold | Search's Glass, Transparency and Grain are the base |
| The switcher's glass look | — | TabSwitcher (one marked region) | Search's switcher, restyled |
| Copied address toast (⇧⌘C) | — | Browser (`announcedAddress`), App (the toast) | Search's "Address copied" line, replaced |
| savannah's defaults | Defaults.swift | Prefs (`register` as it starts, after a new install is told from an old one and before any read, outside test worlds; Sidebar sizing's sizes and Glass tuning's kept even when empty, so the defaults don't come back; `newTabAfterLast`, links as tabs, pin after the last tab) | Search's defaults stay in Search's code; savannah's look, the setup its maker uses (20 Dec 2026: Ardia's look and glass on the clean look, Liquid Glass at its clearest, the first space Smoky, the column on the right at 248 with the clean look's sizes and Sidebar sizing off, the foot bare, tabs in high contrast and new ones on top, Spaces), is registered over them; nothing of one Mac's (sites, search engine, passwords, Spoof Mode) |
| A private window's dashed edge | PrivateBorder.swift | App (one overlay over the window's view) | none in Search: a private window or tab looks like any other |
| The space's colour picker | SpaceColourPicker.swift, SavannahBench (`spacecolour`) | SpaceGradient (`SpaceLookPopover.show`: savannah's picker as the popover's view, dark, above a click low in the window, shown for a run asked to be seen) | Search's SpaceLookPicker stays, unused; its look editing (`chooseLook`, `editGradient`, `setSpaceStrength`) is the base |
| The New Tab menu | CleanNewTabMenu.swift (Close Duplicate Tabs too), CleanLook, SavannahBench (`newtabmenu`) | none: Browser's `summon`, `recentlyClosed`, `reopen`, `clearTabs` and `closingTogether` are called as they are | Search's Clear is its Close All Tabs |
| The address bar's loading glow | AddressGlow.swift | AddressLine.swift: one `.overlay` on the bar | Search's loading line runs along the window's top and lets go once the document is in; the glow fills the bar until the page has loaded |
| Copying without trackers, the keys' hint, picked tabs as Markdown | Copying.swift | Browser.swift: copyAddress and copyMarkdownLink clean the address; TabBar.swift: one menu item | Search cleans only Copy Clean Link (⌥⇧⌘C); Dia cleans every copy |
| Reload Every | ReloadEvery.swift | TabBar.swift: one menu in the tab's menu | Search has no timed reload |
| Tab groups among the tabs, polished | GroupPolish.swift | Side.swift: the column plan adds the groups under the line, the line's counts, a card behind each group; TabGroups.swift: the heading's dot, folded icons and count, and its + | Search keeps groups above the line with the pins (Clear keeps both); savannah lays them among the tabs, Clear still keeping them. Off in Settings, Search's place |
| The downloads button at the foot's corner, and its card of recent files | RecentDownloads.swift; SavannahBench.swift (`recentdownloads`); Defaults.swift (`downloads.button`, `downloads.open`) | Prefs.swift: DownloadsOpening's `recent`; Browser.swift: showDownloads opens the card from the button, the tab from ⇧⌘J; Fetching.swift: FetchDoor's glyph, pressed ground, `float` and going; Side.swift: SideFoot puts the button at the end by the page and keeps the spaces centred; App.swift: the card's layer; Fold.swift: a folded column stays out under the card; SettingsIndex.swift: the setting's words | Search's button shows only while something downloads and opens a tab, its side panel or DownloadsFloat, a window of its own where glass is drawn inactive. All of them are still choices in Settings › Downloads › Open Downloads |
| The sound bars | SoundBars.swift | Side.swift: Speaker draws them while the tab plays | Search shows a still speaker |
| Popups on tinted Liquid Glass | ToastGlass.swift (`PillGlass`: the recording pill, a panel of its own, in the front window's colour) | App.swift: the bottom line and the hint; Sharing.swift: ⇧⌘C's toast; Little.swift: the small window's line; RecordingIndicator.swift: the recording pill | Search draws them on its white ground |
| Squircles, not pills | Squircle.swift (a `Capsule` of the module's own, found before SwiftUI's); OasisOmnibox.swift (the field, its send button, its list); SelectionSearch.swift | none: Search's `Capsule()` and `Capsule(style:)` draw savannah's | Search draws pills with SwiftUI's capsule; savannah draws every one as a squircle. A merge that adds a capsule gets one too; `SwiftUI.Capsule` keeps a real pill |
| Lighter dark glass | OasisOmnibox.swift (`DarkGlass`, the field's glass); SelectionSearch.swift (its button) | none | savannah's own glass, lighter than Search's dark field |
| Every popup on the toast's glass | ToastGlass.swift (PopupGlass, PopoverGlass, `popupTint`); FindGlass.swift (the find bar's) | App.swift: the window's `popupTint`, the new space card, the import card; PageQuestions, CardsUI, TabOffers, StatusLine, CaptivePortalBar, ExtensionsUI, AIAssist, AgentBanner, LinkChooserPanel, SplitView, Stage, DevMode, Spaces, SpaceSettings, Little, DownloadFlight, Plate: `.popupGlass(in:)` for the ground, hairline and shadow; Find.swift: no hairline or shadow; Design.swift: PopoverGround's macOS 26 branch | Search draws its popups white with a hairline and a shadow; savannah draws every one on tinted Liquid Glass. A merge that adds one fails `testNoPopupIsLeftOnTheWhite` until it is on the glass too |
| Popups in the field's glass, popping in | ToastGlass.swift (the field's tint, PopIn); OasisOmnibox.swift (DarkGlass.tint(with:dark:), frost; the field light in light mode) | App.swift: the copy toast and ⌘F pop on their glass, the asks spring quicker (PopIn.spring) | Search fades and slides its popups in; savannah's spring in where they stand |
| Popups replay their pop | ToastGlass.swift (PopIn's replay, PopAgain, `popAgain`); FindGlass.swift (⌘F's findFocus) | Browser.swift: `announce` counts for the window; App.swift: the toast and the line take the count | Search changes a line's words in place; savannah pops it again |
| The Search button over selected words | SelectionSearch.swift; SavannahSettings.swift and its controls (the switch) | Tab.swift: the handler claimed and released, and the page script | Search offers Search with … only in the page's menu; savannah also puts a button over the words |
| No iPhone beta asks | none | IPhoneAsk.swift: `on` is false; Welcome.swift: the last page only with it; WhatsNew.swift: the card's block only with it; IPhoneAskTests, WhatsNewTests: turn it on | Search asks for its iPhone beta in About, Help, a blank tab, the welcome and What's New; savannah has none of them |
| The welcome's stage | WelcomeStage.swift (WelcomeStyle: off unless `welcome.stage`); WelcomeClean.swift: the colour row | Welcome.swift: the backdrop, the icon, the title and the dots, and `plainGlass` | Search's welcome stands on its plain ground, which is also savannah's default; the stage is opt-in |
| Spaces as plain dots | SpaceDotsLook.swift | Spaces.swift: SpaceButtons' pointed dot, SpaceButton's dot colour, icon size and magnification, NewSpaceButton drawn as SpacePlusMark and magnified with dots | Search's dots wear each space's colour and turn into the icon when pointed at; savannah's are grey and magnify |
| Each space's own glass | SpaceGlass.swift; SpaceColourPicker.swift: its sliders | Glass.swift: GlassGround's `space:` and its Transparency and Grain from it; App.swift, Side.swift: the window's space passed in; SpaceGradient.swift: Search's picker's sliders and preview; Spaces.swift: deleteSpace forgets it | Search's Transparency and Grain are one for every space; savannah keeps one each, Settings' the default |
| Each space's own glass | SpaceGlass.swift (Transparency, Grain, Glass tuning and opacity of the sidebar controls); SpaceColourPicker.swift: its sliders; SpaceGlassTuning.swift; SideGlass.swift | Glass.swift: GlassGround's `space:` and its Transparency, Grain and tuning from it; App.swift, Side.swift: the window's space passed in; SpaceGradient.swift: Search's picker's sliders and preview; Spaces.swift: deleteSpace forgets it | Search's Transparency and Grain are one for every space; savannah keeps one each, and its own Glass tuning, Settings' the default |
| Real Liquid Glass | ToastGlass.swift (RealGlass); GroupPolish.swift (GroupCard); WelcomeClean.swift | Welcome.swift: the Sync pane and Big button on it; Side.swift: no wash behind a group on glass | Search draws its panes and buttons with fills; savannah, on macOS 26, puts them on SwiftUI's glass |
| The live pinned square's corners | — | LiquidTab (`LiveLensMark.corner`, the pane's radius), Side (`LiveMatch`'s corner, the pinned square's own) | Search's pane is 9 round for rows and squares alike |
| Settings switch to VoiceOver, Settings in a narrow tab | SettingsFit.swift | Settings (`Switch`: its toggle role, On or Off, Space flips it, named after its `SettingRow`; the tab measured at its pane's width, its sections in a menu over the pane when too narrow for the rail, Find keeping its words and the keys as the rail comes and goes, `SettingRow`'s control under its words in a very narrow tab), Plate (`Line`: its switch named, its control under its words too), ExtensionsUI (an extension's switch named) | Search's own control, made a toggle to assistive technology and the keyboard as SwiftUI's Toggle is |
| Updates off | — | Updater (`enabled`, off by the Info.plist's `SearchAllowsUpstreamUpdates`), Settings and the menu leave Updates out | savannah has no update feed of its own |
| Sidebar row visibility | — | Side (`ColumnWindow.shown`) | Search's row plan and drag geometry are the base; savannah reduces the offscreen buffer and prepares a viewport around the selected tab |
| Glass tuning's looks | GlassLooks.swift, SavannahSettings (the Looks row, the bench's `window.glass.tune.looks` and `window.glass.tuning`), SavannahSettingsControls, SpaceGlassTuning | none of Search's | Search has no Glass tuning; the looks only set savannah's knobs |
| ⌘Q twice to quit | QuitAgain.swift, SavannahSettings (its row), SavannahSettingsControls (its switch) | App (the Quit item asks `QuitAgain.allows` first), Settings (`generalControl` draws its switch) | Search quits on the first ⌘Q, or asks with Confirm before quitting; savannah's asks for a second ⌘Q unless Confirm is on |
| The glass's opening follows the page | GlassFollows.swift (`GlassFollower`, `followPage`); GlassFollowsTests | Glass.swift, GlassPanes: `follower`, `stageShown`, `pageHole`, the call at the end of `cut` | Search cuts the opening again only when the page is laid out; the sidebar changing sides moves the page at its own size, and the opening was left under the sidebar |
| Ardia's tab hover card | TabHoverCard.swift, SavannahSettings (its row), SavannahSettingsControls (its switch), SavannahBench (`hovercard`), Tests/savannah/hover_card.py | App.swift: the card overlays the page in the active window. Side.swift: SideRow's `hover` hands the pointer to the card, and the row says where it is (`TabHoverCard.Row`); Search's glance (PinPreview) is left out of rows while the card is on | Search's Preview every tab on hover shows a picture and can't be used; the card can, and stands in for it on rows. Pinned squares keep Search's glance |
| Ardia look | ArdiaLook.swift (ArdiaMotion too), GlassLooks.swift (the Ardia look), SavannahSettings (its row, `apply`), SavannahSettingsControls | Side.swift: SideRow's `ink`; AtRestLine.swift: the title's `FadingTitle` in the marked block; TabBar.swift: `Give`'s springs | Search's ellipsis, full-ink titles and quick/settle press stay with it off |
| Builds with Swift 6.3 and the macOS 26 SDK | WindowLooks.swift (the window's Liquid Glass sidebar, lit tab, hover accent, Clean look and popup glass in one modifier); TabGlowColour.swift: `Self.lit`; MenuIcons.swift, CleanNewTabMenu.swift: `showImageAlways()` | App.swift: ContentView's `body` in two (`dressed`, then the rest), and `.modifier(WindowLooks(browser, appDark:))` | Search's chain type-checks on Swift 6.4; with savannah's modifiers on it, Swift 6.3 gives up. A merge that moves the chain keeps the split near its middle |
| The glass sidebar's tint | SideGlass.swift (`tintAmount`), SavannahSettings, SavannahSettingsControls | none of Search's | none in Search |

## Merging a new Search

0. Once per clone, add Search as the `upstream` remote (a fresh clone has
   only savannah's, and the merge stops until it's there):
   `git remote add upstream https://github.com/driceroland/Search.git`
1. `./savannah.sh merge`: fetches Search, merges its main on a branch of its
   own, `merge-search-<version>`, and lists the conflicts.
2. For each conflict, find the patch above and keep it, or apply the rule:
   Search's code wins where it does the same thing, better.
3. Read Search's changes to `Omnibox`, `Trouble`, `RestingLights` and
   `SiteCard` and carry what applies over to savannah's own versions.
4. `swift build`, `swift test` (compare failures with Search's own: a test
   that fails in Search fails here too, and a few tests drive the real mouse
   and fail where nobody is at the Mac), `./savannah.sh untagged`. While
   the merge is still open (conflicts settled, not yet committed) it counts
   against the Search being merged, `MERGE_HEAD`, so Search's own incoming
   changes (its `VERSION`, say) are never taken for unmarked patches; once
   committed, against the merge base as ever.
5. CHANGELOG-savannah.md says what changed for savannah; CHANGELOG.md stays Search's.
