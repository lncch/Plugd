<!-- Written by tools/readmes.py. Edit the texts there, not here. -->
<p align="center"><img src="../docs/img/icon.png" width="96" alt="Plugd"></p>

<h1 align="center">Plugd</h1>

<p align="center">FORScan en un Mac, gratis<br>Una app para Mac que configura FORScan y lo abre por ti</p>

<p align="center"><a href="https://github.com/lncch/Plugd/releases/latest/download/Plugd.dmg"><b>Descargar para Mac</b></a><br>Apple Silicon e Intel · macOS 12 o posterior · Adaptador USB, Bluetooth o Wi-Fi</p>

<p align="center"><a href="../README.md">English</a> · <a href="ar.md">العربية</a> · <a href="de.md">Deutsch</a> · <b>Español</b> · <a href="fr.md">Français</a> · <a href="it.md">Italiano</a> · <a href="nl.md">Nederlands</a> · <a href="pl.md">Polski</a> · <a href="pt.md">Português</a> · <a href="ru.md">Русский</a> · <a href="tr.md">Türkçe</a> · <a href="uk.md">Українська</a> · <a href="zh-Hans.md">简体中文</a></p>

<p align="center"><img src="../docs/img/es/hero.webp" width="100%" alt="Plugd: Lecturas en vivo, Códigos del motor"></p>

Hice Plugd porque cada vez que quería activar o desactivar una función con FORScan tenía que buscar un portátil con Windows. Aquí FORScan funciona con Wine, un programa gratuito que ejecuta programas de Windows, y Plugd se encarga de toda la configuración

Si te gusta, dale una ⭐. Así otros dueños de un Ford lo encuentran

## Qué hace

- Instala Wine y descarga FORScan de forscan.org
- Encuentra tu adaptador USB o Bluetooth y conecta FORScan a él. Los adaptadores Wi-Fi se configuran en Ajustes
- Muestra si tu Mac, el adaptador y el coche están conectados, y qué hacer si no lo están
- Lee los códigos del motor sin abrir FORScan, explica cada uno con palabras sencillas y los borra después de avisarte
- **Lecturas en vivo**: elige las lecturas que quieres ver, arrástralas donde quieras y grábalas en un archivo CSV
- **Historial**: códigos, borrados, batería baja, copias de seguridad y viajes grabados, por fecha
- **Mis cambios**: tu propia lista de los ajustes de FORScan que cambiaste, con el valor anterior y el nuevo
- **Comparar copias**: muestra qué ajustes son distintos y en qué módulo del coche
- Te avisa si aún no tienes una copia de seguridad o si la batería del coche está baja
- 13 idiomas, con millas y °F o kilómetros y °C

## Instalación

1. [Descarga Plugd.dmg](https://github.com/lncch/Plugd/releases/latest/download/Plugd.dmg), ábrelo y arrastra Plugd a Aplicaciones
2. Abre Plugd. Apple lo ha revisado, así que se abre como cualquier otra app
3. Haz clic en **Configurar** y acepta la licencia de FORScan. Tarda unos 2 minutos y descarga unos 230 MB
4. Conecta tu adaptador y haz clic en **Abrir FORScan**

¿Solo quieres los códigos del motor y las lecturas en vivo? En el paso 3, haz clic en **Ahora no, solo leer Códigos del motor**

Haz una copia de seguridad antes de cambiar nada y deja un cargador conectado a la batería mientras FORScan escribe

Plugd se actualiza solo. Cuando hay una versión nueva te avisa: haz clic en **Actualizar**

Con Homebrew:

```sh
brew trust --cask lncch/tap/plugd && brew install --cask lncch/tap/plugd
```

## Ayuda

Preguntas o comentarios: plugd@almoayyad.dev o [abre un issue](https://github.com/lncch/Plugd/issues)

Nunca publiques el registro de FORScan ni tus archivos As-Built. Contienen tu clave de licencia y tu número de bastidor (VIN)

Compilar el código, colaborar y licencia: [README en inglés](../README.md#build-from-source)

Plugd no tiene relación con FORScan ni con Ford
