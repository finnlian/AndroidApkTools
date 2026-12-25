import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'fields.dart';
import 'third_party.dart';
import 'tool_forms.dart';
import 'workspace.dart';

/// 启动本地桌面工具箱。
void main() {
  WidgetsFlutterBinding.ensureInitialized();
  LicenseRegistry.addLicense(bundledLicenses);
  runApp(const Toolbox());
}

/// 桌面应用主题和中文本地化。
class Toolbox extends StatelessWidget {
  /// [key] 为根组件标识。
  const Toolbox({super.key});

  /// 为 [context] 设置统一的桌面控件尺寸和色彩。
  @override
  Widget build(BuildContext context) {
    final border = OutlineInputBorder(
      borderRadius: BorderRadius.circular(8),
      borderSide: const BorderSide(color: line),
    );
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'APK 工具箱',
      locale: const Locale('zh', 'CN'),
      supportedLocales: const [Locale('zh', 'CN')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(
          seedColor: primary,
        ).copyWith(primary: primary, surface: Colors.white, onSurface: ink),
        scaffoldBackgroundColor: const Color(0xFFF6F8FC),
        dividerColor: line,
        fontFamily: '.AppleSystemUIFont',
        splashFactory: NoSplash.splashFactory,
        inputDecorationTheme: InputDecorationTheme(
          filled: true,
          fillColor: const Color(0xFFFBFCFE),
          isDense: true,
          constraints: const BoxConstraints.tightFor(height: 39),
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 12,
            vertical: 11,
          ),
          hintStyle: const TextStyle(fontSize: 13, color: Color(0xFF8B97AA)),
          suffixIconConstraints: const BoxConstraints.tightFor(
            width: 40,
            height: 38,
          ),
          enabledBorder: border,
          focusedBorder: border.copyWith(
            borderSide: const BorderSide(color: primary, width: 1.4),
          ),
        ),
        textTheme: const TextTheme(
          bodyLarge: TextStyle(color: ink, fontSize: 14),
          bodyMedium: TextStyle(color: ink, fontSize: 14),
        ),
        chipTheme: ChipThemeData(
          selectedColor: tint,
          backgroundColor: Colors.white,
          checkmarkColor: primary,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(7)),
          side: WidgetStateBorderSide.resolveWith(
            (states) => BorderSide(
              color: states.contains(WidgetState.selected)
                  ? const Color(0xFFB6C8FF)
                  : line,
            ),
          ),
          labelStyle: TextStyle(
            color: WidgetStateColor.resolveWith(
              (states) => states.contains(WidgetState.selected)
                  ? const Color(0xFF2146B8)
                  : ink,
            ),
            fontSize: 14,
            fontWeight: FontWeight.w600,
          ),
        ),
        outlinedButtonTheme: OutlinedButtonThemeData(
          style: OutlinedButton.styleFrom(
            minimumSize: const Size(88, 39),
            side: const BorderSide(color: line),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(8),
            ),
          ),
        ),
        filledButtonTheme: FilledButtonThemeData(
          style: FilledButton.styleFrom(
            minimumSize: const Size(138, 42),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(9),
            ),
          ),
        ),
      ),
      home: const Workbench(),
    );
  }
}

/// 工具导航、操作栏和日志为所有工具共用。
class Workbench extends StatefulWidget {
  /// [key] 标识工作区。
  const Workbench({super.key});

  /// 创建工作区并加载偏好设置。
  @override
  State<Workbench> createState() => _WorkbenchState();
}

class _WorkbenchState extends State<Workbench> {
  final w = Workspace();

  /// 在原生窗口准备好后恢复最近配置。
  @override
  void initState() {
    super.initState();
    w.load();
  }

  /// 释放任务状态。
  @override
  void dispose() {
    w.dispose();
    super.dispose();
  }

  /// 打开当前任务的可复制日志，执行中同步追加结果。
  Future<void> _showLog() => showDialog<void>(
    context: context,
    builder: (context) => ListenableBuilder(
      listenable: w,
      builder: (context, _) => AlertDialog(
        title: Text(
          w.status.isEmpty ? '执行日志' : w.status,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
        ),
        content: SizedBox(
          width: 640,
          child: SingleChildScrollView(
            child: SelectableText(
              w.logs.isEmpty ? '暂无执行记录' : w.logs.join('\n\n'),
              style: const TextStyle(
                fontFamily: 'Menlo',
                fontSize: 12.5,
                height: 1.65,
              ),
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: w.busy
                ? null
                : () {
                    w.logs.clear();
                    Navigator.pop(context);
                  },
            child: const Text('清空日志'),
          ),
          TextButton(
            onPressed: () =>
                Clipboard.setData(ClipboardData(text: w.logs.join('\n\n'))),
            child: const Text('复制日志'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('关闭'),
          ),
        ],
      ),
    ),
  );

  /// 打开应用包内的依赖清单，不提供系统工具路径配置。
  void _dependencies() => showDialog<void>(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text('关于 APK 工具箱'),
      content: Text(
        [
          'Android Build Tools 35.0.0 · apksigner / zipalign',
          'Amazon Corretto 17 · Java / keytool',
          'Walle 1.1.6 · 多渠道打包',
          w.missing.isEmpty ? '全部来自应用包，可离线使用。' : '缺失文件：${w.missing.join("、")}',
        ].join('\n\n'),
      ),
      actions: [
        TextButton(
          onPressed: () =>
              desktop.invokeMethod('reveal', {'path': w.tools.root}),
          child: const Text('显示工具目录'),
        ),
        TextButton(
          onPressed: () =>
              showLicensePage(context: context, applicationName: 'APK 工具箱'),
          child: const Text('第三方开源许可'),
        ),
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('关闭'),
        ),
      ],
    ),
  );

