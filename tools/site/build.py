#!/usr/bin/env python3
"""Builds the website in docs/ from tools/site/: python3 tools/site/build.py
Texts of the home page are in home.py, every other text in pages/."""
import hashlib, os, re
from home import HOME, FRAME
from langs import LANGS

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.join(HERE, "..", "..")
DOCS = os.path.join(ROOT, "docs")
DMG = "https://github.com/lncch/Plugd/releases/latest/download/Plugd.dmg"
REPO = "https://github.com/lncch/Plugd"
SITE = "https://plugd.almoayyad.dev/"
NAMES = {"en": "English", "de": "Deutsch", "es": "Español", "fr": "Français", "pt": "Português", "ru": "Русский", "ar": "العربية"}
code = lambda l: "pt-BR" if l == "pt" else l
folder = lambda l: "" if l == "en" else l + "/"
read = lambda *p: open(os.path.join(*p), encoding="utf-8").read()

def brew(t):
    cmd = "brew trust --cask lncch/tap/plugd &amp;&amp; brew install --cask lncch/tap/plugd"
    return (f'<span class="brew"><code dir="ltr">{cmd.replace("&amp;&amp; ", "&amp;&amp; <br>")}</code>'
            f'<button type="button" class="copy" data-copy="{cmd}" data-done="{t["copied"]}" hidden>{t["copy"]}</button></span>')

def header(t, lang, path, up):
    root = up + ("ar/" if lang == "ar" else "")   # guides, privacy and terms: Arabic, or English for everyone else
    home = "" if path == "index.html" else root or "./"
    # the same page in the other languages, or their home page where it is not translated
    to = lambda l: up + folder(l) + (path.replace("index.html", "") if l in FRAME else "") or "./"
    langs = "".join(f'<a href="{to(l)}" lang="{code(l)}" hreflang="{code(l)}"{" aria-current=true" if l == lang else ""}>{n}</a>' for l, n in NAMES.items())
    here = lambda p: ' aria-current="page"' if p == path else ""
    links = "".join(f'<a href="{home}#{i}">{n}</a>' for i, n in t["nav"]) + f'<a href="{root}guides/"{here("guides/index.html")}>{t["guides"]}</a><a href="{REPO}">GitHub</a>'
    return f'''<a class="skip" href="#main">{t["skip"]}</a>
<header class="bar{' dark' if path == 'index.html' else ''}"><div class="wrap">
  <a class="brand" href="{home or "#"}"><i></i>Plugd</a>
  <nav class="links" aria-label="{t["menu"]}">{links}</nav>
  <details class="drop langs"><summary>{NAMES[lang]}</summary><nav aria-label="{NAMES[lang]}">{langs}</nav></details>
  <a class="btn primary get" href="{DMG}">{t["get"]}</a>
  <details class="drop menu"><summary>{t["menu"]}</summary><nav aria-label="{t["menu"]}">{links}<div class="pick">{langs}</div></nav></details>
</div></header>'''

def footer(t, lang, path, up):
    root = up + ("ar/" if lang == "ar" else "")
    home = "" if path == "index.html" else root or "./"
    fill = lambda x: x.replace("{home}", home).replace("{root}", root).replace("{repo}", REPO).replace("{dmg}", DMG)
    cols = "".join(f'<div><h2>{h}</h2><ul>{"".join(f"<li><a href={chr(34)}{fill(u)}{chr(34)}>{n}</a></li>" for n, u in ls)}</ul></div>' for h, ls in t["cols"])
    return f'''<footer class="dark">
  <div class="wrap cols"><a class="brand" href="{home or "#"}"><i></i>Plugd</a>{cols}</div>
  <div class="wrap small">{"".join(f"<p>{x}</p>" for x in t["credits"])}</div>
</footer>'''

