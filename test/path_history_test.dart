import 'dart:convert';
import 'dart:io';

import 'package:android_apk_tools/main.dart';
import 'package:android_apk_tools/workspace.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

/// 用真实临时文件和内存中的用户偏好验证路径选择、重启和删除后的表现。
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  late Directory temp;
  String? saved;
  String? choice;
  final calls = <String>[];

  setUp(() {
    temp = Directory.systemTemp.createTempSync('路径 历史');
    saved = null;
    choice = null;
    calls.clear();
    messenger.setMockMethodCallHandler(desktop, (call) async {
      calls.add(call.method);
      switch (call.method) {
        case 'passwords':
          return {'Store': 'demo-secret', 'Key': ''};
        case 'profiles':
          return saved;
        case 'saveProfiles':
          saved = call.arguments['profiles'];
          return null;
        case 'open' || 'save' || 'directory':
          return choice;
        default:
          return null;
      }
    });
  });

  tearDown(() {
    messenger.setMockMethodCallHandler(desktop, null);
    temp.deleteSync(recursive: true);
  });

  /// 在临时目录下创建指定 [name] 的测试文件。
  File makeFile(String name) =>
      File(p.join(temp.path, name))..createSync(recursive: true);

  test('所有选框独立保存，重启只恢复最后一条有效记录', () async {
    final w = Workspace();
    addTearDown(w.dispose);
    await w.load();
    final expected = <PathSlot, String>{};
    for (final slot in PathSlot.values) {
      final path = slot == PathSlot.directory
          ? temp.path
          : makeFile(slot.name).path;
      expected[slot] = path;
      await w.changePath(slot, path, picked: true);
      await w.changePath(slot, path, picked: true);
      final removed = p.join(temp.path, 'removed-${slot.name}');
      await w.changePath(slot, removed, picked: true);
      expect(w.profiles.recent(slot), [path]);
    }
    final next = Workspace();
    addTearDown(next.dispose);
    await next.load();
    for (final slot in PathSlot.values) {
      expect(next.paths[slot]!.text, expected[slot], reason: slot.name);
      expect(next.profiles.recent(slot), [expected[slot]]);
    }
    expect(calls, isNot(contains('savePasswords')));
  });

  test('首次使用不导入旧工具配置，选择 APK 也不推算渠道目录', () async {
    final apk = makeFile('test.apk');
    Directory(p.join(temp.path, 'channels')).createSync();
    final w = Workspace();
    addTearDown(w.dispose);
    await w.load();
    expect(calls, ['profiles']);
    await w.changePath(PathSlot.inputApk, apk.path, picked: true);
    await w.changePath(PathSlot.channelApk, apk.path, picked: true);
    expect(w.output.text, p.join(temp.path, 'test-signed.apk'));
    expect(w.signing.file.text, isEmpty);
    expect(w.signing.alias.text, isEmpty);
    expect(w.config.text, isEmpty);
    expect(w.directory.text, isEmpty);
    expect(calls, isNot(contains('passwords')));
  });

  test('旧版混合历史仅供下拉，三个路径分别选择后才回填', () async {
    final key = makeFile('key.jks');
    final config = makeFile('test.json');
    final apk = makeFile('test.apk');
    saved = jsonEncode({
      'keys': {key.path: 'old'},
      'channels': {config.path: temp.path},
      'history': {
        'inputApk': [apk.path],
        'keystore': [key.path],
        'config': [config.path],
        'directory': [temp.path],
      },
    });

    /// 重建工作区，模拟一次应用重启。
    Future<Workspace> restart() async {
      final w = Workspace();
      addTearDown(w.dispose);
      await w.load();
      return w;
    }

    final first = await restart();
    expect(first.apk.text, apk.path);
    expect(first.signing.file.text, isEmpty);
    expect(first.signing.alias.text, isEmpty);
    expect(first.config.text, isEmpty);
    expect(first.directory.text, isEmpty);
    expect(first.profiles.recent(PathSlot.keystore), [key.path]);
    await first.changePath(PathSlot.config, config.path, picked: true);
    expect(first.directory.text, isEmpty);
    final second = await restart();
    expect(second.config.text, config.path);
    expect(second.directory.text, isEmpty);
    expect(second.signing.file.text, isEmpty);
    expect(calls, isNot(contains('passwords')));
    await second.changePath(PathSlot.directory, temp.path, picked: true);
    await second.changePath(PathSlot.keystore, key.path, picked: true);
    final third = await restart();
    expect(third.signing.file.text, key.path);
    expect(third.signing.alias.text, 'old');
    expect(third.directory.text, temp.path);
    expect(calls, contains('passwords'));
    key.deleteSync();
    final last = await restart();
    expect(last.signing.file.text, isEmpty);
    expect(last.profiles.recent(PathSlot.keystore), isEmpty);
  });

  test('已保存的证书信息不能直接作为默认路径，选择后可读取密码', () async {
    final key = makeFile('saved.jks');
    saved = jsonEncode({
      'keys': {key.path: 'release'},
      'channels': {},
    });
    final w = Workspace();
    addTearDown(w.dispose);
    await w.load();
    expect(w.signing.file.text, isEmpty);
    expect(calls, isNot(contains('passwords')));
    await w.selectKey(key.path);
    expect(w.signing.alias.text, 'release');
    expect(w.signing.store.text, 'demo-secret');
    expect(calls, contains('passwords'));
    await w.selectKey('/test/another.jks');
    expect(w.signing.store.text, isEmpty);
    expect(w.signing.alias.text, isEmpty);
  });

  testWidgets('文件面板和下拉选择立即保存，菜单重新展开过滤删除项，取消不改历史', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1080, 780));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final first = makeFile('第一份.apk');
    final second = makeFile('第二份.apk');
    await tester.pumpWidget(const Toolbox());
    await tester.pumpAndSettle();
    final picker = find.byTooltip('选择文件').first;
    for (final item in [first, second]) {
      choice = item.path;
      await tester.tap(picker);
      await tester.pumpAndSettle();
    }
    expect(jsonDecode(saved!)['history']['inputApk'], [
      second.path,
      first.path,
    ]);
    final history = find.byTooltip('选择历史记录 · 待签名 APK');
    await tester.tap(history);
    await tester.pumpAndSettle();
    expect(find.text('第二份.apk'), findsOneWidget);
    await tester.tap(find.text('第一份.apk'));
    await tester.pumpAndSettle();
    expect(find.text(first.path), findsOneWidget);
    expect(find.text(p.join(temp.path, '第一份-signed.apk')), findsOneWidget);
    expect(jsonDecode(saved!)['history']['inputApk'], [
      first.path,
      second.path,
    ]);
    second.deleteSync();
    final before = saved;
    choice = null;
    await tester.tap(picker);
    await tester.pumpAndSettle();
    expect(saved, before);
    await tester.tap(history);
    await tester.pumpAndSettle();
    expect(find.text('第二份.apk'), findsNothing);
    expect(find.text('第一份.apk'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
