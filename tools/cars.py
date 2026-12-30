#!/usr/bin/env python3
"""Which adapters and cars Plugd worked with, counted from the "worked" issues in lncch/plugd-reports.
python3 tools/cars.py             prints two tables, most reports first
python3 tools/cars.py --json F    reads the issues from a file, for a test"""
import json, re, subprocess, sys
from collections import Counter

def issues():
    if "--json" in sys.argv:
        return json.load(open(sys.argv[sys.argv.index("--json") + 1]))
    return json.loads(subprocess.run(["gh", "issue", "list", "-R", "lncch/plugd-reports", "-l", "worked", "-s", "all",
                                      "-L", "5000", "--json", "title,body"], check=True, capture_output=True, text=True).stdout)

def cell(body, row):
    m = re.search(rf"^\| {row} \| `?([^`|\n]*?)`? \|", body, re.M)   # older reports have no ` around it
    return m and m[1] != "none" and m[1]

def count(all):
    """Adapter → reports, and car → (reports, model years)."""
    adapters, cars, years = Counter(), Counter(), {}
    for i in all:
        kind, name = cell(i["body"], "Adapter"), cell(i["body"], "Adapter name")
        adapters[f"{name} ({kind})" if name and kind else kind or "not known"] += 1
        m = re.fullmatch(r"Worked: (.+?)(?: (\d{4}))? · \w+", i["title"])
        if m:
            cars[m[1]] += 1
            if m[2]: years.setdefault(m[1], set()).add(m[2])
    return adapters, {c: (n, sorted(years.get(c, []))) for c, n in cars.most_common()}

if __name__ == "__main__":
    adapters, cars = count(issues())
    print("| Adapter | Reports |\n|---|---|")
    for a, n in adapters.most_common(): print(f"| {a} | {n} |")
    print("\n| Car | Reports | Years |\n|---|---|---|")
    for c, (n, y) in cars.items(): print(f"| {c} | {n} | {', '.join(y)} |")
