<!-- Written by tools/readmes.py. Edit the texts there, not here. -->
<p align="center"><img src="../docs/img/icon.png" width="96" alt="Plugd"></p>

<h1 align="center">Plugd</h1>

<p align="center">FORScan auf dem Mac, kostenlos<br>Eine Mac-App, die FORScan einrichtet und für dich startet</p>

<p align="center"><a href="https://github.com/lncch/Plugd/releases/latest/download/Plugd.dmg"><b>Für Mac laden</b></a><br>Apple Silicon und Intel · macOS 12 oder neuer · Adapter mit USB, Bluetooth oder WLAN</p>

<p align="center"><a href="../README.md">English</a> · <a href="ar.md">العربية</a> · <b>Deutsch</b> · <a href="es.md">Español</a> · <a href="fr.md">Français</a> · <a href="it.md">Italiano</a> · <a href="nl.md">Nederlands</a> · <a href="pl.md">Polski</a> · <a href="pt.md">Português</a> · <a href="ru.md">Русский</a> · <a href="tr.md">Türkçe</a> · <a href="uk.md">Українська</a> · <a href="zh-Hans.md">简体中文</a></p>

<p align="center"><img src="../docs/img/de/hero.webp" width="100%" alt="Plugd: Live-Werte, Fehlercodes"></p>

Ich habe Plugd gemacht, weil ich jedes Mal einen Windows-Laptop suchen musste, wenn ich mit FORScan eine Funktion ein- oder ausschalten wollte. FORScan läuft hier über Wine, ein kostenloses Programm, das Windows-Programme ausführt. Plugd übernimmt die ganze Einrichtung

Wenn dir Plugd gefällt, gib ihm einen ⭐. So finden es andere Ford-Fahrer leichter

## Was Plugd macht

- Installiert Wine und lädt FORScan von forscan.org herunter
- Findet deinen USB- oder Bluetooth-Adapter und verbindet FORScan damit. WLAN-Adapter richtest du in den Einstellungen ein
- Zeigt, ob Mac, Adapter und Auto verbunden sind und was zu tun ist, wenn nicht
- Liest Fehlercodes, ohne FORScan zu öffnen, erklärt jeden in einfachen Worten und löscht sie nach einer Warnung
- **Live-Werte**: Wähle die Werte aus, die du sehen willst, zieh sie dorthin, wo du sie haben willst, und zeichne sie als CSV-Datei auf
- **Verlauf**: Codes, Löschungen, schwache Batterie, Backups und aufgezeichnete Fahrten nach Datum
- **Meine Änderungen**: deine eigene Liste der geänderten FORScan-Einstellungen mit altem und neuem Wert
- **Backups vergleichen**: zeigt, welche Einstellungen anders sind und in welchem Steuergerät
- Warnt dich, wenn noch ein Backup fehlt oder die Autobatterie schwach ist
- 13 Sprachen, dazu Meilen und °F oder Kilometer und °C

## Installation

1. [Lade Plugd.dmg herunter](https://github.com/lncch/Plugd/releases/latest/download/Plugd.dmg), öffne die Datei und zieh Plugd in den Ordner Programme
2. Öffne Plugd. Apple hat die App geprüft, sie öffnet sich also wie jede andere
3. Klicke auf **Einrichten** und akzeptiere die Lizenz von FORScan. Das dauert etwa 2 Minuten, dabei werden rund 230 MB geladen
4. Schließe deinen Adapter an und klicke auf **FORScan öffnen**

Du willst nur Fehlercodes und Live-Werte? Klicke bei Schritt 3 auf **Nicht jetzt, nur Fehlercodes lesen**

Mach ein Backup, bevor du etwas änderst, und lass ein Ladegerät am Auto, während FORScan schreibt

Plugd aktualisiert sich selbst. Gibt es eine neue Version, sagt es Bescheid: Klicke dann auf **Aktualisieren**

Mit Homebrew:

```sh
brew trust --cask lncch/tap/plugd && brew install --cask lncch/tap/plugd
```

## Hilfe

Fragen oder Feedback: plugd@almoayyad.dev oder [öffne ein Issue](https://github.com/lncch/Plugd/issues)

Veröffentliche nie das FORScan-Protokoll oder deine As-Built-Dateien. Darin stehen dein Lizenzschlüssel und deine Fahrgestellnummer (VIN)

Selbst bauen, mitmachen und Lizenz: [README auf Englisch](../README.md#build-from-source)

Plugd gehört weder zu FORScan noch zu Ford
