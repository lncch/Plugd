<!-- Written by tools/readmes.py. Edit the texts there, not here. -->
<p align="center"><img src="../docs/img/icon.png" width="96" alt="Plugd"></p>

<h1 align="center">Plugd</h1>

<p align="center">FORScan на Mac, бесплатно<br>Приложение для Mac, которое настраивает FORScan и запускает его за вас</p>

<p align="center"><a href="https://github.com/lncch/Plugd/releases/latest/download/Plugd.dmg"><b>Скачать для Mac</b></a><br>Apple Silicon и Intel · macOS 12 или новее · Адаптер USB, Bluetooth или Wi-Fi</p>

<p align="center"><a href="../README.md">English</a> · <a href="ar.md">العربية</a> · <a href="de.md">Deutsch</a> · <a href="es.md">Español</a> · <a href="fr.md">Français</a> · <a href="it.md">Italiano</a> · <a href="nl.md">Nederlands</a> · <a href="pl.md">Polski</a> · <a href="pt.md">Português</a> · <b>Русский</b> · <a href="tr.md">Türkçe</a> · <a href="uk.md">Українська</a> · <a href="zh-Hans.md">简体中文</a></p>

<p align="center"><img src="../docs/img/ru/hero.webp" width="100%" alt="Plugd: Текущие показания, Коды двигателя"></p>

Plugd появился потому, что каждый раз, когда нужно было включить или выключить функцию через FORScan, приходилось искать ноутбук с Windows. Здесь FORScan работает через Wine, бесплатную программу для запуска программ Windows, а Plugd берёт на себя всю настройку

Если Plugd вам нравится, поставьте ⭐. Так его найдут другие владельцы Ford

## Что делает Plugd

- Устанавливает Wine и скачивает FORScan с forscan.org
- Находит ваш USB- или Bluetooth-адаптер и подключает к нему FORScan. Адаптеры Wi-Fi настраиваются в разделе «Настройки»
- Показывает, подключены ли Mac, адаптер и машина, и что делать, если нет
- Читает коды двигателя без запуска FORScan, объясняет каждый простыми словами и стирает их после предупреждения
- **Текущие показания**: выберите нужные показания, перетащите их куда удобно и запишите в файл CSV
- **История**: коды, сбросы, слабый аккумулятор, резервные копии и записанные поездки по датам
- **Мои изменения**: ваш собственный список изменённых настроек FORScan со старым и новым значением
- **Сравнение копий**: показывает, какие настройки отличаются и в каком блоке управления машины
- Предупреждает, если резервной копии ещё нет или аккумулятор машины слабый
- 13 языков, мили и °F или километры и °C

## Установка

1. [Скачайте Plugd.dmg](https://github.com/lncch/Plugd/releases/latest/download/Plugd.dmg), откройте его и перетащите Plugd в папку «Программы»
2. Откройте Plugd. Apple проверила приложение, поэтому оно открывается как любое другое
3. Нажмите **Настроить** и примите лицензию FORScan. Это займёт около 2 минут, скачается около 230 МБ
4. Подключите адаптер и нажмите **Открыть FORScan**

Нужны только коды двигателя и текущие показания? На шаге 3 нажмите **Не сейчас, только читать коды двигателя**

Сделайте резервную копию, прежде чем что-то менять, и держите аккумулятор подключённым к зарядному устройству, пока FORScan записывает данные

Plugd обновляется сам. Когда выйдет новая версия, он сообщит: нажмите **Обновить**

Через Homebrew:

```sh
brew trust --cask lncch/tap/plugd && brew install --cask lncch/tap/plugd
```

## Помощь

Вопросы и отзывы: plugd@almoayyad.dev или [создайте issue](https://github.com/lncch/Plugd/issues)

Никогда не публикуйте журнал FORScan и файлы As-Built. В них есть ваш лицензионный ключ и VIN

Сборка из исходного кода, участие и лицензия: [README на английском](../README.md#build-from-source)

Plugd не связан ни с FORScan, ни с Ford
