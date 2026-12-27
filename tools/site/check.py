#!/usr/bin/env python3
"""Checks the built website: missing files and #anchors, ids used twice, banned words. python3 tools/site/check.py"""
import os, re, sys
from html.parser import HTMLParser
from urllib.parse import unquote, urldefrag

DOCS = os.path.realpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "docs"))
BANNED = ["not tested", "untested", "not confirmed", "no reports yet", "natively", "—"]

class Page(HTMLParser):
    def __init__(self, text):
        super().__init__(); self.ids, self.links, self.words, self.skip = [], [], [], 0; self.feed(text)
    def handle_starttag(self, tag, attrs):
        a = dict(attrs); self.skip += tag in ("script", "style")
        if a.get("id"): self.ids.append(a["id"])
        self.links += [a[k] for k in ("href", "src", "srcset", "xlink:href") if a.get(k)]
        if tag == "img" and "alt" not in a: self.words.append("IMG WITHOUT ALT")
    def handle_endtag(self, tag): self.skip -= tag in ("script", "style")
    def handle_data(self, d):
        if not self.skip: self.words.append(d)

pages = {os.path.join(d, f): None for d, _, fs in os.walk(DOCS) for f in fs if f.endswith(".html")}
for p in pages: pages[p] = Page(open(p, encoding="utf-8").read())
bad = []
for p, page in pages.items():
    rel = os.path.relpath(p, DOCS)
    bad += [f"{rel}: id used twice: {i}" for i in {i for i in page.ids if page.ids.count(i) > 1}]
    text = " ".join(page.words)
    bad += [f"{rel}: says {w!r}" for w in BANNED + ["IMG WITHOUT ALT"] if w.lower() in text.lower()]
    for link in page.links:
        if re.match(r"[a-z]+:", link): continue
        url, tag = urldefrag(link)
        to = os.path.normpath(os.path.join(os.path.dirname(p), unquote(url.split("?")[0]))) if url else p
        if os.path.isdir(to): to = os.path.join(to, "index.html")
        if not os.path.exists(to): bad.append(f"{rel}: no file for {link}")
        elif tag and to in pages and tag not in pages[to].ids: bad.append(f"{rel}: no anchor for {link}")
print("\n".join(bad) or f"OK: {len(pages)} pages, {sum(len(p.links) for p in pages.values())} links")
sys.exit(bool(bad))
