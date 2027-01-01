import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lumaleaf_design/lumaleaf_design.dart';

import '../browser/image_cache.dart';
import '../models.dart';
import '../persistence.dart';
import 'viewer_theme.dart';
import 'viewer_widgets.dart';

typedef ScaleRatio = ({int numerator, int denominator});

InputDecoration viewerInputDecoration(InkColors c, {String? hint}) {
  InputDecoration border(Color color, [double width = 1]) => InputDecoration(
    isDense: true,
    filled: true,
    fillColor: c.chrome,
    hintText: hint,
    hintStyle: T.ui12.copyWith(color: c.textTertiary),
    contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 11),
    enabledBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(6),
      borderSide: BorderSide(color: color),
    ),
    focusedBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(6),
      borderSide: BorderSide(color: viewerActiveAccent(c), width: 1.5),
    ),
    border: OutlineInputBorder(
      borderRadius: BorderRadius.circular(6),
      borderSide: BorderSide(color: color),
    ),
  );
  return border(c.chromeLine);
}

typedef ExportChoice = ({ViewerExportFormat format, PngMetadata metadata});
Future<ExportChoice?> showExportDialog(
  BuildContext context, {
  required InkColors c,
  required ViewerSnapshotView snapshot,
}) {
  return showDialog<ExportChoice>(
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
  PngMetadata _metadata = PngMetadata.pixels;

  @override
  Widget build(BuildContext context) {
    final c = widget.c;
    final snapshot = widget.snapshot;
    final opaque = snapshot.diagnostics.opaque;
    final accent = viewerActiveAccent(c);
    return ViewerDialogShell(
      c: c,
      title: '另存副本',
      width: 480,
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
          onTap: () =>
              Navigator.of(context).pop((format: _format, metadata: _metadata)),
        ),
      ],
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              '当前编辑结果 ${snapshot.width} × ${snapshot.height} px · ${opaque ? '全部像素不透明' : '包含透明或半透明像素'}',
              style: T.ui12.copyWith(color: c.textSecondary),
            ),
            const SizedBox(height: 11),
            for (final format
                in snapshot.diagnostics.bitDepthReduced
                    ? [ViewerExportFormat.png]
                    : ViewerExportFormat.values) ...[
              _ExportOption(
                c: c,
                format: format,
                selected: _format == format,
                enabled: !(format == ViewerExportFormat.jpeg) || opaque,
                onTap: () => setState(() => _format = format),
              ),
              const SizedBox(height: 6),
            ],
            if (_format == ViewerExportFormat.png &&
                snapshot.diagnostics.source == ViewerSourceFormat.png)
              DropdownButton<PngMetadata>(
                isExpanded: true,
                value: _metadata,
                dropdownColor: c.surface,
                style: T.ui12.copyWith(color: c.text),
                items: const [
                  DropdownMenuItem(
                    value: PngMetadata.pixels,
                    child: Text('仅像素（移除色彩配置等附加信息）'),
                  ),
                  DropdownMenuItem(
                    value: PngMetadata.privateCopy,
                    child: Text('保留分辨率与兼容色彩信息'),
                  ),
                  DropdownMenuItem(
                    value: PngMetadata.compatible,
                    child: Text('同时保留文本和时间（可能含个人信息）'),
                  ),
                ],
                onChanged: (v) => setState(() => _metadata = v!),
              ),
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
                    child: Icon(Icons.info_outline, size: 15, color: accent),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      _format == ViewerExportFormat.png &&
                              _metadata != PngMetadata.pixels
                          ? '${snapshot.diagnostics.bitDepthReduced ? 16 : 8} 位 PNG。仅当色彩类型和位深一致时复制兼容色彩信息。移除 EXIF，不做色彩转换。'
                          : snapshot.diagnostics.bitDepthReduced
                          ? '保留每通道 16 位精度。预览为 8 位，导出不写入附加元数据。'
                          : _formatNote(_format, opaque),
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
          '无损 · 输出静态 8 位 RGBA PNG。保留像素和透明度，不写入 EXIF、ICC 等元数据。',
        ViewerExportFormat.jpeg =>
          opaque
              ? '有损 · 压缩质量由引擎固定，不能调整；不写入 EXIF、ICC，也不会自动旋转方向。'
              : 'JPEG 没有透明通道，当前画布不能无损转换为 JPEG，因此此格式不可用。',
        ViewerExportFormat.qwir =>
          '工程 · QWIR 文本工程内含完整像素资源，保留实例 ID、共享关系和绘制顺序，可独立重新打开。',
        ViewerExportFormat.qwb =>
          '工程 · QWB 二进制工程内含同样完整的资源，通常比 QWIR 文本工程更紧凑，可独立重新打开。',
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
    final accent = viewerActiveAccent(c);
    return Semantics(
      button: true,
      enabled: enabled,
      selected: selected,
      label: format.label,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          key: ValueKey<String>('export-${format.name}'),
          onTap: enabled ? onTap : null,
          borderRadius: BorderRadius.circular(6),
          hoverColor: c.hover,
          focusColor: Colors.transparent,
          child: Ink(
            padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 9),
            decoration: BoxDecoration(
              color: selected && enabled ? c.accentSoft : c.chrome,
              borderRadius: BorderRadius.circular(6),
              border: Border.all(
                color: selected && enabled
                    ? accent
                    : c.chromeLine.withValues(alpha: enabled ? 1 : 0.45),
              ),
            ),
            child: Row(
              children: [
                Icon(
                  selected && enabled
                      ? Icons.radio_button_checked
                      : Icons.radio_button_unchecked,
                  size: 17,
                  color: !enabled
                      ? c.textTertiary.withValues(alpha: 0.5)
                      : selected
                      ? accent
                      : c.textSecondary,
                ),
                const SizedBox(width: 9),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Text(
                            format.label,
                            style: T.ui12.copyWith(
                              fontWeight: FontWeight.w700,
                              color: enabled
                                  ? c.text
                                  : c.textTertiary.withValues(alpha: 0.65),
                            ),
                          ),
                          const SizedBox(width: 7),
                          Text(
                            '.${format.extension}',
                            style: T.numSm.copyWith(
                              fontSize: 10.5,
                              color: c.textTertiary,
                            ),
                          ),
                          if (format == ViewerExportFormat.jpeg &&
                              !enabled) ...[
                            const SizedBox(width: 8),
                            Text(
                              '含透明度，不可用',
                              style: T.ui11.copyWith(
                                fontSize: 10.5,
                                color: c.textTertiary,
                              ),
                            ),
                          ],
                        ],
                      ),
                      const SizedBox(height: 2),
                      Text(
                        format.description,
                        style: T.ui11.copyWith(
                          fontSize: 11,
                          color: c.textSecondary,
                          height: 1.35,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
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
      final millions = (_targetWidth * _targetHeight / 1000000).toStringAsFixed(
        1,
      );
      _problem =
          '结果将达到 $_targetWidth × $_targetHeight px（约 $millions 百万像素），超过 16,777,216 像素上限。';
    } else {
      _problem = null;
    }
  }

  void _choosePreset(int percent) {
    _controller.text = '$percent';
    _controller.selection = TextSelection.collapsed(
      offset: _controller.text.length,
    );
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
    final accent = viewerActiveAccent(c);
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
        ViewerFilledButton(c: c, label: '应用缩放', onTap: valid ? _apply : null),
      ],
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              '当前 ${snapshot.width} × ${snapshot.height} px。缩放通过引擎的有理数最近邻重采样完成，是实际编辑，可撤销。',
              style: T.ui12.copyWith(color: c.textSecondary, height: 1.5),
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
                    selected: _percent == preset && _problem == null,
                    onTap: () => _choosePreset(preset),
                  ),
              ],
            ),
            const SizedBox(height: 13),
            Row(
              children: [
                SizedBox(
                  width: 112,
                  child: TextField(
                    key: const ValueKey<String>('scale-percent-input'),
                    controller: _controller,
                    keyboardType: TextInputType.number,
                    inputFormatters: <TextInputFormatter>[
                      FilteringTextInputFormatter.digitsOnly,
                      LengthLimitingTextInputFormatter(4),
                    ],
                    style: T.numSm.copyWith(color: c.text, fontSize: 13),
                    decoration: viewerInputDecoration(c),
                    onSubmitted: (_) {
                      if (valid) _apply();
                    },
                  ),
                ),
                const SizedBox(width: 7),
                Text('%', style: T.ui12.copyWith(color: c.textSecondary)),
                const SizedBox(width: 18),
                Icon(Icons.arrow_forward, size: 15, color: c.textTertiary),
                const SizedBox(width: 12),
                Text(
                  valid || _targetWidth > 0
                      ? '$_targetWidth × $_targetHeight px'
                      : '— × — px',
                  style: T.numSm.copyWith(
                    fontSize: 13,
                    color: valid ? c.text : c.textTertiary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 9),
            Text(
              _problem ?? '宽高按整数像素计算；长期保存或继续编辑时请选择一个副本名称。',
              style: T.ui11.copyWith(
                color: _problem == null ? c.textTertiary : accent,
                height: 1.45,
              ),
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
    final accent = viewerActiveAccent(c);
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(5),
        hoverColor: c.hover,
        child: Ink(
          height: 28,
          padding: const EdgeInsets.symmetric(horizontal: 10),
          decoration: BoxDecoration(
            color: selected ? c.accentSoft : c.chrome,
            borderRadius: BorderRadius.circular(5),
            border: Border.all(color: selected ? accent : c.chromeLine),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                label,
                style: T.numSm.copyWith(
                  fontSize: 11.5,
                  color: selected ? c.text : c.textSecondary,
                  fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

Future<double?> showCustomZoomDialog(
  BuildContext context, {
  required InkColors c,
  required double currentZoom,
}) {
  return showDialog<double>(
    context: context,
    barrierColor: const Color(0x660B0D10),
    builder: (_) => _CustomZoomDialog(c: c, currentZoom: currentZoom),
  );
}

class _CustomZoomDialog extends StatefulWidget {
  const _CustomZoomDialog({required this.c, required this.currentZoom});

  final InkColors c;
  final double currentZoom;

  @override
  State<_CustomZoomDialog> createState() => _CustomZoomDialogState();
}

class _CustomZoomDialogState extends State<_CustomZoomDialog> {
  late final TextEditingController _controller = TextEditingController(
    text: _initial,
  );
  String? _problem;

  String get _initial {
    final value = widget.currentZoom * 100;
    return value == value.roundToDouble()
        ? value.round().toString()
        : value.toStringAsFixed(1);
  }

  @override
  void initState() {
    super.initState();
    _controller.addListener(_validate);
  }

  @override
  void dispose() {
    _controller.removeListener(_validate);
    _controller.dispose();
    super.dispose();
  }

  double? get _parsed {
    final value = double.tryParse(_controller.text.trim());
    if (value == null || !value.isFinite) return null;
    return value / 100;
  }

  void _validate() {
    final parsed = _parsed;
    setState(() {
      if (parsed == null) {
        _problem = '请输入 2–3200 之间的百分比，例如 125 或 62.5。';
      } else if (parsed < 0.02 || parsed > 32.0) {
        _problem = '缩放范围是 2%–3200%。';
      } else {
        _problem = null;
      }
    });
  }

  void _apply() {
    final parsed = _parsed;
    if (parsed == null || _problem != null) return;
    Navigator.of(context).pop(parsed);
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.c;
    final parsed = _parsed;
    return ViewerDialogShell(
      c: c,
      title: '自定义缩放比例',
      width: 400,
      actions: [
        ViewerOutlinedButton(
          c: c,
          label: '取消',
          onTap: () => Navigator.of(context).pop(),
        ),
        ViewerFilledButton(
          c: c,
          label: '应用比例',
          onTap: _problem == null ? _apply : null,
        ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            '输入百分比后回车应用。100% 表示一个源图像像素精确对应一个物理显示像素，不受系统缩放比例影响。',
            style: T.ui12.copyWith(color: c.textSecondary, height: 1.5),
          ),
          const SizedBox(height: 13),
          Row(
            children: [
              SizedBox(
                width: 132,
                child: TextField(
                  key: const ValueKey<String>('custom-zoom-input'),
                  controller: _controller,
                  autofocus: true,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  inputFormatters: <TextInputFormatter>[
                    FilteringTextInputFormatter.allow(RegExp(r'[0-9.]')),
                    LengthLimitingTextInputFormatter(8),
                  ],
                  style: T.numSm.copyWith(color: c.text, fontSize: 13.5),
                  decoration: viewerInputDecoration(c),
                  onSubmitted: (_) {
                    if (_problem == null) _apply();
                  },
                ),
              ),
              const SizedBox(width: 7),
              Text('%', style: T.ui12.copyWith(color: c.text)),
              const SizedBox(width: 14),
              Expanded(
                child: Text(
                  parsed == null
                      ? '—'
                      : '${(parsed * 100).toStringAsFixed(2)}%',
                  textAlign: TextAlign.end,
                  style: T.numSm.copyWith(color: c.textSecondary, fontSize: 12),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            _problem ?? '可输入小数；应用后会围绕画布中心缩放并保留当前视图位置。',
            style: T.ui11.copyWith(
              color: _problem == null ? c.textTertiary : viewerWarningText(c),
              height: 1.45,
            ),
          ),
        ],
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
      width: 520,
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
              title: '文件 · 浏览 · 外观',
              rows: const [
                ('打开图片', ['Ctrl', 'O']),
                ('关闭当前浏览组', ['Ctrl', 'W']),
                ('上一张 / 下一张', ['←', '→']),
                ('首张 / 末张', ['Home', 'End']),
                ('缩略图条', ['T']),
                ('临时顺时针旋转 90°（仅查看）', ['R']),
                ('固定底栏 / 自动隐藏底栏', ['A']),
                ('浅色 / 深色外观', ['L']),
                ('透明背景：棋盘格 / 白 / 黑', ['B']),
                ('专注模式', ['F11']),
                ('逐层返回：先收浮层，再退出专注/编辑，查看时回到适应', ['Esc']),
                ('快捷键帮助', ['F1']),
              ],
            ),
            _ShortcutGroup(
              c: c,
              title: '缩放 · 平移 · 指针',
              rows: const [
                ('适应窗口', ['Ctrl', '0']),
                ('实际像素 100%（一源像素 = 一物理像素）', ['Ctrl', '1']),
                ('放大 / 缩小', ['Ctrl', '+ / -']),
                ('围绕指针缩放', ['滚轮']),
                ('左键直接拖动平移（放大后）', ['左键', '拖动']),
                ('备用平移', ['Space', '拖动 / 中键']),
                ('在适应 / 实际像素间切换，围绕指针', ['双击']),
                ('图片边缘翻页', ['左/右热区', '鼠标侧键']),
              ],
            ),
            _ShortcutGroup(
              c: c,
              title: '仅编辑模式内',
              rows: const [
                ('进入编辑（普通查看不显示编辑工具）', ['E']),
                ('退出编辑 / 取消裁剪', ['Esc']),
                ('裁剪：进入 / 应用 / 取消', ['C', 'Enter', 'Esc']),
                ('撤销上一步', ['Ctrl', 'Z']),
                ('另存副本…（不覆盖原件）', ['Ctrl', 'S']),
              ],
            ),
            Text(
              '单键快捷键在文本输入、菜单、对话框和滑块正在操作时不会触发；滑块聚焦时方向键用于细调缩放。按住 Space 拖动可从画布获得焦点时使用。',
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
  required ViewerPreferences preferences,
  required ViewerEngineInfo? engine,
  required String storePath,
  required ValueChanged<ViewerPreferences> onChanged,
}) {
  return showDialog<void>(
    context: context,
    barrierColor: const Color(0x660B0D10),
    builder: (_) => _SettingsDialog(
      initial: preferences,
      onChanged: onChanged,
      engine: engine,
      storePath: storePath,
    ),
  );
}

class _SettingsDialog extends StatefulWidget {
  const _SettingsDialog({
    required this.initial,
    required this.onChanged,
    required this.engine,
    required this.storePath,
  });

  final ViewerPreferences initial;
  final ValueChanged<ViewerPreferences> onChanged;
  final ViewerEngineInfo? engine;
  final String storePath;

  @override
  State<_SettingsDialog> createState() => _SettingsDialogState();
}

class _SettingsDialogState extends State<_SettingsDialog> {
  late ViewerPreferences _prefs = widget.initial;

  void _update(ViewerPreferences value) {
    setState(() => _prefs = value);
    widget.onChanged(value);
  }

  @override
  Widget build(BuildContext context) {
    final c = viewerColors(_prefs.dark);
    final engine = widget.engine;
    return ViewerDialogShell(
      c: c,
      title: '偏好设置',
      width: 500,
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
                  child: _ChoiceTile(
                    c: c,
                    icon: Icons.light_mode_outlined,
                    label: '浅色',
                    selected: !_prefs.dark,
                    onTap: () => _update(_prefs.copyWith(dark: false)),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _ChoiceTile(
                    c: c,
                    icon: Icons.dark_mode_outlined,
                    label: '深色',
                    selected: _prefs.dark,
                    onTap: () => _update(_prefs.copyWith(dark: true)),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 15),
            _settingsLabel(c, '底栏行为'),
            Row(
              children: [
                Expanded(
                  child: _ChoiceTile(
                    c: c,
                    icon: Icons.vertical_align_bottom,
                    label: '固定显示',
                    selected: _prefs.bottomBarMode == BottomBarMode.pinned,
                    onTap: () => _update(
                      _prefs.copyWith(bottomBarMode: BottomBarMode.pinned),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _ChoiceTile(
                    c: c,
                    icon: Icons.horizontal_rule,
                    label: '自动隐藏',
                    selected: _prefs.bottomBarMode == BottomBarMode.auto,
                    onTap: () => _update(
                      _prefs.copyWith(bottomBarMode: BottomBarMode.auto),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 15),
            _settingsLabel(c, '透明图片的默认背景'),
            Row(
              children: [
                for (final option in TransparentBackdrop.values) ...[
                  if (option != TransparentBackdrop.values.first)
                    const SizedBox(width: 7),
                  Expanded(
                    child: _ChoiceTile(
                      c: c,
                      icon: switch (option) {
                        TransparentBackdrop.checker => Icons.grid_on,
                        TransparentBackdrop.white => Icons.crop_square,
                        TransparentBackdrop.black =>
                          Icons.check_box_outline_blank,
                      },
                      label: switch (option) {
                        TransparentBackdrop.checker => '棋盘格',
                        TransparentBackdrop.white => '白色',
                        TransparentBackdrop.black => '黑色',
                      },
                      selected: _prefs.backdrop == option,
                      onTap: () => _update(_prefs.copyWith(backdrop: option)),
                    ),
                  ),
                ],
              ],
            ),
            const SizedBox(height: 7),
            Text(
              '只影响显示，不增减图片本身的像素或透明度。不透明图片不会绘制棋盘格或底色。',
              style: T.ui11.copyWith(color: c.textTertiary, height: 1.45),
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
                      Icon(
                        Icons.memory,
                        size: 15,
                        color: viewerActiveAccent(c),
                      ),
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
                        ? '打开图片后这里显示本地引擎版本、ABI 与库校验值。'
                        : '本地 Windows x64 共享库，离线解码、显示和导出。SHA-256 ${engine.sha256.substring(0, engine.sha256.length.clamp(0, 16))}…',
                    style: T.ui11.copyWith(color: c.textSecondary, height: 1.5),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 15),
            _settingsLabel(c, '本地数据与网络'),
            Text(
              'Viewer 不需要账户，也不会发起网络请求。偏好只写入本机 preferences.json（外观、底栏模式、透明背景）。',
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
              '旧版 state.json 若存在会原样保留，不再用于显示或新增浏览记录；Viewer 不会删除它。',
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

class _ChoiceTile extends StatelessWidget {
  const _ChoiceTile({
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
    final accent = viewerActiveAccent(c);
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(6),
        hoverColor: c.hover,
        focusColor: Colors.transparent,
        child: Ink(
          height: 38,
          padding: const EdgeInsets.symmetric(horizontal: 10),
          decoration: BoxDecoration(
            color: selected ? c.accentSoft : c.chrome,
            borderRadius: BorderRadius.circular(6),
            border: Border.all(color: selected ? accent : c.chromeLine),
          ),
          child: Row(
            children: [
              Icon(icon, size: 16, color: selected ? accent : c.textSecondary),
              const SizedBox(width: 7),
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: T.ui12.copyWith(
                    color: selected ? c.text : c.textSecondary,
                    fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                  ),
                ),
              ),
              if (selected) Icon(Icons.check, size: 14, color: accent),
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
  required String path,
  required BrowserImageRecord image,
  required ViewerEngineInfo engine,
}) {
  final diagnostics = image.snapshot.diagnostics;
  final exif =
      diagnostics.source == ViewerSourceFormat.jpeg &&
      diagnostics.exifOrientationPresent &&
      diagnostics.exifOrientation > 1 &&
      diagnostics.exifOrientation <= 8;
  String label(ViewerSourceFormat source) => switch (source) {
    ViewerSourceFormat.png => 'PNG',
    ViewerSourceFormat.jpeg => 'JPEG',
    ViewerSourceFormat.apng ||
    ViewerSourceFormat.gif ||
    ViewerSourceFormat.webp ||
    ViewerSourceFormat.tiff ||
    ViewerSourceFormat.bmp => source.label,
    ViewerSourceFormat.qwir => 'QWIR 工程',
    ViewerSourceFormat.qwb => 'QWB 工程',
    ViewerSourceFormat.rgba => 'RGBA',
    ViewerSourceFormat.unknown => '未知',
  };
  return showDialog<void>(
    context: context,
    barrierColor: const Color(0x660B0D10),
    builder: (_) => ViewerDialogShell(
      c: c,
      title: '图片信息与引擎',
      width: 520,
      actions: [
        ViewerFilledButton(
          c: c,
          label: '关闭',
          onTap: () => Navigator.of(context).pop(),
        ),
      ],
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _propertyRow(c, '文件', fileNameOf(path)),
            Padding(
              padding: const EdgeInsets.only(bottom: 7),
              child: SelectableText(
                path,
                style: T.numSm.copyWith(
                  fontSize: 10.5,
                  color: c.textTertiary,
                  height: 1.4,
                ),
              ),
            ),
            _propertyRow(c, '格式', label(diagnostics.source)),
            if (diagnostics.readOnly) _propertyRow(c, '操作', '仅浏览'),
            if (diagnostics.frameCount > 1)
              _propertyRow(
                c,
                diagnostics.animated ? '动画帧' : '页面',
                '${diagnostics.frameIndex + 1} / ${diagnostics.frameCount}',
              ),
            if (diagnostics.bitDepthReduced)
              _propertyRow(
                c,
                '位深',
                diagnostics.readOnly ? '显示时转换为 8 位' : '16 位原图与编辑 · 8 位预览',
              ),
            if (diagnostics.alphaLost) _propertyRow(c, '透明度', '解码时未保留源透明度'),
            _propertyRow(c, '像素尺寸', '${image.width} × ${image.height} px'),
            _propertyRow(c, '文件大小', formatBytes(image.fileSize)),
            _propertyRow(c, '基础画面占用（估计）', formatBytes(image.estimatedBytes)),
            if (engine.browseStats case final stats?) ...[
              _propertyRow(c, '基础画面解码', switch (stats['path']) {
                2 => '按区域读取',
                3 => '逐行扫描',
                _ => '整帧解码',
              }),
              if (stats['fallback'] != 0)
                _propertyRow(c, '回退原因代码', '${stats['fallback']}'),
              _propertyRow(
                c,
                '累计读取',
                '${stats['calls']} 次 · ${formatBytes(stats['bytes']!)}',
              ),
              _propertyRow(
                c,
                '浏览会话峰值 / 预算',
                '${formatBytes(stats['peak']!)} / ${formatBytes(stats['budget']!)}',
              ),
            ],
            _propertyRow(
              c,
              '透明通道',
              image.opaque
                  ? '全部像素不透明'
                  : image.isPreview
                  ? '可能包含透明像素'
                  : '包含透明或半透明像素',
            ),
            _propertyRow(
              c,
              '颜色/方向说明',
              diagnostics.lossySource
                  ? '有损来源；显示解码后的像素，本查看器不执行 ICC 色彩管理。'
                  : '显示解码后的像素；本查看器不执行 ICC 色彩管理。',
            ),
            if (exif) ...[
              const SizedBox(height: 5),
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: c.chrome,
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(color: c.chromeLine),
                ),
                child: Text(
                  '检测到 EXIF 方向标记 ${diagnostics.exifOrientation}。Quirewise Image SDK 按存储像素显示，不自动应用 EXIF 方向；按 R 可临时旋转 90°（仅查看、不写文件），或进入编辑执行实际旋转。',
                  style: T.ui11.copyWith(color: c.textSecondary, height: 1.5),
                ),
              ),
            ],
            if (!diagnostics.readOnly &&
                (diagnostics.metadataDiscarded || !exif)) ...[
              const SizedBox(height: 5),
              Text(
                diagnostics.metadataDiscarded
                    ? '源包含的附加元数据不会保留到另存副本。'
                    : '默认仅导出像素或工程数据。静态 PNG 可选择保留兼容信息。',
                style: T.ui11.copyWith(color: c.textTertiary, height: 1.45),
              ),
            ],
            const SizedBox(height: 12),
            Text(
              'Quirewise Image SDK ${engine.version} · ABI ${engine.abi}',
              style: T.ui12.copyWith(
                color: c.text,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              '能力：${engine.capabilities.length} 项。只读浏览不保留原生工程；按需编辑时才建立独立会话，关闭或退出即释放。',
              style: T.ui11.copyWith(color: c.textSecondary, height: 1.45),
            ),
            const SizedBox(height: 4),
            SelectableText(
              engine.libraryPath,
              style: T.numSm.copyWith(
                fontSize: 10.5,
                color: c.textTertiary,
                height: 1.4,
              ),
            ),
            const SizedBox(height: 3),
            SelectableText(
              'SHA-256 ${engine.sha256}',
              style: T.numSm.copyWith(
                fontSize: 10,
                color: c.textTertiary,
                height: 1.4,
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

Widget _propertyRow(InkColors c, String label, String value) => Padding(
  padding: const EdgeInsets.symmetric(vertical: 4),
  child: Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      SizedBox(
        width: 138,
        child: Text(
          label,
          style: T.ui11.copyWith(color: c.textSecondary, height: 1.4),
        ),
      ),
      Expanded(
        child: Text(value, style: T.ui12.copyWith(color: c.text, height: 1.4)),
      ),
    ],
  ),
);

/// Discarding is always explicit. Returns true only when the user chooses to
/// abandon unsaved edits; dismissing the dialog or Escape keeps them.
Future<bool> showDiscardEditDialog(
  BuildContext context, {
  required InkColors c,
  required String fileName,
}) async {
  final result = await showDialog<bool>(
    context: context,
    barrierDismissible: false,
    barrierColor: const Color(0x660B0D10),
    builder: (dialogContext) => ViewerDialogShell(
      c: c,
      title: '放弃未导出的编辑？',
      width: 430,
      actions: [
        ViewerOutlinedButton(
          c: c,
          label: '放弃更改',
          danger: true,
          onTap: () => Navigator.of(dialogContext).pop(true),
        ),
        ViewerFilledButton(
          c: c,
          label: '继续编辑',
          onTap: () => Navigator.of(dialogContext).pop(false),
        ),
      ],
      child: Text(
        '“$fileName”的编辑尚未另存为副本。放弃后这些编辑会丢失；原文件从未被修改。',
        style: T.ui12.copyWith(color: c.textSecondary, height: 1.55),
      ),
    ),
  );
  return result ?? false;
}
