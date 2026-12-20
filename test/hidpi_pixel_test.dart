import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lumaleaf_viewer/src/app.dart';
import 'package:lumaleaf_viewer/src/persistence.dart';
import 'package:lumaleaf_viewer/src/ui/image_canvas.dart';

import 'support/browser_fakes.dart';
import 'support/fakes.dart';
import 'support/widget_harness.dart';

const _stripePath = r'C:\pics\stripes.png';
const _black = <int>[0, 0, 0, 255];
const _white = <int>[255, 255, 255, 255];

Uint8List _stripes(int width, int height) {
  final bytes = Uint8List(width * height * 4);
  for (var y = 0; y < height; y++) {
    for (var x = 0; x < width; x++) {
      final colour = (x & 1) == 0 ? _black : _white;
      final i = (y * width + x) * 4;
      bytes.setAll(i, colour);
    }
  }
  return bytes;
}

void main() {
  for (final dpr in <double>[1.0, 1.25, 1.5, 1.75, 2.0]) {
    testWidgets('100% maps 320 alternating 1px stripes to exact physical pixels at DPR $dpr', (tester) async {
      final boundaryKey = GlobalKey();
      final frame = fakeFrame(
        width: 320,
        height: 48,
        opaque: true,
        rgba: _stripes(320, 48),
        fileSize: 320 * 48 * 4,
      );
      final browser = FakeBrowserEngine(frames: {_stripePath: frame});
      const logical = Size(900, 600);
      tester.view.physicalSize = logical * dpr;
      tester.view.devicePixelRatio = dpr;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        RepaintBoundary(
          key: boundaryKey,
          child: ViewerApp(
            editBackend: FakeViewerBackend(),
            preferencesStore: MemoryPreferencesStore(),
            browserEngine: browser,
            neighborSource: FakeNeighborSource(),
            initialPaths: const <String>[_stripePath],
            enableDrop: false,
          ),
        ),
      );
      await drainRealAsync(tester, cycles: 4);
      await waitFor(tester, () => hasCanvasImage(tester), reason: 'stripe bitmap decoded');
      await drainRealAsync(tester, cycles: 2);
      await clickCanvas(tester);
      await pressKey(tester, LogicalKeyboardKey.digit1, ctrl: true);
      await tester.pump();

      final canvasFinder = find.byType(ImageCanvas);
      final canvas = tester.widget<ImageCanvas>(canvasFinder);
      final controller = canvas.canvas;
      expect(controller.zoom, 1.0);
      expect(controller.isActual, isTrue);
      final rect = controller.imageRect;
      expect(rect.width * dpr, closeTo(320, 1e-6), reason: 'exactly 320 device pixels wide');
      expect(rect.height * dpr, closeTo(48, 1e-6), reason: 'exactly 48 device pixels high');
      final origin = tester.getTopLeft(canvasFinder);
      final xPhysical = ((origin.dx + rect.left) * dpr).round();
      final yPhysical = ((origin.dy + rect.top) * dpr).round();
      final midRow = yPhysical + (48 ~/ 2);
      ui.Image? shot;
      ByteData? data;
      await tester.runAsync(() async {
        final boundary = boundaryKey.currentContext!.findRenderObject()! as RenderRepaintBoundary;
        shot = await boundary.toImage(pixelRatio: dpr);
        data = await shot!.toByteData(format: ui.ImageByteFormat.rawRgba);
      });
      addTearDown(() => shot?.dispose());
      final bytes = data!.buffer.asUint8List();
      final shotWidth = shot!.width;
      expect(shot!.width, (logical.width * dpr).round());
      expect(shot!.height, (logical.height * dpr).round());
      expect(xPhysical, greaterThanOrEqualTo(0));
      expect(xPhysical + 240, lessThanOrEqualTo(shotWidth));
      for (var i = 0; i < 200; i++) {
        final sourceColumn = 20 + i;
        final expected = (sourceColumn & 1) == 0 ? _black : _white;
        final offset = (midRow * shotWidth + xPhysical + sourceColumn) * 4;
        expect(
          bytes.sublist(offset, offset + 4),
          expected,
          reason: 'DPR $dpr source column $sourceColumn at physical x ${xPhysical + sourceColumn}, row $midRow',
        );
      }
    });
  }

  testWidgets('temporary 90° rotation at 100% keeps one-to-one physical pixels at DPR 1.5', (tester) async {
    final boundaryKey = GlobalKey();
    const dpr = 1.5;
    final frame = fakeFrame(
      width: 320,
      height: 48,
      opaque: true,
      rgba: _stripes(320, 48),
      fileSize: 320 * 48 * 4,
    );
    final browser = FakeBrowserEngine(frames: {_stripePath: frame});
    const logical = Size(900, 600);
    tester.view.physicalSize = logical * dpr;
    tester.view.devicePixelRatio = dpr;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      RepaintBoundary(
        key: boundaryKey,
        child: ViewerApp(
          editBackend: FakeViewerBackend(),
          preferencesStore: MemoryPreferencesStore(),
          browserEngine: browser,
          neighborSource: FakeNeighborSource(),
          initialPaths: const <String>[_stripePath],
          enableDrop: false,
        ),
      ),
    );
    await drainRealAsync(tester, cycles: 4);
    await waitFor(tester, () => hasCanvasImage(tester), reason: 'stripe bitmap decoded');
    await drainRealAsync(tester, cycles: 2);
    await clickCanvas(tester);
    await pressKey(tester, LogicalKeyboardKey.keyR);
    await tester.pump();
    final canvasFinder = find.byType(ImageCanvas);
    final canvas = tester.widget<ImageCanvas>(canvasFinder);
    final controller = canvas.canvas;
    expect(controller.quarterTurns, 1);
    expect(controller.zoom, 1.0, reason: 'fit caps at one physical pixel per source pixel');
    final rect = controller.imageRect;
    expect(rect.width * dpr, closeTo(48, 1e-6));
    expect(rect.height * dpr, closeTo(320, 1e-6));
    final origin = tester.getTopLeft(canvasFinder);
    final xPhysical = ((origin.dx + rect.left) * dpr).round();
    final yPhysical = ((origin.dy + rect.top) * dpr).round();
    final midColumn = xPhysical + 24;
    ui.Image? shot;
    ByteData? data;
    await tester.runAsync(() async {
      final boundary = boundaryKey.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      shot = await boundary.toImage(pixelRatio: dpr);
      data = await shot!.toByteData(format: ui.ImageByteFormat.rawRgba);
    });
    addTearDown(() => shot?.dispose());
    final bytes = data!.buffer.asUint8List();
    final shotWidth = shot!.width;
    for (var i = 0; i < 200; i++) {
      final sourceColumn = 20 + i;
      final expected = (sourceColumn & 1) == 0 ? _black : _white;
      final offset = ((yPhysical + sourceColumn) * shotWidth + midColumn) * 4;
      expect(
        bytes.sublist(offset, offset + 4),
        expected,
        reason: 'rotated source column $sourceColumn at physical y ${yPhysical + sourceColumn}',
      );
    }
  });
}
