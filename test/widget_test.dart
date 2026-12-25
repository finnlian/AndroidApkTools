import 'package:android_apk_tools/fields.dart';
import 'package:android_apk_tools/main.dart';
import 'package:android_apk_tools/workspace.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// 验证工具箱入口、表单保留和紧凑窗口布局。
void main() {
  testWidgets('四个工具独立可用，切换时保留签名输入', (tester) async {
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(desktop, (call) async => null);
    addTearDown(() => messenger.setMockMethodCallHandler(desktop, null));
    await tester.binding.setSurfaceSize(const Size(1080, 780));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(const Toolbox());
    await tester.pumpAndSettle();
    expect(find.text('开始签名'), findsOneWidget);
    expect(
      tester.widget<FilterChip>(find.widgetWithText(FilterChip, 'v2')).selected,
      isTrue,
    );
    expect(
      tester.widget<FilterChip>(find.widgetWithText(FilterChip, 'v3')).selected,
      isTrue,
    );
    await tester.enterText(find.byType(TextField).first, '/tmp/输入.apk');
    await tester.pump();
    expect(find.text('/tmp/输入-signed.apk'), findsOneWidget);
    await tester.tap(find.byType(Switch));
    await tester.pumpAndSettle();
    expect(find.text('渠道配置'), findsOneWidget);
    await tester.binding.setSurfaceSize(const Size(880, 590));
    await tester.pumpAndSettle();
    for (final tool in [Tool.verify, Tool.channels, Tool.generate, Tool.sign]) {
      await tester.tap(find.text(tool.title).first);
      await tester.pumpAndSettle();
      expect(find.text(tool.action), findsOneWidget);
      expect(tester.takeException(), isNull);
    }
    expect(find.text('/tmp/输入.apk'), findsOneWidget);
    await tester.tap(find.text('执行日志'));
    await tester.pumpAndSettle();
    expect(find.text('暂无执行记录'), findsOneWidget);
  });

  testWidgets('签名方案切换前后，实际渲染文字与背景的对比度均达到 4.5', (tester) async {
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(desktop, (call) async => null);
    addTearDown(() => messenger.setMockMethodCallHandler(desktop, null));
    await tester.binding.setSurfaceSize(const Size(1080, 780));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(const Toolbox());
    await tester.pumpAndSettle();

    /// 检查版本 [label] 的最终文字样式，避免主题被控件默认颜色覆盖。
    Color checkLabel(String label) {
      final chip = tester.widget<FilterChip>(
        find.widgetWithText(FilterChip, label),
      );
      final rendered = tester.widget<RichText>(
        find.descendant(of: find.text(label), matching: find.byType(RichText)),
      );
      final foreground = rendered.text.style!.color!;
      final background = chip.selected ? tint : Colors.white;
      expect(
        (background.computeLuminance() + 0.05) /
            (foreground.computeLuminance() + 0.05),
        greaterThanOrEqualTo(4.5),
        reason: label,
      );
      return foreground;
    }

    for (final v in ['v1', 'v2', 'v3', 'v4']) {
      final before = checkLabel(v);
      await tester.tap(find.widgetWithText(FilterChip, v));
      await tester.pumpAndSettle();
      expect(checkLabel(v), isNot(before));
    }
  });
}
