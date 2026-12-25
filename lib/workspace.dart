import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;

import 'apk_tools.dart';

/// macOS 负责与系统交互，任务执行和数据校验统一由 Dart 处理。
const desktop = MethodChannel('apk_tools/desktop');

/// 工具导航与主操作定义，新增工具不依赖签名页。
enum Tool {
  sign('APK 签名', '对齐 APK 并签名，完成后自动校验签名。', Icons.draw_outlined, '开始签名'),
  verify('签名验证', '检查 APK 签名方案、签名者和证书指纹。', Icons.verified_user_outlined, '验证签名'),
  channels(
    '多渠道打包',
    '通过 Walle 为已签名的 APK 写入渠道信息，需要 v2 签名。',
    Icons.account_tree_outlined,
    '开始打包',
  ),
  generate(
    '生成 Keystore',
    '创建 JKS 密钥库和 RSA 2048 位密钥对，完成后可直接用于签名。',
    Icons.vpn_key_outlined,
    '生成证书',
  );

  /// [title] 和 [icon] 用于导航，[description] 说明用途，[action] 为执行按钮文字。
  const Tool(this.title, this.description, this.icon, this.action);
  final String title, description, action;
  final IconData icon;
}

/// 按选框分开记录历史，签名后的渠道配置与独立打包页共用同一组。
enum PathSlot {
  inputApk,
  outputApk,
  keystore,
  verifyApk,
  channelApk,
  config,
  directory,
  newKeystore;

  /// [path] 必须仍指向该选框所需的文件或目录，断开的链接也会被过滤。
  bool exists(String path) =>
      p.isAbsolute(path) &&
      (this == directory
          ? Directory(path).existsSync()
          : File(path).existsSync());
}

/// 路径历史与非敏感配置共用本地偏好，密码只经过系统钥匙串接口。
class Profiles {
  final keys = <String, String>{};
  final channels = <String, String>{};
  final _history = <PathSlot, List<String>>{};
  // 旧记录可能来自原生应用或自动推算，仅供用户从下拉框重新选择。
  final _previous = <PathSlot, List<String>>{};

  /// 按最近选择顺序检查 [slot] 的记录，避免启动后删除的文件仍出现在菜单。
  Iterable<String> recent(PathSlot slot) =>
      <String>{...?_history[slot], ...?_previous[slot]}.where(slot.exists);

  /// [slot] 只有经过本工具实际选择的有效路径才能用于默认回填。
  String? lastSelected(PathSlot slot) =>
      _history[slot]?.where(slot.exists).firstOrNull;

  /// 判断 [path] 是否是 [slot] 中已选择且仍然有效的记录。
  bool wasSelected(PathSlot slot, String path) =>
      (_history[slot]?.contains(path) ?? false) && slot.exists(path);

  /// 只读本工具的偏好。旧版会导入外部配置，无法确认来源的三类路径不参与回填。
  Future<void> load() async {
    final value = await desktop.invokeMethod<String>('profiles');
    if (value == null) return;
    final json = jsonDecode(value);
    keys.addAll(Map<String, String>.from(json['keys']));
    channels.addAll(Map<String, String>.from(json['channels']));
    const manualSlots = {
      PathSlot.keystore,
      PathSlot.config,
      PathSlot.directory,
    };
    for (final slot in PathSlot.values) {
      final old = json['previous']?[slot.name];
      if (old is List) _previous[slot] = old.whereType<String>().toList();
      final paths = json['history']?[slot.name];
      if (paths is! List) continue;
      final imported =
          json['historyVersion'] == null && manualSlots.contains(slot);
      (imported ? _previous : _history)[slot] = paths
          .whereType<String>()
          .toSet()
          .toList();
    }
  }

  /// 将 [slot] 的 [path] 提到首位。保存面板选中的新路径在文件生成前不参与回填。
  void remember(PathSlot slot, String path) {
    if (!p.isAbsolute(path)) return;
    _previous[slot]?.remove(path);
    final paths = _history.putIfAbsent(slot, () => []);
    paths.remove(path);
    paths.insert(0, path);
  }

