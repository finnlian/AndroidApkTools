import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'apk_tools.dart';

/// 将随包许可按组件注册到 Flutter 许可页，共用许可只加载一次。
Stream<LicenseEntry> bundledLicenses() async* {
  const files = {
    'THIRD_PARTY_NOTICES.md': ['APK 工具箱 · 第三方声明'],
    'licenses/JSON-20080701-LICENSE.txt': ['JSON.org (Walle)'],
    'licenses/Apache-2.0.txt': [
      'Android Build Tools',
      'Walle',
      'JCommander',
      'Gson',
      'Apache Commons IO',
      'Material Icons',
    ],
    'licenses/Commons-IO-NOTICE.txt': ['Apache Commons IO'],
    'licenses/LLVM-libcxx.txt': ['LLVM libc++ / libc++abi'],
    'licenses/MaterialIcons-CC-BY-4.0.txt': ['Material Icons'],
  };
  for (final entry in files.entries) {
    yield LicenseEntryWithLineBreaks(
      entry.value,
      await rootBundle.loadString(entry.key),
    );
  }

  // 读取实际随包 JDK 的许可，避免开发者更换 JDK 后仍显示旧版本文本。
  final root = ApkTools.bundledRoot;
  for (final name in [
    'LICENSE',
    'ADDITIONAL_LICENSE_INFO',
    'ASSEMBLY_EXCEPTION',
  ]) {
    final file = File('$root/runtime/legal/java.base/$name');
    if (await file.exists()) {
      yield LicenseEntryWithLineBreaks(const [
        'Java / keytool',
      ], await file.readAsString());
    }
  }
}
