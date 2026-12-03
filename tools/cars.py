#!/usr/bin/env python3
"""Fills the Tested cars table on both home pages from the "worked" issues in lncch/plugd-reports.
Run by hand before a site push, then read the diff: python3 tools/cars.py   (or --json FILE to test offline)."""
import html, json, os, re, subprocess, sys
from collections import Counter

MAKES = ("Ford ", "Lincoln ", "Mercury ", "Mazda ")
LINKS = {"usb": "USB", "bluetooth": "Bluetooth", "wifi": "Wi-Fi"}
TEXT = {
    "en": ("Reported by Plugd users", "Car", "Adapter", "Reports"),
    "ar": ("أبلغ عنها مستخدمو Plugd", "السيارة", "القطعة", "عدد البلاغات"),
}

def titles():
    if "--json" in sys.argv:
        return [i["title"] for i in json.load(open(sys.argv[sys.argv.index("--json") + 1]))]
    out = subprocess.run(["gh", "issue", "list", "-R", "lncch/plugd-reports", "-l", "worked", "-s", "all",
                          "-L", "5000", "--json", "title"], check=True, capture_output=True, text=True).stdout
    return [i["title"] for i in json.loads(out)]

def rows(ts):
    """(car, adapter) → count, only for Ford, Lincoln, Mercury and Mazda, most reports first."""
    c = Counter()
    for t in ts:
        m = re.fullmatch(r"Worked: (.{2,45}) · (usb|bluetooth|wifi|unknown)", t)
        if m and m.group(1).startswith(MAKES):
            c[(m.group(1), LINKS.get(m.group(2), "?"))] += 1
    return sorted(c.items(), key=lambda kv: (-kv[1], kv[0]))

def block(rs, lang):
    if not rs: return ""
    h, car, ad, n = TEXT[lang]
    body = "".join(f"        <tr><td>{html.escape(c)}</td><td>{a}</td><td>{k}</td></tr>\n" for (c, a), k in rs)
    return (f'\n    <h3 style="margin-top:32px">{h}</h3>\n    <div class="table-wrap">\n    <table>\n'
            f"      <thead><tr><th>{car}</th><th>{ad}</th><th>{n}</th></tr></thead>\n      <tbody>\n{body}      </tbody>\n    </table>\n    </div>\n")

here = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "docs")
rs = rows(titles())
for lang, path in (("en", "index.html"), ("ar", "ar/index.html")):
    p = os.path.join(here, path)
    s = open(p, encoding="utf-8").read()
    new, n = re.subn(r"<!-- cars:start -->.*?<!-- cars:end -->", lambda _: "<!-- cars:start -->" + block(rs, lang) + "<!-- cars:end -->", s, flags=re.S)
    if n != 1: sys.exit(f"cars.py: no cars markers in {path}")
    open(p, "w", encoding="utf-8").write(new)
print(len(rs), "rows written")