  /// 一次写入本次修改的路径和关联配置，不写入密码。
  Future<void> save() => desktop.invokeMethod('saveProfiles', {
    'profiles': jsonEncode({
      'historyVersion': 2,
      'previous': {
        for (final entry in _previous.entries) entry.key.name: entry.value,
      },
      'keys': keys,
      'channels': channels,
      'history': {
        for (final entry in _history.entries) entry.key.name: entry.value,
      },
    }),
  });
}

/// 表单按用途分别持有输入，切换工具时保留用户的编辑内容。
class KeyFields {
  /// [create] 仅在新建证书时提供默认别名。
  KeyFields({bool create = false})
    : alias = TextEditingController(text: create ? 'release' : '');
  final file = TextEditingController();
  final TextEditingController alias;
  final store = TextEditingController();
  final key = TextEditingController();

  /// 执行前复制参数，密码保持原样。
  Credentials get value => (
    path: file.text.trim(),
    alias: alias.text.trim(),
    store: store.text,
    key: key.text,
  );

  /// 将刚创建的 [credentials] 回填到签名页。
  void fill(Credentials credentials) {
    if (file.text != credentials.path) file.text = credentials.path;
    alias.text = credentials.alias;
    store.text = credentials.store;
    key.text = credentials.key;
  }

  /// 释放包括密码在内的所有输入框。
  void dispose() {
    for (final field in [file, alias, store, key]) {
      field.dispose();
    }
  }
}

/// 管理各工具共享的表单、任务进度和日志。
class Workspace extends ChangeNotifier {
  /// [root] 仅供测试指定内置工具目录。
  Workspace({String? root}) {
    tools = ApkTools(_log, root: root);
    missing = tools.missing;
  }
  late final ApkTools tools;
  late final List<String> missing;
  final profiles = Profiles();
  final signing = KeyFields();
  final generating = KeyFields(create: true);
  final apk = TextEditingController();
  final output = TextEditingController();
  final verifyApk = TextEditingController();
  final channelApk = TextEditingController();
  final config = TextEditingController();
  final directory = TextEditingController();
  final subject = TextEditingController(text: 'CN=Android,O=Release,C=CN');
  final days = TextEditingController(text: '36500');
  final versions = <int>{2, 3};
  final logs = <String>[];
  Tool selected = Tool.sign;
  bool withChannels = false, busy = false, reading = false, failed = false;
  String status = '', result = '', aliasHint = '';
  List<String> aliases = [];
  Timer? _timer;
  int _revision = 0;
  bool _closed = false;

  /// 选框、历史记录与输入控制器一一对应。
  late final paths = <PathSlot, TextEditingController>{
    PathSlot.inputApk: apk,
    PathSlot.outputApk: output,
    PathSlot.keystore: signing.file,
    PathSlot.verifyApk: verifyApk,
    PathSlot.channelApk: channelApk,
    PathSlot.config: config,
    PathSlot.directory: directory,
    PathSlot.newKeystore: generating.file,
  };

  /// 恢复各选框最近仍可用的路径。启动过程中用户已填写的内容优先。
  Future<void> load() async {
    try {
      await profiles.load();
      if (_closed) return;
      for (final entry in paths.entries) {
        if (entry.key == PathSlot.keystore || entry.value.text.isNotEmpty) {
          continue;
        }
        final path = profiles.lastSelected(entry.key);
        if (path != null) entry.value.text = path;
      }
      final key = profiles.lastSelected(PathSlot.keystore);
      if (key != null && signing.file.text.isEmpty) {
        await selectKey(key);
      } else {
        notifyListeners();
      }
    } on PlatformException catch (e) {
      _log('无法读取配置：${e.message}');
    } on FormatException {
      _log('已保存的配置格式异常，请重新选择文件');
    }
  }

