import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lumaleaf_design/lumaleaf_design.dart';

import '../models.dart';
import '../state/viewer_tab.dart';
import 'viewer_theme.dart';
import 'viewer_widgets.dart';

typedef ScaleRatio = ({int numerator, int denominator});

enum CloseDirtyResult { cancel, discard, export }

InputDecoration viewerInputDecoration(InkColors c, {String? hint}) {
  OutlineInputBorder border(Color color, [double width = 1]) =>
      OutlineInputBorder(
        borderRadius: BorderRadius.circular(6),
        borderSide: BorderSide(color: color, width: width),
      );
  return InputDecoration(
    isDense: true,
    filled: true,
    fillColor: c.chrome,
    hintText: hint,
    hintStyle: T.ui12.copyWith(color: c.textTertiary),
    contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 11),
    enabledBorder: border(c.chromeLine),
    focusedBorder: border(c.accent, 1.5),
    border: border(c.chromeLine),
  );
}

Future<ViewerExportFormat?> showExportDialog(
  BuildContext context, {
  required InkColors c,
  required ViewerSnapshotView snapshot,
}) {
  return showDialog<ViewerExportFormat>(
    context: context,
    barrierColor: const Color(0x660B0D10),
    builder: (_) => _ExportDialog(c: c, snapshot: snapshot),
  );
}

class _ExportDialog extends StatefulWidget {
  const _ExportDialog({required this.c, required this.snapshot});

  final InkColors c;
  final ViewerSnapshotView snapshot;

  @override
  State<_ExportDialog> createState() => _ExportDialogState();
}

class _ExportDialogState extends State<_ExportDialog> {
  ViewerExportFormat _format = ViewerExportFormat.png;

