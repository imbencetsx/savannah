"""The made-up sites in Settings' pictures, served to a test run through a
proxy of the script's own, so their addresses read as addresses. Every word,
name and drawing is savannah's own."""
import base64
import io
import socket
import ssl
import subprocess
import threading

import art

BASE = """<!doctype html><html lang=en><meta charset=utf-8><title>%(title)s</title>
<link rel=icon type=image/png sizes=128x128 href="data:image/png;base64,%(icon)s"><meta name=viewport content="width=device-width">
<style>
:root{color-scheme:light dark;--ground:%(ground)s;--ink:#1d1b19;--soft:#1d1b1999;--line:#1d1b1918;--card:#fff;--accent:%(accent)s}
@media(prefers-color-scheme:dark){:root{--ground:%(dark)s;--ink:#f3efe9;--soft:#f3efe999;--line:#f3efe91c;--card:#ffffff0d}}
*{box-sizing:border-box;margin:0}html{scrollbar-width:none}
body{background:var(--ground);color:var(--ink);font:15px/1.6 -apple-system,system-ui;-webkit-font-smoothing:antialiased}
.serif{font-family:ui-serif,"New York",Georgia,serif}a{color:inherit;text-decoration:none}
nav{display:flex;align-items:center;gap:26px;padding:18px 36px;font-size:13px;color:var(--soft)}
nav b{color:var(--ink);font-size:17px;margin-right:auto;letter-spacing:-.01em}
nav a,nav b{white-space:nowrap}@media(max-width:560px){nav a:not(.go){display:none}}
.go{background:var(--accent);color:#fff;border-radius:99px;padding:6px 15px;font-weight:600}
img{display:block;width:100%%;object-fit:cover}
%(css)s</style><body>%(body)s"""


def nav(name, *links, go=None):
    return f"<nav><b>{name}</b>" + "".join(f"<a>{x}</a>" for x in links) + (f"<a class=go>{go}</a>" if go else "") + "</nav>"


JOURNAL = """main{padding:0 36px}.hero{position:relative;border-radius:20px;overflow:hidden}.hero img{height:372px}
.hero div{position:absolute;inset:auto 0 0 0;padding:70px 34px 28px;color:#fff;background:linear-gradient(#0000,#0009)}
h1{font-size:50px;line-height:1.05;letter-spacing:-.02em;font-weight:600;max-width:12em}.hero p{opacity:.88;margin-top:8px}
.cols{display:grid;grid-template-columns:1.7fr 1fr;gap:44px;padding:32px 4px}.cols p{font-size:17px;line-height:1.68}
.cols p:first-letter{font-size:56px;float:left;line-height:.9;padding:6px 10px 0 0;color:var(--accent)}
aside{font-size:13px;color:var(--soft)}aside h4{color:var(--ink);font-size:13px;margin-bottom:8px}aside li{list-style:none;padding:9px 0;border-top:1px solid var(--line);display:flex;justify-content:space-between}aside ul{padding:0}"""

GRID = """main{padding:6px 36px}h1{font-size:38px;letter-spacing:-.025em;line-height:1.12;font-weight:700}main>p{color:var(--soft);margin:8px 0 24px;font-size:16px}
.grid{display:grid;grid-template-columns:repeat(3,1fr);gap:20px}.grid img{height:158px;border-radius:14px}.grid h3{font-size:15px;margin-top:11px;letter-spacing:-.01em}.grid small{color:var(--soft);font-size:13px}"""

BOARD = """main{padding:4px 30px}h1{font-size:27px;letter-spacing:-.02em;padding:0 6px 18px}.board{display:grid;grid-template-columns:repeat(3,1fr);gap:16px}
.board section{background:var(--line);border-radius:16px;padding:12px}.board h4{font-size:13px;padding:3px 6px 10px;display:flex;justify-content:space-between}.board h4 i{font-style:normal;color:var(--soft)}
.card{background:var(--card);border-radius:11px;padding:12px 13px;margin-bottom:9px;font-size:13.5px;line-height:1.4;box-shadow:0 1px 2px #0001}.card em{display:inline-block;font-style:normal;font-size:11px;font-weight:600;border-radius:6px;padding:1px 7px;margin-bottom:7px;color:var(--t);background:color-mix(in srgb,var(--t) 16%,transparent)}.card img{height:96px;border-radius:8px;margin-bottom:10px}"""

