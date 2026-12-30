"""The app's window on the home page: every page of the real app, drawn in HTML with the app's own words. site.js makes it work."""
import json, math, os, re

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..")
# Tabler Icons, MIT License, Copyright (c) 2020-2026 Paweł Kuna: github.com/tabler/tabler-icons. Apple does not allow its own icons on a website
ICONS = {
    "home": "M5 17a2 2 0 1 0 4 0a2 2 0 1 0 -4 0M15 17a2 2 0 1 0 4 0a2 2 0 1 0 -4 0M5 17h-2v-6l2 -5h9l4 5h1a2 2 0 0 1 2 2v4h-2m-4 0h-6m-6 -6h15m-6 0v-5",
    "codes": "M3 10v6M12 5v3M10 5h4M5 13h-2M6 10h2l2 -2h3.382a1 1 0 0 1 .894 .553l1.448 2.894a1 1 0 0 0 .894 .553h1.382v-2h2a1 1 0 0 1 1 1v6a1 1 0 0 1 -1 1h-2v-2h-3v2a1 1 0 0 1 -1 1h-3.465a1 1 0 0 1 -.832 -.445l-1.703 -2.555h-2v-6",
    "live": "M3 12a9 9 0 1 0 18 0a9 9 0 1 0 -18 0M11 12a1 1 0 1 0 2 0a1 1 0 1 0 -2 0M13.41 10.59l2.59 -2.59M7 12a5 5 0 0 1 5 -5",
    "history": "M12 8l0 4l2 2M3.05 11a9 9 0 1 1 .5 4m-.5 5v-5h5",
    "files": "M5 4h4l3 3h7a2 2 0 0 1 2 2v8a2 2 0 0 1 -2 2h-14a2 2 0 0 1 -2 -2v-11a2 2 0 0 1 2 -2",
    "guide": "M3 19a9 9 0 0 1 9 0a9 9 0 0 1 9 0M3 6a9 9 0 0 1 9 0a9 9 0 0 1 9 0M3 6l0 13M12 6l0 13M21 6l0 13",
    "settings": "M12 6a2 2 0 1 0 4 0a2 2 0 1 0 -4 0M4 6l8 0M16 6l4 0M6 12a2 2 0 1 0 4 0a2 2 0 1 0 -4 0M4 12l2 0M10 12l10 0M15 18a2 2 0 1 0 4 0a2 2 0 1 0 -4 0M4 18l11 0M19 18l1 0",
    "backup": "M3 6a2 2 0 0 1 2 -2h14a2 2 0 0 1 2 2a2 2 0 0 1 -2 2h-14a2 2 0 0 1 -2 -2M5 8v10a2 2 0 0 0 2 2h10a2 2 0 0 0 2 -2v-10M10 12l4 0",
    "key": "M16.555 3.843l3.602 3.602a2.877 2.877 0 0 1 0 4.069l-2.643 2.643a2.877 2.877 0 0 1 -4.069 0l-.301 -.301l-6.558 6.558a2 2 0 0 1 -1.239 .578l-.175 .008h-1.172a1 1 0 0 1 -.993 -.883l-.007 -.117v-1.172a2 2 0 0 1 .467 -1.284l.119 -.13l.414 -.414h2v-2h2v-2l2.144 -2.144l-.301 -.301a2.877 2.877 0 0 1 0 -4.069l2.643 -2.643a2.877 2.877 0 0 1 4.069 0M15 9h.01",
    "down": "M6 9l6 6l6 -6",
    "sidebar": "M4 6a2 2 0 0 1 2 -2h12a2 2 0 0 1 2 2v12a2 2 0 0 1 -2 2h-12a2 2 0 0 1 -2 -2l0 -12M9 4l0 16",
    "check": "M5 12l5 5l10 -10",
    "choose": "M8 9l4 -4l4 4M16 15l-4 4l-4 -4",
    "plug": "M9.785 6l8.215 8.215l-2.054 2.054a5.81 5.81 0 1 1 -8.215 -8.215l2.054 -2.054M4 20l3.5 -3.5M15 4l-3.5 3.5M20 9l-3.5 3.5",
    "changes": "M3.5 5.5l1.5 1.5l2.5 -2.5M3.5 11.5l1.5 1.5l2.5 -2.5M3.5 17.5l1.5 1.5l2.5 -2.5M11 6l9 0M11 12l9 0M11 18l9 0",
    "report": "M18 4a3 3 0 0 1 3 3v8a3 3 0 0 1 -3 3h-5l-5 3v-3h-2a3 3 0 0 1 -3 -3v-8a3 3 0 0 1 3 -3h12M12 8v3M12 14v.01",
}
# What the owner of the demo car wrote down. The addresses and values are examples only: nobody should copy them into a car
MODS = {"en": ("No honk when locking", "Speed in numbers", "Fog lights with high beams"), "de": ("Kein Hupen beim Abschließen", "Tempo als Zahl", "Nebelscheinwerfer mit Fernlicht"),
        "es": ("Sin bocina al cerrar", "Velocidad en números", "Antiniebla con las largas"), "fr": ("Pas de klaxon au verrouillage", "Vitesse en chiffres", "Antibrouillards avec feux de route"),
        "it": ("Niente clacson alla chiusura", "Velocità in cifre", "Fendinebbia con gli abbaglianti"), "nl": ("Niet toeteren bij vergrendelen", "Snelheid in cijfers", "Mistlampen met grootlicht"),
        "pl": ("Bez klaksonu przy zamykaniu", "Prędkość w cyfrach", "Przeciwmgłowe z drogowymi"), "tr": ("Kilitlerken korna yok", "Rakamla hız", "Uzun farla sis farı"),
        "uk": ("Без гудка під час замикання", "Швидкість цифрами", "Протитуманні з дальнім світлом"), "zh-Hans": ("锁车时不鸣笛", "数字车速", "远光灯亮时开雾灯"),
        "pt": ("Sem buzina ao trancar", "Velocidade em números", "Neblina com farol alto"), "ru": ("Без гудка при закрытии", "Скорость цифрами", "Противотуманки с дальним светом"),
        "ar": ("بدون بوري عند القفل", "السرعة بالأرقام", "كشافات الضباب مع النور العالي")}
