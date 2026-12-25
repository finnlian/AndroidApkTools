import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;

/// 私钥输入。path 为文件路径，alias 为私钥别名，key 为空时复用 store 密码。
typedef Credentials = ({String path, String alias, String store, String key});

/// Walle 的 JSON 配置路径与输出目录。
typedef Channels = ({String config, String directory});

/// 仅使用随应用安装的工具。测试可通过 [root] 注入同样的目录结构。
class ApkTools {
  /// [log] 接收脱敏后的任务信息，[root] 默认从当前 macOS 可执行文件定位。
  ApkTools(this.log, {String? root}) : root = root ?? bundledRoot;

  /// 工具和第三方许可都从当前应用包内定位。
  static String get bundledRoot => p.join(
    p.dirname(p.dirname(Platform.resolvedExecutable)),
    'Resources',
    'tools',
  );

  final String root;
  final void Function(String) log;
  static const _java = 'runtime/bin/java';
  static const _keytool = 'runtime/bin/keytool';
  static const _signer = 'apksigner.jar';
  static const _walle = 'walle-cli-all.jar';

  /// 只检查应用包内文件，缺失时不回退到系统环境。
  List<String> get missing => [
    _java,
    _keytool,
    _signer,
    _walle,
    'zipalign',
    'lib64/libc++.dylib',
    'runtime/lib/modules',
    'runtime/lib/server/libjvm.dylib',
  ].where((name) => !File(p.join(root, name)).existsSync()).toList();

  /// 在隔离的环境中执行 [tool] 和 [args]。密码 [secrets] 仅传给当前子进程。
  Future<String> _run(
    String tool,
    List<String> args, {
    Map<String, String> secrets = const {},
  }) async {
    final jar = tool.endsWith('.jar');
    final command = p.join(root, jar ? _java : tool);
    // 缺少某个组件时只影响依赖它的工具。
    if (!File(command).existsSync() || !File(p.join(root, tool)).existsSync()) {
      throw ToolError('应用包内的 $tool 或其运行时缺失，请重新安装完整工具箱');
    }
    final result = await Process.run(
      command,
      [
        if (jar) ...[
          '-Dfile.encoding=UTF-8',
          '-Duser.language=en',
          '-jar',
          p.join(root, tool),
        ],
        if (tool == _keytool) ...[
          '-J-Duser.language=en',
          '-J-Duser.country=US',
        ],
        ...args,
      ],
      environment: {'LANG': 'en_US.UTF-8', ...secrets},
      includeParentEnvironment: false,
    );
    var text = '${result.stdout}\n${result.stderr}'.trim();
    // Walle 1.1.6 会自行捕获异常并以 0 退出，必须同时检查错误流和产物。
    if (result.exitCode != 0 ||
        (tool == _walle && result.stderr.toString().trim().isNotEmpty)) {
      for (final password in secrets.values) {
        if (password.isNotEmpty) text = text.replaceAll(password, '******');
      }
      throw ToolError('$tool 执行失败\n$text');
    }
    return text;
  }

  /// 检查 [path] 指向的 [label] 文件存在。
  void _input(String path, String label) {
    if (!p.isAbsolute(path) || !File(path).existsSync()) {
      throw ToolError('请选择有效的$label文件');
    }
  }

  /// 拒绝覆盖已有文件或链接，[path] 为目标文件名。
  void _unused(String path) {
    if (!p.isAbsolute(path)) throw ToolError('请选择输出路径');
    if (FileSystemEntity.typeSync(path, followLinks: false) !=
        FileSystemEntityType.notFound) {
      throw ToolError('输出已存在，请更换路径：$path');
    }
  }

  /// 在独立目录中执行 [task]，确保无论成功或失败都清理中间文件。
  Future<void> _temporary(Future<void> Function(String) task) async {
    final dir = await Directory.systemTemp.createTemp('apk-tools-');
    try {
      await task(dir.path);
    } finally {
      await dir.delete(recursive: true);
    }
  }

  /// 将已校验的 [source] 写入新文件 [target]，避免覆盖任务过程中新增的用户文件。
  Future<void> _publish(String source, String target) async {
    final file = File(target);
    await file.parent.create(recursive: true);
    await file.create(exclusive: true);
    try {
      await File(source).openRead().pipe(file.openWrite());
    } catch (_) {
      await file.delete();
      rethrow;
    }
  }

