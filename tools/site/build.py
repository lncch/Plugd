#!/usr/bin/env python3
"""Builds the website in docs/ from tools/site/: python3 tools/site/build.py
Texts of the home page are in home.py, every other text in pages/. The cars come from Sources/Cars.swift.
The "Reported by Plugd users" table that tools/cars.py writes into docs/ is kept."""
import hashlib, math, os, re
from home import HOME, FRAME

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.join(HERE, "..", "..")
DOCS = os.path.join(ROOT, "docs")
DMG = "https://github.com/lncch/Plugd/releases/latest/download/Plugd.dmg"
REPO = "https://github.com/lncch/Plugd"
read = lambda *p: open(os.path.join(*p), encoding="utf-8").read()

# The cars, exactly as the app draws them.
SWIFT = read(ROOT, "Sources", "Cars.swift")
SHAPES = re.search(r"enum CarShape.*?case ([\w, ]+)", SWIFT, re.S)[1].split(", ")
PAINTS = dict(re.findall(r"case \.(\w+): 0x([0-9A-F]{6})", SWIFT))

def cars():
    out = {}
    for m in re.finditer(r"static let (\w+?)(?:Art)? = CarArt\((.*?)\)\n", SWIFT, re.S):
        d = dict(re.findall(r'(\w+): "([^"]*)"', m[2]))
        d["wheels"] = [float(x) for x in re.search(r"wheels: \[(.*?)\]", m[2])[1].split(",")]
        d["r"], d["sill"] = (float(re.search(k + r": ([\d.]+)", m[2])[1]) for k in ("radius", "sill"))
        out[m[1]] = d
    assert set(out) == {*SHAPES, "cover"}, f"cars in Cars.swift: {sorted(out)}"
    assert len(PAINTS) == 8, PAINTS
    return out

def draw(name, d):
    r, sill, up = d["r"], d["sill"], 150 - d["r"]
    part = lambda cls, key: f'<path class="{cls}" d="{d[key]}"/>' if d.get(key) else ""
    wheels = "".join(
        f'<g transform="translate({x:g} {up:g})"><circle class="tire" r="{r:g}"/><circle class="alloy" r="{r * .7:.1f}"/><g class="spin">'
        + "".join(f'<path class="spoke" d="M0 {-r * .16:.1f}V{-r * .58:.1f}" transform="rotate({72 * i})"/>' for i in range(5)) + "</g></g>" for x in d["wheels"])
    if name == "cover":
        return wheels + part("cloth", "body") + part("shade", "body") + part("fold", "lines") + part("shine", "shine")
    R, h = r + 6, up - sill
    half = math.sqrt(max(R * R - h * h, 0))
    arches = "".join(f'<path class="tire" d="M{x - half:.1f} {sill:g}A{R:g} {R:g} 0 {int(h < 0)} 1 {x + half:.1f} {sill:g}Z"/>' for x in d["wheels"])
    return (part("paint", "body") + part("shade", "body") + arches + part("tire", "trim") + part("glass", "glass") + part("seam", "lines")
            + f'<clipPath id="clip-{name}"><path d="{d["body"]}"/></clipPath><g clip-path="url(#clip-{name})">{part("head", "head")}{part("tail", "tail")}</g>'
            + part("shine", "shine") + part("edge", "body") + wheels)

CARS = cars()
SPRITE = ('<svg class="sprite" aria-hidden="true"><defs><linearGradient id="shade" x2="0" y2="1"><stop stop-color="#fff" stop-opacity=".14"/>'
          '<stop offset=".45" stop-color="#000" stop-opacity="0"/><stop offset="1" stop-color="#000" stop-opacity=".28"/></linearGradient></defs>'
          + "".join(f'<symbol id="car-{n}" viewBox="0 0 370 150">{draw(n, d)}</symbol>' for n, d in CARS.items()) + "</svg>")
# The middle of each headlight: the hero's light beam starts there.
HEAD_Y = {n: (lambda ys: (min(ys) + max(ys)) / 2)([float(y) for y in re.findall(r"[\d.]+ ([\d.]+)", d["head"])]) for n, d in CARS.items() if n != "cover"}