  /// [tool] 对应独立的工具入口。
  Widget _item(Tool tool) {
    final active = w.selected == tool;
    final color = active ? primary : const Color(0xFF46546C);
    return Padding(
      padding: const EdgeInsets.only(bottom: 5),
      child: Material(
        color: active ? tint : Colors.transparent,
        borderRadius: BorderRadius.circular(9),
        child: InkWell(
          borderRadius: BorderRadius.circular(9),
          onTap: w.busy ? null : () => w.select(tool),
          child: Container(
            height: 45,
            padding: const EdgeInsets.symmetric(horizontal: 14),
            child: Row(
              children: [
                Icon(tool.icon, size: 19, color: color),
                const SizedBox(width: 12),
                Flexible(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      tool.title,
                      style: TextStyle(
                        fontSize: 14,
                        color: color,
                        fontWeight: active ? FontWeight.w600 : FontWeight.w400,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// [text] 为侧栏工具组名称。
  Widget _group(String text) => Padding(
    padding: const EdgeInsets.fromLTRB(14, 28, 0, 10),
    child: Text(
      text,
      style: const TextStyle(
        color: muted,
        fontSize: 12,
        fontWeight: FontWeight.w500,
      ),
    ),
  );

  /// 左侧固定导航与工具包状态。
  Widget _sidebar() => Container(
    width: 206,
    padding: const EdgeInsets.fromLTRB(14, 28, 14, 19),
    decoration: const BoxDecoration(
      color: Colors.white,
      border: Border(right: BorderSide(color: line)),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 9, bottom: 8),
          child: Row(
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: primary,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(
                  Icons.layers_rounded,
                  color: Colors.white,
                  size: 25,
                ),
              ),
              const SizedBox(width: 11),
              Flexible(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: const Text(
                    'APK 工具箱',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                      letterSpacing: -0.3,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
        _group('应用包'),
        _item(Tool.sign),
        _item(Tool.verify),
        _item(Tool.channels),
        _group('证书管理'),
        _item(Tool.generate),
        const Spacer(),
        const Divider(color: line, height: 32),
        InkWell(
          onTap: _dependencies,
          child: Padding(
            padding: const EdgeInsets.all(10),
            child: Row(
              children: [
                Icon(
                  Icons.circle,
                  size: 9,
                  color: w.missing.isEmpty
                      ? const Color(0xFF21A675)
                      : Colors.orange,
                ),
                const SizedBox(width: 9),
                Text(
                  w.missing.isEmpty ? '内置工具就绪' : '内置工具缺失',
                  style: const TextStyle(fontSize: 13, color: muted),
                ),
                const Spacer(),
                const Text(
                  '关于',
                  style: TextStyle(fontSize: 13, color: primary),
                ),
              ],
            ),
          ),
        ),
      ],
    ),
  );

  /// 启动任务。验签报告和失败详情直接展开，其余任务显示产物入口。
  Future<void> _run() async {
    FocusScope.of(context).unfocus();
    await w.run();
    if (mounted &&
        (w.failed || w.selected == Tool.verify) &&
        ModalRoute.of(context)!.isCurrent) {
      await _showLog();
    }
  }

  /// 展示当前任务的主操作和状态。
  Widget _footer() {
    final color = w.failed
        ? Colors.red.shade700
        : w.status.isEmpty || w.busy
        ? muted
        : const Color(0xFF12815E);
    final hint = switch (w.selected) {
      Tool.sign || Tool.generate => '密码仅保存到 macOS 钥匙串',
      Tool.verify => '本地验证，不修改原文件',
      Tool.channels => '保留原始 APK，不覆盖已有文件',
    };
    return Container(
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(top: BorderSide(color: line)),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 16),
      child: Row(
        children: [
          if (w.busy)
            const SizedBox.square(
              dimension: 16,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          else
            Icon(
              w.failed
                  ? Icons.error_outline
                  : w.status.isEmpty
                  ? Icons.lock_outline
                  : Icons.check_circle_outline,
              size: 17,
              color: color,
            ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              w.status.isEmpty ? hint : w.status,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(color: color, fontSize: 13),
            ),
          ),
          if (w.result.isNotEmpty)
            TextButton(
              onPressed: () =>
                  desktop.invokeMethod('reveal', {'path': w.result}),
              child: const Text('在访达中显示'),
            ),
          const SizedBox(width: 12),
          FilledButton.icon(
            onPressed: w.busy ? null : _run,
            icon: Icon(w.selected.icon, size: 18),
            label: Text(w.busy ? '执行中…' : w.selected.action),
          ),
        ],
      ),
    );
  }

  /// 在 [context] 的窗口内固定导航与操作按钮，内容独立滚动。
  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: w,
    builder: (context, _) => Scaffold(
      body: Row(
        children: [
          _sidebar(),
          Expanded(
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(32, 26, 32, 23),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              w.selected.title,
                              style: const TextStyle(
                                fontSize: 25,
                                fontWeight: FontWeight.bold,
                                letterSpacing: -0.5,
                              ),
                            ),
                            const SizedBox(height: 5),
                            Text(
                              w.selected.description,
                              style: const TextStyle(
                                fontSize: 13,
                                color: muted,
                              ),
                            ),
                          ],
                        ),
                      ),
                      OutlinedButton.icon(
                        onPressed: _showLog,
                        icon: const Icon(Icons.subject_rounded, size: 18),
                        label: const Text('执行日志'),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: AbsorbPointer(
                    absorbing: w.busy,
                    child: ExcludeFocus(excluding: w.busy, child: ToolForms(w)),
                  ),
                ),
                _footer(),
              ],
            ),
          ),
        ],
      ),
    ),
  );
}