with open(os.path.join(os.path.dirname(os.path.abspath(__file__)), "drawings.json")) as f: DRAWINGS = json.load(f)
PAGES = (("home", "My car"), ("codes", "Engine codes"), ("live", "Live readings"), ("history", "History"), ("files", "Files & backups"), ("changes", "My changes"), ("guide", "How to use"), ("settings", "Settings"))
# On the page at first, in this order; the rest waits in the list beside it
READINGS = (("rpm", "Engine speed", "rpm"), ("speed", "Speed", "km/h"), ("coolant", "Coolant", "°C"), ("battery", "Battery", "V"), ("load", "Engine load", "%"),
            ("throttle", "Throttle", "%"), ("fuel", "Fuel level", "%"), ("air", "Intake air", "°C"))
MORE = (("oil", "Oil temp", "°C"), ("run", "Engine running", "min"), ("rate", "Fuel rate", "L/h"), ("trim", "Short fuel trim", "%"), ("long", "Long fuel trim", "%"),
        ("pressure", "Intake pressure", "kPa"), ("flow", "Air flow", "g/s"), ("outside", "Outside air", "°C"))
GROUPS = (("Engine", ("rpm", "coolant", "load", "oil", "run")), ("Fuel", ("fuel", "rate", "trim", "long")), ("Air", ("throttle", "air", "pressure", "flow")), ("Car", ("speed", "battery", "outside")))
DAYS = {"en": ("Today", "Yesterday", "Mar 14", "Mar 2"), "de": ("Heute", "Gestern", "14. März", "2. März"), "es": ("Hoy", "Ayer", "14 mar", "2 mar"), "fr": ("Aujourd’hui", "Hier", "14 mars", "2 mars"),
        "it": ("Oggi", "Ieri", "14 mar", "2 mar"), "nl": ("Vandaag", "Gisteren", "14 mrt", "2 mrt"), "pl": ("Dzisiaj", "Wczoraj", "14 mar", "2 mar"), "tr": ("Bugün", "Dün", "14 Mar", "2 Mar"),
        "uk": ("Сьогодні", "Вчора", "14 бер.", "2 бер."), "zh-Hans": ("今天", "昨天", "3月14日", "3月2日"),
        "pt": ("Hoje", "Ontem", "14 de mar.", "2 de mar."), "ru": ("Сегодня", "Вчера", "14 мар.", "2 мар."), "ar": ("اليوم", "أمس", "14 مارس", "2 مارس")}