def car(name, cls="", **box):
    size = "".join(f' {k}="{v}"' for k, v in box.items())
    return f'<use{f" class={chr(34)}{cls}{chr(34)}" if cls else ""} href="#car-{name}"{size}/>'

SCENE = read(HERE, "scene.svg").replace("{{cover}}", car("cover", x=0, y=0, width=370, height=150)).replace("{{car}}", car("sedan", "mine", x=0, y=0, width=370, height=150))

def fault(kind):
    return f'''<svg class="mini" data-fault="{kind}" viewBox="0 0 420 82" aria-hidden="true">
      <path class="wire a" d="M96 42C96 74 112 72 178 72"/><path class="wire b" d="M222 72C268 72 262 62 306 62"/>
      {car("sedan", "mine", x=0, y=4, width=148, height=60)}<circle class="dot" cx="96" cy="40" r="5"/>
      <rect class="plug" x="184" y="60" width="38" height="22" rx="6"/><path class="lines" d="M177 67h7M177 72h7M177 77h7"/>
      <rect class="ink" x="320" y="8" width="76" height="52" rx="6"/><rect class="hole" x="325" y="13" width="66" height="42" rx="3"/><path class="ink" d="M306 60h104q0 7-9 7h-86q-9 0-9-7Z"/></svg>'''

def brew(t):
    cmd = "brew trust --cask lncch/tap/plugd &amp;&amp; brew install --cask lncch/tap/plugd"
    return (f'<span class="brew"><code dir="ltr">{cmd.replace("&amp;&amp; ", "&amp;&amp;<br>")}</code>'
            f'<button type="button" class="copy" data-copy="{cmd}" data-done="{t["copied"]}" hidden>{t["copy"]}</button></span>')

def header(t, lang, path, up):
    root = up + ("ar/" if lang == "ar" else "")
    home = "" if path == "index.html" else root or "./"
    tidy = path.replace("index.html", "")
    other = up + ("" if lang == "ar" else "ar/") + tidy or "./"
    ol, on = ("en", "English") if lang == "ar" else ("ar", "العربية")
    here = lambda p: ' aria-current="page"' if p == path else ""
    links = "".join(f'<a href="{home}#{i}">{n}</a>' for i, n in t["nav"]) + f'<a href="{root}guides/"{here("guides/index.html")}>{t["guides"]}</a><a href="{REPO}">GitHub</a><a href="{other}" lang="{ol}" hreflang="{ol}">{on}</a>'
    return f'''<a class="skip" href="#main">{t["skip"]}</a>
<header class="bar"><div class="wrap">
  <a class="brand" href="{home or "#"}"><img src="{up}img/mark.svg?v=0.3.0" alt="" width="31" height="17">Plugd</a>
  <nav class="links" aria-label="{t["menu"]}">{links}</nav>
  <a class="btn primary get" href="{DMG}">{t["get"]}</a>
  <details class="menu"><summary>{t["menu"]}</summary><nav aria-label="{t["menu"]}">{links}</nav></details>
</div></header>'''

LINEUP = [("van", "white"), ("mpv", "green"), ("suv", "gray"), ("pickup", "red"), ("sedan", "blue"), ("hatchback", "silver"), ("coupe", "orange")]
assert {s for s, _ in LINEUP} == set(SHAPES)

def footer(t, lang, path, up):
    root = up + ("ar/" if lang == "ar" else "")
    home = "" if path == "index.html" else root or "./"
    fill = lambda x: x.replace("{home}", home).replace("{root}", root).replace("{repo}", REPO).replace("{dmg}", DMG)
    cols = "".join(f'<div><h2>{h}</h2><ul>{"".join(f"<li><a href={chr(34)}{fill(u)}{chr(34)}>{n}</a></li>" for n, u in ls)}</ul></div>' for h, ls in t["cols"])
    row = "".join(f'<svg viewBox="0 0 370 150" style="--paint:#{PAINTS[p]}">{car(s)}</svg>' for s, p in LINEUP)
    return f'''<footer>
  <div class="lineup" aria-hidden="true"><div class="wrap">{row}</div></div>
  <div class="wrap cols">{cols}</div>
  <div class="wrap small">{"".join(f"<p>{x}</p>" for x in t["credits"])}</div>
</footer>'''

