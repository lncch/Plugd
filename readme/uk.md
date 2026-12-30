<!-- Written by tools/readmes.py. Edit the texts there, not here. -->
<p align="center"><img src="../docs/img/icon.png" width="96" alt="Plugd"></p>

<h1 align="center">Plugd</h1>

<p align="center">FORScan на Mac, безкоштовно<br>Застосунок для Mac, який налаштовує FORScan і запускає його за вас</p>

<p align="center"><a href="https://github.com/lncch/Plugd/releases/latest/download/Plugd.dmg"><b>Завантажити для Mac</b></a><br>Apple Silicon та Intel · macOS 12 або новіша · адаптер USB, Bluetooth або Wi-Fi</p>

<p align="center"><a href="../README.md">English</a> · <a href="ar.md">العربية</a> · <a href="de.md">Deutsch</a> · <a href="es.md">Español</a> · <a href="fr.md">Français</a> · <a href="it.md">Italiano</a> · <a href="nl.md">Nederlands</a> · <a href="pl.md">Polski</a> · <a href="pt.md">Português</a> · <a href="ru.md">Русский</a> · <a href="tr.md">Türkçe</a> · <b>Українська</b> · <a href="zh-Hans.md">简体中文</a></p>

<p align="center"><img src="../docs/img/uk/hero.webp" width="100%" alt="Plugd: Поточні показники, Коди двигуна"></p>

Plugd з’явився тому, що щоразу, коли треба було ввімкнути чи вимкнути функцію через FORScan, доводилося шукати ноутбук із Windows. Тут FORScan працює через Wine, безкоштовну програму для запуску програм Windows, а Plugd бере на себе все налаштування

Якщо Plugd вам подобається, поставте ⭐. Так його знайдуть інші власники Ford

## Що робить Plugd

- Встановлює Wine і завантажує FORScan із forscan.org
- Знаходить ваш USB- або Bluetooth-адаптер і підключає до нього FORScan. Адаптери Wi-Fi налаштовуються в розділі «Параметри»
- Показує, чи підключені Mac, адаптер і авто, і що робити, якщо ні
- Зчитує коди двигуна без запуску FORScan, пояснює кожен простими словами й стирає їх після попередження
- **Поточні показники**: виберіть потрібні показники, перетягніть їх куди зручно й запишіть у файл CSV
- **Історія**: коди, стирання, слабкий акумулятор, резервні копії та записані поїздки за датами
- **Мої зміни**: ваш власний список змінених параметрів FORScan зі старим і новим значенням
- **Порівняти резервні копії**: показує, які параметри відрізняються і в якому блоці керування авто
- Попереджає, якщо резервної копії ще немає або акумулятор авто слабкий
- 13 мов, милі й °F або кілометри й °C

## Встановлення

1. [Завантажте Plugd.dmg](https://github.com/lncch/Plugd/releases/latest/download/Plugd.dmg), відкрийте його й перетягніть Plugd у папку «Програми»
2. Відкрийте Plugd. Apple перевірила застосунок, тому він відкривається як будь-який інший
3. Натисніть **Налаштувати** і прийміть ліцензію FORScan. Це займе близько 2 хвилин, завантажиться близько 230 МБ
4. Підключіть адаптер і натисніть **Відкрити FORScan**

Потрібні лише коди двигуна та поточні показники? На кроці 3 натисніть **Не зараз, лише зчитати коди двигуна**

Зробіть резервну копію, перш ніж щось змінювати, і тримайте акумулятор підключеним до зарядного пристрою, поки FORScan записує дані

Plugd оновлюється сам. Коли вийде нова версія, він повідомить: натисніть **Оновити**

Через Homebrew:

```sh
brew trust --cask lncch/tap/plugd && brew install --cask lncch/tap/plugd
```

## Допомога

Запитання й відгуки: plugd@almoayyad.dev або [створіть issue](https://github.com/lncch/Plugd/issues)

Ніколи не публікуйте журнал FORScan і файли As-Built. У них є ваш ліцензійний ключ і VIN

Збірка з вихідного коду, участь у розробці та ліцензія: [README англійською](../README.md#build-from-source)

Plugd не пов’язаний ні з FORScan, ні з Ford