PLAYER = """main{padding:4px 36px;display:grid;grid-template-columns:300px 1fr;gap:38px}.cover{height:300px;border-radius:18px;box-shadow:0 18px 44px #0004}h1{font-size:34px;letter-spacing:-.02em;line-height:1.1;margin-top:22px}main p{color:var(--soft)}
ol{padding:0}li{list-style:none;display:grid;grid-template-columns:30px 1fr auto;padding:12px 10px;border-radius:10px;font-size:14.5px}li span{color:var(--soft)}li.on{background:color-mix(in srgb,var(--accent) 16%,transparent);color:var(--accent);font-weight:600}
.bar{height:5px;border-radius:9px;background:var(--line);margin:20px 0 6px}.bar:before{content:"";display:block;width:38%;height:100%;border-radius:9px;background:var(--accent)}"""


def journal(name, title, sub, first, facts, picture, links=("Journal", "Places", "Letters")):
    rows = "".join(f"<li>{a}<span>{b}</span></li>" for a, b in facts)
    return JOURNAL, nav(name, *links, go="Subscribe") + f"""<main><div class=hero><img src="/{picture}.png"><div><h1 class=serif>{title}</h1><p>{sub}</p></div></div>
<div class=cols><p class=serif>{first}</p><aside><h4>At a glance</h4><ul>{rows}</ul></aside></div></main>"""


def grid(name, title, sub, cards, links=("New", "Saved", "About")):
    return GRID, nav(name, *links, go="Sign up") + f"<main><h1>{title}</h1><p>{sub}</p><div class=grid>" + "".join(
        f'<div><img src="/{p}.png"><h3>{t}</h3><small>{s}</small></div>' for p, t, s in cards) + "</div></main>"


def board():
    def card(tag, colour, words, picture=None):
        return (f'<div class=card style="--t:{colour}">' + (f'<img src="/{picture}.png">' if picture else "") + f"<em>{tag}</em><br>{words}</div>")
    columns = [("To do", [card("Copy", "#c2571a", "Write the opening page for the spring issue"), card("Print", "#7a4fd0", "Ask the printer about uncoated paper"), card("Web", "#1c7fc2", "Shorter names for the archive’s sections")]),
               ("Doing", [card("Cover", "#c23a6b", "Second pass at the cover, warmer sky", "rose"), card("Copy", "#c2571a", "Cut the interview to 900 words")]),
               ("Done", [card("Web", "#1c7fc2", "Reading view on small screens"), card("Print", "#7a4fd0", "Proofs back from the binder"), card("Cover", "#c23a6b", "Pick the typeface")])]
    return BOARD, nav("Paperweight", "Boards", "Calendar", "Files", go="Share") + "<main><h1>Spring issue</h1><div class=board>" + "".join(
        f"<section><h4>{n}<i>{len(c)}</i></h4>{''.join(c)}</section>" for n, c in columns) + "</div></main>"


def player():
    songs = [("Tidewater", "4:12"), ("Salt on the Window", "3:48"), ("Harbour Lights, Late", "5:20"), ("Nine Knots", "3:05"), ("A Map of the Fog", "4:41"), ("Low Tide", "6:02"), ("Gulls", "2:37"), ("Slack Water", "4:55")]
    rows = "".join(f'<li class={"on" if n == 2 else "x"}><span>{n + 1}</span>{t}<span>{s}</span></li>' for n, (t, s) in enumerate(songs))
    return PLAYER, nav("Lowtide", "Listen", "Albums", "Radio") + f'<main><div><img class=cover src="/night.png"><h1>Slack Water</h1><p>The Harbour Quartet · 2026</p><div class=bar></div><p>2:01 · Harbour Lights, Late</p></div><ol>{rows}</ol></main>'


