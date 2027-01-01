import 'dart:async';
import '../engine/image_exports.dart';
import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:lumaleaf_design/lumaleaf_design.dart';
import 'viewer_widgets.dart';
import 'viewer_theme.dart';
import 'dialogs.dart';

class AngleDialog extends StatefulWidget {
  const AngleDialog(this.c, this.image, {super.key});
  final InkColors c;
  final ui.Image image;
  @override
  State<AngleDialog> createState() => _AngleDialogState();
}

class _AngleDialogState extends State<AngleDialog> {
  final field = TextEditingController(text: '0');
  double angle = 0;
  bool valid = true, grid = true;
  void update(double value) => setState(() {
    angle = value;
    valid = true;
    field.text = value.toStringAsFixed(1);
  });
  @override
  void dispose() {
    field.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.c;
    final rad = angle * math.pi / 180;
    final w = widget.image.width, h = widget.image.height;
    final sine = math.sin(rad).abs(), cosine = math.cos(rad).abs();
    return ViewerDialogShell(
      c: c,
      title: '精细旋转',
      width: 560,
      actions: [
        ViewerOutlinedButton(
          c: c,
          label: '取消',
          onTap: () => Navigator.pop(context),
        ),
        ViewerFilledButton(
          c: c,
          label: '应用',
          onTap: valid && angle != 0
              ? () => Navigator.pop(context, angle)
              : null,
        ),
      ],
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              height: 220,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  ColoredBox(
                    color: c.chrome,
                    child: FittedBox(
                      fit: BoxFit.contain,
                      child: SizedBox(
                        width: w * cosine + h * sine,
                        height: h * cosine + w * sine,
                        child: OverflowBox(
                          maxWidth: w.toDouble(),
                          minWidth: w.toDouble(),
                          maxHeight: h.toDouble(),
                          minHeight: h.toDouble(),
                          child: Transform.rotate(
                            angle: rad,
                            child: RawImage(
                              image: widget.image,
                              fit: BoxFit.fill,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  if (grid)
                    const IgnorePointer(child: CustomPaint(painter: _Grid())),
                ],
              ),
            ),
            Row(
              children: [
                Expanded(
                  child: Slider(
                    value: angle,
                    min: -180,
                    max: 180,
                    activeColor: viewerActiveAccent(c),
                    onChanged: (v) => update((v * 10).round() / 10),
                  ),
                ),
                SizedBox(
                  width: 90,
                  child: TextField(
                    controller: field,
                    style: TextStyle(color: c.text),
                    decoration: viewerInputDecoration(
                      c,
                    ).copyWith(suffixText: '°'),
                    onChanged: (s) {
                      final v = double.tryParse(s);
                      setState(() {
                        valid = v != null && v.isFinite && v.abs() <= 180;
                        if (valid) angle = v!;
                      });
                    },
                  ),
                ),
              ],
            ),
            Row(
              children: [
                Checkbox(
                  value: grid,
                  onChanged: (v) => setState(() => grid = v!),
                ),
                Text('网格', style: TextStyle(color: c.text)),
                TextButton(onPressed: () => update(0), child: const Text('重置')),
                const Spacer(),
                Text(
                  valid ? '非直角旋转会重新采样并扩展画布' : '请输入 −180 至 180 度',
                  style: TextStyle(fontSize: 12, color: c.textSecondary),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _Grid extends CustomPainter {
  const _Grid();
  @override
  void paint(Canvas canvas, Size size) {
    for (final color in [Colors.black38, Colors.white70]) {
      final pen = Paint()
        ..color = color
        ..strokeWidth = (color == Colors.black38 ? 2 : 0.7);
      for (var i = 1; i < 6; i++) {
        final x = size.width * i / 6, y = size.height * i / 6;
        canvas.drawLine(Offset(x, 0), Offset(x, size.height), pen);
        canvas.drawLine(Offset(0, y), Offset(size.width, y), pen);
      }
    }
  }

  @override
  bool shouldRepaint(_Grid oldDelegate) => false;
}

typedef AnimationOptions = ({int? delay, int? loops});
Future<AnimationOptions?> animationOptions(
  BuildContext context,
  InkColors c, {
  required bool composing,
}) {
  String delay = composing ? '100' : '', loops = composing ? '0' : '';
  return showDialog<AnimationOptions>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, refresh) {
        final ms = int.tryParse(delay), count = int.tryParse(loops);
        final valid =
            ((!composing && delay.isEmpty) ||
                ms != null && ms >= 1 && ms <= 65535) &&
            ((!composing && loops.isEmpty) ||
                count != null && count >= 0 && count <= 65535);
        return ViewerDialogShell(
          c: c,
          title: composing ? '合成 APNG' : '另存为 APNG',
          actions: [
            ViewerOutlinedButton(
              c: c,
              label: '取消',
              onTap: () => Navigator.pop(ctx),
            ),
            ViewerFilledButton(
              c: c,
              label: '生成预览',
              onTap: valid
                  ? () => Navigator.pop(ctx, (delay: ms, loops: count))
                  : null,
            ),
          ],
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  composing ? '按文件选择器返回的顺序合成同尺寸静态图片。' : '留空时沿用原动画的帧时长和播放次数。',
                  style: TextStyle(color: c.text),
                ),
                const SizedBox(height: 16),
                for (final isDelay in [true, false]) ...[
                  Text(
                    isDelay ? '每帧毫秒数（1–65535）' : '播放次数（0 为无限循环）',
                    style: TextStyle(color: c.textSecondary),
                  ),
                  const SizedBox(height: 5),
                  TextFormField(
                    initialValue: isDelay ? delay : loops,
                    style: TextStyle(color: c.text),
                    decoration: viewerInputDecoration(c),
                    onChanged: (v) => refresh(() {
                      if (isDelay) {
                        delay = v.trim();
                      } else {
                        loops = v.trim();
                      }
                    }),
                  ),
                  const SizedBox(height: 12),
                ],
                Text(
                  '输出 8 位 RGBA，不保留附加信息。最多 512 帧，未压缩总量不超过 96 MiB。',
                  style: TextStyle(color: c.textSecondary),
                ),
              ],
            ),
          ),
        );
      },
    ),
  );
}

class AnimationPreview extends StatefulWidget {
  const AnimationPreview(this.c, this.frames, {super.key});
  final InkColors c;
  final List<PreviewFrame> frames;
  @override
  State<AnimationPreview> createState() => _AnimationPreviewState();
}

class _AnimationPreviewState extends State<AnimationPreview> {
  Timer? timer;
  int index = 0;
  void play() {
    timer = Timer(
      Duration(milliseconds: widget.frames[index].delay.clamp(16, 65535)),
      () {
        setState(() => index = (index + 1) % widget.frames.length);
        play();
      },
    );
  }

  @override
  void initState() {
    super.initState();
    play();
  }

  @override
  void dispose() {
    timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ViewerDialogShell(
    c: widget.c,
    title: '循环预览 · ${widget.frames.length} 帧',
    actions: [
      ViewerOutlinedButton(
        c: widget.c,
        label: '取消',
        onTap: () => Navigator.pop(context),
      ),
      ViewerFilledButton(
        c: widget.c,
        label: '另存副本…',
        onTap: () => Navigator.pop(context, true),
      ),
    ],
    child: SizedBox(
      height: 240,
      child: Image.memory(
        widget.frames[index].png,
        fit: BoxFit.contain,
        gaplessPlayback: true,
      ),
    ),
  );
}
