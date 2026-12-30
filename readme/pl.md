<!-- Written by tools/readmes.py. Edit the texts there, not here. -->
<p align="center"><img src="../docs/img/icon.png" width="96" alt="Plugd"></p>

<h1 align="center">Plugd</h1>

<p align="center">FORScan na Macu, za darmo<br>Aplikacja na Maca, która konfiguruje FORScan i uruchamia go za ciebie</p>

<p align="center"><a href="https://github.com/lncch/Plugd/releases/latest/download/Plugd.dmg"><b>Pobierz na Maca</b></a><br>Apple Silicon i Intel · macOS 12 lub nowszy · adapter USB, Bluetooth lub Wi-Fi</p>

<p align="center"><a href="../README.md">English</a> · <a href="ar.md">العربية</a> · <a href="de.md">Deutsch</a> · <a href="es.md">Español</a> · <a href="fr.md">Français</a> · <a href="it.md">Italiano</a> · <a href="nl.md">Nederlands</a> · <b>Polski</b> · <a href="pt.md">Português</a> · <a href="ru.md">Русский</a> · <a href="tr.md">Türkçe</a> · <a href="uk.md">Українська</a> · <a href="zh-Hans.md">简体中文</a></p>

<p align="center"><img src="../docs/img/pl/hero.webp" width="100%" alt="Plugd: Odczyty na żywo, Kody silnika"></p>

Plugd powstał, bo za każdym razem, gdy trzeba było włączyć lub wyłączyć jakąś funkcję w FORScan, potrzebny był laptop z Windows. Tutaj FORScan działa przez Wine, darmowy program uruchamiający programy Windows, a Plugd zajmuje się całą konfiguracją

Jeśli Plugd ci się podoba, daj mu ⭐. Dzięki temu znajdą go inni właściciele Fordów

## Co robi Plugd

- Instaluje Wine i pobiera FORScan z forscan.org
- Znajduje adapter USB lub Bluetooth i łączy z nim FORScan. Adaptery Wi-Fi ustawisz w sekcji Ustawienia
- Pokazuje, czy Mac, adapter i auto są połączone, i co zrobić, gdy nie są
- Odczytuje kody silnika bez otwierania FORScan, wyjaśnia każdy prostymi słowami i kasuje je po ostrzeżeniu
- **Odczyty na żywo**: wybierz odczyty, które chcesz widzieć, przeciągnij je w wybrane miejsce i zapisz do pliku CSV
- **Historia**: kody, kasowania, słaby akumulator, kopie zapasowe i nagrane przejazdy według daty
- **Moje zmiany**: twoja lista zmienionych ustawień FORScan ze starą i nową wartością
- **Porównaj kopie zapasowe**: pokazuje, które ustawienia się różnią i w którym sterowniku auta
- Ostrzega, gdy nie masz jeszcze kopii zapasowej albo gdy akumulator auta jest słaby
- 13 języków, mile i °F albo kilometry i °C

## Instalacja

1. [Pobierz Plugd.dmg](https://github.com/lncch/Plugd/releases/latest/download/Plugd.dmg), otwórz go i przeciągnij Plugd do folderu Aplikacje
2. Otwórz Plugd. Apple sprawdziło tę aplikację, więc otwiera się jak każda inna
3. Kliknij **Skonfiguruj** i zaakceptuj licencję FORScan. Trwa to około 2 minut i pobiera około 230 MB
4. Podłącz adapter i kliknij **Otwórz FORScan**

Chcesz tylko kody silnika i odczyty na żywo? W kroku 3 kliknij **Nie teraz, tylko odczytaj kody silnika**

Zrób kopię zapasową, zanim coś zmienisz, i trzymaj prostownik podłączony do akumulatora, gdy FORScan zapisuje zmiany

Plugd aktualizuje się sam. Gdy pojawi się nowa wersja, da ci znać: kliknij **Uaktualnij**

Przez Homebrew:

```sh
brew trust --cask lncch/tap/plugd && brew install --cask lncch/tap/plugd
```

## Pomoc

Pytania lub uwagi: plugd@almoayyad.dev albo [otwórz issue](https://github.com/lncch/Plugd/issues)

Nigdy nie publikuj dziennika FORScan ani swoich plików As-Built. Zawierają klucz licencji i numer VIN

Kompilacja, współpraca i licencja: [README po angielsku](../README.md#build-from-source)

Plugd nie jest powiązany z FORScan ani z Fordem
