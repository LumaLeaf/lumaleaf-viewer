import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lumaleaf_viewer/src/state/crop_geometry.dart';
import 'package:lumaleaf_viewer/src/ui/image_canvas.dart';

import 'support/fakes.dart';
import 'support/widget_harness.dart';

void main() {
  testWidgets('wheel zoom anchors on the pointer and Space-drag pans the canvas', (tester) async {
    final backend = FakeViewerBackend(width: 1000, height: 800);
    await pumpViewer(
      tester,
      backend: backend,
      initialPaths: <String>[r'C:\Pictures\field.png'],
    );
    final canvasFinder = find.byType(ImageCanvas);
    final canvas = tester.widget<ImageCanvas>(canvasFinder).canvas;
    final controller = canvas;
    final canvasOrigin = tester.getTopLeft(canvasFinder);
    final startZoom = controller.zoom;
    const localFocal = Offset(300, 250);
    final focal = canvasOrigin + localFocal;
    final before = controller.viewportToImage(localFocal);

    final pointer = TestPointer(11, PointerDeviceKind.mouse);
    await tester.sendEventToBinding(pointer.hover(focal));
    await tester.sendEventToBinding(pointer.scroll(const Offset(0, -120)));
    await tester.pumpAndSettle();
    expect(controller.zoom, greaterThan(startZoom));
    final after = controller.viewportToImage(localFocal);
    expect(after.dx, closeTo(before.dx, 0.05));
    expect(after.dy, closeTo(before.dy, 0.05));

    final beforePan = controller.pan;
    await tester.sendKeyDownEvent(LogicalKeyboardKey.space);
    await tester.pump();
    await tester.dragFrom(canvasOrigin + const Offset(560, 360), const Offset(-60, -30));
    await tester.pump();
    final afterPan = controller.pan;
    expect(afterPan.dx - beforePan.dx, closeTo(-60, 0.05));
    expect(afterPan.dy - beforePan.dy, closeTo(-30, 0.05));
    await tester.sendKeyUpEvent(LogicalKeyboardKey.space);
    await tester.pump();
    // Let the double-tap recognizer release its 40 ms countdown.
    await tester.pump(const Duration(milliseconds: 500));
    expect(tester.takeException(), isNull);
  });

  testWidgets('dragging a crop handle updates the integer crop preview', (tester) async {
    final backend = FakeViewerBackend(width: 1000, height: 800);
    await pumpViewer(
      tester,
      backend: backend,
      initialPaths: <String>[r'C:\Pictures\field.png'],
    );
    await tapFinder(tester, find.byTooltip('裁剪画布'));
    await tester.pumpAndSettle();

    final canvasFinder = find.byType(ImageCanvas);
    final canvas = tester.widget<ImageCanvas>(canvasFinder).canvas;
    final canvasOrigin = tester.getTopLeft(canvasFinder);
    final crop = initialCropRect(1000, 800);
    final cropViewport = cropViewportRect(
      crop,
      canvas.imageRect,
      canvas.imageSize,
    ).shift(canvasOrigin);
    const drag = Offset(-20, -10);
    await tester.dragFrom(cropViewport.topLeft, drag);
    await tester.pumpAndSettle();

    final expectedRect = resizeCropRect(
      crop,
      CropHandle.topLeft,
      drag / canvas.zoom,
      1000,
      800,
    );
    final expected = integerCropRect(expectedRect, 1000, 800);
    expect(find.text('${expected.width} × ${expected.height} px'), findsWidgets);
    expect(find.textContaining('裁剪 ${expected.width} × ${expected.height} px'), findsOneWidget);
    expect(expected.x, lessThan(64));
    expect(expected.y, lessThan(64));

    await pressKey(tester, LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.text('裁剪模式 · 拖动选区或边缘'), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
