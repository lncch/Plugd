<!-- Written by tools/readmes.py. Edit the texts there, not here. -->
<p align="center"><img src="../docs/img/icon.png" width="96" alt="Plugd"></p>

<h1 align="center">Plugd</h1>

<p align="center">FORScan على الماك، مجانًا<br>تطبيق ماك يجهّز FORScan ويشغّله لك</p>

<p align="center"><a href="https://github.com/lncch/Plugd/releases/latest/download/Plugd.dmg"><b>تنزيل للماك</b></a><br>أجهزة Apple Silicon و Intel · نظام macOS 12 أو أحدث · قطعة USB أو Bluetooth أو Wi-Fi</p>

<p align="center"><a href="../README.md">English</a> · <b>العربية</b> · <a href="de.md">Deutsch</a> · <a href="es.md">Español</a> · <a href="fr.md">Français</a> · <a href="it.md">Italiano</a> · <a href="nl.md">Nederlands</a> · <a href="pl.md">Polski</a> · <a href="pt.md">Português</a> · <a href="ru.md">Русский</a> · <a href="tr.md">Türkçe</a> · <a href="uk.md">Українська</a> · <a href="zh-Hans.md">简体中文</a></p>

<p align="center"><img src="../docs/img/ar/hero.webp" width="100%" alt="Plugd: القراءات المباشرة, أعطال المحرك"></p>

<div dir="rtl">

صنعت هذا التطبيق لأني كنت أحتاج إلى لابتوب ويندوز كل مرة أريد فيها تشغيل ميزة أو إيقافها عبر FORScan. يعمل FORScan هنا عبر Wine، وهو برنامج مجاني يشغّل برامج ويندوز، ويتولّى Plugd التجهيز كله

إذا أعجبك فأعطه ⭐، فهذا يساعد غيرك من ملّاك فورد على إيجاده

</div>

<div dir="rtl">

## ماذا يفعل

- يثبّت Wine وينزّل FORScan من forscan.org
- يجد قطعة USB أو Bluetooth ويوصل FORScan بها. قطع Wi-Fi تضبطها من الإعدادات
- يوضّح لك ما إذا كان الماك والقطعة والسيارة متصلة، وماذا تفعل إن لم تكن كذلك
- يقرأ أعطال المحرك بدون فتح FORScan، ويشرح كل عطل بكلمات بسيطة، ويمسحها بعد تنبيهك
- **القراءات المباشرة**: اختر القراءات التي تريدها، واسحبها إلى المكان الذي تريده، وسجّلها في ملف CSV
- **السجل**: الأعطال ومسحها وضعف البطارية والنسخ الاحتياطية والرحلات المسجّلة، حسب التاريخ
- **تغييراتي**: قائمتك بإعدادات FORScan التي غيّرتها، مع القيمة القديمة والجديدة
- **مقارنة النسخ الاحتياطية**: يوضّح الإعدادات المختلفة وفي أي كمبيوتر من كمبيوترات السيارة
- ينبّهك إذا لم تكن لديك نسخة احتياطية أو كانت بطارية السيارة ضعيفة
- 13 لغة، مع الأميال و °F أو الكيلومترات و °C

</div>

<div dir="rtl">

## التثبيت

1. [نزّل Plugd.dmg](https://github.com/lncch/Plugd/releases/latest/download/Plugd.dmg)، وافتحه، واسحب Plugd إلى مجلد التطبيقات
2. افتح Plugd. فحصته Apple، فيفتح مثل أي تطبيق آخر
3. اضغط **تجهيز** ووافق على ترخيص FORScan. يستغرق ذلك دقيقتين تقريبًا وينزّل نحو 230 ميجابايت
4. وصّل القطعة واضغط **افتح FORScan**

تريد أعطال المحرك والقراءات المباشرة فقط؟ اضغط **ليس الآن، أريد قراءة أعطال المحرك فقط** في الخطوة 3

احفظ نسخة احتياطية قبل أي تغيير، وأبقِ شاحن البطارية موصولًا بالسيارة أثناء كتابة FORScan للإعدادات

يحدّث Plugd نفسه. عند صدور نسخة جديدة يخبرك، فاضغط **تحديث**

عبر Homebrew:

</div>

```sh
brew trust --cask lncch/tap/plugd && brew install --cask lncch/tap/plugd
```

<div dir="rtl">

## المساعدة

أسئلة أو ملاحظات: plugd@almoayyad.dev أو [افتح issue](https://github.com/lncch/Plugd/issues)

لا تنشر أبدًا سجل FORScan ولا ملفات As-Built، ففيها مفتاح ترخيصك ورقم هيكل سيارتك (VIN)

البناء من المصدر والمساهمة والرخصة: [README بالإنجليزية](../README.md#build-from-source)

لا صلة لتطبيق Plugd بـ FORScan ولا بفورد

</div>
