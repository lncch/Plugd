<!-- Written by tools/readmes.py. Edit the texts there, not here. -->
<p align="center"><img src="../docs/img/icon.png" width="96" alt="Plugd"></p>

<h1 align="center">Plugd</h1>

<p align="center">FORScan no Mac, de graça<br>Um app para Mac que configura o FORScan e o abre para você</p>

<p align="center"><a href="https://github.com/lncch/Plugd/releases/latest/download/Plugd.dmg"><b>Baixar para Mac</b></a><br>Apple Silicon e Intel · macOS 12 ou mais recente · Adaptador USB, Bluetooth ou Wi-Fi</p>

<p align="center"><a href="../README.md">English</a> · <a href="ar.md">العربية</a> · <a href="de.md">Deutsch</a> · <a href="es.md">Español</a> · <a href="fr.md">Français</a> · <a href="it.md">Italiano</a> · <a href="nl.md">Nederlands</a> · <a href="pl.md">Polski</a> · <b>Português</b> · <a href="ru.md">Русский</a> · <a href="tr.md">Türkçe</a> · <a href="uk.md">Українська</a> · <a href="zh-Hans.md">简体中文</a></p>

<p align="center"><img src="../docs/img/pt/hero.webp" width="100%" alt="Plugd: Leituras ao vivo, Códigos do motor"></p>

Fiz o Plugd porque, sempre que queria ativar ou desativar uma função com o FORScan, eu precisava procurar um notebook com Windows. Aqui o FORScan funciona com o Wine, um programa gratuito que executa programas do Windows, e o Plugd cuida de toda a configuração

Se você gostar, dê uma ⭐. Isso ajuda outros donos de Ford a encontrar o app

## O que ele faz

- Instala o Wine e baixa o FORScan de forscan.org
- Encontra seu adaptador USB ou Bluetooth e conecta o FORScan a ele. Adaptadores Wi-Fi são configurados em Ajustes
- Mostra se o Mac, o adaptador e o carro estão conectados, e o que fazer quando não estão
- Lê os códigos do motor sem abrir o FORScan, explica cada um com palavras simples e os apaga depois de um aviso
- **Leituras ao vivo**: escolha as leituras que você quer ver, arraste cada uma para onde quiser e grave em um arquivo CSV
- **Histórico**: códigos, limpezas, bateria fraca, backups e viagens gravadas, por data
- **Minhas alterações**: sua própria lista dos ajustes do FORScan que você alterou, com o valor antigo e o novo
- **Comparar backups**: mostra quais ajustes são diferentes e em qual módulo do carro
- Avisa quando você ainda não tem um backup ou quando a bateria do carro está fraca
- 13 idiomas, com milhas e °F ou quilômetros e °C

## Instalação

1. [Baixe o Plugd.dmg](https://github.com/lncch/Plugd/releases/latest/download/Plugd.dmg), abra e arraste o Plugd para Aplicativos
2. Abra o Plugd. A Apple verificou o app, então ele abre como qualquer outro
3. Clique em **Configurar** e aceite a licença do FORScan. Leva cerca de 2 minutos e baixa cerca de 230 MB
4. Conecte seu adaptador e clique em **Abrir FORScan**

Quer só os códigos do motor e as leituras ao vivo? No passo 3, clique em **Agora não, ler apenas códigos do motor**

Faça um backup antes de mudar qualquer coisa e mantenha um carregador na bateria enquanto o FORScan grava

O Plugd se atualiza sozinho. Quando sai uma versão nova, ele avisa: clique em **Atualizar**

Com o Homebrew:

```sh
brew trust --cask lncch/tap/plugd && brew install --cask lncch/tap/plugd
```

## Ajuda

Dúvidas ou comentários: plugd@almoayyad.dev ou [abra uma issue](https://github.com/lncch/Plugd/issues)

Nunca publique o log do FORScan nem seus arquivos As-Built. Eles contêm sua chave de licença e o número do chassi (VIN)

Compilar o código, contribuir e licença: [README em inglês](../README.md#build-from-source)

O Plugd não tem ligação com o FORScan nem com a Ford
