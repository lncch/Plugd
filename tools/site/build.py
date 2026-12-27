#!/usr/bin/env python3
"""Builds the website in docs/ from tools/site/: python3 tools/site/build.py
Texts of the home page are in home.py, every other text in pages/.
The "Reported by Plugd users" table that tools/cars.py writes into docs/ is kept."""
import hashlib, os, re
from home import HOME, FRAME

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.join(HERE, "..", "..")
DOCS = os.path.join(ROOT, "docs")
DMG = "https://github.com/lncch/Plugd/releases/latest/download/Plugd.dmg"
REPO = "https://github.com/lncch/Plugd"
read = lambda *p: open(os.path.join(*p), encoding="utf-8").read()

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
<header class="bar{' dark' if path == 'index.html' else ''}"><div class="wrap">
  <a class="brand" href="{home or "#"}"><i></i>Plugd</a>
  <nav class="links" aria-label="{t["menu"]}">{links}</nav>
  <a class="btn primary get" href="{DMG}">{t["get"]}</a>
  <details class="menu"><summary>{t["menu"]}</summary><nav aria-label="{t["menu"]}">{links}</nav></details>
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

def home(t, f, tested_faq):
    img = lambda n, a: f'<img class="shot" src="{{{{up}}}}img/{f["img"]}{n}.png?v=0.5.0" width="1760" height="1224" alt="{a}" loading="lazy">'
    photo = lambda n, w, h, a="", cls="", late=False: f'<img src="{{{{up}}}}img/{n}.webp?v=0.5.0" width="{w}" height="{h}" alt="{a}"{f" class={chr(34)}{cls}{chr(34)}" if cls else ""}{" loading=lazy" if late else ""}>'
    # phones get their own photo, taller, with the laptop in front of the car
    tall = lambda n, *a: f'<picture><source media="(max-width: 700px)" srcset="{{{{up}}}}img/{f["img"]}{n}-tall.webp?v=0.5.0">{photo(f["img"] + n, 2400, 1350, *a)}</picture>'
    tested, faq = tested_faq.split("\n\n", 1)
    return f'''<div class="hero-photo dark">
  <div class="wrap intro">
    <h1>{t["h1"]}</h1>
    <p>{t["sub"]}</p>
    <div class="cta"><a class="btn primary" id="get" href="{DMG}">{t["dl"]}</a><a class="btn" href="{REPO}">{t["gh"]}</a></div>
    <p class="req">{t["req"]}</p>
  </div>
  <div class="photo">{tall("studio-off")}{tall("studio-on", t["photo_alt"], "lit")}</div>
</div>

<section><div class="wrap">
  <div class="head"><h2 class="huge">{t["wrong"]}</h2><p class="lead">{t["wrong_p"]}</p></div>
  <figure>{img("fix", t["alt"][0])}</figure>
</div></section>

<section><div class="wrap side">
  <div><h2 class="huge">{t["live"]}</h2><p class="lead">{t["live_p"]}</p></div>
  <figure>{img("dashboard", t["alt"][1])}</figure>
</div></section>

<section><div class="wrap side">
  <div><h2 class="huge">{t["codes"]}</h2><p class="lead">{t["codes_p"]}</p>
  <dl class="codes">{"".join(f"<div><dt>{c}</dt><dd>{m}</dd></div>" for c, m in t["code_list"])}</dl></div>
  <figure>{img("codes", t["alt"][2])}</figure>
</div></section>

<section class="how" id="how"><div class="wrap">
  <h2 class="huge">{t["how"]}</h2>
  <ol>{"".join(f"<li><h3>{a}</h3><p>{b}</p></li>" for a, b in t["steps"])}</ol>
  <p class="req">{t["wine"]}</p>
  <h3 class="more">{t["more"]}</h3>
  <dl class="feats">{"".join(f"<div><dt>{a}</dt><dd>{b}</dd></div>" for a, b in t["feats"])}</dl>
</div></section>

{tested}

{faq.strip()}

<section class="end dark"><div class="wrap">
  <h2 class="huge">{t["end"]}</h2>
  <div class="cta"><a class="btn primary" href="{DMG}">{t["dl"]}</a><a class="btn" href="{REPO}">{t["gh"]}</a></div>
  <p class="req">{t["brew"]} {{{{brew}}}}</p>
  <p class="req">{t["new"]}</p>
</div>
<div class="photo">{photo("tail", 2400, 1200, late=True)}</div></section>'''

def build():
    css, js = read(HERE, "site.css"), read(HERE, "site.js")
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
                                             'family=Archivo:wdth,wght@62..125,100..900&display=swap" rel="stylesheet">\n')
            page = f'''<!doctype html>
<html lang="{lang}"{' dir="rtl"' if lang == "ar" else ""}>
<head>
<!-- Written by tools/site/build.py. Edit the files in tools/site/, not this one. -->
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<meta name="theme-color" content="#0B0B0B">
{head}<link rel="icon" href="{up}img/icon.png?v=0.3.2">
{fonts}<link rel="stylesheet" href="{up}site.css?v={ver}">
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
