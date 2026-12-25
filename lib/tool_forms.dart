import 'package:flutter/material.dart';

import 'fields.dart';
import 'workspace.dart';

/// 四个独立入口按需组合 APK、证书和渠道输入。
class ToolForms extends StatefulWidget {
  /// [workspace] 保存页面间共享的用户输入。
  const ToolForms(this.workspace, {super.key});
  final Workspace workspace;

  /// 初始化表单交互。
  @override
  State<ToolForms> createState() => _ToolFormsState();
}

class _ToolFormsState extends State<ToolForms> {
  Workspace get w => widget.workspace;

  /// 为 [key] 构建密码输入，只有签名页 [signing] 需要自动读取别名。
  Widget _passwords(KeyFields key, {required bool signing}) => FieldRow(
    '密钥库密码',
    Row(
      children: [
        Expanded(
          child: Password(
            key.store,
            signing ? '输入密码' : '至少 6 位',
            onChanged: signing ? (_) => w.scheduleAliases() : null,
          ),
        ),
        const Padding(
          padding: EdgeInsets.symmetric(horizontal: 16),
          child: Text('私钥密码', style: TextStyle(fontSize: 13)),
        ),
        Expanded(child: Password(key.key, '留空则同左侧')),
      ],
    ),
  );

  /// 在一致的字段中选择、识别或手填私钥别名。
  Widget _alias() => FieldRow(
    '别名 Alias',
    Row(
      children: [
        Expanded(
          child: TextField(
            controller: w.signing.alias,
            decoration: InputDecoration(
              hintText: '输入或自动识别',
              suffixIcon: w.aliases.isEmpty
                  ? null
                  : PopupMenuButton<String>(
                      tooltip: '选择别名',
                      icon: const Icon(Icons.expand_more, size: 18),
                      itemBuilder: (_) => [
                        for (final name in w.aliases)
                          PopupMenuItem(value: name, child: Text(name)),
                      ],
                      onSelected: (name) => setState(() {
                        w.signing.alias.text = name;
                        w.aliasHint = '';
                      }),
                    ),
            ),
          ),
        ),
        const SizedBox(width: 10),
        OutlinedButton(
          onPressed: w.reading ? null : w.readAliases,
          child: Text(w.reading ? '读取中…' : '读取别名'),
        ),
      ],
    ),
  );

  /// 渠道配置在独立打包和签名后打包间共享。
  Widget _channels() => Section('渠道配置', Icons.account_tree_outlined, [
    PathField(w, PathSlot.config, '配置文件', '选择 Walle 渠道配置 JSON', types: 'json'),
    PathField(w, PathSlot.directory, '输出目录', '选择渠道 APK 保存目录'),
  ]);

  /// 组合签名方案和可选多渠道任务。
  Widget _options() => Section('签名选项', Icons.tune_rounded, [
    FieldRow(
      '签名方案',
      Wrap(
        spacing: 12,
        runSpacing: 6,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          for (final v in [1, 2, 3, 4])
            Tooltip(
              message: const [
                '兼容 Android 6.0 及以下',
                'Android 7.0 起支持，Walle 必需',
                'Android 9.0 起支持',
                '增量安装，额外生成 .idsig',
              ][v - 1],
              child: FilterChip(
                label: Text('v$v'),
                selected: w.versions.contains(v),
                onSelected: (on) => setState(() {
                  on ? w.versions.add(v) : w.versions.remove(v);
                }),
              ),
            ),
          const Text(
            '推荐 v2 + v3',
            style: TextStyle(color: muted, fontSize: 12),
          ),
        ],
      ),
    ),
    Row(
      children: [
        const Expanded(child: Text('签名后多渠道打包', style: TextStyle(fontSize: 13))),
        SizedBox(
          height: 30,
          child: Switch.adaptive(
            value: w.withChannels,
            onChanged: (on) => setState(() => w.withChannels = on),
          ),
        ),
      ],
    ),
  ]);

  /// 签名工具的输入、证书与输出设置。
  List<Widget> _sign() => [
    Section('APK 文件', Icons.inventory_2_outlined, [
      PathField(
        w,
        PathSlot.inputApk,
        '待签名 APK',
        '选择需要签名的 APK 文件',
        types: 'apk',
      ),
      PathField(
        w,
        PathSlot.outputApk,
        '输出 APK',
        '默认保存在原文件目录',
        name: 'signed.apk',
      ),
    ]),
    Section('签名证书', Icons.vpn_key_outlined, [
      PathField(
        w,
        PathSlot.keystore,
        'Keystore',
        '选择 .jks、.keystore 或 .p12 文件',
      ),
      _passwords(w.signing, signing: true),
      _alias(),
      if (w.aliasHint.isNotEmpty)
        FieldRow(
          '',
          Text(
            w.aliasHint,
            style: const TextStyle(color: Colors.deepOrange, fontSize: 12),
          ),
        ),
    ]),
    _options(),
    if (w.withChannels) _channels(),
  ];

  /// 已签名 APK 可直接进入校验或多渠道流程。
  List<Widget> _verify() => [
    Section('验证文件', Icons.verified_user_outlined, [
      PathField(w, PathSlot.verifyApk, 'APK 文件', '选择要验证的 APK 文件', types: 'apk'),
      const FieldRow(
        '',
        Text(
          '如同目录存在同名 .idsig 文件，将同时检查 v4 签名。',
          style: TextStyle(color: muted, fontSize: 13),
        ),
      ),
    ]),
  ];

  /// 独立打包入口无需选择私钥。
  List<Widget> _package() => [
    Section('源文件', Icons.inventory_2_outlined, [
      PathField(
        w,
        PathSlot.channelApk,
        '已签名 APK',
        '选择已通过 v2 签名的 APK',
        types: 'apk',
      ),
    ]),
    _channels(),
  ];

  /// 新建证书时单独保留主题和有效期。
  List<Widget> _generate() => [
    Section('密钥库', Icons.vpn_key_outlined, [
      PathField(
        w,
        PathSlot.newKeystore,
        '输出文件',
        '选择新证书的保存位置',
        name: 'release.jks',
      ),
      FieldRow('别名 Alias', TextField(controller: w.generating.alias)),
      _passwords(w.generating, signing: false),
    ]),
    Section('证书信息', Icons.badge_outlined, [
      FieldRow('证书主题', TextField(controller: w.subject)),
      FieldRow(
        '有效天数',
        TextField(controller: w.days, keyboardType: TextInputType.number),
      ),
    ]),
  ];

  /// 按 [context] 可用空间滚动，切换工具时重置滚动位置和密码可见状态。
  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    key: ValueKey(w.selected),
    padding: const EdgeInsets.fromLTRB(32, 0, 32, 8),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: switch (w.selected) {
        Tool.sign => _sign(),
        Tool.verify => _verify(),
        Tool.channels => _package(),
        Tool.generate => _generate(),
      },
    ),
  );
}