SIGNIN = """main{display:grid;grid-template-columns:1.25fr 1fr;gap:56px;padding:4px 36px;align-items:center}main img{height:470px;border-radius:22px}
form{max-width:320px}h1{font-size:34px;letter-spacing:-.02em;line-height:1.12}form p{color:var(--soft);margin:8px 0 22px}label{display:block;font-size:13px;font-weight:600;margin:14px 0 6px}
input{width:100%%;font:15px -apple-system;padding:11px 13px;border-radius:11px;border:1px solid var(--line);background:var(--card);color:var(--ink)}form a{display:block;text-align:center;background:var(--accent);color:#fff;font-weight:600;border-radius:11px;padding:11px;margin-top:20px}"""


def signin():
    return SIGNIN.replace("%%", "%"), nav("Orchard", "Shop", "Seasons", "Help") + """<main><img src="/rose.png"><form><h1>Welcome back</h1><p>Your basket kept its place.</p>
<label>Email</label><input value="robin@orchard.example"><label>Password</label><input type=password value="0123456789ab"><a>Sign in</a></form></main>"""


S = {
    "orchard.example": ("Orchard", "Sign in · Orchard", "#b03a63", "O", "#fcf5f6", "#1d1418", signin()),
    "slowroads.example": ("Slow Roads", "Four days along the ridge", "#c2571a", "S", "#fbf6ef", "#1c1815",
        journal("Slow Roads", "Four days along the ridge", "On foot from the last village to the first light · 12 min",
                "The path leaves the village behind the bakery and climbs before you have finished your bread. By the first saddle the valley is a bowl of mist, and every ridge after it is a shade paler than the one before.",
                [("Distance", "64 km"), ("Highest point", "2,180 m"), ("Best in", "September")], "dawn")),
    "supper.example": ("Supper Club", "What to cook this week", "#2f7d4f", "C", "#f7f8f1", "#151a16",
        grid("Supper Club", "What to cook this week", "Six quiet dinners, none over forty minutes.",
             [("dune", "Saffron rice, burnt lemon", "35 minutes"), ("forest", "Green soup, everything in it", "25 minutes"), ("rose", "Beetroot, walnut, soft cheese", "20 minutes"),
              ("lagoon", "Mussels in cider", "30 minutes"), ("dawn", "Roast peaches", "40 minutes"), ("night", "Black bean noodles", "15 minutes")])),
    "paperweight.example": ("Paperweight", "Spring issue · Paperweight", "#5b5bd6", "P", "#f6f6fa", "#17171d", board()),
    "lowtide.example": ("Lowtide", "Slack Water · Lowtide", "#1c7f8f", "L", "#f1f7f7", "#10191b", player()),
    "farther.example": ("Farther", "Cabins you can reach by train", "#1c7fc2", "F", "#f4f8fb", "#12181d",
        grid("Farther", "Cabins you can reach by train", "No car, one bag, back by Sunday night.",
             [("forest", "The Gatekeeper’s House", "Two nights from €140"), ("lagoon", "Boathouse No. 4", "Two nights from €165"), ("dawn", "Upper Meadow", "Two nights from €120"),
              ("night", "The Observatory", "Two nights from €210"), ("dune", "Red Barn", "Two nights from €98"), ("rose", "Orchard Loft", "Two nights from €132")])),
    "cabins.example": ("Cabins", "Trains to the coast, Friday night", "#b0472f", "K", "#fbf5f2", "#1b1513",
        grid("Trains", "Trains to the coast", "Friday night, back on Sunday.", [("rose", "The 18:40", "Change at Hollow Bridge"), ("lagoon", "The 19:15", "Direct"), ("dune", "The 21:02", "Sleeper")])),
    "nightsky.example": ("Night Sky", "Tonight above you", "#6a5bd0", "N", "#f5f4fb", "#0f1020",
        journal("Night Sky", "Tonight, the moon sits beside Saturn", "Clear until two · look south-east after ten",
                "You won’t need anything but your eyes and a few minutes away from the lamps. Find the moon first; the steady yellow point to its left, the one that doesn’t twinkle, is a planet.",
                [("Moonrise", "21:14"), ("Clouds", "8 %"), ("Seeing", "Good")], "night", ("Tonight", "Calendar", "Guides"))),
    "fernhill.example": ("Fernhill", "A garden in the shade", "#2c6e57", "G", "#f4f7f2", "#121a16",
        journal("Fernhill", "A garden for the shady side", "What grows where the sun gives up · 8 min",
                "Every garden has a corner that gets two hours of light and all of the damp. Stop fighting it. Ferns, moss and one pale flowering thing will do more there than a lawn ever will.",
                [("Light", "2 hours"), ("Water", "Little"), ("Start in", "October")], "forest", ("Garden", "Seeds", "Letters"))),
}


