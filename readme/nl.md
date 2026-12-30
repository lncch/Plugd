<!-- Written by tools/readmes.py. Edit the texts there, not here. -->
<p align="center"><img src="../docs/img/icon.png" width="96" alt="Plugd"></p>

<h1 align="center">Plugd</h1>

<p align="center">FORScan op een Mac, gratis<br>Een Mac-app die FORScan instelt en voor je opent</p>

<p align="center"><a href="https://github.com/lncch/Plugd/releases/latest/download/Plugd.dmg"><b>Download voor Mac</b></a><br>Apple Silicon en Intel · macOS 12 of nieuwer · adapter met USB, Bluetooth of wifi</p>

<p align="center"><a href="../README.md">English</a> · <a href="ar.md">العربية</a> · <a href="de.md">Deutsch</a> · <a href="es.md">Español</a> · <a href="fr.md">Français</a> · <a href="it.md">Italiano</a> · <b>Nederlands</b> · <a href="pl.md">Polski</a> · <a href="pt.md">Português</a> · <a href="ru.md">Русский</a> · <a href="tr.md">Türkçe</a> · <a href="uk.md">Українська</a> · <a href="zh-Hans.md">简体中文</a></p>

<p align="center"><img src="../docs/img/nl/hero.webp" width="100%" alt="Plugd: Live-metingen, Motorfoutcodes"></p>

Ik heb Plugd gemaakt omdat ik steeds een Windows-laptop moest zoeken als ik met FORScan een functie aan of uit wilde zetten. FORScan werkt hier via Wine, een gratis programma dat Windows-programma’s uitvoert, en Plugd regelt de hele installatie

Vind je Plugd fijn? Geef het een ⭐. Zo vinden andere Ford-rijders het ook

## Wat Plugd doet

- Installeert Wine en downloadt FORScan van forscan.org
- Vindt je USB- of Bluetooth-adapter en verbindt FORScan ermee. Wifi-adapters stel je in bij Instellingen
- Laat zien of je Mac, je adapter en je auto verbonden zijn, en wat je kunt doen als dat niet zo is
- Leest motorfoutcodes zonder FORScan te openen, legt elke code uit in gewone woorden en wist ze na een waarschuwing
- **Live-metingen**: kies de metingen die je wilt zien, sleep ze naar de gewenste plek en neem ze op in een CSV-bestand
- **Geschiedenis**: codes, gewiste codes, zwakke accu, back-ups en opgenomen ritten, per datum
- **Mijn wijzigingen**: je eigen lijst van gewijzigde FORScan-instellingen, met de oude en de nieuwe waarde
- **Vergelijk back-ups**: laat zien welke instellingen anders zijn en in welke regeleenheid van de auto
- Waarschuwt je als je nog geen back-up hebt of als de accu van de auto zwak is
- 13 talen, met mijlen en °F of kilometers en °C

## Installeren

1. [Download Plugd.dmg](https://github.com/lncch/Plugd/releases/latest/download/Plugd.dmg), open het en sleep Plugd naar Apps
2. Open Plugd. Apple heeft de app gecontroleerd, dus hij opent zoals elke andere app
3. Klik op **Instellen** en accepteer de licentie van FORScan. Dit duurt ongeveer 2 minuten en er wordt ongeveer 230 MB gedownload
4. Sluit je adapter aan en klik op **FORScan openen**

Wil je alleen motorfoutcodes en live-metingen? Klik bij stap 3 op **Niet nu, alleen motorfoutcodes lezen**

Maak een back-up voordat je iets wijzigt en houd een acculader aangesloten terwijl FORScan schrijft

Plugd werkt zichzelf bij. Als er een nieuwe versie is, laat het dat weten: klik dan op **Werk bij**

Met Homebrew:

```sh
brew trust --cask lncch/tap/plugd && brew install --cask lncch/tap/plugd
```

## Hulp

Vragen of feedback: plugd@almoayyad.dev of [open een issue](https://github.com/lncch/Plugd/issues)

Plaats nooit het logbestand van FORScan of je As-Built-bestanden online. Daarin staan je licentiesleutel en je chassisnummer (VIN)

Zelf bouwen, meehelpen en licentie: [README in het Engels](../README.md#build-from-source)

Plugd is niet verbonden aan FORScan of Ford
