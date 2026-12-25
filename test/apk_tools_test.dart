import 'dart:io';

import 'package:android_apk_tools/apk_tools.dart';
import 'package:android_apk_tools/workspace.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

/// 使用无业务内容的测试 APK 和临时证书验证随包分发的二进制工具。
void main() {
  late Directory temp;
  late ApkTools tools;
  late Credentials keys;
  late Channels channels;
  final logs = <String>[];
  final fixture = p.absolute('test/fixtures/unsigned.apk');
  setUp(() async {
    temp = await Directory.systemTemp.createTemp('工具箱 测试');
    logs.clear();
    tools = ApkTools(
      logs.add,
      root: Platform.environment['TEST_TOOLS'] ?? p.absolute('Resources/tools'),
    );
    keys = (
      path: p.join(temp.path, '签名.jks'),
      alias: 'release',
      store: 'release',
      key: 'private-key-123',
    );
    channels = (
      config: p.join(temp.path, '渠道.json'),
      directory: p.join(temp.path, '多渠道'),
    );
    await File(channels.config).writeAsString(
      '{"channelInfoList":[{"channel":"one","alias":"小米"},{"channel":"two"}]}',
    );
  });
  tearDown(() => temp.delete(recursive: true));

  test(
    '内置工具生成证书，支持独立密码、读取别名、签名、验签与多渠道打包',
    () async {
      expect(tools.missing, isEmpty);
      await tools.generate(keys, 'CN=测试,O=Android,C=CN', 365);
      expect(await tools.aliases(keys.path, keys.store), [keys.alias]);
      await expectLater(
        tools.generate(keys, 'CN=test', 365),
        throwsA(isA<ToolError>()),
      );
      final signed = p.join(temp.path, '测试 signed.apk');
      await tools.sign(fixture, keys, {2, 3}, signed, channels: channels);
      expect(logs.join(), isNot(contains(keys.key)));
      final output = p.join(channels.directory, '测试 signed_小米.apk');
      final report = await tools.verify(output);
      for (final v in [2, 3]) {
        expect(report, matches(RegExp('Verified using v$v scheme .*: true')));
      }
      expect(Directory(channels.directory).listSync(), hasLength(2));
      final v4 = p.join(temp.path, '全部方案.apk');
      await tools.sign(fixture, keys, {1, 2, 3, 4}, v4);
      expect(
        await tools.verify(v4),
        contains('Verified using v4 scheme (APK Signature Scheme v4): true'),
      );
      await tools.package(v4, channels);
      expect(Directory(channels.directory).listSync(), hasLength(4));
      await expectLater(
        tools.sign(fixture, keys, {2, 3}, signed),
        throwsA(isA<ToolError>()),
      );
    },
    timeout: const Timeout(Duration(minutes: 1)),
  );

  test('拒绝未签名的 APK、错误密码和包含路径的渠道名', () async {
    await expectLater(tools.verify(fixture), throwsA(isA<ToolError>()));
    await tools.generate(keys, 'CN=test', 365);
    await expectLater(
      tools.aliases(keys.path, 'wrong-password'),
      throwsA(
        predicate(
          (e) => e is ToolError && !e.toString().contains('wrong-password'),
        ),
      ),
    );
    await File(
      channels.config,
    ).writeAsString('{"channelInfoList":[{"channel":"../bad"}]}');
    await expectLater(
      tools.package(fixture, channels),
      throwsA(isA<ToolError>()),
    );
    expect(Directory(channels.directory).existsSync(), isFalse);
  });

  test('包内工具缺失时直接报错，不使用宿主机 Java', () async {
    final empty = ApkTools(logs.add, root: temp.path);
    expect(empty.missing, contains('runtime/bin/java'));
    await expectLater(empty.verify(fixture), throwsA(isA<ToolError>()));
  });

  test('含多份私钥时不自动选择第一个别名', () async {
    await tools.generate(keys, 'CN=test', 365);
    final result = await Process.run(
      p.join(tools.root, 'runtime/bin/keytool'),
      [
        '-genkeypair',
        '-keystore',
        keys.path,
        '-alias',
        'second',
        '-keyalg',
        'RSA',
        '-dname',
        'CN=second',
        '-storepass:env',
        'PASS',
        '-keypass:env',
        'PASS',
      ],
      includeParentEnvironment: false,
      environment: {'PASS': keys.store},
    );
    expect(result.exitCode, 0, reason: result.stderr.toString());
    final workspace = Workspace(root: tools.root);
    addTearDown(workspace.dispose);
    workspace.signing.file.text = keys.path;
    workspace.signing.store.text = keys.store;
    await workspace.readAliases();
    expect(workspace.aliases, containsAll(['release', 'second']));
    expect(workspace.signing.alias.text, isEmpty);
    expect(workspace.aliasHint, contains('多个私钥'));
  });
}
