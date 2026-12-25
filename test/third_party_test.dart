import 'package:android_apk_tools/main.dart' as app;
import 'package:android_apk_tools/third_party.dart';
import 'package:android_apk_tools/workspace.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// 核对随包许可和离线入口，避免只在仓库中保留声明。
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('Walle 的 JSON 许可保留三条版权行和用途条款，字体和动态库附原许可', () async {
    final entries = await bundledLicenses()
        .cast<LicenseEntryWithLineBreaks>()
        .toList();
    final json = entries.singleWhere(
      (e) => e.packages.contains('JSON.org (Walle)'),
    );
    for (final year in [2002, 2006, 2008]) {
      expect(json.text, contains('Copyright (c) $year JSON.org'));
    }
    expect(
      json.text,
      contains('The Software shall be used for Good, not Evil.'),
    );
    final text = entries.map((e) => e.text).join('\n');
    expect(text, contains('LLVM Exceptions to the Apache 2.0 License'));
    expect(text, contains('Attribution 4.0 International'));
    expect(text, contains('The Apache Software Foundation'));
  });

  testWidgets('紧凑窗口从关于进入许可页并返回工作区', (tester) async {
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(desktop, (call) async => null);
    addTearDown(() => messenger.setMockMethodCallHandler(desktop, null));
    await tester.binding.setSurfaceSize(const Size(880, 590));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    app.main();
    // 系统许可解压使用独立 isolate。先在真实事件循环读取，再让组件测试渲染同一条目。
    final json = await tester.runAsync(
      () => LicenseRegistry.licenses.singleWhere(
        (entry) => entry.packages.contains('JSON.org (Walle)'),
      ),
    );
    LicenseRegistry.reset();
    addTearDown(LicenseRegistry.reset);
    LicenseRegistry.addLicense(() => Stream.value(json!));
    await tester.pumpAndSettle();
    await tester.tap(find.text('关于'));
    await tester.pumpAndSettle();
    expect(find.text('显示工具目录'), findsOneWidget);
    await tester.tap(find.text('第三方开源许可'));
    await tester.pumpAndSettle();
    expect(find.byType(LicensePage), findsOneWidget);
    expect(find.text('JSON.org (Walle)'), findsWidgets);
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    await tester.tap(find.text('关闭'));
    await tester.pumpAndSettle();
    expect(find.text('开始签名'), findsOneWidget);
  });
}