  /// 从 [path] 使用 [password] 读取私钥别名，不列入仅含公钥的证书条目。
  Future<List<String>> aliases(String path, String password) async {
    _input(path, 'Keystore');
    if (password.isEmpty) throw ToolError('请输入 Keystore 密码');
    final output = await _run(
      _keytool,
      ['-list', '-v', '-keystore', path, '-storepass:env', 'STORE_PASS'],
      secrets: {'STORE_PASS': password},
    );
    final names = <String>[];
    for (final entry
        in output.split(RegExp(r'^Alias name: ', multiLine: true)).skip(1)) {
      if (entry.contains('Entry type: PrivateKeyEntry')) {
        names.add(entry.split('\n').first.trim());
      }
    }
    if (names.isEmpty) throw ToolError('未找到可签名的私钥别名');
    return names;
  }

  /// 从 [credentials] 构造工具识别的密码环境变量。
  Map<String, String> _passwords(Credentials credentials) => {
    'STORE_PASS': credentials.store,
    'KEY_PASS': credentials.key.isEmpty ? credentials.store : credentials.key,
  };

  /// 按 [credentials] 创建 JKS，证书主题为 [subject]，有效期为 [days] 天。
  Future<void> generate(
    Credentials credentials,
    String subject,
    int days,
  ) async {
    _unused(credentials.path);
    if (credentials.alias.isEmpty || subject.isEmpty || days <= 0) {
      throw ToolError('请填写别名、证书主题和有效天数');
    }
    if (_passwords(credentials).values.any((s) => s.length < 6)) {
      throw ToolError('密码至少需要 6 位');
    }
    await _temporary((dir) async {
      final temp = p.join(dir, 'release.jks');
      log('正在生成 RSA 2048 位密钥对…');
      // JKS 支持库密码和私钥密码不同，PKCS12 在 keytool 中会忽略独立私钥密码。
      await _run(_keytool, [
        '-genkeypair',
        '-storetype',
        'JKS',
        '-keystore',
        temp,
        '-storepass:env',
        'STORE_PASS',
        '-keypass:env',
        'KEY_PASS',
        '-alias',
        credentials.alias,
        '-keyalg',
        'RSA',
        '-keysize',
        '2048',
        '-validity',
        '$days',
        '-dname',
        subject,
      ], secrets: _passwords(credentials));
      await _publish(temp, credentials.path);
      log('已生成证书：${credentials.path}');
    });
  }

  /// 校验 [apk] 的签名与证书，存在同名的 v4 签名文件时一并校验。
  Future<String> verify(String apk) async {
    _input(apk, ' APK ');
    log('校验签名 · ${p.basename(apk)}');
    final report = await _run(_signer, [
      'verify',
      '--verbose',
      '--print-certs',
      if (File('$apk.idsig').existsSync()) ...[
        '--v4-signature-file',
        '$apk.idsig',
      ],
      apk,
    ]);
    log(report);
    return report;
  }