CODES = (("P0171", "Fuel mixture too lean (bank 1)", "Stored"), ("P0420", "Catalytic converter efficiency below limit (bank 1)", "Stored"), ("P0302", "Misfire on cylinder 2", "Pending"))
GUIDE = (
    ("Connect to your car", "connect", ("Plug the adapter into the car. The socket is under the dashboard, on the driver's side",
                             "Connect the adapter to your Mac: plug in its USB cable, or pair it in System Settings > Bluetooth",
                             "Turn the ignition on: press the Start button without the brake, or turn the key to ON. If the adapter has an HS/MS switch, set it to HS",
                             "On My car, click Open FORScan. In FORScan, click Connect at the bottom")),
    ("Adapter not found?", "missing", ("Unplug the adapter and plug it in again. Try another USB port or a different USB-C converter",
                                       "If Plugd says the adapter needs a driver, click the link on My car to get it")),
    ("Read and clear engine codes", "codes", ("Connect the adapter and turn the ignition on. Keep FORScan closed",
                                     "Open Engine codes in the sidebar and click Check",
                                     "To clear codes, click Clear… on the same page. Fix the cause first, or the codes come back")),
    ("Load a license key", "key", ("Drop the .key file on the Plugd window", "In FORScan, open About (the i button) and click Load key",
                            "Pick the key on drive O:, which is your Plugd folder on the Mac. You do this once; the key stays")),
    ("Back up before a change", "backup", ("Connect, then open Configuration and programming",
                                           "Pick the module you will change, for example BCM. A module is one of the car's small computers. Open its As-Built format, which is the module's saved settings",
                                           "Click Save and choose the O: drive. That is your Plugd folder on the Mac. The backup shows up under Files & backups")),
    ("Change a setting", "change", ("You need FORScan's Extended license. Back up the module first",
                                    "In FORScan, connect, then open Configuration and programming",
                                    "Pick the module and change one setting at a time. Don't change values you don't understand",
                                    "Click Write and follow FORScan's steps. Then check it in the car")),
    ("Undo a change", "undo", ("Open the same module's As-Built format", "Click Load, pick your backup on drive O:, then Write")),
    ("Stay safe while writing", "safe", ("Connect a battery charger before you write settings", "Do not turn the car off or unplug the adapter during a write")),
)
LANGUAGES = (("en", "English"), ("de", "Deutsch"), ("es", "Español"), ("fr", "Français"), ("it", "Italiano"), ("nl", "Nederlands"),
             ("pl", "Polski"), ("pt", "Português (Brasil)"), ("tr", "Türkçe"), ("ru", "Русский"), ("uk", "Українська"), ("ar", "العربية"), ("zh-Hans", "简体中文"))
SETTINGS = (
    ("General", (("Open at login", "Starts in the menu bar, without a window", False),
                 ("Show in menu bar", "Plugd stays there when you close the window", True))),
    ("Reminders and updates", (("Remind me to back up", "Before FORScan opens for a car with no backup, and after it closes", True),
                               ("Ask if FORScan worked", "Asks once. Nothing is sent unless you answer Yes", True),
                               ("Check for updates", "Looks at forscan.org and GitHub when Plugd starts", True))),
)


def drawing(kind):
    """One of the app's line drawings, from drawings.json (made by drawings.swift)"""
    def path(s):
        c = " ".join([s["tone"], *(k for k in ("fill", "dots", "late") if s[k])])
        move = f' style="--x:{s["x"]:g}px;--y:{s["y"]:g}px"' if s["x"] or s["y"] else ""
        return f'<path class="{c}"{move} d="{s["d"]}"/>'
    return f'<svg class="draw" viewBox="0 0 220 130" aria-hidden="true">{"".join(map(path, DRAWINGS[kind]))}</svg>'