def home(t, f, tested_faq):
    img = lambda n, a: f'<img class="shot" src="{{{{up}}}}img/{f["img"]}{n}.png?v=0.5.0" width="1760" height="1224" alt="{a}" loading="lazy">'
    radio = lambda group, value, label, on: f'<label><input type="radio" name="{group}" value="{value}" autocomplete="off"{" checked" if on else ""}>{label}</label>'
    shapes = "".join(radio("shape", s, f'<svg viewBox="0 0 370 150" aria-hidden="true">{car(s)}</svg><span>{t["shapes"][s]}</span>', s == "sedan") for s in SHAPES)
    paints = "".join(radio("paint", h, f'<i style="background:#{h}"></i><span class="sr">{t["paints"][p]}</span>', p == "blue") for p, h in PAINTS.items())
    states = "".join(radio("state", k, f"<span>{v[0]}</span>", k == "none") for k, v in t["states"].items())
    caps = "".join(f'<div data-for="{k}"><h2>{v[1]}</h2><p>{v[2]}</p></div>' for k, v in t["states"].items())
    tested, faq = tested_faq.split("\n\n", 1)
    return f'''<div class="demo" data-state="none" data-covered style="--beam:{HEAD_Y["sedan"]:g}px">
  <div class="stage">
    <div class="wrap intro">
      <h1>{t["h1"]}</h1>
      <p>{t["sub"]}</p>
      <div class="go"><div class="cta"><a class="btn primary" id="get" href="{DMG}">{t["dl"]}</a><a class="btn" href="{REPO}">{t["gh"]}</a></div>
      <p class="req">{t["req"]}</p></div>
    </div>
    <div class="wrap">{SCENE}</div>
  </div>
  <div class="wrap controls">
    <div class="cap" aria-live="polite">{caps}</div>
    <fieldset class="states"><legend class="sr">{t["pick_state"]}</legend>{states}</fieldset>
    <fieldset class="shapes"><legend>{t["pick_car"]}</legend><div>{shapes}</div></fieldset>
    <fieldset class="paints"><legend>{t["pick_paint"]}</legend><div>{paints}</div></fieldset>
  </div>
</div>

<section class="faults"><div class="wrap">
  <h2 class="huge">{t["wrong"]}</h2>
  <p class="lead">{t["wrong_p"]}</p>
  <ul>{"".join(f"<li>{fault(k)}<div><h3>{a}</h3><p>{b}</p></div></li>" for k, a, b in t["faults"])}</ul>
  <figure>{img("fix", t["alt"][0])}<figcaption>{t["fix_cap"]}</figcaption></figure>
</div></section>

<section class="live"><div class="wrap">
  <div class="words"><h2 class="huge">{t["live"]}</h2><p class="lead">{t["live_p"]}</p></div>
  {DIAL}
  <figure>{img("dashboard", t["alt"][1])}</figure>
</div></section>

<section class="plain"><div class="wrap">
  <h2 class="huge">{t["codes"]}</h2>
  <dl>{"".join(f"<div><dt>{c}</dt><dd>{m}</dd></div>" for c, m in t["code_list"])}</dl>
  <div class="pair"><p class="lead">{t["codes_p"]}</p><figure>{img("codes", t["alt"][2])}</figure></div>
</div></section>

<section class="how" id="how"><div class="wrap">
  <h2 class="huge">{t["how"]}</h2>
  <ol>{"".join(f"<li><h3>{a}</h3><p>{b}</p></li>" for a, b in t["steps"])}</ol>
  <p class="lead">{t["wine"]}</p>
  <h3 class="more">{t["more"]}</h3>
  <dl class="feats">{"".join(f"<div><dt>{a}</dt><dd>{b}</dd></div>" for a, b in t["feats"])}</dl>
</div></section>

{tested}

{faq.strip()}

<section class="end"><div class="wrap">
  <h2 class="huge">{t["end"]}</h2>
  <div>
    <div class="cta"><a class="btn primary" href="{DMG}">{t["dl"]}</a><a class="btn" href="{REPO}">{t["gh"]}</a></div>
    <p class="req">{t["brew"]} {{{{brew}}}}</p>
    <p class="req">{t["new"]}</p>
  </div>
</div></section>'''

