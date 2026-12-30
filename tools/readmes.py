#!/usr/bin/env python3
"""Writes readme/<language>.md and the language links in README.md: python3 tools/readmes.py
Names of buttons and pages in {braces} come from the app's own translations."""
import json, os, re, sys

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
sys.path[:0] = [os.path.join(ROOT, "tools"), os.path.join(ROOT, "tools", "site")]
from build import pages, NAMES
from strings import AR

DMG = "https://github.com/lncch/Plugd/releases/latest/download/Plugd.dmg"
APP = dict(setup="Set Up", open="Open FORScan", only="Not now, only read engine codes", settings="Settings", live="Live readings",
           history="History", changes="My changes", compare="Compare Backups", update="Update")
ORDER = ["en", "ar", "de", "es", "fr", "it", "nl", "pl", "pt", "ru", "tr", "uk", "zh-Hans"]

# tag, what it is, why, star | does, its lines | install, its steps, only codes, back up, updates, Homebrew | help, private files, code, not linked
T = {
"ar": ("FORScan على الماك، مجانًا", "تطبيق ماك يجهّز FORScan ويشغّله لك",
 "صنعت هذا التطبيق لأني كنت أحتاج إلى لابتوب ويندوز كل مرة أريد فيها تشغيل ميزة أو إيقافها عبر FORScan. يعمل FORScan هنا عبر Wine، وهو برنامج مجاني يشغّل برامج ويندوز، ويتولّى Plugd التجهيز كله",
 "إذا أعجبك فأعطه ⭐، فهذا يساعد غيرك من ملّاك فورد على إيجاده",
 "ماذا يفعل", [
 "يثبّت Wine وينزّل FORScan من forscan.org",
 "يجد قطعة USB أو Bluetooth ويوصل FORScan بها. قطع Wi-Fi تضبطها من {settings}",
 "يوضّح لك ما إذا كان الماك والقطعة والسيارة متصلة، وماذا تفعل إن لم تكن كذلك",
 "يقرأ أعطال المحرك بدون فتح FORScan، ويشرح كل عطل بكلمات بسيطة، ويمسحها بعد تنبيهك",
 "{live}: اختر القراءات التي تريدها، واسحبها إلى المكان الذي تريده، وسجّلها في ملف CSV",
 "{history}: الأعطال ومسحها وضعف البطارية والنسخ الاحتياطية والرحلات المسجّلة، حسب التاريخ",
 "{changes}: قائمتك بإعدادات FORScan التي غيّرتها، مع القيمة القديمة والجديدة",
 "{compare}: يوضّح الإعدادات المختلفة وفي أي كمبيوتر من كمبيوترات السيارة",
 "ينبّهك إذا لم تكن لديك نسخة احتياطية أو كانت بطارية السيارة ضعيفة",
 "13 لغة، مع الأميال و °F أو الكيلومترات و °C"],
 "التثبيت", ["[نزّل Plugd.dmg]({dmg})، وافتحه، واسحب Plugd إلى مجلد التطبيقات", "افتح Plugd. فحصته Apple، فيفتح مثل أي تطبيق آخر", "اضغط {setup} ووافق على ترخيص FORScan. يستغرق ذلك دقيقتين تقريبًا وينزّل نحو 230 ميجابايت", "وصّل القطعة واضغط {open}"],
 "تريد أعطال المحرك والقراءات المباشرة فقط؟ اضغط {only} في الخطوة 3",
 "احفظ نسخة احتياطية قبل أي تغيير، وأبقِ شاحن البطارية موصولًا بالسيارة أثناء كتابة FORScan للإعدادات",
 "يحدّث Plugd نفسه. عند صدور نسخة جديدة يخبرك، فاضغط {update}", "عبر Homebrew:",
 "المساعدة", "لا تنشر أبدًا سجل FORScan ولا ملفات As-Built، ففيها مفتاح ترخيصك ورقم هيكل سيارتك (VIN)", "البناء من المصدر والمساهمة والرخصة: [README بالإنجليزية](../README.md#build-from-source)",
 "أسئلة أو ملاحظات: plugd@almoayyad.dev أو [افتح issue](https://github.com/lncch/Plugd/issues)", "لا صلة لتطبيق Plugd بـ FORScan ولا بفورد"),
"de": ("FORScan auf dem Mac, kostenlos", "Eine Mac-App, die FORScan einrichtet und für dich startet",
 "Ich habe Plugd gemacht, weil ich jedes Mal einen Windows-Laptop suchen musste, wenn ich mit FORScan eine Funktion ein- oder ausschalten wollte. FORScan läuft hier über Wine, ein kostenloses Programm, das Windows-Programme ausführt. Plugd übernimmt die ganze Einrichtung",
 "Wenn dir Plugd gefällt, gib ihm einen ⭐. So finden es andere Ford-Fahrer leichter",
 "Was Plugd macht", [
 "Installiert Wine und lädt FORScan von forscan.org herunter",
 "Findet deinen USB- oder Bluetooth-Adapter und verbindet FORScan damit. WLAN-Adapter richtest du in den {settings} ein",
 "Zeigt, ob Mac, Adapter und Auto verbunden sind und was zu tun ist, wenn nicht",
 "Liest Fehlercodes, ohne FORScan zu öffnen, erklärt jeden in einfachen Worten und löscht sie nach einer Warnung",
 "{live}: Wähle die Werte aus, die du sehen willst, zieh sie dorthin, wo du sie haben willst, und zeichne sie als CSV-Datei auf",
 "{history}: Codes, Löschungen, schwache Batterie, Backups und aufgezeichnete Fahrten nach Datum",
 "{changes}: deine eigene Liste der geänderten FORScan-Einstellungen mit altem und neuem Wert",
 "{compare}: zeigt, welche Einstellungen anders sind und in welchem Steuergerät",
 "Warnt dich, wenn noch ein Backup fehlt oder die Autobatterie schwach ist",
 "13 Sprachen, dazu Meilen und °F oder Kilometer und °C"],
 "Installation", ["[Lade Plugd.dmg herunter]({dmg}), öffne die Datei und zieh Plugd in den Ordner Programme", "Öffne Plugd. Apple hat die App geprüft, sie öffnet sich also wie jede andere", "Klicke auf {setup} und akzeptiere die Lizenz von FORScan. Das dauert etwa 2 Minuten, dabei werden rund 230 MB geladen", "Schließe deinen Adapter an und klicke auf {open}"],
 "Du willst nur Fehlercodes und Live-Werte? Klicke bei Schritt 3 auf {only}",
 "Mach ein Backup, bevor du etwas änderst, und lass ein Ladegerät am Auto, während FORScan schreibt",
 "Plugd aktualisiert sich selbst. Gibt es eine neue Version, sagt es Bescheid: Klicke dann auf {update}", "Mit Homebrew:",
 "Hilfe", "Veröffentliche nie das FORScan-Protokoll oder deine As-Built-Dateien. Darin stehen dein Lizenzschlüssel und deine Fahrgestellnummer (VIN)", "Selbst bauen, mitmachen und Lizenz: [README auf Englisch](../README.md#build-from-source)",
 "Fragen oder Feedback: plugd@almoayyad.dev oder [öffne ein Issue](https://github.com/lncch/Plugd/issues)", "Plugd gehört weder zu FORScan noch zu Ford"),
"es": ("FORScan en un Mac, gratis", "Una app para Mac que configura FORScan y lo abre por ti",
 "Hice Plugd porque cada vez que quería activar o desactivar una función con FORScan tenía que buscar un portátil con Windows. Aquí FORScan funciona con Wine, un programa gratuito que ejecuta programas de Windows, y Plugd se encarga de toda la configuración",
 "Si te gusta, dale una ⭐. Así otros dueños de un Ford lo encuentran",
 "Qué hace", [
 "Instala Wine y descarga FORScan de forscan.org",
 "Encuentra tu adaptador USB o Bluetooth y conecta FORScan a él. Los adaptadores Wi-Fi se configuran en {settings}",
 "Muestra si tu Mac, el adaptador y el coche están conectados, y qué hacer si no lo están",
 "Lee los códigos del motor sin abrir FORScan, explica cada uno con palabras sencillas y los borra después de avisarte",
 "{live}: elige las lecturas que quieres ver, arrástralas donde quieras y grábalas en un archivo CSV",
 "{history}: códigos, borrados, batería baja, copias de seguridad y viajes grabados, por fecha",
 "{changes}: tu propia lista de los ajustes de FORScan que cambiaste, con el valor anterior y el nuevo",
 "{compare}: muestra qué ajustes son distintos y en qué módulo del coche",
 "Te avisa si aún no tienes una copia de seguridad o si la batería del coche está baja",
 "13 idiomas, con millas y °F o kilómetros y °C"],
 "Instalación", ["[Descarga Plugd.dmg]({dmg}), ábrelo y arrastra Plugd a Aplicaciones", "Abre Plugd. Apple lo ha revisado, así que se abre como cualquier otra app", "Haz clic en {setup} y acepta la licencia de FORScan. Tarda unos 2 minutos y descarga unos 230 MB", "Conecta tu adaptador y haz clic en {open}"],
 "¿Solo quieres los códigos del motor y las lecturas en vivo? En el paso 3, haz clic en {only}",
 "Haz una copia de seguridad antes de cambiar nada y deja un cargador conectado a la batería mientras FORScan escribe",
 "Plugd se actualiza solo. Cuando hay una versión nueva te avisa: haz clic en {update}", "Con Homebrew:",
 "Ayuda", "Nunca publiques el registro de FORScan ni tus archivos As-Built. Contienen tu clave de licencia y tu número de bastidor (VIN)", "Compilar el código, colaborar y licencia: [README en inglés](../README.md#build-from-source)",
 "Preguntas o comentarios: plugd@almoayyad.dev o [abre un issue](https://github.com/lncch/Plugd/issues)", "Plugd no tiene relación con FORScan ni con Ford"),
"fr": ("FORScan sur Mac, gratuitement", "Une app Mac qui configure FORScan et le lance pour vous",
 "J’ai créé Plugd parce que je devais ressortir un PC Windows chaque fois que je voulais activer ou désactiver une fonction avec FORScan. Ici, FORScan fonctionne grâce à Wine, un logiciel gratuit qui exécute les programmes Windows, et Plugd s’occupe de toute la configuration",
 "Si Plugd vous plaît, donnez-lui une ⭐. Cela aide d’autres propriétaires de Ford à le trouver",
 "Ce que fait Plugd", [
 "Installe Wine et télécharge FORScan depuis forscan.org",
 "Trouve votre adaptateur USB ou Bluetooth et y connecte FORScan. Les adaptateurs Wi-Fi se configurent dans {settings}",
 "Montre si votre Mac, l’adaptateur et la voiture sont connectés, et quoi faire si ce n’est pas le cas",
 "Lit les codes moteur sans ouvrir FORScan, explique chacun avec des mots simples et les efface après un avertissement",
 "{live} : choisissez les mesures à afficher, faites-les glisser où vous voulez et enregistrez-les dans un fichier CSV",
 "{history} : codes, effacements, batterie faible, sauvegardes et trajets enregistrés, par date",
 "{changes} : votre propre liste des réglages FORScan modifiés, avec l’ancienne et la nouvelle valeur",
 "{compare} : montre quels réglages sont différents et dans quel calculateur de la voiture",
 "Vous prévient s’il n’y a pas encore de sauvegarde ou si la batterie de la voiture est faible",
 "13 langues, avec miles et °F ou kilomètres et °C"],
 "Installation", ["[Téléchargez Plugd.dmg]({dmg}), ouvrez-le et faites glisser Plugd dans Applications", "Ouvrez Plugd. Apple l’a vérifié, il s’ouvre donc comme n’importe quelle app", "Cliquez sur {setup} et acceptez la licence de FORScan. Cela prend environ 2 minutes et télécharge environ 230 Mo", "Branchez votre adaptateur et cliquez sur {open}"],
 "Vous voulez seulement les codes moteur et les mesures en direct ? À l’étape 3, cliquez sur {only}",
 "Faites une sauvegarde avant de changer quoi que ce soit et laissez un chargeur sur la batterie pendant que FORScan écrit",
 "Plugd se met à jour tout seul. Quand une nouvelle version sort, il vous prévient : cliquez sur {update}", "Avec Homebrew :",
 "Aide", "Ne publiez jamais le journal de FORScan ni vos fichiers As-Built. Ils contiennent votre clé de licence et votre numéro de châssis (VIN)", "Compiler le code, contribuer et licence : [README en anglais](../README.md#build-from-source)",
 "Questions ou avis : plugd@almoayyad.dev ou [ouvrez une issue](https://github.com/lncch/Plugd/issues)", "Plugd n’est lié ni à FORScan ni à Ford"),
"it": ("FORScan su Mac, gratis", "Un’app per Mac che configura FORScan e lo avvia per te",
 "Ho creato Plugd perché ogni volta che volevo attivare o disattivare una funzione con FORScan dovevo cercare un portatile Windows. Qui FORScan funziona con Wine, un programma gratuito che esegue i programmi per Windows, e Plugd pensa a tutta la configurazione",
 "Se ti piace, lascia una ⭐. Aiuta altri proprietari di Ford a trovarlo",
 "Cosa fa", [
 "Installa Wine e scarica FORScan da forscan.org",
 "Trova il tuo adattatore USB o Bluetooth e ci collega FORScan. Gli adattatori Wi-Fi si configurano in {settings}",
 "Mostra se il Mac, l’adattatore e l’auto sono collegati, e cosa fare se non lo sono",
 "Legge i codici motore senza aprire FORScan, spiega ognuno con parole semplici e li cancella dopo un avviso",
 "{live}: scegli le letture che vuoi vedere, trascinale dove preferisci e registrale in un file CSV",
 "{history}: codici, cancellazioni, batteria scarica, backup e viaggi registrati, per data",
 "{changes}: il tuo elenco delle impostazioni di FORScan modificate, con il valore vecchio e quello nuovo",
 "{compare}: mostra quali impostazioni sono diverse e in quale centralina dell’auto",
 "Ti avvisa se non hai ancora un backup o se la batteria dell’auto è scarica",
 "13 lingue, con miglia e °F o chilometri e °C"],
 "Installazione", ["[Scarica Plugd.dmg]({dmg}), aprilo e trascina Plugd in Applicazioni", "Apri Plugd. Apple l’ha controllato, quindi si apre come qualsiasi altra app", "Fai clic su {setup} e accetta la licenza di FORScan. Richiede circa 2 minuti e scarica circa 230 MB", "Collega l’adattatore e fai clic su {open}"],
 "Vuoi solo i codici motore e le letture in tempo reale? Al passaggio 3 fai clic su {only}",
 "Fai un backup prima di cambiare qualsiasi cosa e tieni un caricabatterie collegato all’auto mentre FORScan scrive",
 "Plugd si aggiorna da solo. Quando esce una nuova versione ti avvisa: fai clic su {update}", "Con Homebrew:",
 "Aiuto", "Non pubblicare mai il file di log di FORScan o i tuoi file As-Built. Contengono la chiave di licenza e il numero di telaio (VIN)", "Compilare il codice, contribuire e licenza: [README in inglese](../README.md#build-from-source)",
 "Domande o commenti: plugd@almoayyad.dev o [apri una issue](https://github.com/lncch/Plugd/issues)", "Plugd non è affiliato né a FORScan né a Ford"),
"nl": ("FORScan op een Mac, gratis", "Een Mac-app die FORScan instelt en voor je opent",
 "Ik heb Plugd gemaakt omdat ik steeds een Windows-laptop moest zoeken als ik met FORScan een functie aan of uit wilde zetten. FORScan werkt hier via Wine, een gratis programma dat Windows-programma’s uitvoert, en Plugd regelt de hele installatie",
 "Vind je Plugd fijn? Geef het een ⭐. Zo vinden andere Ford-rijders het ook",
 "Wat Plugd doet", [
 "Installeert Wine en downloadt FORScan van forscan.org",
 "Vindt je USB- of Bluetooth-adapter en verbindt FORScan ermee. Wifi-adapters stel je in bij {settings}",
 "Laat zien of je Mac, je adapter en je auto verbonden zijn, en wat je kunt doen als dat niet zo is",
 "Leest motorfoutcodes zonder FORScan te openen, legt elke code uit in gewone woorden en wist ze na een waarschuwing",
 "{live}: kies de metingen die je wilt zien, sleep ze naar de gewenste plek en neem ze op in een CSV-bestand",
 "{history}: codes, gewiste codes, zwakke accu, back-ups en opgenomen ritten, per datum",
 "{changes}: je eigen lijst van gewijzigde FORScan-instellingen, met de oude en de nieuwe waarde",
 "{compare}: laat zien welke instellingen anders zijn en in welke regeleenheid van de auto",
 "Waarschuwt je als je nog geen back-up hebt of als de accu van de auto zwak is",
 "13 talen, met mijlen en °F of kilometers en °C"],
 "Installeren", ["[Download Plugd.dmg]({dmg}), open het en sleep Plugd naar Apps", "Open Plugd. Apple heeft de app gecontroleerd, dus hij opent zoals elke andere app", "Klik op {setup} en accepteer de licentie van FORScan. Dit duurt ongeveer 2 minuten en er wordt ongeveer 230 MB gedownload", "Sluit je adapter aan en klik op {open}"],
 "Wil je alleen motorfoutcodes en live-metingen? Klik bij stap 3 op {only}",
 "Maak een back-up voordat je iets wijzigt en houd een acculader aangesloten terwijl FORScan schrijft",
 "Plugd werkt zichzelf bij. Als er een nieuwe versie is, laat het dat weten: klik dan op {update}", "Met Homebrew:",
 "Hulp", "Plaats nooit het logbestand van FORScan of je As-Built-bestanden online. Daarin staan je licentiesleutel en je chassisnummer (VIN)", "Zelf bouwen, meehelpen en licentie: [README in het Engels](../README.md#build-from-source)",
 "Vragen of feedback: plugd@almoayyad.dev of [open een issue](https://github.com/lncch/Plugd/issues)", "Plugd is niet verbonden aan FORScan of Ford"),
"pl": ("FORScan na Macu, za darmo", "Aplikacja na Maca, która konfiguruje FORScan i uruchamia go za ciebie",
 "Plugd powstał, bo za każdym razem, gdy trzeba było włączyć lub wyłączyć jakąś funkcję w FORScan, potrzebny był laptop z Windows. Tutaj FORScan działa przez Wine, darmowy program uruchamiający programy Windows, a Plugd zajmuje się całą konfiguracją",
 "Jeśli Plugd ci się podoba, daj mu ⭐. Dzięki temu znajdą go inni właściciele Fordów",
 "Co robi Plugd", [
 "Instaluje Wine i pobiera FORScan z forscan.org",
 "Znajduje adapter USB lub Bluetooth i łączy z nim FORScan. Adaptery Wi-Fi ustawisz w sekcji {settings}",
 "Pokazuje, czy Mac, adapter i auto są połączone, i co zrobić, gdy nie są",
 "Odczytuje kody silnika bez otwierania FORScan, wyjaśnia każdy prostymi słowami i kasuje je po ostrzeżeniu",
 "{live}: wybierz odczyty, które chcesz widzieć, przeciągnij je w wybrane miejsce i zapisz do pliku CSV",
 "{history}: kody, kasowania, słaby akumulator, kopie zapasowe i nagrane przejazdy według daty",
 "{changes}: twoja lista zmienionych ustawień FORScan ze starą i nową wartością",
 "{compare}: pokazuje, które ustawienia się różnią i w którym sterowniku auta",
 "Ostrzega, gdy nie masz jeszcze kopii zapasowej albo gdy akumulator auta jest słaby",
 "13 języków, mile i °F albo kilometry i °C"],
 "Instalacja", ["[Pobierz Plugd.dmg]({dmg}), otwórz go i przeciągnij Plugd do folderu Aplikacje", "Otwórz Plugd. Apple sprawdziło tę aplikację, więc otwiera się jak każda inna", "Kliknij {setup} i zaakceptuj licencję FORScan. Trwa to około 2 minut i pobiera około 230 MB", "Podłącz adapter i kliknij {open}"],
 "Chcesz tylko kody silnika i odczyty na żywo? W kroku 3 kliknij {only}",
 "Zrób kopię zapasową, zanim coś zmienisz, i trzymaj prostownik podłączony do akumulatora, gdy FORScan zapisuje zmiany",
 "Plugd aktualizuje się sam. Gdy pojawi się nowa wersja, da ci znać: kliknij {update}", "Przez Homebrew:",
 "Pomoc", "Nigdy nie publikuj dziennika FORScan ani swoich plików As-Built. Zawierają klucz licencji i numer VIN", "Kompilacja, współpraca i licencja: [README po angielsku](../README.md#build-from-source)",
 "Pytania lub uwagi: plugd@almoayyad.dev albo [otwórz issue](https://github.com/lncch/Plugd/issues)", "Plugd nie jest powiązany z FORScan ani z Fordem"),
"pt": ("FORScan no Mac, de graça", "Um app para Mac que configura o FORScan e o abre para você",
 "Fiz o Plugd porque, sempre que queria ativar ou desativar uma função com o FORScan, eu precisava procurar um notebook com Windows. Aqui o FORScan funciona com o Wine, um programa gratuito que executa programas do Windows, e o Plugd cuida de toda a configuração",
 "Se você gostar, dê uma ⭐. Isso ajuda outros donos de Ford a encontrar o app",
 "O que ele faz", [
 "Instala o Wine e baixa o FORScan de forscan.org",
 "Encontra seu adaptador USB ou Bluetooth e conecta o FORScan a ele. Adaptadores Wi-Fi são configurados em {settings}",
 "Mostra se o Mac, o adaptador e o carro estão conectados, e o que fazer quando não estão",
 "Lê os códigos do motor sem abrir o FORScan, explica cada um com palavras simples e os apaga depois de um aviso",
 "{live}: escolha as leituras que você quer ver, arraste cada uma para onde quiser e grave em um arquivo CSV",
 "{history}: códigos, limpezas, bateria fraca, backups e viagens gravadas, por data",
 "{changes}: sua própria lista dos ajustes do FORScan que você alterou, com o valor antigo e o novo",
 "{compare}: mostra quais ajustes são diferentes e em qual módulo do carro",
 "Avisa quando você ainda não tem um backup ou quando a bateria do carro está fraca",
 "13 idiomas, com milhas e °F ou quilômetros e °C"],
 "Instalação", ["[Baixe o Plugd.dmg]({dmg}), abra e arraste o Plugd para Aplicativos", "Abra o Plugd. A Apple verificou o app, então ele abre como qualquer outro", "Clique em {setup} e aceite a licença do FORScan. Leva cerca de 2 minutos e baixa cerca de 230 MB", "Conecte seu adaptador e clique em {open}"],
 "Quer só os códigos do motor e as leituras ao vivo? No passo 3, clique em {only}",
 "Faça um backup antes de mudar qualquer coisa e mantenha um carregador na bateria enquanto o FORScan grava",
 "O Plugd se atualiza sozinho. Quando sai uma versão nova, ele avisa: clique em {update}", "Com o Homebrew:",
 "Ajuda", "Nunca publique o log do FORScan nem seus arquivos As-Built. Eles contêm sua chave de licença e o número do chassi (VIN)", "Compilar o código, contribuir e licença: [README em inglês](../README.md#build-from-source)",
 "Dúvidas ou comentários: plugd@almoayyad.dev ou [abra uma issue](https://github.com/lncch/Plugd/issues)", "O Plugd não tem ligação com o FORScan nem com a Ford"),
"ru": ("FORScan на Mac, бесплатно", "Приложение для Mac, которое настраивает FORScan и запускает его за вас",
 "Plugd появился потому, что каждый раз, когда нужно было включить или выключить функцию через FORScan, приходилось искать ноутбук с Windows. Здесь FORScan работает через Wine, бесплатную программу для запуска программ Windows, а Plugd берёт на себя всю настройку",
 "Если Plugd вам нравится, поставьте ⭐. Так его найдут другие владельцы Ford",
 "Что делает Plugd", [
 "Устанавливает Wine и скачивает FORScan с forscan.org",
 "Находит ваш USB- или Bluetooth-адаптер и подключает к нему FORScan. Адаптеры Wi-Fi настраиваются в разделе «{settings}»",
 "Показывает, подключены ли Mac, адаптер и машина, и что делать, если нет",
 "Читает коды двигателя без запуска FORScan, объясняет каждый простыми словами и стирает их после предупреждения",
 "{live}: выберите нужные показания, перетащите их куда удобно и запишите в файл CSV",
 "{history}: коды, сбросы, слабый аккумулятор, резервные копии и записанные поездки по датам",
 "{changes}: ваш собственный список изменённых настроек FORScan со старым и новым значением",
 "{compare}: показывает, какие настройки отличаются и в каком блоке управления машины",
 "Предупреждает, если резервной копии ещё нет или аккумулятор машины слабый",
 "13 языков, мили и °F или километры и °C"],
 "Установка", ["[Скачайте Plugd.dmg]({dmg}), откройте его и перетащите Plugd в папку «Программы»", "Откройте Plugd. Apple проверила приложение, поэтому оно открывается как любое другое", "Нажмите {setup} и примите лицензию FORScan. Это займёт около 2 минут, скачается около 230 МБ", "Подключите адаптер и нажмите {open}"],
 "Нужны только коды двигателя и текущие показания? На шаге 3 нажмите {only}",
 "Сделайте резервную копию, прежде чем что-то менять, и держите аккумулятор подключённым к зарядному устройству, пока FORScan записывает данные",
 "Plugd обновляется сам. Когда выйдет новая версия, он сообщит: нажмите {update}", "Через Homebrew:",
 "Помощь", "Никогда не публикуйте журнал FORScan и файлы As-Built. В них есть ваш лицензионный ключ и VIN", "Сборка из исходного кода, участие и лицензия: [README на английском](../README.md#build-from-source)",
 "Вопросы и отзывы: plugd@almoayyad.dev или [создайте issue](https://github.com/lncch/Plugd/issues)", "Plugd не связан ни с FORScan, ни с Ford"),
"tr": ("Mac'te FORScan, ücretsiz", "FORScan'ı kuran ve senin için çalıştıran bir Mac uygulaması",
 "Plugd'ı yaptım çünkü FORScan ile bir özelliği açıp kapatmak istediğim her seferde bir Windows dizüstü bilgisayar bulmam gerekiyordu. Burada FORScan, Windows programlarını çalıştıran ücretsiz bir program olan Wine ile çalışır. Bütün kurulumu Plugd yapar",
 "Beğendiysen bir ⭐ ver. Diğer Ford sahiplerinin bulmasına yardımcı olur",
 "Neler yapar", [
 "Wine'ı kurar ve FORScan'ı forscan.org'dan indirir",
 "USB veya Bluetooth adaptörünü bulur ve FORScan'ı ona bağlar. Wi-Fi adaptörleri {settings} sayfasından ayarlanır",
 "Mac'in, adaptörün ve aracın bağlı olup olmadığını, bağlı değilse ne yapacağını gösterir",
 "FORScan'ı açmadan motor kodlarını okur, her birini basit sözcüklerle açıklar ve seni uyardıktan sonra siler",
 "{live}: görmek istediğin değerleri seç, istediğin yere sürükle ve CSV dosyasına kaydet",
 "{history}: kodlar, silmeler, zayıf akü, yedekler ve kaydedilen sürüşler, tarihe göre",
 "{changes}: değiştirdiğin FORScan ayarlarının eski ve yeni değerleriyle kendi listen",
 "{compare}: hangi ayarların farklı olduğunu ve aracın hangi modülünde olduğunu gösterir",
 "Henüz yedeğin yoksa veya aracın aküsü zayıfsa seni uyarır",
 "13 dil, mil ve °F veya kilometre ve °C"],
 "Kurulum", ["[Plugd.dmg dosyasını indir]({dmg}), aç ve Plugd'ı Uygulamalar klasörüne sürükle", "Plugd'ı aç. Apple uygulamayı denetledi, bu yüzden diğer uygulamalar gibi açılır", "{setup} düğmesine tıkla ve FORScan lisansını kabul et. Yaklaşık 2 dakika sürer ve yaklaşık 230 MB indirir", "Adaptörünü tak ve {open} düğmesine tıkla"],
 "Yalnızca motor kodlarını ve canlı değerleri mi istiyorsun? 3. adımda {only} seçeneğine tıkla",
 "Bir şey değiştirmeden önce yedek al ve FORScan yazarken aküye bağlı bir şarj cihazı bulundur",
 "Plugd kendini günceller. Yeni sürüm çıktığında haber verir: {update} düğmesine tıkla", "Homebrew ile:",
 "Yardım", "FORScan günlüğünü veya As-Built dosyalarını asla paylaşma. İçlerinde lisans anahtarın ve şasi numaran (VIN) var", "Kaynaktan derleme, katkı ve lisans: [İngilizce README](../README.md#build-from-source)",
 "Soru veya görüşlerin için: plugd@almoayyad.dev ya da [bir issue aç](https://github.com/lncch/Plugd/issues)", "Plugd'ın FORScan veya Ford ile bir bağlantısı yoktur"),
"uk": ("FORScan на Mac, безкоштовно", "Застосунок для Mac, який налаштовує FORScan і запускає його за вас",
 "Plugd з’явився тому, що щоразу, коли треба було ввімкнути чи вимкнути функцію через FORScan, доводилося шукати ноутбук із Windows. Тут FORScan працює через Wine, безкоштовну програму для запуску програм Windows, а Plugd бере на себе все налаштування",
 "Якщо Plugd вам подобається, поставте ⭐. Так його знайдуть інші власники Ford",
 "Що робить Plugd", [
 "Встановлює Wine і завантажує FORScan із forscan.org",
 "Знаходить ваш USB- або Bluetooth-адаптер і підключає до нього FORScan. Адаптери Wi-Fi налаштовуються в розділі «{settings}»",
 "Показує, чи підключені Mac, адаптер і авто, і що робити, якщо ні",
 "Зчитує коди двигуна без запуску FORScan, пояснює кожен простими словами й стирає їх після попередження",
 "{live}: виберіть потрібні показники, перетягніть їх куди зручно й запишіть у файл CSV",
 "{history}: коди, стирання, слабкий акумулятор, резервні копії та записані поїздки за датами",
 "{changes}: ваш власний список змінених параметрів FORScan зі старим і новим значенням",
 "{compare}: показує, які параметри відрізняються і в якому блоці керування авто",
 "Попереджає, якщо резервної копії ще немає або акумулятор авто слабкий",
 "13 мов, милі й °F або кілометри й °C"],
 "Встановлення", ["[Завантажте Plugd.dmg]({dmg}), відкрийте його й перетягніть Plugd у папку «Програми»", "Відкрийте Plugd. Apple перевірила застосунок, тому він відкривається як будь-який інший", "Натисніть {setup} і прийміть ліцензію FORScan. Це займе близько 2 хвилин, завантажиться близько 230 МБ", "Підключіть адаптер і натисніть {open}"],
 "Потрібні лише коди двигуна та поточні показники? На кроці 3 натисніть {only}",
 "Зробіть резервну копію, перш ніж щось змінювати, і тримайте акумулятор підключеним до зарядного пристрою, поки FORScan записує дані",
 "Plugd оновлюється сам. Коли вийде нова версія, він повідомить: натисніть {update}", "Через Homebrew:",
 "Допомога", "Ніколи не публікуйте журнал FORScan і файли As-Built. У них є ваш ліцензійний ключ і VIN", "Збірка з вихідного коду, участь у розробці та ліцензія: [README англійською](../README.md#build-from-source)",
 "Запитання й відгуки: plugd@almoayyad.dev або [створіть issue](https://github.com/lncch/Plugd/issues)", "Plugd не пов’язаний ні з FORScan, ні з Ford"),
"zh-Hans": ("在 Mac 上免费使用 FORScan", "一款 Mac 应用，帮你设置并运行 FORScan",
 "我做 Plugd，是因为每次想用 FORScan 打开或关闭某个功能，都得找一台 Windows 笔记本。在这里，FORScan 通过 Wine 运行（Wine 是一款可以运行 Windows 程序的免费软件），所有设置都由 Plugd 完成",
 "如果你喜欢，请点一个 ⭐，让更多福特车主找到它",
 "功能", [
 "安装 Wine，并从 forscan.org 下载 FORScan",
 "找到你的 USB 或蓝牙适配器，并让 FORScan 连接它。Wi-Fi 适配器在“{settings}”中设置",
 "显示 Mac、适配器和车辆是否已连接，没有连接时告诉你该怎么做",
 "不打开 FORScan 也能读取发动机故障码，用简单的话解释每个故障码，并在提醒后清除",
 "{live}：选择想看的数据，拖到合适的位置，并记录为 CSV 文件",
 "{history}：按日期查看故障码、清除记录、电瓶电量低、备份和行程记录",
 "{changes}：你自己的 FORScan 设置更改清单，包含旧值和新值",
 "{compare}：显示哪些设置不同，以及它们在车上的哪个控制模块里",
 "还没有备份或车辆电瓶电量低时提醒你",
 "13 种语言，可选英里和 °F，或公里和 °C"],
 "安装", ["[下载 Plugd.dmg]({dmg})，打开后把 Plugd 拖到“应用程序”文件夹", "打开 Plugd。它已通过 Apple 公证，可以像其他应用一样打开", "点击 {setup} 并接受 FORScan 的许可协议。大约需要 2 分钟，下载约 230 MB", "插上适配器，然后点击 {open}"],
 "只想看故障码和实时数据？在第 3 步点击 {only}",
 "更改任何设置之前先备份，并在 FORScan 写入期间让车辆电瓶一直接着充电器",
 "Plugd 会自动更新。有新版本时它会提醒你，点击 {update} 即可", "使用 Homebrew：",
 "帮助", "切勿公开 FORScan 日志或 As-Built 文件，其中包含你的许可证密钥和车架号 (VIN)", "从源代码构建、参与贡献和许可证：[英文 README](../README.md#build-from-source)",
 "问题或反馈：plugd@almoayyad.dev，或[提交 issue](https://github.com/lncch/Plugd/issues)", "Plugd 与 FORScan 和福特均无关联"),
}