def words(lang):
    """The app's own words. A word the app no longer has stops the build, so the website cannot fall behind the app"""
    if lang == "en":
        said = {}
    else:
        with open(os.path.join(ROOT, "Localization", f"{lang}.lproj", "Localizable.strings"), encoding="utf-8") as f:
            said = {k.replace('\\"', '"'): v.replace('\\"', '"') for k, v in re.findall(r'^"((?:[^"\\]|\\.)+)" = "((?:[^"\\]|\\.)*)";$', f.read(), re.M)}

    def w(k, *fill):
        if said and k not in said: raise SystemExit(f"window.py: the app has no {lang} text for: {k}")
        text = said.get(k, k)
        for x in fill: text = re.sub(r"%(lld|@)", str(x), text, count=1)
        return text.replace("&", "&amp;").replace("<", "&lt;").replace(">", "&gt;")
    return w, lambda unit: said.get(unit, unit)


def window(lang, alt):
    w, unit = words(lang)
    icon = lambda k: f'<svg viewBox="0 0 24 24" aria-hidden="true"><path d="{ICONS[k]}"/></svg>'
    tab = lambda k, n: (f'<button type="button" role="tab" id="w-{k}" data-page="{k}" aria-controls="v-{k}" aria-selected="{str(k == "live").lower()}"{"" if k == "live" else " tabindex=-1"}>'
                        f'{icon(k)}<span>{w(n)}</span>{"<em>3</em>" if k == "codes" else ""}</button>')
    stops = "".join(f"<li><b>{w(a)}</b>{b}</li>" for a, b in (("Your Mac", "FORScan"), ("Adapter", w("Connected")), ("Car", w("Connected"))))
    names = dict(PAGES)

    def page(k, body, buttons=""):
        return (f'<div class="page p-{k}" role="tabpanel" id="v-{k}" aria-labelledby="w-{k}"{"" if k == "live" else " hidden"}>'
                f'<div class="tools"><b>{w(names[k])}</b>{buttons}<a href="#get">{w("Open FORScan")}</a></div>{body}</div>')

    button = lambda n, do, more="": f'<button type="button" class="b{more}" data-do="{do}">{w(n)}</button>'
    row = lambda c, m, s: f'<li><button type="button" data-go="codes"><i class="dot {s.lower()}"></i><span>{w(m)}</span><code>{c}</code></button></li>'
    fact = lambda n, v, go="": f'<li>{f"""<button type="button" data-go="{go}">""" if go else "<div>"}<b><bdi>{v}</bdi></b><span>{w(n)}</span>{"</button>" if go else "</div>"}</li>'

    home = (
        f'<div class="body"><h3>{w("Your car is connected")}</h3><p>{w("Check the engine codes here, or open FORScan for everything else")}</p>'
        f'<ul class="facts">{fact("Battery", "14.2 V", "live")}{fact("Backups", 3, "files")}{fact("License", w("Standard"), "guide")}{fact("VIN", "…23456")}</ul>'
        f'<div class="line"><b>{w("Engine codes")}</b></div><ul class="list">{"".join(row(*c) for c in CODES)}</ul>'
        f'<button type="button" class="link" data-go="codes">{w("Saved readings and details")}</button></div>')

    freeze = "".join(f'<li><b class="ltr">{v} <small>{unit(u)}</small></b>{w(n)}</li>' for n, v, u in (("Engine speed", 1840, "rpm"), ("Speed", 62, "km/h"), ("Coolant", 91, "°C"), ("Engine load", 38, "%")))
    sure = {"Stored": "The car is sure about this fault and saved it", "Pending": "The car noticed this and is still watching. It goes away by itself if the fault does not come back"}
    fault = lambda i, c, m, s: (
        f'<div class="topic fault{"" if i else " open"}"><button type="button" aria-expanded="{str(not i).lower()}" aria-controls="f{i}"><i class="dot {s.lower()}"></i>'
        f'<span><b>{w(m)}</b><span><code>{c}</code> · <i class="{s.lower()}">{w(s)}</i></span></span>{icon("down")}</button>'
        f'<div class="steps" id="f{i}"><div><p>{w(sure[s])}</p>{"" if i else f"""<p class="when-it">{w("When it happened")}</p><ul class="freeze">{freeze}</ul>"""}</div></div></div>')
    checks = "".join(f'<li>{"""<i class="dot"></i>""" if n in ("Catalyst", "Oxygen sensor") else icon("check")}{w(n)}</li>'
                     for n in ("Catalyst", "Oxygen sensor", "Misfire", "Fuel system", "Components", "Evaporative system", "Oxygen sensor heater"))
    codes = (
        f'<div class="body"><h3 aria-live="polite" data-found="{w("Codes found: %lld", 3)}" data-none="{w("No codes")}" data-wait="{w("Talking to the car…")}">{w("Codes found: %lld", 3)}</h3>'
        f'<p class="light"><span>{w("Check engine light is on")}</span><span>{w("Check engine light is off")}</span></p>'
        f'<div class="faults">{"".join(fault(i, *c) for i, c in enumerate(CODES))}</div>'
        f'<div class="fix"><span>{w("Fixed the fault? Then clear the codes")}</span>{button("Clear…", "clear", " red")}</div>'
        f'<div><div class="topic checks"><button type="button" aria-expanded="false" aria-controls="sc"><span>{w("Self-checks: %lld of %lld finished", 5, 7)}</span>{icon("down")}<span class="strip" aria-hidden="true">{"<i></i>" * 7}</span></button>'
        f'<div class="steps" id="sc"><ul>{checks}</ul></div></div></div></div>')

    traces = "".join(f'<li data-row="{k}"{"" if (k, n, u) in READINGS else " hidden"}><div>{w(n)}<b class="ltr"><i></i> <small>{unit(u)}</small></b><em class="ltr"></em></div><svg viewBox="0 0 600 50" preserveAspectRatio="none" aria-hidden="true"><path class="line"/></svg></li>' for k, n, u in READINGS + MORE)
    about, on, count = {k: (n, u) for k, n, u in READINGS + MORE}, {r[0] for r in READINGS}, len(READINGS + MORE)
    lists = "".join(f'<p>{w(g)}</p>' + "".join(f'<button type="button" data-pick="{k}" aria-pressed="{str(k in on).lower()}">{icon("check")}<span>{w(about[k][0])}</span><small>{unit(about[k][1])}</small></button>' for k in ks) for g, ks in GROUPS)
    when = f'<div><span>{w("Last 60 seconds")}</span><span>{w("Now")}</span></div>'
    live = (f'<div class="split"><div class="board"><div class="head"><span class="count" data-say="{w("%lld of %lld readings")}">{w("%lld of %lld readings", len(READINGS), count)}</span>'
            f'<button type="button" class="link" data-do="choose" data-off="{w("Choose readings")}" data-on="{w("Done")}">{w("Choose readings")}</button><span class="hint">{w("Drag a reading to move it")}</span></div>'
            f'<div class="when">{when * 2}</div><ul class="traces">{traces}</ul></div>'
            f'<div class="picker"><p class="hint">{w("Drag a reading onto the page, or back here to take it off")}</p>{lists}</div></div>')

    today, yesterday, before, first = DAYS[lang]
    moment = lambda dot, title, day, detail="", more="": f'<li><i class="dot {dot}"></i><div><b>{title}</b><span>{day}{f" · <bdi>{detail}</bdi>" if detail else ""}</span>{more}</div></li>'
    def graph(n, u, low, high, waves):
        """A recorded line: the same every time the site is built"""
        v = [sum(a * math.sin(i / 70 * f + a * 9) for a, f in waves) for i in range(141)]
        lo, hi = min(v), max(v)
        d = "".join(f'{"L" if i else "M"}{i / 140 * 300:.1f} {42 - (y - lo) / (hi - lo) * 38:.1f}' for i, y in enumerate(v))
        return f'<li><span>{w(n)}</span><b class="ltr">{low} – {high} {unit(u)}</b><svg viewBox="0 0 300 44" preserveAspectRatio="none" aria-hidden="true"><path d="{d}"/></svg></li>'
    graphs = (graph("Engine speed", "rpm", 780, 4120, ((1, 5), (.7, 13), (.45, 31))) + graph("Speed", "km/h", 0, 96, ((1, 4), (.4, 9)))
              + graph("Coolant", "°C", 71, 92, ((1, 1.4), (.06, 17))) + graph("Engine load", "%", 14, 83, ((1, 7), (.8, 19), (.5, 37))))
    ride = (f'<li><i class="dot"></i><div class="topic open ride"><button type="button" aria-expanded="true" aria-controls="rd"><span><b>{w("Drive recorded")}</b><span>{today} · {w("%lld min", 24)}</span></span>{icon("down")}</button>'
            f'<div class="steps" id="rd"><ul class="graphs">{graphs}</ul></div></div></li>')
    seen = "".join(f'<span class="seen">{w(m)}<code>{c}</code></span>' for c, m, _ in CODES)
    history = (f'<div class="body"><h3>{w("Your car")}</h3><p>{w("What Plugd finds and saves, with the date")}</p><ul class="path past">{ride}'
               + moment("warn", w("Codes found: %lld", 3), today, more=seen) + moment("", w("Backup saved"), yesterday, "BCM-lights.abt")
               + moment("good", w("Codes cleared"), before, "P0302") + moment("", w("Backup saved"), first, "BCM-original.abt") + "</ul></div>")
    record = (f'<span class="rec" hidden>0:00</span><button type="button" class="b" data-do="record" data-off="{w("Record")}" data-on="{w("Stop Recording")}">{w("Record")}</button>'
              f'<button type="button" class="b" data-do="stop" data-off="{w("Stop")}" data-on="{w("Start")}">{w("Stop")}</button>')

    backup = lambda n: f'<li><i class="dot"></i><span dir="ltr">{n}</span></li>'
    file = lambda i, n: f'<li>{icon(i)}<span dir="ltr">{n}</span></li>'
    steps = ("Open FORScan and connect to the car", "Go to Configuration and programming, pick the module you will change (for example BCM), and start its As-Built format", "In the As-Built editor, click Save and choose the O: drive")
    files = (
        f'<div class="body"><h3>{w("Backups: %lld", 3)}</h3><p>{w("You can undo a change with these")}</p>'
        f'<ul class="path">{backup("BCM-lights.abt")}{backup("IPC-original.abt")}{backup("BCM-original.abt")}</ul>'
        f'<b>{w("Other files")}</b><ul class="files">{file("key", "FORScan-license.key")}{file("live", "Plugd-drive.csv")}</ul>'
        f'<div><div class="topic saves"><button type="button" aria-expanded="false" aria-controls="sb"><span>{w("Save an As-Built backup")}</span>{icon("down")}</button>'
        f'<div class="steps" id="sb"><ul class="path todo">{"".join(f"""<li><i class="dot"></i><span>{w(s)}</span></li>""" for s in steps)}</ul></div></div></div></div>')

    def mod(i, name, place, day, old="Disabled", new="Enabled"):
        said = f'<i class="on">{day}</i><i class="off">{w("Not yet")}</i>'
        return (f'<li><input type="checkbox" class="tick" aria-label="{w("Changed in the car")}: {name}"{" checked" if i else ""}><div class="topic{"" if i else " open"}"><button type="button" aria-expanded="{str(not i).lower()}" aria-controls="m{i}">'
                f'<span><b>{name}</b><span>{said} · <bdi>{place}</bdi></span></span>{icon("down")}</button><div class="steps" id="m{i}"><p><b>{place}</b><span>{w(old)}</span><span class="to">→</span><span>{w(new)}</span></p></div></div></li>')
    mods = (f'<div class="body"><h3>{w("Your car")}</h3><p>{w("Your own list of settings to turn on or off in FORScan")}</p><ul class="mods">'
            + "".join(mod(i, n, p, d, *v) for i, (n, p, d, v) in enumerate(zip(MODS[lang], ("BdyCM", "IPC", "BdyCM"), (today, yesterday, before), (("Enabled", "Disabled"), (), ())))) + "</ul></div>")

    guide = '<div class="body picks">' + "".join(
        f'<div class="topic{"" if i else " open"}"><button type="button" aria-expanded="{str(not i).lower()}" aria-controls="t{i}">{drawing(k)}<span>{w(t)}</span></button>'
        f'<div class="steps" id="t{i}">{drawing(k)}<div><b>{w(t)}</b><ol>{"".join(f"<li>{w(s)}</li>" for s in steps)}</ol></div></div></div>' for i, (t, k, steps) in enumerate(GUIDE)) + "</div>"

    # A button that opens a panel over the window, and the panel (site.js puts it beside the button)
    opens = lambda k, face, cls, kind, more="": f'<button type="button" class="{cls}" data-open="o-{k}" aria-haspopup="{kind}" aria-expanded="false" aria-controls="o-{k}"{more}>{face}</button>'
    choice = lambda n, on, more="", tag="button": f'<{tag}{" type=button" if tag == "button" else ""} role="option" tabindex="-1" aria-selected="{str(on).lower()}"{more}><span><bdi>{n}</bdi></span>{icon("check")}</{tag}>'
    up = "" if lang == "en" else "../"
    lists = (("port", "Adapter", choice(w("Automatic"), True) + choice("usbserial-1420", False) + choice(w("Wi-Fi adapter"), False, ' class="apart"')),
             ("lang", "Language", "".join(choice(n, l == lang, f' lang="{l}" href="{(up + ("" if l == "en" else l + "/")) or "./"}#demo"', "a") for l, n in LANGUAGES)))
    units = choice(w("Automatic"), True) + "".join(choice(w(n), False) for n in ("Kilometers and °C", "Miles and °F", "Miles and °C"))
    lists += (("units", "Units", units),)
    drop = lambda k, title, detail, now: (f'<li><div class="set"><span><b>{w(title)}</b>{w(detail) if detail else ""}</span>'
                                          + opens(k, f'<span><bdi>{now}</bdi></span>{icon("choose")}', "b", "listbox", f' aria-label="{w(title)}"') + "</div></li>")
    floats = ("".join(f'<div class="float big" id="o-{k}" role="listbox" tabindex="-1" aria-label="{w(n)}" hidden>{body}</div>' for k, n, body in lists)
              + f'<div class="float name" id="o-car" role="dialog" tabindex="-1" aria-label="{w("Your car")}" hidden><div class="garage" hidden></div><span>{w("Name")}</span><input type="text" maxlength="40" autocomplete="off" spellcheck="false" placeholder="{w("Your car")}" aria-label="{w("Name")}"><button type="button" class="link" data-do="add">{w("Add a Car")}</button></div>')
    warn = w("This turns the check engine light off and erases the saved readings. It does not fix the fault: the code comes back if the problem is still there. The car's emission self-checks start over, which can take a few days of driving. Stop the engine and leave the ignition on first")
    ask = (f'<div class="ask" role="alertdialog" aria-modal="true" aria-labelledby="ask" hidden><div><b id="ask">{w("Clear the engine's codes?")}</b>{"".join(f"<p>{x}</p>" for x in warn.split(". "))}'
           f'<div>{button("Cancel", "keep")}{button("Clear Codes", "erase", " danger")}</div></div></div>')

    settings = ('<div class="body narrow">' + f'<b>{w("Adapter")}</b><ul class="sets">{drop("port", "Adapter to use", "Pick yours if Plugd misses it", w("Automatic"))}</ul>' + "".join(
        f'<b>{w(g)}</b><ul class="sets">{drop("lang", "Language", "", dict(LANGUAGES)[lang]) + drop("units", "Units", "For speed, distance, temperature and pressure", w("Automatic")) if g == "General" else ""}{"".join(f"""<li><label><span><b>{w(n)}</b>{w(d)}</span><input type="checkbox" role="switch"{" checked" if on else ""}></label></li>""" for n, d, on in rows)}</ul>' for g, rows in SETTINGS) + "</div>")

    return f'''<div class="live win" id="demo" role="group" aria-label="{alt}"><div class="w">
  <div class="sidebar"><div class="dots" aria-hidden="true"><i></i><i></i><i></i></div>{opens("car", f"<span>{w('Your car')}</span>{icon('choose')}", "car", "dialog", f' data-first="{w("Your car")[0]}"')}<ul class="stops">{stops}</ul>
    <button type="button" class="fold" data-do="fold" aria-label="{w("Hide Sidebar")}" data-off="{w("Hide Sidebar")}" data-on="{w("Show Sidebar")}">{icon("sidebar")}</button>
    <div class="menu-list" role="tablist" aria-orientation="vertical" aria-label="Plugd">{"".join(tab(*p) for p in PAGES)}</div>
    <div class="foot"><span>Plugd</span><a class="q" href="https://github.com/lncch/Plugd/issues" aria-label="{w("Report a Problem…")}" title="{w("Report a Problem…")}">{icon("report")}</a></div></div>
  {page("home", home)}
  {page("codes", codes, button("Check Again", "check", " white"))}
  {page("live", live, record)}
  {page("history", history)}
  {page("files", files)}
  {page("changes", mods)}
  {page("guide", guide)}
  {page("settings", settings)}
  {floats}
  {ask}
</div></div>'''