def dial():
    """An engine speed dial, 0 to 8, like the one in the app. Its needle climbs as the section scrolls by."""
    at = lambda v, r: (300 + r * math.cos(math.radians(135 + v * 270 / 8)), 300 + r * math.sin(math.radians(135 + v * 270 / 8)))
    p = lambda v, r: "%.1f %.1f" % at(v, r)
    ticks = "".join(f'<path class="{"big" if i % 5 == 0 else "tick"}" d="M{p(i / 5, 262)}L{p(i / 5, 238 if i % 5 == 0 else 250)}"/>' for i in range(41))
    nums = "".join('<text x="%.1f" y="%.1f">%d</text>' % (at(v, 205)[0], at(v, 205)[1] + 11, v) for v in range(9))
    return (f'<svg class="dial" viewBox="0 0 600 600" aria-hidden="true"><path class="arc" d="M{p(0, 285)}A285 285 0 1 1 {p(8, 285)}"/>'
            f'<path class="red" d="M{p(6.5, 285)}A285 285 0 0 1 {p(8, 285)}"/>{ticks}{nums}<path class="needle" d="M300 292L492 298.5v3L300 308Z"/><circle class="hub" cx="300" cy="300" r="22"/><text class="unit" x="300" y="400">x 1000 rpm</text></svg>')

DIAL = dial()

def build():
    css, js = read(HERE, "site.css"), read(HERE, "site.js").replace("{{beam}}", str(HEAD_Y).replace("'", '"'))
    ver = hashlib.sha256((css + js).encode()).hexdigest()[:8]
    for name, text in (("site.css", css), ("site.js", js)):
        open(os.path.join(DOCS, name), "w", encoding="utf-8").write(text)
    for lang in ("en", "ar"):
        base, f = os.path.join(HERE, "pages", lang), FRAME[lang]
        for path in sorted(os.path.relpath(os.path.join(d, n), base) for d, _, ns in os.walk(base) for n in ns if n.endswith(".html")):
            head, body = read(base, path).split("<!-- body -->\n")
            up = "../" * (path.count("/") + (lang == "ar"))
            out = os.path.join(DOCS, "ar" if lang == "ar" else "", path)
            if path == "index.html":
                kept = re.search(r"<!-- cars:start -->.*?<!-- cars:end -->", read(out), re.S) if os.path.exists(out) else None
                body = home(HOME[lang], f, body).replace("{{cars}}", kept[0] if kept else "<!-- cars:start --><!-- cars:end -->").replace("{{up}}", up)
            kind = "home" if path == "index.html" else "guide" if path.startswith("guides/") else "legal"
            if kind == "legal": body = f'<div class="wrap prose">\n{body}</div>\n'
            fonts = "" if lang == "ar" else ('<link rel="preconnect" href="https://fonts.googleapis.com">\n<link href="https://fonts.googleapis.com/css2?'
                                             'family=Geist:wght@400;500;600;700&family=Geist+Mono:wght@400;500&display=swap" rel="stylesheet">\n')
            page = f'''<!doctype html>
<html lang="{lang}"{' dir="rtl"' if lang == "ar" else ""}>
<head>
<!-- Written by tools/site/build.py. Edit the files in tools/site/, not this one. -->
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<meta name="theme-color" content="#30251D">
{head}<link rel="icon" href="{up}img/icon.png?v=0.3.2">
{fonts}<link rel="stylesheet" href="{up}site.css?v={ver}">
<script src="{up}site.js?v={ver}" defer></script>
</head>
<body class="{kind}">
{SPRITE}
{header(f, lang, path, up)}
<main id="main">
{body.replace("{{brew}}", brew(f)).strip()}
</main>
{footer(f, lang, path, up)}
</body>
</html>
'''
            assert "{{" not in page, f"{lang}/{path}: unfilled {re.search('{{.*?}}', page)}"
            open(out, "w", encoding="utf-8").write(page)
            print("wrote", os.path.relpath(out, ROOT))

if __name__ == "__main__":
    build()
