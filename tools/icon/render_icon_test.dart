// Renders the 1024 px master icon from the same folded-leaf geometry as
// lumaleaf-design's BrandMark. Run with:
//   flutter test tools/icon/render_icon_test.dart
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';

const _back = ui.Color(0xFF00745B);
const _leaf = ui.Color(0xFF10A081);
const _fold = ui.Color(0xFF8CECDD);

void _paintLeaf(ui.Canvas canvas, ui.Size size) {
  canvas.save();
  canvas.scale(size.width / 100, size.height / 100);
  final back = ui.Path()
    ..moveTo(6, 18)
    ..cubicTo(21, 18, 34, 22, 44, 31)
    ..cubicTo(32, 45, 27, 63, 30, 80)
    ..cubicTo(12, 68, 6, 48, 6, 18)
    ..close();
  canvas.drawPath(back, ui.Paint()..color = _back);
  final leaf = ui.Path()
    ..moveTo(37, 86)
    ..cubicTo(31, 49, 50, 17, 94, 6)
    ..cubicTo(95, 53, 82, 83, 44, 93)
    ..lineTo(76, 31)
    ..close();
  canvas.drawPath(leaf, ui.Paint()..color = _leaf);
  final fold = ui.Path()
    ..moveTo(37, 86)
    ..lineTo(76, 31)
    ..cubicTo(67, 57, 58, 77, 44, 93)
    ..close();
  canvas.drawPath(fold, ui.Paint()..color = _fold);
  canvas.restore();
}

void main() {
  testWidgets('render Viewer icon master', (tester) async {
    final bytes = await tester.runAsync(() async {
      final recorder = ui.PictureRecorder();
      final canvas = ui.Canvas(recorder, const ui.Rect.fromLTWH(0, 0, 1024, 1024));
      _paintLeaf(canvas, const ui.Size(1024, 1024));
      final picture = recorder.endRecording();
      final image = await picture.toImage(1024, 1024);
      final data = await image.toByteData(format: ui.ImageByteFormat.png);
      image.dispose();
      picture.dispose();
      return data!.buffer.asUint8List();
    });
    final file = File('docs/brand/viewer-icon-1024.png');
    file.parent.createSync(recursive: true);
    file.writeAsBytesSync(bytes!);
  });
}