def port(top=False):
    """The OBD port, drawn like the one in the app (Port in Sources/Scene.swift)."""
    def shell(inset, r):
        l, t, w, b = inset, inset, 440 - inset, 202 - inset
        p = [(l, t), (w, t), (w - 25, b), (l + 25, b)]
        toward = lambda a, c: tuple(x + (y - x) * r / ((c[0] - a[0]) ** 2 + (c[1] - a[1]) ** 2) ** .5 for x, y in zip(a, c))
        turns = [(toward(p[i], p[i - 1]), p[i], toward(p[i], p[(i + 1) % 4])) for i in range(4)]
        xy = lambda q: f"{q[0]:.1f} {q[1]:.1f}"
        return "M" + "L".join(f"{xy(i)}Q{xy(c)} {xy(o)}" for i, c, o in turns) + "Z"
    pins = ""
    for n in range(1, 17):
        edge, y = (66, 67) if n <= 8 else (71.3, 136)
        on = f' class="on" style="--n:{n % 8}"' if n in (4, 5, 6, 14, 16) else ""
        x = edge + (440 - 2 * edge) * ((n - 1) % 8) / 7
        what = {16: 0, 4: 1, 5: 1, 6: 2, 14: 2, 3: 3, 11: 3}.get(n)
        pin = f'<rect{on} x="{x - 5:.1f}" y="{y - 13}" width="10" height="26" rx="2.5"/>'
        # at the top of the page a pin says what it does; the wide clear shape makes it easy to point at
        pins += f'<g data-pin="{what}">{pin}<path class="hit" d="M{x - 21:.1f} {y - 32}h42v64h-42z"/></g>' if top and what is not None else pin
    return f'<svg class="port" viewBox="0 0 440 202" aria-hidden="true"><path class="ring" d="{shell(-13, 34)}"/><path d="{shell(1, 24)}"/><path class="in" d="{shell(15, 16)}"/><path class="in" d="M158.5 101.5h123"/>{pins}</svg>'

def words(lang):
    """The app's own words, so the window drawn on the page says what the app says."""
    said = dict(re.findall(r'^"(.+?)" = "(.*?)";$', read(ROOT, "Localization", f"{lang}.lproj", "Localizable.strings"), re.M))
    return lambda k: said.get(k, k)

ICONS = {"My car": "M3 10.5 4.6 6h6.8L13 10.5M2.5 10.5h11v3h-11zM4 13.5V15M12 13.5V15M5 12h.01M11 12h.01", "Engine codes": "M4 7h2V5h4v2h2l1.5 2H15v4h-1.5L12 14.5H6L4 12.5zM8 5V3.5M6.5 3.5h3M4 10H1.5M1.5 8v4",
         "Live readings": "M1.5 9H4l2-5.5 3.5 11L11.5 9h3", "Files & backups": "M2 13.5v-9h4.5L8 6h6v7.5z", "How to use": "M8 4.5C6.5 3.5 4 3.5 2 4v9c2-.5 4.5-.5 6 .5 1.5-1 4-1 6-.5V4c-2-.5-4.5-.5-6 .5v9", "Settings": "M2 5h12M2 9h12M2 13h12M10 3.5v3M5 7.5v3M11 11.5v3"}

def window(lang, alt):
    """The app's Live readings page, drawn in the page: site.js moves its lines. Sizes are the app's own points (var(--u))."""
    w = words(lang)
    icon = lambda k: f'<svg viewBox="0 0 16 18"><path d="{ICONS[k]}"/></svg>'
    item = lambda k: f'<li{" class=now" if k == "Live readings" else ""}>{icon(k)}{w(k)}</li>'
    stops = "".join(f"<li><b>{w(a)}</b>{b}</li>" for a, b in (("Your Mac", "FORScan"), ("Adapter", w("Connected")), ("Car", w("Connected"))))
    rows = "".join(f'<li data-row="{k}"><div>{w(n)}<b class="ltr"><i></i> <small>{w(u)}</small></b><em class="ltr"></em></div><svg viewBox="0 0 600 50" preserveAspectRatio="none"><path class="grid" d="M0 0h600M0 25h600M0 50h600"/><path class="line"/></svg></li>'
                   for k, n, u in (("rpm", "Engine speed", "rpm"), ("speed", "Speed", "km/h"), ("coolant", "Coolant", "°C"), ("load", "Engine load", "%"), ("throttle", "Throttle", "%"), ("air", "Intake air", "°C"), ("pressure", "Intake pressure", "kPa"), ("battery", "Battery", "V")))
    return f'''<div class="live win" role="img" aria-label="{alt}"><div class="w" aria-hidden="true">
  <div class="sidebar"><div class="dots"><i></i><i></i><i></i></div><b class="car">{w("Your car")}</b><ul class="stops">{stops}</ul>
    <ul class="menu-list">{"".join(map(item, ("My car", "Engine codes", "Live readings", "Files & backups")))}</ul><ul class="menu-list last">{item("How to use")}{item("Settings")}</ul></div>
  <div class="page"><div class="tools"><div class="dots"><i></i><i></i><i></i></div><b>{w("Live readings")}</b><span>{w("Record")}</span><span>{w("Stop")}</span><span>{w("Open FORScan")}</span></div>
    <div class="when"><span>{w("Last 60 seconds")}</span><span>{w("Now")}</span></div><ul class="traces">{rows}</ul></div>
</div></div>'''

