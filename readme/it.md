<!-- Written by tools/readmes.py. Edit the texts there, not here. -->
<p align="center"><img src="../docs/img/icon.png" width="96" alt="Plugd"></p>

<h1 align="center">Plugd</h1>

<p align="center">FORScan su Mac, gratis<br>Un’app per Mac che configura FORScan e lo avvia per te</p>

<p align="center"><a href="https://github.com/lncch/Plugd/releases/latest/download/Plugd.dmg"><b>Scarica per Mac</b></a><br>Apple Silicon e Intel · macOS 12 o successivo · adattatore USB, Bluetooth o Wi-Fi</p>

<p align="center"><a href="../README.md">English</a> · <a href="ar.md">العربية</a> · <a href="de.md">Deutsch</a> · <a href="es.md">Español</a> · <a href="fr.md">Français</a> · <b>Italiano</b> · <a href="nl.md">Nederlands</a> · <a href="pl.md">Polski</a> · <a href="pt.md">Português</a> · <a href="ru.md">Русский</a> · <a href="tr.md">Türkçe</a> · <a href="uk.md">Українська</a> · <a href="zh-Hans.md">简体中文</a></p>

<p align="center"><img src="../docs/img/it/hero.webp" width="100%" alt="Plugd: Letture in tempo reale, Codici motore"></p>

Ho creato Plugd perché ogni volta che volevo attivare o disattivare una funzione con FORScan dovevo cercare un portatile Windows. Qui FORScan funziona con Wine, un programma gratuito che esegue i programmi per Windows, e Plugd pensa a tutta la configurazione

Se ti piace, lascia una ⭐. Aiuta altri proprietari di Ford a trovarlo

## Cosa fa

- Installa Wine e scarica FORScan da forscan.org
- Trova il tuo adattatore USB o Bluetooth e ci collega FORScan. Gli adattatori Wi-Fi si configurano in Impostazioni
- Mostra se il Mac, l’adattatore e l’auto sono collegati, e cosa fare se non lo sono
- Legge i codici motore senza aprire FORScan, spiega ognuno con parole semplici e li cancella dopo un avviso
- **Letture in tempo reale**: scegli le letture che vuoi vedere, trascinale dove preferisci e registrale in un file CSV
- **Cronologia**: codici, cancellazioni, batteria scarica, backup e viaggi registrati, per data
- **Le mie modifiche**: il tuo elenco delle impostazioni di FORScan modificate, con il valore vecchio e quello nuovo
- **Confronta backup**: mostra quali impostazioni sono diverse e in quale centralina dell’auto
- Ti avvisa se non hai ancora un backup o se la batteria dell’auto è scarica
- 13 lingue, con miglia e °F o chilometri e °C

## Installazione

1. [Scarica Plugd.dmg](https://github.com/lncch/Plugd/releases/latest/download/Plugd.dmg), aprilo e trascina Plugd in Applicazioni
2. Apri Plugd. Apple l’ha controllato, quindi si apre come qualsiasi altra app
3. Fai clic su **Configura** e accetta la licenza di FORScan. Richiede circa 2 minuti e scarica circa 230 MB
4. Collega l’adattatore e fai clic su **Apri FORScan**

Vuoi solo i codici motore e le letture in tempo reale? Al passaggio 3 fai clic su **Non ora, leggi solo i codici motore**

Fai un backup prima di cambiare qualsiasi cosa e tieni un caricabatterie collegato all’auto mentre FORScan scrive

Plugd si aggiorna da solo. Quando esce una nuova versione ti avvisa: fai clic su **Aggiorna**

Con Homebrew:

```sh
brew trust --cask lncch/tap/plugd && brew install --cask lncch/tap/plugd
```

## Aiuto

Domande o commenti: plugd@almoayyad.dev o [apri una issue](https://github.com/lncch/Plugd/issues)

Non pubblicare mai il file di log di FORScan o i tuoi file As-Built. Contengono la chiave di licenza e il numero di telaio (VIN)

Compilare il codice, contribuire e licenza: [README in inglese](../README.md#build-from-source)

Plugd non è affiliato né a FORScan né a Ford