def bar(here):
    link = lambda l: ("README.md" if here == "en" else "../README.md") if l == "en" else ("readme/" if here == "en" else "") + l + ".md"
    return '<p align="center">' + " · ".join(f"<b>{NAMES[l]}</b>" if l == here else f'<a href="{link(l)}">{NAMES[l]}</a>' for l in ORDER) + "</p>"

def main():
    home = {lang: d for lang, path, _, d, *_ in pages() if path == "index.html"}
    os.makedirs(os.path.join(ROOT, "readme"), exist_ok=True)
    for l, (tag, sub, why, star, does, lines, install, steps, only, safe, update, brew, help_, private, code, ask, apart) in T.items():
        app = AR if l == "ar" else json.load(open(os.path.join(ROOT, "tools", "lang", l + ".json"), encoding="utf-8"))
        words = {k: app[v] for k, v in APP.items()}
        plain = lambda s: s.format(**words, dmg=DMG)
        bold = lambda s: s.format(**{k: f"**{v}**" for k, v in words.items()}, dmg=DMG)
        s = f'''<!-- Written by tools/readmes.py. Edit the texts there, not here. -->
<p align="center"><img src="../docs/img/icon.png" width="96" alt="Plugd"></p>

<h1 align="center">Plugd</h1>

<p align="center">{tag}<br>{sub}</p>

<p align="center"><a href="{DMG}"><b>{home[l]["dl"]}</b></a><br>{home[l]["req"]}</p>

{bar(l)}

<p align="center"><img src="../docs/img/{l}/hero.webp" width="100%" alt="Plugd: {app["Live readings"]}, {app["Engine codes"]}"></p>

{why}

{star}

## {does}

''' + "\n".join("- " + (bold(x) if x.startswith("{") else plain(x)) for x in lines) + f"\n\n## {install}\n\n" + "\n".join(f"{i}. {bold(x)}" for i, x in enumerate(steps, 1)) + f'''

{bold(only)}

{safe}

{bold(update)}

{brew}

```sh
brew trust --cask lncch/tap/plugd && brew install --cask lncch/tap/plugd
```

## {help_}

{ask}

{private}

{code}

{apart}
'''
        if l == "ar":   # GitHub only turns text around when a tag says so; lists and headings inside follow it
            s = s.replace("\n## ", '\n</div>\n\n<div dir="rtl">\n\n## ').replace(why, '<div dir="rtl">\n\n' + why, 1).replace("```sh", '</div>\n\n```sh').replace("```\n\n</div>\n\n", "```\n\n") + "\n</div>\n"
        open(os.path.join(ROOT, "readme", l + ".md"), "w", encoding="utf-8").write(s)
    p = os.path.join(ROOT, "README.md"); s = open(p, encoding="utf-8").read()
    s, n = re.subn(r'<p align="center">(?:<b>)?English.*</p>', lambda _: bar("en"), s)
    assert n == 1, "README.md: the line with the languages"
    open(p, "w", encoding="utf-8").write(s)

if __name__ == "__main__":
    main()