def gauge():
    from math import cos, sin, radians
    out, at = "", lambda r, a: f"{200 + r * cos(radians(a)):.1f} {200 + r * sin(radians(a)):.1f}"
    for i in range(71):   # one line for every 100 rpm
        a = 150 + i * 240 / 70
        out += f'<path class="{"hot" if i > 60 else ""}" d="M{at(150 if i % 10 else 140, a)}L{at(172 if i % 10 else 178, a)}"/>'
        if i % 10 == 0: x, y = at(118, a).split(); out += f'<text x="{x}" y="{float(y) + 6}">{i // 10}</text>'
    return f'<svg viewBox="16 16 368 286" aria-hidden="true">{out}</svg>'

def home(t, f, faq, lang):
    src = lambda n: f'{{{{up}}}}img/{f["img"]}{n}.webp?v=0.5.0'
    img = lambda n, w, h, a, extra=' loading="lazy"': f'<img class="shot" src="{src(n)}" width="{w}" height="{h}" alt="{a}"{extra}>'
    # phones get the app in a narrow window, so its words can be read
    top = lambda n, a, cls: f'<picture class="{cls}"><source media="(max-width: 700px)" srcset="{src(n + "-phone")}" width="1440" height="1520">{img(n, 2400, 1520, a, "")}</picture>'
    tabs = "".join(f'<button type="button" role="tab" id="p{i}" aria-controls="s{i}" aria-selected="{str(not i).lower()}"{" tabindex=-1" if i else ""}><b>{a}</b><span>{b}</span></button>' for i, (a, b) in enumerate(t["problems"]))
    shots = "".join(f'<div role="tabpanel" id="s{i}" aria-labelledby="p{i}"{" hidden" if i else ""}>{img(f"fix-{i + 1}", 2080, 1280, a + ". " + b)}</div>' for i, (a, b) in enumerate(t["problems"]))
    rows = "".join(f'<li><span>{n}</span><b class="ltr"><i>{v}</i> <small>{u}</small></b><svg viewBox="0 0 600 48" preserveAspectRatio="none" aria-hidden="true"><path/></svg></li>' for (n, u), v in zip(t["readings"][1:], ("62", "90", "34", "14.2")))
    demos = ('<ul class="gets"><li>Wine<i></i></li><li>FORScan<i></i></li><li>Plugd<i></i></li></ul>', port(),
             f'<div class="opens"><span>{t["steps"][2][0]}</span><div><b>FORScan</b><i></i><i></i><i></i></div></div>')
    return f'''<div class="top dark">
  <div class="wrap hero"><div class="intro">
    <h1>{t["h1"]}</h1>
    <p>{t["sub"]}</p>
    <div class="cta"><a class="btn primary" id="get" href="{DMG}">{t["dl"]}</a><a class="btn" href="{REPO}">{t["gh"]}</a></div>
    <p class="req">{t["req"]}</p>
    <div class="req install">{t["brew"]} {{{{brew}}}}</div>
  </div>
  <div class="plug">
    <button type="button" id="plug" aria-pressed="true" aria-label="{t["plug"][0]}">{port(True)}</button>
    <div class="wire"><p aria-hidden="true" data-say="{"|".join(t["plug"])}">{t["plug"][0]}</p></div>
  </div></div>
  <div class="wrap"><div class="app">{top("off", "", "off")}{window(lang, t["alt"][0])}</div></div>
</div>

<section class="story"><div class="pin"><div class="wrap side">
  <div><h2 class="huge">{t["wrong"]}</h2><p class="lead">{t["wrong_p"]}</p>
  <div class="tabs" role="tablist" aria-orientation="vertical" aria-label="{t["wrong"]}">{tabs}</div></div>
  <div class="shots">{shots}</div>
</div></div></section>

<section class="dark readings"><div class="wrap">
  <div class="head"><h2 class="huge">{t["live"]}</h2><p class="lead">{t["live_p"]}</p></div>
  <div class="drive">
    <div class="tach"><div class="dial">{gauge()}<p class="ltr"><b id="rpm">1840</b>{t["readings"][0][1]}</p></div>
      <button type="button" class="btn primary" id="hold">{t["hold"]}</button></div>
    <ul id="live">{rows}</ul>
  </div>
  <p class="req">{t["sample"]}</p>
</div></section>

<section><div class="wrap side">
  <div><h2 class="huge">{t["codes"]}</h2><p class="lead">{t["codes_p"]}</p>
  <dl class="codes">{"".join(f"<div><dt>{c}</dt><dd>{m}</dd></div>" for c, m in t["code_list"])}</dl></div>
  <figure>{img("codes", 1760, 1292, t["alt"][1])}</figure>
</div></section>

<section class="how" id="how"><div class="wrap">
  <h2 class="huge">{t["how"]}</h2>
  <ol>{"".join(f"<li><div class='demo' aria-hidden='true'>{d}</div><h3>{a}</h3><p>{b}</p></li>" for (a, b), d in zip(t["steps"], demos))}</ol>
  <p class="req">{t["wine"]}</p>
  <h3 class="more">{t["more"]}</h3>
  <dl class="feats">{"".join(f"<div><dt>{a}</dt><dd>{b}</dd></div>" for a, b in t["feats"])}</dl>
</div></section>

{faq.strip()}

<section class="end dark">{port().replace('class="port"', 'class="port far" preserveAspectRatio="none"')}<div class="wrap">
  <h2 class="huge">{t["end"]}</h2>
  <div class="cta"><a class="btn primary" href="{DMG}">{t["dl"]}</a><a class="btn" href="{REPO}">{t["gh"]}</a></div>
  <p class="req">{t["brew"]} {{{{brew}}}}</p>
  <p class="req">{t["new"]}</p>
</div></section>'''

