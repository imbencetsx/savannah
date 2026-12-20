# ardia-tab-check

What Ardia's own code gives for the lit tab, for savannah's
`TabGlowTests.testEveryColourAsArdiasOwnCode` to match byte for byte.

It builds against Ardia's `ardia-theme` crate (serde only), checked out at
the commit the port follows (main at 5d824be, 0.3.0), into `ardia/`
(ignored):

```
git clone https://github.com/ardia-browser/ardia.git ardia && git -C ardia checkout 5d824be
cargo run --release > ardia-tabs.json
```

For each look it runs `Theme::custom` (or `Theme::preset` for a space with
no colour) as Ardia's state does with its settings as they come (spaces
follow the app's appearance, text adapts to the colour), then
`sidebar_ink`, and writes: dark, darkened, the sidebar's ink white, the
sidebar at both ends, the lit tab's fill, its title, the hover, the
hairline's top and bottom, the glow's colour and radius.

A newer Ardia: check out its tag, run it again, and the test says what
changed.