def page(host):
    name, title, accent, _, ground, dark, (css, body) = S[host]
    if host == "nightsky.example":  # night whatever the look: a page that stands off the column
        css += ":root{--ground:#191c44;--ink:#f1efff;--soft:#f1efffa0;--line:#f1efff20}"
    return (BASE % dict(title=title, ground=ground, dark=dark, accent=accent, css=css, body=body,
                        icon=base64.b64encode(FILES[host]).decode())).encode()


FILES = {}


def draw():
    """Every picture and icon, once."""
    for name in art.SCENES:
        out = io.BytesIO(); art.scene(name, 1520, 760).save(out, "PNG"); FILES[f"/{name}.png"] = out.getvalue()
    for host, (_, _, accent, letter, *_) in S.items():
        out = io.BytesIO(); art.icon(accent, letter).save(out, "PNG"); FILES[host] = out.getvalue()


def serve(work):
    """An HTTP proxy holding only these sites, over TLS with a certificate
    made for the run (trusted by nothing: the test run goes past the app's
    own warning, as a person would). Anything else asked of it is refused,
    so a picture never waits on, or shows, the real web."""
    key, cert = work / "key.pem", work / "cert.pem"
    names = ",".join(f"DNS:{host}" for host in S)
    subprocess.run(["openssl", "req", "-x509", "-newkey", "rsa:2048", "-nodes", "-days", "2", "-subj", "/CN=showcases.example",
                    "-addext", f"subjectAltName={names}", "-keyout", str(key), "-out", str(cert)], check=True, capture_output=True)
    secure = ssl.SSLContext(ssl.PROTOCOL_TLS_SERVER)
    secure.load_cert_chain(cert, key)
    server = socket.create_server(("127.0.0.1", 0))

    def talk(connection):
        try:
            words = connection.recv(65536).decode("latin-1").split()
            host, _, port = words[1].partition(":") if len(words) > 1 else ("", "", "")
            if words[:1] != ["CONNECT"] or host not in S or port != "443":
                connection.sendall(b"HTTP/1.1 502 No\r\nContent-Length: 0\r\n\r\n"); return
            connection.sendall(b"HTTP/1.1 200 OK\r\n\r\n")
            with secure.wrap_socket(connection, server_side=True) as line, line.makefile("rb") as lines:
                while len(first := lines.readline().decode("latin-1").split()) > 1:
                    while lines.readline().strip(): pass
                    path = first[1]
                    body = page(host) if path == "/" else FILES[host] if path in ("/icon.png", "/favicon.ico") else FILES.get(path)
                    kind = "text/html; charset=utf-8" if path == "/" else "image/png"
                    line.sendall(f"HTTP/1.1 {'200 OK' if body else '404 No'}\r\nContent-Type: {kind}\r\nContent-Length: {len(body or b'')}\r\n\r\n".encode() + (body or b""))
        except OSError:
            pass  # hung up on: the certificate's first refusal, or a page left
        finally:
            connection.close()

    def take():
        while True:
            connection, _ = server.accept()
            threading.Thread(target=talk, args=(connection,), daemon=True).start()
    threading.Thread(target=take, daemon=True).start()
    return server.getsockname()[1]
