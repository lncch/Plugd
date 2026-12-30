<p align="center"><img src="docs/img/icon.png" width="96" alt="Plugd icon"></p>

<h1 align="center">Plugd</h1>

<p align="center">FORScan on a Mac, for free.<br>A native Mac app that sets up FORScan and runs it for you.</p>

<p align="center">
  <a href="https://github.com/lncch/Plugd/releases/latest"><img src="https://img.shields.io/github/v/release/lncch/Plugd" alt="Latest release"></a>
  <a href="https://github.com/lncch/Plugd/releases"><img src="https://img.shields.io/github/downloads/lncch/Plugd/total" alt="Downloads"></a>
  <a href="LICENSE"><img src="https://img.shields.io/github/license/lncch/Plugd" alt="License"></a>
  <img src="https://img.shields.io/badge/macOS-12%2B-black?logo=apple" alt="macOS 12 or later">
  <img src="https://img.shields.io/badge/native-Swift-F05138?logo=swift&logoColor=white" alt="Native Swift app">
  <a href="https://github.com/lncch/Plugd/stargazers"><img src="https://img.shields.io/github/stars/lncch/Plugd" alt="GitHub stars"></a>
</p>

<p align="center"><a href="https://github.com/lncch/Plugd/releases/latest/download/Plugd.dmg"><b>Download for Mac</b></a> · macOS 12+ · Apple Silicon or Intel · USB, Bluetooth or Wi-Fi OBD adapter</p>

<p align="center"><b>English</b> · <a href="readme/ar.md">العربية</a> · <a href="readme/de.md">Deutsch</a> · <a href="readme/es.md">Español</a> · <a href="readme/fr.md">Français</a> · <a href="readme/it.md">Italiano</a> · <a href="readme/nl.md">Nederlands</a> · <a href="readme/pl.md">Polski</a> · <a href="readme/pt.md">Português</a> · <a href="readme/ru.md">Русский</a> · <a href="readme/tr.md">Türkçe</a> · <a href="readme/uk.md">Українська</a> · <a href="readme/zh-Hans.md">简体中文</a></p>

<p align="center"><img src="docs/img/hero.webp" width="100%" alt="Plugd showing live readings from the car, with the engine codes window in front"></p>

I made this because every time I wanted to turn a feature on or off with FORScan I had to dig out a Windows laptop. The usual ways around that on a Mac cost money: CrossOver, or Parallels or downloading a whole VM.

It runs FORScan on my Mac through Wine (free software that runs Windows programs), and it does the annoying setup for you. You click Set Up, plug in your adapter, and click Open FORScan.

I've used it on my own car and it works.

If you like it, give it a ⭐. It helps other Ford owners find it.

## What it does

- Installs Wine and downloads FORScan from forscan.org
- Finds your USB OBD adapter, or a paired Bluetooth one, and connects FORScan to it. Wi-Fi adapters connect from Settings.
- Shows in the sidebar if your Mac, your adapter and your car are connected, and what to do when one is not
- Tells you when your USB adapter needs a driver, and links to it
- Gives FORScan a folder on your Mac (it shows up as drive O:) for license keys and As-Built backups
- Warns you when you don't have a backup yet, and labels each backup with the car it came from
- Compares two backups and shows which settings are different, and in which car computer (BdyCM, IPMA and others)
- Keeps your own list of the FORScan settings you changed, with the old and new values, so you can find them later
- Keeps your Mac awake while FORScan is open, and warns you when the car battery is low
- Reads engine codes without opening FORScan: what each code means, what the engine was doing when it was set, and which self-checks are done before an inspection
- Copies the codes as text for your mechanic, and clears them after a warning
- Shows live readings (RPM, speed, temperatures, fuel and more) while FORScan is closed. You pick the ones you want, drag them where you want them, and record them to a CSV file
- Keeps a history by date: codes, clears, low battery, backups and recorded drives with their graphs
- Keeps codes and history apart for each car, if you have more than one
- Speaks 13 languages, and shows miles and °F or kilometers and °C. You pick both in Settings
- Removes Wine and FORScan for you before you delete Plugd
- Lives in the menu bar if you want, and can start at login (macOS 13 or later)
- Tells you when a new FORScan version is out, and when your license runs out

## Install

1. [Download Plugd.dmg](https://github.com/lncch/Plugd/releases/latest/download/Plugd.dmg), open it, and drag Plugd into Applications.
2. Open it. Plugd is notarized by Apple, so it opens like any other app.
3. Click **Set Up** and accept FORScan's license. It takes about 2 minutes and downloads about 230 MB.
4. Plug in your adapter and click **Open FORScan**.

Only want engine codes and live readings? In step 3, click **Not now, only read engine codes**.

Back up before you change anything, and keep a battery charger on the car while FORScan writes.

From 0.3.5 on, Plugd updates itself. When a new version is out, it tells you; click **Update** and it installs and reopens. Older versions need one manual download of the latest release.

With Homebrew:

```sh
brew trust --cask lncch/tap/plugd && brew install --cask lncch/tap/plugd
```

Homebrew 7 and newer only load casks you trust, so the first command is needed once. On older Homebrew, run only the second.

Homebrew leaves updates to Plugd itself.

## Build from source

You need the Xcode command line tools (`xcode-select --install`), cmake (`brew install cmake`) and Python 3.

```sh
git clone https://github.com/lncch/Plugd.git
cd Plugd
./build.sh
```

The first build takes a few minutes, because it builds innoextract and downloads Sparkle. You get `Plugd.app`, signed only for your own Mac. `Plugd.app/Contents/MacOS/Plugd --self-test` runs the built-in tests.

While you work on the code, `QUICK=1 ./build.sh` is about four times faster. It builds only `Plugd.app`, for your Mac's own chip and without optimization.

## Contributing

Bug reports and ideas are welcome in [Issues](https://github.com/lncch/Plugd/issues). For a bigger change, open an issue first so we can agree on it.

Never paste or attach FORScan's log or your As-Built files. They hold your license key, your hardware ID and your VIN. Security problems go by email, see [SECURITY.md](SECURITY.md).

## License

Plugd is free software under the [GPL-3.0](LICENSE). Versions up to 0.3.7 are MIT. See [NOTICE](NOTICE).

Plugd is not made by, or linked to, FORScan or Ford. It ships none of FORScan's files: you download FORScan from forscan.org and accept its own license. Plugd also uses Wine, innoextract and Sparkle; [THIRD_PARTY.md](THIRD_PARTY.md) lists each one and its license.

## Contact

Questions or feedback: plugd@almoayyad.dev, or open an issue.

More projects coming. Follow me on [GitHub](https://github.com/lncch) or [X (@1lnch)](https://x.com/1lnch).
