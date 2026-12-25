import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;

import 'workspace.dart';

const primary = Color(0xFF325DE8);
const ink = Color(0xFF182339);
const muted = Color(0xFF65738A);
const line = Color(0xFFE1E6EF);
const tint = Color(0xFFEAF0FF);

/// 同一组输入共享边框和标题。
class Section extends StatelessWidget {
  /// [title]、[icon] 描述分组，[children] 为表单行。
  const Section(this.title, this.icon, this.children, {super.key});
  final String title;
  final IconData icon;
  final List<Widget> children;

  /// 在 [context] 中布局表单，紧凑窗口允许外层滚动。
  @override
  Widget build(BuildContext context) => Container(
    margin: const EdgeInsets.only(bottom: 16),
    padding: const EdgeInsets.fromLTRB(21, 16, 21, 20),
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(14),
      border: Border.all(color: line),
    ),
    child: Column(
      children: [
        SizedBox(
          height: 28,
          child: Row(
            children: [
              Icon(icon, size: 19, color: primary),
              const SizedBox(width: 9),
              Text(
                title,
                style: const TextStyle(
                  fontWeight: FontWeight.w600,
                  fontSize: 15,
                ),
              ),
            ],
          ),
        ),
        for (final item in children)
          Padding(padding: const EdgeInsets.only(top: 12), child: item),
      ],
    ),
  );
}

/// 统一标签宽度和输入对齐方式。
class FieldRow extends StatelessWidget {
  /// [label] 为标签，[child] 可为输入框或组合控件。
  const FieldRow(this.label, this.child, {super.key});
  final String label;
  final Widget child;

  /// 在 [context] 中对齐标签和字段。
  @override
  Widget build(BuildContext context) => Row(
    children: [
      SizedBox(
        width: 106,
        child: Text(
          label,
          style: const TextStyle(fontSize: 13, color: Color(0xFF35435C)),
        ),
      ),
      Expanded(child: child),
    ],
  );
}

/// 可编辑路径框，历史下拉与原生文件面板共用同一选择逻辑。
class PathField extends StatelessWidget {
  /// [workspace] 提供 [slot] 的控制器与历史，[label] 和 [hint] 为界面提示。
  /// [types] 限定打开文件的类型，[name] 指定另存时建议的文件名。
  const PathField(
    this.workspace,
    this.slot,
    this.label,
    this.hint, {
    this.types = '',
    this.name = '',
    super.key,
  });

  final Workspace workspace;
  final PathSlot slot;
  final String label, hint, types, name;

  /// 根据选框用途确定原生面板。
  String get mode => switch (slot) {
    PathSlot.directory => 'directory',
    PathSlot.outputApk || PathSlot.newKeystore => 'save',
    _ => 'open',
  };

  /// 使用原生面板，用户取消时保持原值。[context] 用于检查面板返回时表单是否仍然可用。
  Future<void> _pick(BuildContext context) async {
    final current = workspace.paths[slot]!.text;
    final path = await desktop.invokeMethod<String>(mode, {
      'path': p.isAbsolute(current)
          ? (mode == 'directory' ? current : p.dirname(current))
          : '',
      'name': current.isEmpty ? name : p.basename(current),
      'types': types,
    });
    if (path != null && context.mounted) {
      await workspace.changePath(slot, path, picked: true);
    }
  }

  /// 展开时重新检查路径，使用文件名和完整路径区分同名文件。
  Widget _history() => PopupMenuButton<String>(
    tooltip: '选择历史记录 · $label',
    position: PopupMenuPosition.under,
    constraints: const BoxConstraints(
      minWidth: 340,
      maxWidth: 480,
      maxHeight: 340,
    ),
    icon: const Icon(Icons.keyboard_arrow_down_rounded, size: 20, color: muted),
    onSelected: (path) {
      // 菜单展开期间也可能发生移动或删除。
      if (slot.exists(path)) workspace.changePath(slot, path, picked: true);
    },
    itemBuilder: (_) {
      final items = workspace.profiles.recent(slot).toList();
      if (items.isEmpty) {
        return const [
          PopupMenuItem<String>(enabled: false, child: Text('暂无可用记录')),
        ];
      }
      return [
        for (final path in items)
          PopupMenuItem<String>(
            value: path,
            height: 58,
            child: Tooltip(
              message: path,
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          p.basename(path),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                        Text(
                          path,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 12, color: muted),
                        ),
                      ],
                    ),
                  ),
                  if (workspace.paths[slot]!.text == path)
                    const Icon(Icons.check_rounded, color: primary, size: 17),
                ],
              ),
            ),
          ),
      ];
    },
  );

  /// 在 [context] 中并排显示历史和文件夹入口，保留手动编辑。
  @override
  Widget build(BuildContext context) => FieldRow(
    label,
    TextField(
      controller: workspace.paths[slot],
      onChanged: (path) => workspace.changePath(slot, path),
      onSubmitted: (path) {
        if (slot == PathSlot.directory && slot.exists(path)) {
          workspace.changePath(slot, path, picked: true);
        }
      },
      decoration: InputDecoration(
        hintText: hint,
        suffixIconConstraints: const BoxConstraints.tightFor(
          width: 76,
          height: 38,
        ),
        suffixIcon: Row(
          children: [
            Expanded(child: _history()),
            Expanded(
              child: IconButton(
                tooltip: mode == 'save'
                    ? '另存为'
                    : mode == 'directory'
                    ? '选择目录'
                    : '选择文件',
                icon: const Icon(
                  Icons.folder_open_rounded,
                  size: 19,
                  color: primary,
                ),
                onPressed: () => _pick(context),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

/// 独立管理每个密码框的显示状态。
class Password extends StatefulWidget {
  /// [field] 保存密码，[hint] 提示填写要求，[onChanged] 可触发别名识别。
  const Password(this.field, this.hint, {this.onChanged, super.key});
  final TextEditingController field;
  final String hint;
  final ValueChanged<String>? onChanged;

  /// 初始化为隐藏状态。
  @override
  State<Password> createState() => _PasswordState();
}

class _PasswordState extends State<Password> {
  bool hidden = true;

  /// 在 [context] 中展示可切换可见性的安全输入框。
  @override
  Widget build(BuildContext context) => TextField(
    controller: widget.field,
    obscureText: hidden,
    enableSuggestions: false,
    autocorrect: false,
    onChanged: widget.onChanged,
    decoration: InputDecoration(
      hintText: widget.hint,
      suffixIcon: IconButton(
        tooltip: hidden ? '显示密码' : '隐藏密码',
        icon: Icon(
          hidden ? Icons.visibility_off_outlined : Icons.visibility_outlined,
          size: 17,
          color: muted,
        ),
        onPressed: () => setState(() => hidden = !hidden),
      ),
    ),
  );
}
