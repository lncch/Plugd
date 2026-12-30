<!-- Written by tools/readmes.py. Edit the texts there, not here. -->
<p align="center"><img src="../docs/img/icon.png" width="96" alt="Plugd"></p>

<h1 align="center">Plugd</h1>

<p align="center">FORScan sur Mac, gratuitement<br>Une app Mac qui configure FORScan et le lance pour vous</p>

<p align="center"><a href="https://github.com/lncch/Plugd/releases/latest/download/Plugd.dmg"><b>Télécharger pour Mac</b></a><br>Apple Silicon et Intel · macOS 12 ou plus récent · Adaptateur USB, Bluetooth ou Wi-Fi</p>

<p align="center"><a href="../README.md">English</a> · <a href="ar.md">العربية</a> · <a href="de.md">Deutsch</a> · <a href="es.md">Español</a> · <b>Français</b> · <a href="it.md">Italiano</a> · <a href="nl.md">Nederlands</a> · <a href="pl.md">Polski</a> · <a href="pt.md">Português</a> · <a href="ru.md">Русский</a> · <a href="tr.md">Türkçe</a> · <a href="uk.md">Українська</a> · <a href="zh-Hans.md">简体中文</a></p>

<p align="center"><img src="../docs/img/fr/hero.webp" width="100%" alt="Plugd: Mesures en direct, Codes moteur"></p>

J’ai créé Plugd parce que je devais ressortir un PC Windows chaque fois que je voulais activer ou désactiver une fonction avec FORScan. Ici, FORScan fonctionne grâce à Wine, un logiciel gratuit qui exécute les programmes Windows, et Plugd s’occupe de toute la configuration

Si Plugd vous plaît, donnez-lui une ⭐. Cela aide d’autres propriétaires de Ford à le trouver

## Ce que fait Plugd

- Installe Wine et télécharge FORScan depuis forscan.org
- Trouve votre adaptateur USB ou Bluetooth et y connecte FORScan. Les adaptateurs Wi-Fi se configurent dans Réglages
- Montre si votre Mac, l’adaptateur et la voiture sont connectés, et quoi faire si ce n’est pas le cas
- Lit les codes moteur sans ouvrir FORScan, explique chacun avec des mots simples et les efface après un avertissement
- **Mesures en direct** : choisissez les mesures à afficher, faites-les glisser où vous voulez et enregistrez-les dans un fichier CSV
- **Historique** : codes, effacements, batterie faible, sauvegardes et trajets enregistrés, par date
- **Mes modifications** : votre propre liste des réglages FORScan modifiés, avec l’ancienne et la nouvelle valeur
- **Comparer les sauvegardes** : montre quels réglages sont différents et dans quel calculateur de la voiture
- Vous prévient s’il n’y a pas encore de sauvegarde ou si la batterie de la voiture est faible
- 13 langues, avec miles et °F ou kilomètres et °C

## Installation

1. [Téléchargez Plugd.dmg](https://github.com/lncch/Plugd/releases/latest/download/Plugd.dmg), ouvrez-le et faites glisser Plugd dans Applications
2. Ouvrez Plugd. Apple l’a vérifié, il s’ouvre donc comme n’importe quelle app
3. Cliquez sur **Configurer** et acceptez la licence de FORScan. Cela prend environ 2 minutes et télécharge environ 230 Mo
4. Branchez votre adaptateur et cliquez sur **Ouvrir FORScan**

Vous voulez seulement les codes moteur et les mesures en direct ? À l’étape 3, cliquez sur **Pas maintenant, lire uniquement les codes moteur**

Faites une sauvegarde avant de changer quoi que ce soit et laissez un chargeur sur la batterie pendant que FORScan écrit

Plugd se met à jour tout seul. Quand une nouvelle version sort, il vous prévient : cliquez sur **Mettre à jour**

Avec Homebrew :

```sh
brew trust --cask lncch/tap/plugd && brew install --cask lncch/tap/plugd
```

## Aide

Questions ou avis : plugd@almoayyad.dev ou [ouvrez une issue](https://github.com/lncch/Plugd/issues)

Ne publiez jamais le journal de FORScan ni vos fichiers As-Built. Ils contiennent votre clé de licence et votre numéro de châssis (VIN)

Compiler le code, contribuer et licence : [README en anglais](../README.md#build-from-source)

Plugd n’est lié ni à FORScan ni à Ford