  /// 处理 [slot] 的 [path]。原生面板和下拉选择 [picked] 立即保存，手输文件只记录有效路径。
  Future<void> changePath(
    PathSlot slot,
    String path, {
    bool picked = false,
  }) async {
    final field = paths[slot]!;
    if (field.text != path) field.text = path;
    switch (slot) {
      case PathSlot.inputApk:
        inputChanged(path);
      case PathSlot.keystore:
        unawaited(selectKey(path));
      case PathSlot.config:
        // 仅恢复用户曾亲自选择并与当前 JSON 关联的目录。
        final stored = profiles.channels[path];
        if (stored != null &&
            profiles.wasSelected(PathSlot.directory, stored)) {
          directory.text = stored;
          profiles.remember(PathSlot.directory, stored);
        }
      default:
        break;
    }
    if (!picked && (slot == PathSlot.directory || !slot.exists(path))) return;
    if (!p.isAbsolute(path)) return;
    profiles.remember(slot, path);
    if (slot == PathSlot.directory && PathSlot.config.exists(config.text)) {
      profiles.channels[config.text] = path;
    }
    try {
      await profiles.save();
    } on PlatformException catch (e) {
      _log('保存路径历史失败：${e.message}');
    }
  }

  /// 切换到 [tool]，保留上次任务的完整日志。
  void select(Tool tool) {
    if (busy || selected == tool) return;
    selected = tool;
    status = result = '';
    failed = false;
    notifyListeners();
  }

  /// 选择新的 [path] 时默认在原目录输出，避免误用上一个 APK 的文件名。
  void inputChanged(String path) {
    output.text = path.isEmpty ? '' : '${p.withoutExtension(path)}-signed.apk';
  }

  /// 切换到证书 [path]，每次切换先清除上一份密码，再按需读取钥匙串。
  Future<void> selectKey(String path) async {
    signing.fill((
      path: path,
      alias: profiles.keys[path] ?? '',
      store: '',
      key: '',
    ));
    scheduleAliases();
    if (!profiles.keys.containsKey(path) || !PathSlot.keystore.exists(path)) {
      return;
    }
    final revision = _revision;
    try {
      final saved = await desktop.invokeMapMethod<String, String>('passwords', {
        'path': path,
      });
      if (_closed || revision != _revision || saved == null) return;
      signing.store.text = saved['Store'] ?? '';
      signing.key.text = saved['Key'] ?? '';
      scheduleAliases();
    } on PlatformException catch (e) {
      if (_closed || revision != _revision) return;
      aliasHint = '钥匙串读取失败，请手动输入密码。';
      _log('${e.message}');
    }
  }

  /// 密码输入停止后读取别名。版本号避免异步结果覆盖新选择。
  void scheduleAliases() {
    _timer?.cancel();
    _revision++;
    reading = false;
    aliases = [];
    aliasHint = '';
    if (signing.store.text.isNotEmpty &&
        File(signing.file.text.trim()).existsSync()) {
      _timer = Timer(const Duration(milliseconds: 500), readAliases);
    }
    notifyListeners();
  }

  /// 手动或自动加载当前私钥别名，有多个时允许用户选择。
  Future<void> readAliases() async {
    _timer?.cancel();
    final revision = ++_revision;
    reading = true;
    aliasHint = '';
    notifyListeners();
    try {
      final names = await tools.aliases(
        signing.file.text.trim(),
        signing.store.text,
      );
      if (_closed || revision != _revision) return;
      aliases = names;
      if (signing.alias.text.trim().isEmpty) {
        if (names.length == 1) {
          signing.alias.text = names.single;
        } else {
          aliasHint = '此密钥库含多个私钥，请在下拉列表中选择别名。';
        }
      }
    } catch (e) {
      if (!_closed && revision == _revision) {
        aliasHint = '未能读取别名，请检查证书和密码。';
        _log('$e');
      }
    } finally {
      if (!_closed && revision == _revision) {
        reading = false;
        notifyListeners();
      }
    }
  }