UNTIL = {"en": "Mar 14", "de": "14. März", "es": "14 mar", "fr": "14 mars", "it": "14 mar", "nl": "14 mrt", "pl": "14 mar", "tr": "14 Mar", "uk": "14 бер.", "zh-Hans": "3月14日", "pt": "14 de mar.", "ru": "14 мар.", "ar": "14 مارس"}


def pieces(lang):
    """Four small pieces of the app for "Also in the box", in the order of its texts: files, backups, license and updates, menu bar"""
    w, _ = words(lang)
    icon = lambda k: f'<svg viewBox="0 0 24 24"><path d="{ICONS[k]}"/></svg>'
    file = lambda i, n, more="", cls="": f'<li{cls}>{icon(i)}<span><bdi>{n}</bdi>{more}</span></li>'
    copy = lambda n, car, when, cls: file("backup", n, f"<small><bdi>{car}</bdi></small>", f' class="{cls}"').replace("</li>", f"<time><bdi>{when}</bdi></time></li>")
    return (
        f'<div class="pane drop"><p>{icon("files")}<bdi>O:</bdi></p><ul>{file("key", "FORScan-license.key", cls=" class=new")}{file("backup", "BCM-original.abt")}{file("live", "Plugd-drive.csv")}</ul></div>',
        f'<div class="pane saves"><p>{w("Backups")}<b><i>{w("None yet")}</i><em>2</em></b></p><ul>{copy("BCM-original.abt", "Ford F-150 · 2021", "12:04", "one")}{copy("IPC-original.abt", "Ford F-150 · 2021", "12:06", "two")}</ul></div>',
        f'<div class="pane fresh"><p>{w("License")}<b>{w("Until %@", UNTIL[lang])}</b></p><div><span><bdi>FORScan <i>2.3.72</i><em>2.3.73</em></bdi></span><b>{w("Update to %@", "2.3.73")}</b>{icon("check")}</div><div><span>Plugd</span>{icon("check")}</div></div>',
        f'<div class="bar-menu"><p><svg class="mark" viewBox="0 0 22 14"><path d="M1.5 1.5h19l-3 11h-13zM6 4v2M8.5 4v2M11 4v2M13.5 4v2M16 4v2M7 8.5v2M9.5 8.5v2M12 8.5v2M15 8.5v2"/></svg><span>9:41</span></p>'
        f'<ul><li>{w("%@ connected", "ELM327 v1.5").replace("ELM327 v1.5", "<bdi>ELM327 v1.5</bdi>")}</li><li>{w("Car battery %@", "12.6 V").replace("12.6 V", "<bdi>12.6 V</bdi>")}</li><li class="pick">{w("Open FORScan")}</li><li>{w("Check Engine Codes")}</li><li>{w("Open Plugd")}</li></ul></div>')
