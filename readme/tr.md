<!-- Written by tools/readmes.py. Edit the texts there, not here. -->
<p align="center"><img src="../docs/img/icon.png" width="96" alt="Plugd"></p>

<h1 align="center">Plugd</h1>

<p align="center">Mac'te FORScan, ücretsiz<br>FORScan'ı kuran ve senin için çalıştıran bir Mac uygulaması</p>

<p align="center"><a href="https://github.com/lncch/Plugd/releases/latest/download/Plugd.dmg"><b>Mac için indir</b></a><br>Apple Silicon ve Intel · macOS 12 veya üzeri · USB, Bluetooth veya Wi-Fi adaptörü</p>

<p align="center"><a href="../README.md">English</a> · <a href="ar.md">العربية</a> · <a href="de.md">Deutsch</a> · <a href="es.md">Español</a> · <a href="fr.md">Français</a> · <a href="it.md">Italiano</a> · <a href="nl.md">Nederlands</a> · <a href="pl.md">Polski</a> · <a href="pt.md">Português</a> · <a href="ru.md">Русский</a> · <b>Türkçe</b> · <a href="uk.md">Українська</a> · <a href="zh-Hans.md">简体中文</a></p>

<p align="center"><img src="../docs/img/tr/hero.webp" width="100%" alt="Plugd: Canlı değerler, Motor kodları"></p>

Plugd'ı yaptım çünkü FORScan ile bir özelliği açıp kapatmak istediğim her seferde bir Windows dizüstü bilgisayar bulmam gerekiyordu. Burada FORScan, Windows programlarını çalıştıran ücretsiz bir program olan Wine ile çalışır. Bütün kurulumu Plugd yapar

Beğendiysen bir ⭐ ver. Diğer Ford sahiplerinin bulmasına yardımcı olur

## Neler yapar

- Wine'ı kurar ve FORScan'ı forscan.org'dan indirir
- USB veya Bluetooth adaptörünü bulur ve FORScan'ı ona bağlar. Wi-Fi adaptörleri Ayarlar sayfasından ayarlanır
- Mac'in, adaptörün ve aracın bağlı olup olmadığını, bağlı değilse ne yapacağını gösterir
- FORScan'ı açmadan motor kodlarını okur, her birini basit sözcüklerle açıklar ve seni uyardıktan sonra siler
- **Canlı değerler**: görmek istediğin değerleri seç, istediğin yere sürükle ve CSV dosyasına kaydet
- **Geçmiş**: kodlar, silmeler, zayıf akü, yedekler ve kaydedilen sürüşler, tarihe göre
- **Değişikliklerim**: değiştirdiğin FORScan ayarlarının eski ve yeni değerleriyle kendi listen
- **Yedekleri karşılaştır**: hangi ayarların farklı olduğunu ve aracın hangi modülünde olduğunu gösterir
- Henüz yedeğin yoksa veya aracın aküsü zayıfsa seni uyarır
- 13 dil, mil ve °F veya kilometre ve °C

## Kurulum

1. [Plugd.dmg dosyasını indir](https://github.com/lncch/Plugd/releases/latest/download/Plugd.dmg), aç ve Plugd'ı Uygulamalar klasörüne sürükle
2. Plugd'ı aç. Apple uygulamayı denetledi, bu yüzden diğer uygulamalar gibi açılır
3. **Kur** düğmesine tıkla ve FORScan lisansını kabul et. Yaklaşık 2 dakika sürer ve yaklaşık 230 MB indirir
4. Adaptörünü tak ve **FORScan'ı aç** düğmesine tıkla

Yalnızca motor kodlarını ve canlı değerleri mi istiyorsun? 3. adımda **Şimdi değil, yalnızca motor kodlarını oku** seçeneğine tıkla

Bir şey değiştirmeden önce yedek al ve FORScan yazarken aküye bağlı bir şarj cihazı bulundur

Plugd kendini günceller. Yeni sürüm çıktığında haber verir: **Güncelle** düğmesine tıkla

Homebrew ile:

```sh
brew trust --cask lncch/tap/plugd && brew install --cask lncch/tap/plugd
```

## Yardım

Soru veya görüşlerin için: plugd@almoayyad.dev ya da [bir issue aç](https://github.com/lncch/Plugd/issues)

FORScan günlüğünü veya As-Built dosyalarını asla paylaşma. İçlerinde lisans anahtarın ve şasi numaran (VIN) var

Kaynaktan derleme, katkı ve lisans: [İngilizce README](../README.md#build-from-source)

Plugd'ın FORScan veya Ford ile bir bağlantısı yoktur
