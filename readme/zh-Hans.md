<!-- Written by tools/readmes.py. Edit the texts there, not here. -->
<p align="center"><img src="../docs/img/icon.png" width="96" alt="Plugd"></p>

<h1 align="center">Plugd</h1>

<p align="center">在 Mac 上免费使用 FORScan<br>一款 Mac 应用，帮你设置并运行 FORScan</p>

<p align="center"><a href="https://github.com/lncch/Plugd/releases/latest/download/Plugd.dmg"><b>下载 Mac 版</b></a><br>Apple 芯片和 Intel 芯片 · macOS 12 或更高版本 · USB、蓝牙或 Wi-Fi 适配器</p>

<p align="center"><a href="../README.md">English</a> · <a href="ar.md">العربية</a> · <a href="de.md">Deutsch</a> · <a href="es.md">Español</a> · <a href="fr.md">Français</a> · <a href="it.md">Italiano</a> · <a href="nl.md">Nederlands</a> · <a href="pl.md">Polski</a> · <a href="pt.md">Português</a> · <a href="ru.md">Русский</a> · <a href="tr.md">Türkçe</a> · <a href="uk.md">Українська</a> · <b>简体中文</b></p>

<p align="center"><img src="../docs/img/zh-Hans/hero.webp" width="100%" alt="Plugd: 实时数据, 发动机故障码"></p>

我做 Plugd，是因为每次想用 FORScan 打开或关闭某个功能，都得找一台 Windows 笔记本。在这里，FORScan 通过 Wine 运行（Wine 是一款可以运行 Windows 程序的免费软件），所有设置都由 Plugd 完成

如果你喜欢，请点一个 ⭐，让更多福特车主找到它

## 功能

- 安装 Wine，并从 forscan.org 下载 FORScan
- 找到你的 USB 或蓝牙适配器，并让 FORScan 连接它。Wi-Fi 适配器在“设置”中设置
- 显示 Mac、适配器和车辆是否已连接，没有连接时告诉你该怎么做
- 不打开 FORScan 也能读取发动机故障码，用简单的话解释每个故障码，并在提醒后清除
- **实时数据**：选择想看的数据，拖到合适的位置，并记录为 CSV 文件
- **历史记录**：按日期查看故障码、清除记录、电瓶电量低、备份和行程记录
- **我的更改**：你自己的 FORScan 设置更改清单，包含旧值和新值
- **比较备份**：显示哪些设置不同，以及它们在车上的哪个控制模块里
- 还没有备份或车辆电瓶电量低时提醒你
- 13 种语言，可选英里和 °F，或公里和 °C

## 安装

1. [下载 Plugd.dmg](https://github.com/lncch/Plugd/releases/latest/download/Plugd.dmg)，打开后把 Plugd 拖到“应用程序”文件夹
2. 打开 Plugd。它已通过 Apple 公证，可以像其他应用一样打开
3. 点击 **设置** 并接受 FORScan 的许可协议。大约需要 2 分钟，下载约 230 MB
4. 插上适配器，然后点击 **打开 FORScan**

只想看故障码和实时数据？在第 3 步点击 **暂时不要，只读取发动机故障码**

更改任何设置之前先备份，并在 FORScan 写入期间让车辆电瓶一直接着充电器

Plugd 会自动更新。有新版本时它会提醒你，点击 **更新** 即可

使用 Homebrew：

```sh
brew trust --cask lncch/tap/plugd && brew install --cask lncch/tap/plugd
```

## 帮助

问题或反馈：plugd@almoayyad.dev，或[提交 issue](https://github.com/lncch/Plugd/issues)

切勿公开 FORScan 日志或 As-Built 文件，其中包含你的许可证密钥和车架号 (VIN)

从源代码构建、参与贡献和许可证：[英文 README](../README.md#build-from-source)

Plugd 与 FORScan 和福特均无关联