  @override
  Widget build(BuildContext context) {
    final c = widget.c;
    final snapshot = widget.snapshot;
    final opaque = snapshot.diagnostics.opaque;
    return ViewerDialogShell(
      c: c,
      title: '导出图片',
      width: 500,
      actions: [
        ViewerOutlinedButton(
          c: c,
          label: '取消',
          onTap: () => Navigator.of(context).pop(),
        ),
        ViewerFilledButton(
          c: c,
          label: '选择保存位置…',
          icon: Icons.folder_open_outlined,
          onTap: () => Navigator.of(context).pop(_format),
        ),
      ],
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              '当前画布 ${snapshot.width} × ${snapshot.height} px · ${opaque ? '全部像素不透明' : '包含透明或半透明像素'}',
              style: T.ui12.copyWith(color: c.textSecondary),
            ),
            const SizedBox(height: 11),
            for (final format in ViewerExportFormat.values) ...[
              _ExportOption(
                c: c,
                format: format,
                selected: _format == format,
                enabled:
                    !(format == ViewerExportFormat.jpeg) || opaque,
                onTap: () => setState(() => _format = format),
              ),
              const SizedBox(height: 6),
            ],
            const SizedBox(height: 4),
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: c.chrome,
                borderRadius: BorderRadius.circular(6),
                border: Border.all(color: c.chromeLine),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.only(top: 1),
                    child: Icon(
                      _format == ViewerExportFormat.png
                          ? Icons.verified_outlined
                          : Icons.info_outline,
                      size: 15,
                      color: c.accent,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      _formatNote(_format, opaque),
                      style: T.ui11.copyWith(
                        color: c.textSecondary,
                        height: 1.5,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 9),
            Row(
              children: [
                Icon(Icons.shield_outlined, size: 13, color: c.textTertiary),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    '导出始终另存为新文件，不会覆盖当前打开的源文件。',
                    style: T.ui11.copyWith(color: c.textTertiary, height: 1.4),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  static String _formatNote(ViewerExportFormat format, bool opaque) =>
      switch (format) {
        ViewerExportFormat.png =>
          '无损 · 输出静态 8 位 RGBA PNG。保留所有像素和透明度，不写入 EXIF、ICC 等元数据。',
        ViewerExportFormat.jpeg =>
          opaque
              ? '有损 · 使用引擎内置质量与色度采样，不能调整 JPEG 质量；不写入 EXIF、ICC，也不会自动旋转方向。'
              : 'JPEG 没有透明通道。当前画布不能无损转换为 JPEG，因此此格式不可用。',
        ViewerExportFormat.qwir =>
          '工程 · QWIR 文本工程内置完整像素资源，保留实例 ID、共享关系和绘制顺序，可独立重新打开。',
        ViewerExportFormat.qwb =>
          '工程 · QWB 二进制工程内含同样的完整资源，通常比 QWIR 文本工程更紧凑，可独立重新打开。',
      };
}

class _ExportOption extends StatelessWidget {
  const _ExportOption({
    required this.c,
    required this.format,
    required this.selected,
    required this.enabled,
    required this.onTap,
  });

  final InkColors c;
  final ViewerExportFormat format;
  final bool selected;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: enabled ? onTap : null,
        borderRadius: BorderRadius.circular(7),
        hoverColor: c.hover,
        child: Ink(
          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 9),
          decoration: BoxDecoration(
            color: selected && enabled ? c.accentSoft : c.surface,
            borderRadius: BorderRadius.circular(7),
            border: Border.all(
              color: selected && enabled ? c.accent : c.chromeLine,
              width: selected && enabled ? 1.3 : 1,
            ),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.only(top: 1),
                child: Icon(
                  selected && enabled
                      ? Icons.radio_button_checked
                      : Icons.radio_button_off,
                  size: 17,
                  color: !enabled
                      ? c.textTertiary.withValues(alpha: 0.45)
                      : selected
                      ? c.accent
                      : c.textTertiary,
                ),
              ),
              const SizedBox(width: 9),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Text(
                          _title(format),
                          style: T.ui13.copyWith(
                            color: enabled ? c.text : c.textTertiary,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(width: 7),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                          decoration: BoxDecoration(
                            color: c.chrome,
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: Text(
                            format.extension.toUpperCase(),
                            style: T.numSm.copyWith(
                              fontSize: 9,
                              color: c.textSecondary,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 3),
                    Text(
                      format.description,
                      style: T.ui11.copyWith(
                        color: enabled ? c.textSecondary : c.textTertiary,
                        height: 1.4,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  static String _title(ViewerExportFormat format) => switch (format) {
    ViewerExportFormat.png => 'PNG · 无损画布',
    ViewerExportFormat.jpeg => 'JPEG · 有损压缩',
    ViewerExportFormat.qwir => 'QWIR · 文本工程',
    ViewerExportFormat.qwb => 'QWB · 二进制工程',
  };
}

Future<ScaleRatio?> showScaleDialog(
  BuildContext context, {
  required InkColors c,
  required ViewerSnapshotView snapshot,
}) {
  return showDialog<ScaleRatio>(
    context: context,
    barrierColor: const Color(0x660B0D10),
    builder: (_) => _ScaleDialog(c: c, snapshot: snapshot),
  );
}

class _ScaleDialog extends StatefulWidget {
  const _ScaleDialog({required this.c, required this.snapshot});

  final InkColors c;
  final ViewerSnapshotView snapshot;

  @override
  State<_ScaleDialog> createState() => _ScaleDialogState();
}

class _ScaleDialogState extends State<_ScaleDialog> {
  static const presets = <int>[25, 50, 75, 100, 150, 200, 300, 400];
  final _controller = TextEditingController(text: '150');
  int? _percent = 150;
  int _targetWidth = 0;
  int _targetHeight = 0;
  String? _problem;

  @override
  void initState() {
    super.initState();
    _controller.addListener(_parse);
    _compute();
  }

  @override
  void dispose() {
    _controller.removeListener(_parse);
    _controller.dispose();
    super.dispose();
  }

  void _parse() => setState(_compute);

  void _compute() {
    final value = int.tryParse(_controller.text.trim());
    _percent = value;
    if (value == null || value < 1 || value > 1600) {
      _targetWidth = 0;
      _targetHeight = 0;
      _problem = '请输入 1–1600 之间的整数百分比。';
      return;
    }
    final snapshot = widget.snapshot;
    _targetWidth = scaledExtent(snapshot.width, value, 100);
    _targetHeight = scaledExtent(snapshot.height, value, 100);
    if (value == 100) {
      _problem = '当前已是 100%，无需缩放。';
    } else if (_targetWidth > viewerMaxDimension ||
        _targetHeight > viewerMaxDimension) {
      _problem =
          '结果将达到 $_targetWidth × $_targetHeight px，超过单边 $viewerMaxDimension px 上限。';
    } else if (_targetWidth * _targetHeight > viewerMaxPixels) {
      final millions = (_targetWidth * _targetHeight / 1000000)
          .toStringAsFixed(1);
      _problem =
          '结果将达到 $_targetWidth × $_targetHeight px（约 $millions 百万像素），超过 16,777,216 像素上限。';
    } else {
      _problem = null;
    }
  }

  void _choosePreset(int percent) {
    _controller.text = '$percent';
    _controller.selection = TextSelection.collapsed(offset: _controller.text.length);
  }

  void _apply() {
    final percent = _percent;
    if (percent == null || _problem != null) return;
    Navigator.of(context).pop((numerator: percent, denominator: 100));
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.c;
    final snapshot = widget.snapshot;
    final valid = _problem == null;
    return ViewerDialogShell(
      c: c,
      title: '调整像素尺寸',
      width: 480,
      actions: [
        ViewerOutlinedButton(
          c: c,
          label: '取消',
          onTap: () => Navigator.of(context).pop(),
        ),
        ViewerFilledButton(
          c: c,
          label: '应用缩放',
          onTap: valid ? _apply : null,
        ),
      ],
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              '当前画布 ${snapshot.width} × ${snapshot.height} px。选择输出比例后，引擎按精确有理数做最近邻重采样。',
              style: T.ui12.copyWith(color: c.textSecondary, height: 1.55),
            ),
            const SizedBox(height: 13),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final preset in presets)
                  _PresetChip(
                    c: c,
                    label: '$preset%',
                    selected: _percent == preset,
                    onTap: () => _choosePreset(preset),
                  ),
              ],
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Text(
                  '自定义比例',
                  style: T.ui12.copyWith(
                    color: c.text,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(width: 12),
                SizedBox(
                  width: 92,
                  child: TextField(
                    controller: _controller,
                    keyboardType: TextInputType.number,
                    textAlign: TextAlign.right,
                    inputFormatters: [
                      FilteringTextInputFormatter.digitsOnly,
                      LengthLimitingTextInputFormatter(4),
                    ],
                    style: T.num.copyWith(
                      fontSize: 13,
                      color: c.text,
                      fontWeight: FontWeight.w600,
                    ),
                    decoration: viewerInputDecoration(c).copyWith(
                      suffixText: '%',
                      suffixStyle: T.ui12.copyWith(color: c.textSecondary),
                    ),
                    onSubmitted: (_) {
                      if (valid) _apply();
                    },
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    '整数百分比',
                    style: T.ui11.copyWith(color: c.textTertiary),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: c.chrome,
                borderRadius: BorderRadius.circular(7),
                border: Border.all(
                  color: valid ? c.chromeLine : viewerDangerText(c).withValues(alpha: 0.45),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '输出尺寸',
                    style: T.ui11.copyWith(color: c.textTertiary),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    valid
                        ? '$_targetWidth × $_targetHeight px'
                        : (_percent == null ? '—' : '不可用'),
                    style: T.num.copyWith(
                      fontSize: 16,
                      color: valid ? c.accent : c.textTertiary,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  if (valid) ...[
                    const SizedBox(height: 4),
                    Text(
                      '约 ${(_targetWidth * _targetHeight / 1000000).toStringAsFixed(2)} 百万像素 · 最近邻采样',
                      style: T.ui11.copyWith(color: c.textSecondary),
                    ),
                  ],
                  if (!valid && _problem != null) ...[
                    const SizedBox(height: 6),
                    Text(
                      _problem!,
                      style: T.ui11.copyWith(
                        color: viewerDangerText(c),
                        height: 1.45,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 11),
            Text(
              '缩小会丢弃细节，放大不会创造细节；此操作不会进行抗锯齿或双线性插值。应用后在导出前仍可撤销。',
              style: T.ui11.copyWith(color: c.textTertiary, height: 1.5),
            ),
          ],
        ),
      ),
    );
  }
}

class _PresetChip extends StatelessWidget {
  const _PresetChip({
    required this.c,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final InkColors c;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(5),
        hoverColor: c.hover,
        child: Ink(
          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
          decoration: BoxDecoration(
            color: selected ? c.accentSoft : c.chrome,
            borderRadius: BorderRadius.circular(5),
            border: Border.all(color: selected ? c.accent : c.chromeLine),
          ),
          child: Text(
            label,
            style: T.numSm.copyWith(
              color: selected ? c.accent : c.textSecondary,
              fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
            ),
          ),
        ),
      ),
    );
  }
}

Future<void> showShortcutsDialog(BuildContext context, {required InkColors c}) {
  return showDialog<void>(
    context: context,
    barrierColor: const Color(0x660B0D10),
    builder: (_) => ViewerDialogShell(
      c: c,
      title: '键盘快捷键',
      width: 480,
      actions: [
        ViewerFilledButton(
          c: c,
          label: '知道了',
          onTap: () => Navigator.of(context).pop(),
        ),
      ],
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _ShortcutGroup(
              c: c,
              title: '打开与标签',
              rows: const [
                ('打开图片', ['Ctrl', 'O']),
                ('关闭当前标签', ['Ctrl', 'W']),
                ('恢复刚关闭的标签', ['Ctrl', 'Shift', 'T']),
                ('下一个标签', ['Ctrl', 'Tab']),
                ('上一个标签', ['Ctrl', 'Shift', 'Tab']),
              ],
            ),
            _ShortcutGroup(
              c: c,
              title: '查看',
              rows: const [
                ('适应窗口', ['Ctrl', '0']),
                ('实际像素 100%', ['Ctrl', '1']),
                ('放大', ['Ctrl', '+']),
                ('缩小', ['Ctrl', '-']),
                ('围绕指针缩放', ['滚轮']),
                ('平移画布', ['空格', '拖动']),
                ('平移画布', ['鼠标中键', '拖动']),
                ('抓手工具开关', ['H']),
                ('查看或返回原图', ['O']),
                ('专注查看 / 退出', ['F11']),
                ('取消裁剪 / 退出专注', ['Esc']),
              ],
            ),
            _ShortcutGroup(
              c: c,
              title: '编辑与导出',
              rows: const [
                ('撤销上一步', ['Ctrl', 'Z']),
                ('导出为…', ['Ctrl', 'S']),
                ('打开快捷键帮助', ['F1']),
              ],
            ),
            Text(
              '在输入框内输入时，单键快捷键不会触发。编辑不会自动写回源文件。',
              style: T.ui11.copyWith(color: c.textTertiary, height: 1.5),
            ),
          ],
        ),
      ),
    ),
  );
}

class _ShortcutGroup extends StatelessWidget {
  const _ShortcutGroup({
    required this.c,
    required this.title,
    required this.rows,
  });

  final InkColors c;
  final String title;
  final List<(String, List<String>)> rows;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 13),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            title,
            style: T.ui11.copyWith(
              color: c.textSecondary,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.5,
            ),
          ),
          const SizedBox(height: 6),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
            decoration: BoxDecoration(
              color: c.chrome,
              borderRadius: BorderRadius.circular(6),
              border: Border.all(color: c.chromeLine),
            ),
            child: Column(
              children: [
                for (final row in rows)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 5),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            row.$1,
                            style: T.ui12.copyWith(color: c.text),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Wrap(
                          spacing: 4,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            for (final key in row.$2) KeyCap(label: key, c: c),
                          ],
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

Future<void> showSettingsDialog(
  BuildContext context, {
  required InkColors c,
  required bool dark,
  required ValueChanged<bool> onDarkChanged,
  required ViewerEngineInfo? engine,
  required String storePath,
}) {
  return showDialog<void>(
    context: context,
    barrierColor: const Color(0x660B0D10),
    builder: (_) => _SettingsDialog(
      initialDark: dark,
      onDarkChanged: onDarkChanged,
      engine: engine,
      storePath: storePath,
    ),
  );
}

class _SettingsDialog extends StatefulWidget {
  const _SettingsDialog({
    required this.initialDark,
    required this.onDarkChanged,
    required this.engine,
    required this.storePath,
  });

  final bool initialDark;
  final ValueChanged<bool> onDarkChanged;
  final ViewerEngineInfo? engine;
  final String storePath;

  @override
  State<_SettingsDialog> createState() => _SettingsDialogState();
}

class _SettingsDialogState extends State<_SettingsDialog> {
  late bool _dark = widget.initialDark;

  void _setDark(bool value) {
    if (_dark == value) return;
    setState(() => _dark = value);
    widget.onDarkChanged(value);
  }

  @override
  Widget build(BuildContext context) {
    final c = viewerColors(_dark);
    final engine = widget.engine;
    return ViewerDialogShell(
      c: c,
      title: '设置',
      width: 470,
      actions: [
        ViewerFilledButton(
          c: c,
          label: '完成',
          onTap: () => Navigator.of(context).pop(),
        ),
      ],
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _settingsLabel(c, '外观'),
            Row(
              children: [
                Expanded(
                  child: _ThemeChoice(
                    c: c,
                    icon: Icons.light_mode_outlined,
                    label: '浅色',
                    selected: !_dark,
                    onTap: () => _setDark(false),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _ThemeChoice(
                    c: c,
                    icon: Icons.dark_mode_outlined,
                    label: '深色',
                    selected: _dark,
                    onTap: () => _setDark(true),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 15),
            _settingsLabel(c, '图片引擎'),
            Container(
              padding: const EdgeInsets.all(11),
              decoration: BoxDecoration(
                color: c.chrome,
                borderRadius: BorderRadius.circular(6),
                border: Border.all(color: c.chromeLine),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(Icons.memory, size: 15, color: c.accent),
                      const SizedBox(width: 7),
                      Expanded(
                        child: Text(
                          'Quirewise Image SDK',
                          style: T.ui12.copyWith(
                            color: c.text,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      if (engine != null)
                        Text(
                          '${engine.version} · ABI ${engine.abi}',
                          style: T.numSm.copyWith(color: c.textSecondary),
                        ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    engine == null
                        ? '打开一张图片后，这里会显示已加载的引擎版本、ABI 与库校验值。'
                        : '本地 C11 共享库，离线完成解码、变换与导出。SHA-256 ${engine.sha256.substring(0, engine.sha256.length.clamp(0, 16))}…',
                    style: T.ui11.copyWith(color: c.textSecondary, height: 1.5),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 15),
            _settingsLabel(c, '本地数据与网络'),
            Text(
              'Viewer 不需要账户，也不会发起网络请求。最近记录与外观偏好保存在本机：',
              style: T.ui12.copyWith(color: c.textSecondary, height: 1.5),
            ),
            const SizedBox(height: 6),
            SelectableText(
              widget.storePath,
              style: T.numSm.copyWith(
                fontSize: 10.5,
                color: c.textTertiary,
                height: 1.45,
              ),
            ),
            const SizedBox(height: 7),
            Text(
              '图片只在本机解码。关闭标签不会修改源文件；导出需要你选择新的保存位置。',
              style: T.ui11.copyWith(color: c.textTertiary, height: 1.5),
            ),
            const SizedBox(height: 13),
            Align(
              alignment: Alignment.centerLeft,
              child: ViewerOutlinedButton(
                c: c,
                label: '查看键盘快捷键',
                icon: Icons.keyboard_outlined,
                height: 32,
                onTap: () => showShortcutsDialog(context, c: c),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _settingsLabel(InkColors c, String title) => Padding(
    padding: const EdgeInsets.only(bottom: 7),
    child: Text(
      title,
      style: T.ui11.copyWith(
        color: c.textSecondary,
        fontWeight: FontWeight.w700,
        letterSpacing: 0.5,
      ),
    ),
  );
}

class _ThemeChoice extends StatelessWidget {
  const _ThemeChoice({
    required this.c,
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final InkColors c;
  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(6),
        hoverColor: c.hover,
        child: Ink(
          height: 38,
          padding: const EdgeInsets.symmetric(horizontal: 11),
          decoration: BoxDecoration(
            color: selected ? c.accentSoft : c.chrome,
            borderRadius: BorderRadius.circular(6),
            border: Border.all(color: selected ? c.accent : c.chromeLine),
          ),
          child: Row(
            children: [
              Icon(
                icon,
                size: 16,
                color: selected ? c.accent : c.textSecondary,
              ),
              const SizedBox(width: 8),
              Text(
                label,
                style: T.ui12.copyWith(
                  color: selected ? c.accent : c.textSecondary,
                  fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                ),
              ),
              const Spacer(),
              if (selected) Icon(Icons.check, size: 15, color: c.accent),
            ],
          ),
        ),
      ),
    );
  }
}

Future<void> showImagePropertiesDialog(
  BuildContext context, {
  required InkColors c,
  required ViewerTab tab,
}) {
  final opened = tab.opened;
  final snapshot = tab.opened?.frame.snapshot;
  if (opened == null || snapshot == null) {
    return Future<void>.value();
  }
  final diagnostics = snapshot.diagnostics;
  final engine = opened.engine;
  return showDialog<void>(
    context: context,
    barrierColor: const Color(0x660B0D10),
    builder: (_) => ViewerDialogShell(
      c: c,
      title: '图片属性与诊断',
      width: 510,
      actions: [
        ViewerFilledButton(
          c: c,
          label: '完成',
          onTap: () => Navigator.of(context).pop(),
        ),
      ],
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _propertyRow(c, '文件', tab.title),
            _propertyRow(c, '路径', opened.path, selectable: true),
            _propertyRow(c, '文件大小', formatBytes(opened.fileSize)),
            const SizedBox(height: 9),
            _propertyLabel(c, '画布'),
            _propertyRow(c, '当前尺寸', '${snapshot.width} × ${snapshot.height} px'),
            _propertyRow(c, '来源格式', diagnostics.source.label),
            _propertyRow(
              c,
              '透明度',
              diagnostics.opaque ? '全部像素不透明' : '包含透明或半透明像素',
            ),
            _propertyRow(c, '实例数量', '${snapshot.instances.length}'),
            if (snapshot.instances.isNotEmpty) ...[
              const SizedBox(height: 4),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
                decoration: BoxDecoration(
                  color: c.chrome,
                  borderRadius: BorderRadius.circular(5),
                  border: Border.all(color: c.chromeLine),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (final instance in snapshot.instances)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 2),
                        child: Text(
                          '#${instance.order + 1}  ${instance.id} → ${instance.resource} @ (${instance.x}, ${instance.y})',
                          style: T.numSm.copyWith(
                            fontSize: 10.5,
                            color: c.textSecondary,
                            height: 1.35,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 11),
            _propertyLabel(c, '来源诊断'),
            _propertyRow(
              c,
              '有损解码来源',
              diagnostics.lossySource ? '是（编辑后仍保留此标记）' : '否',
            ),
            _propertyRow(
              c,
              '元数据',
              diagnostics.metadataDiscarded ? '导入时已丢弃' : '未丢弃任何记录到的元数据',
            ),
            _propertyRow(
              c,
              'EXIF 方向',
              diagnostics.exifOrientationPresent
                  ? '记录为 ${diagnostics.exifOrientation}，未自动应用'
                  : '未记录或无需旋转',
            ),
            const SizedBox(height: 11),
            _propertyLabel(c, '图片引擎'),
            _propertyRow(
              c,
              'Quirewise Image SDK',
              '${engine.version} · ABI ${engine.abi}',
            ),
            _propertyRow(c, '能力数量', '${engine.capabilities.length} 项'),
            _propertyRow(c, '库路径', engine.libraryPath, selectable: true),
            _propertyRow(c, 'SHA-256', engine.sha256, selectable: true),
            const SizedBox(height: 6),
            Text(
              '诊断描述的是当前画布。JPEG 方向仅报告、不自动应用；保存为工程的来源在重新打开后会显示为工程格式。',
              style: T.ui11.copyWith(color: c.textTertiary, height: 1.5),
            ),
          ],
        ),
      ),
    ),
  );
}

Widget _propertyLabel(InkColors c, String text) => Padding(
  padding: const EdgeInsets.only(bottom: 5),
  child: Text(
    text,
    style: T.ui11.copyWith(
      color: c.textSecondary,
      fontWeight: FontWeight.w700,
      letterSpacing: 0.5,
    ),
  ),
);

Widget _propertyRow(
  InkColors c,
  String label,
  String value, {
  bool selectable = false,
}) {
  return Padding(
    padding: const EdgeInsets.symmetric(vertical: 2.5),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 112,
          child: Text(
            label,
            style: T.ui11.copyWith(color: c.textTertiary, height: 1.45),
          ),
        ),
        Expanded(
          child: selectable
              ? SelectableText(
                  value,
                  style: T.ui12.copyWith(
                    color: c.text,
                    height: 1.4,
                    fontSize: 12,
                  ),
                )
              : Text(
                  value,
                  style: T.ui12.copyWith(color: c.text, height: 1.4),
                ),
        ),
      ],
    ),
  );
}

Future<CloseDirtyResult> showCloseDirtyDialog(
  BuildContext context, {
  required InkColors c,
  required String title,
  bool multiple = false,
}) async {
  final result = await showDialog<CloseDirtyResult>(
    context: context,
    barrierColor: const Color(0x660B0D10),
    builder: (dialogContext) => ViewerDialogShell(
      c: c,
      title: multiple ? '放弃未导出的更改？' : '关闭前要导出吗？',
      width: 440,
      actions: [
        ViewerOutlinedButton(
          c: c,
          label: '取消',
          onTap: () => Navigator.of(dialogContext).pop(CloseDirtyResult.cancel),
        ),
        ViewerTextButton(
          c: c,
          label: multiple ? '放弃并退出' : '放弃更改',
          onTap: () =>
              Navigator.of(dialogContext).pop(CloseDirtyResult.discard),
          padding: const EdgeInsets.symmetric(horizontal: 11),
          height: 34,
        ),
        if (!multiple)
          ViewerFilledButton(
            c: c,
            label: '导出…',
            onTap: () => Navigator.of(dialogContext).pop(CloseDirtyResult.export),
          ),
      ],
      child: Text(
        multiple
            ? '有标签包含尚未导出的更改。关闭窗口后这些编辑会丢失；源文件不会被修改。请先导出需要保留的更改。'
            : '“$title”有尚未导出的更改。关闭标签不会修改源文件，但当前会话中的编辑会丢失。',
        style: T.ui13.copyWith(color: c.textSecondary, height: 1.6),
      ),
    ),
  );
  return result ?? CloseDirtyResult.cancel;
}