  /// 追加 [line] 到当前任务的执行记录。
  void _log(String line) {
    if (_closed) return;
    logs.add(line);
    notifyListeners();
  }

  /// 成功后补记手动输入和实际生成的文件，钥匙串拒绝访问不影响已有路径记录。
  Future<void> _saveResult() async {
    final slots = switch (selected) {
      Tool.sign => [PathSlot.inputApk, PathSlot.outputApk, PathSlot.keystore],
      Tool.generate => [PathSlot.newKeystore],
      Tool.verify => [PathSlot.verifyApk],
      Tool.channels => [PathSlot.channelApk],
    };
    if (selected == Tool.channels || (selected == Tool.sign && withChannels)) {
      slots.addAll([PathSlot.config, PathSlot.directory]);
      profiles.channels[config.text.trim()] = directory.text.trim();
    }
    for (final slot in slots) {
      profiles.remember(slot, paths[slot]!.text.trim());
    }
    final saveKey = selected == Tool.sign || selected == Tool.generate;
    final credentials = signing.value;
    if (saveKey) profiles.keys[credentials.path] = credentials.alias;
    await profiles.save();
    if (saveKey) {
      await desktop.invokeMethod('savePasswords', {
        'path': credentials.path,
        'Store': credentials.store,
        'Key': credentials.key,
      });
    }
  }

  /// 执行当前工具，任务期间冻结表单，区分任务错误与配置保存错误。
  Future<void> run() async {
    if (busy) return;
    busy = true;
    failed = false;
    status = '正在处理…';
    result = '';
    logs.clear();
    notifyListeners();
    final channels = (
      config: config.text.trim(),
      directory: directory.text.trim(),
    );
    try {
      switch (selected) {
        case Tool.sign:
          if (signing.alias.text.trim().isEmpty &&
              signing.store.text.isNotEmpty) {
            await readAliases();
            if (aliasHint.isNotEmpty) throw ToolError(aliasHint);
          }
          await tools.sign(
            apk.text.trim(),
            signing.value,
            versions,
            output.text.trim(),
            channels: withChannels ? channels : null,
          );
          result = withChannels ? channels.directory : output.text.trim();
          // 保留用户为其他工具主动选过的文件，未选择时延续签名后自动带入的行为。
          for (final slot in [PathSlot.verifyApk, PathSlot.channelApk]) {
            if (profiles.recent(slot).isEmpty) {
              paths[slot]!.text = output.text.trim();
            }
          }
          status = withChannels ? '签名和多渠道打包完成' : '签名完成，验证通过';
        case Tool.verify:
          await tools.verify(verifyApk.text.trim());
          status = '签名验证通过';
        case Tool.channels:
          await tools.package(channelApk.text.trim(), channels);
          result = channels.directory;
          status = '多渠道打包完成';
        case Tool.generate:
          await tools.generate(
            generating.value,
            subject.text.trim(),
            int.tryParse(days.text.trim()) ?? 0,
          );
          signing.fill(generating.value);
          scheduleAliases();
          result = generating.value.path;
          status = '已生成证书并填入签名页';
      }
      try {
        await _saveResult();
      } on PlatformException catch (e) {
        status += '，配置未完整保存';
        _log('保存配置失败：${e.message}');
      }
    } catch (e) {
      failed = true;
      status = e.toString().split('\n').first;
      _log('$e');
    } finally {
      busy = false;
      if (!_closed) notifyListeners();
    }
  }

  /// 终止待处理的别名查询并释放各页输入。
  @override
  void dispose() {
    _closed = true;
    _timer?.cancel();
    signing.dispose();
    generating.dispose();
    for (final field in [
      apk,
      output,
      verifyApk,
      channelApk,
      config,
      directory,
      subject,
      days,
    ]) {
      field.dispose();
    }
    super.dispose();
  }
}