  /// 将 [apk] 对齐后用 [credentials] 和 [versions] 签名到 [output]，可选执行 [channels]。
  Future<void> sign(
    String apk,
    Credentials credentials,
    Set<int> versions,
    String output, {
    Channels? channels,
  }) async {
    _input(apk, ' APK ');
    _input(credentials.path, ' Keystore ');
    _unused(output);
    _unused('$output.idsig');
    if (!output.toLowerCase().endsWith('.apk')) {
      throw ToolError('输出文件应以 .apk 结尾');
    }
    if (credentials.alias.isEmpty || credentials.store.isEmpty) {
      throw ToolError('请填写密钥别名和 Keystore 密码');
    }
    if (!versions.any((v) => v >= 1 && v <= 3) ||
        (versions.contains(4) &&
            !versions.contains(2) &&
            !versions.contains(3))) {
      throw ToolError('至少选择 v1、v2、v3 中的一项，v4 需要同时启用 v2 或 v3');
    }
    if (channels != null) {
      if (!versions.contains(2)) throw ToolError('Walle 多渠道打包需要开启 v2');
      _channelConfig(channels);
    }
    await _temporary((dir) async {
      final aligned = p.join(dir, 'aligned.apk');
      final signed = p.join(dir, 'signed.apk');
      log('对齐 APK · zipalign');
      await _run('zipalign', ['-P', '16', '4', apk, aligned]);
      log('签名 · ${versions.map((v) => "v$v").join(" + ")}');
      await _run(_signer, [
        'sign',
        '--ks',
        credentials.path,
        '--ks-key-alias',
        credentials.alias,
        '--ks-pass',
        'env:STORE_PASS',
        '--key-pass',
        'env:KEY_PASS',
        for (var v = 1; v <= 4; v++) ...[
          '--v$v-signing-enabled',
          '${versions.contains(v)}',
        ],
        '--out',
        signed,
        aligned,
      ], secrets: _passwords(credentials));
      await verify(signed);
      if (versions.contains(4)) {
        await _publish('$signed.idsig', '$output.idsig');
      }
      await _publish(signed, output);
      log('签名完成：$output');
    });
    if (channels != null) {
      try {
        await package(output, channels, verified: true);
      } catch (e) {
        throw ToolError('签名已完成，渠道打包失败，可单独重试打包\n$output\n$e');
      }
    }
  }

  /// 校验 [channels] 中会被 Walle 拼入文件名的字段，禁止目录穿越和同名覆盖。
  Map<String, dynamic> _channelConfig(Channels channels) {
    _input(channels.config, '渠道配置');
    if (!p.isAbsolute(channels.directory)) throw ToolError('请选择渠道输出目录');
    final data = jsonDecode(File(channels.config).readAsStringSync());
    final items = data is Map<String, dynamic> ? data['channelInfoList'] : null;
    if (items is! List || items.isEmpty) {
      throw ToolError('渠道配置需要非空的 channelInfoList');
    }
    final names = <String>{};
    for (final item in items) {
      final channel = item is Map ? item['channel'] : null;
      final alias = item is Map ? item['alias'] : null;
      final name = alias == null || alias == '' ? channel : alias;
      if (channel is! String ||
          channel.trim().isEmpty ||
          name is! String ||
          name.trim().isEmpty ||
          name.contains(RegExp(r'[/\\\x00-\x1f]')) ||
          !names.add(name.toLowerCase())) {
        throw ToolError('渠道名不能为空，输出名不能重复或包含路径分隔符');
      }
    }
    return data;
  }

  /// 用 [channels] 给已签名的 [apk] 写入渠道信息。[verified] 表示刚完成签名校验。
  Future<void> package(
    String apk,
    Channels channels, {
    bool verified = false,
  }) async {
    final config = _channelConfig(channels);
    if (!verified) {
      final report = await verify(apk);
      if (!RegExp(r'Verified using v2 scheme .*: true').hasMatch(report)) {
        throw ToolError('请使用已通过 v2 签名的 APK');
      }
    }
    await _temporary((dir) async {
      final snapshot = File(p.join(dir, 'config.json'));
      await snapshot.writeAsString(jsonEncode(config));
      final out = await Directory(p.join(dir, 'channels')).create();
      log('正在写入渠道信息 · Walle');
      await _run(_walle, ['batch2', '-f', snapshot.path, apk, out.path]);
      final files = out
          .listSync()
          .whereType<File>()
          .where((f) => f.path.endsWith('.apk'))
          .toList();
      if (files.length != (config['channelInfoList'] as List).length) {
        throw ToolError('实际生成的 APK 数量与渠道配置不一致');
      }
      final targets = {
        for (final file in files)
          file.path: p.join(channels.directory, p.basename(file.path)),
      };
      for (final path in targets.values) {
        _unused(path);
      }
      for (final entry in targets.entries) {
        await _publish(entry.key, entry.value);
        log('已生成 ${p.basename(entry.value)}');
      }
      log('共生成 ${files.length} 个渠道包：${channels.directory}');
    });
  }
}

/// 可直接展示给用户的错误，消息不包含命令行密码。
class ToolError implements Exception {
  /// [message] 为输入校验或工具返回的错误信息。
  ToolError(this.message);
  final String message;

  /// 将错误格式化为任务日志。
  @override
  String toString() => message;
}