def head(d, lang):
    url = SITE + folder(lang)
    return f'''<title>{d["title"]}</title>
<meta name="description" content="{d["desc"]}">
<link rel="canonical" href="{url}">
<meta property="og:type" content="website">
<meta property="og:url" content="{url}">
<meta property="og:title" content="{d["title"]}">
<meta property="og:description" content="{d["desc"]}">
<meta property="og:image" content="{SITE}img/social-preview.png?v=0.5.0">
<meta name="twitter:card" content="summary_large_image">
'''

def questions(d):
    asks = "".join(f'<details{" id=adapters" if i == 2 else ""}><summary>{q}</summary>{"".join(f"<p>{p}</p>" for p in ps)}</details>\n' for i, (q, ps) in enumerate(d["faq"]))
    return f'<section id="faq"><div class="wrap">\n<h2 class="large">{d["frame"]["nav"][1][1]}</h2>\n{asks}</div></section>'

def pages():
    for lang in FRAME:
        base = os.path.join(HERE, "pages", lang)
        for path in sorted(os.path.relpath(os.path.join(d, n), base) for d, _, ns in os.walk(base) for n in ns if n.endswith(".html")):
            yield (lang, path, FRAME[lang], HOME[lang], *read(base, path).split("<!-- body -->\n"))
    for lang, d in LANGS.items():
        yield lang, "index.html", d["frame"], d["home"], head(d, lang), questions(d)

def build():
    css, js = read(HERE, "site.css"), read(HERE, "site.js")
    ver = hashlib.sha256((css + js).encode()).hexdigest()[:8]
    for name, text in (("site.css", css), ("site.js", js)):
        open(os.path.join(DOCS, name), "w", encoding="utf-8").write(text)
    for lang, path, f, words_, top, body in pages():
        up = "../" * (path.count("/") + (lang != "en"))
        out = os.path.join(DOCS, folder(lang), path)
        os.makedirs(os.path.dirname(out), exist_ok=True)
        if path == "index.html":
            body = home(words_, f, body, lang).replace("{{up}}", up)
            top += "".join(f'<link rel="alternate" hreflang="{code(l)}" href="{SITE}{folder(l)}">\n' for l in NAMES) + f'<link rel="alternate" hreflang="x-default" href="{SITE}">\n'
        kind = "home" if path == "index.html" else "guide" if path.startswith("guides/") else "legal"
        if kind == "legal": body = f'<div class="wrap prose">\n{body}</div>\n'
        fonts = "" if lang in ("ar", "ru") else f'<link rel="preload" href="{up}font/archivo.woff2" as="font" type="font/woff2" crossorigin>\n'
        page = f'''<!doctype html>
<html lang="{code(lang)}"{' dir="rtl"' if lang == "ar" else ""}>
<head>
<!-- Written by tools/site/build.py. Edit the files in tools/site/, not this one. -->
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<meta name="theme-color" content="#0B0B0B">
{top}<link rel="icon" href="{up}img/icon.png?v=0.5.0">
{fonts}<link rel="stylesheet" href="{up}site.css?v={ver}">
<noscript><style>.win, .wire p, #hold {{ display: none; }}</style></noscript>
<script src="{up}site.js?v={ver}" defer></script>
</head>
<body class="{kind}">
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
