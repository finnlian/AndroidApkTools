# Android APK 工具箱第三方许可

本项目的个人学习使用声明仅适用于原创部分。第三方组件保留各自许可授予的权利和规定的义务。下列内容对应 v0.0.2 的 macOS arm64 发行包。

在应用左下角打开「关于 → 第三方开源许可」可离线阅读许可。下文 licenses/ 和本清单位于应用包 Contents/Frameworks/App.framework/Resources/flutter_assets/ 下。工具目录为 Contents/Resources/tools/。

## Walle CLI 1.1.6

Walle、JCommander 1.48、Gson 2.8.0 和 Apache Commons IO 2.5 适用 Apache License 2.0，见 licenses/Apache-2.0.txt 和 licenses/Commons-IO-NOTICE.txt。保留官方 JAR 中的 META-INF/LICENSE.txt 和 META-INF/NOTICE.txt。

Walle 内嵌的 org.json:json:20080701 另按 JSON License 分发。Copyright (c) 2002, 2006, 2008 JSON.org。完整版权及许可见 licenses/JSON-20080701-LICENSE.txt。

- https://github.com/Meituan-Dianping/walle/tree/v1.1.6
- https://repo.maven.apache.org/maven2/org/json/json/20080701/

## Android SDK Build Tools 35.0.0

apksigner、apksig、Conscrypt 和 zipalign 的主要代码适用 Apache License 2.0。SDK 原版 NOTICE.txt 保留在工具目录，含 Netty、Apache Harmony、Chromium、Zopfli、zlib 等组件声明。各组件分别适用其许可。

zipalign 随附的 lib64/libc++.dylib 来自 macOS Build Tools 35.0.0。原版 NOTICE.txt 包含 libc++ 和 libc++abi 的 UIUC/MIT 许可。另附 AOSP 工具链中的两库许可文本（含 LLVM 例外与历史许可），见 licenses/LLVM-libcxx.txt。工具链文本仅作补充，未确认 SDK 成品对应的精确 LLVM 修订。

- https://android.googlesource.com/platform/tools/apksig/
- https://android.googlesource.com/platform/build/+/android-15.0.0_r1/tools/zipalign/
- https://android.googlesource.com/platform/prebuilts/clang/host/darwin-x86/+/android-15.0.0_r1/clang-r522817/NOTICE

## Java 17、keytool 和运行时

本项目从 Amazon Corretto 17.0.21.1.2 macOS aarch64 JDK 通过 jlink 裁剪生成运行时。该裁剪版由本项目提供，未获 Amazon 背书。上游提交 6b5ef0a78a706cd019b3cd3540e9043d17df6fc3，提交日期为 2026-11-17 UTC。

适用 GPLv2 及指定文件的 Classpath Exception 等条款。工具目录下的 runtime/legal/ 保留各模块的 LICENSE、ADDITIONAL_LICENSE_INFO、ASSEMBLY_EXCEPTION 和第三方声明。对应源码及裁剪脚本与应用在同一发布页提供。源码包中的 doc/building.md、configure、make/ 及 build.gradle 记录 JDK 构建流程。本项目的 scripts/prepare_tools.sh 记录生成运行时的模块和参数。

- https://github.com/finnlian/AndroidApkTools/releases/tag/v0.0.2
- https://github.com/corretto/corretto-17/tree/17.0.21.1.2

## Flutter 3.35.7、Dart 3.9.2 与 Material Icons

Flutter、Dart、引擎和软件包的版权及许可见 Flutter 生成的 NOTICES.Z，可在应用许可页按组件查看。

Material Icons，Copyright 2019 Google LLC. All Rights Reserved. 字体由 Flutter 3.35.7 提供，发行构建仅保留本应用使用的图标字形。Google 官方指南列出 Apache License 2.0，Flutter 原配字体许可文件列出 Creative Commons Attribution 4.0 International。随附两份文本并保留署名及裁剪说明，见 licenses/Apache-2.0.txt 和 licenses/MaterialIcons-CC-BY-4.0.txt。

- https://developers.google.com/fonts/docs/material_icons
- https://creativecommons.org/licenses/by/4.0/
- https://github.com/flutter/flutter/tree/3.35.7
