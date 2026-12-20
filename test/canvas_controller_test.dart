import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:lumaleaf_viewer/src/state/canvas_controller.dart';

ViewerCanvasController _controller({
  Size viewport = const Size(1000, 600),
  Size image = const Size(1600, 1000),
  double dpr = 1.0,
}) {
  final controller = ViewerCanvasController()
    ..setDevicePixelRatio(dpr)
    ..setViewport(viewport)
    ..setContent(image);
  return controller;
}

void main() {
  group('ViewerCanvasController · physical-pixel viewport', () {
    test('large image fits edge-to-edge without fixed padding or upscaling', () {
      final c = _controller(viewport: const Size(1000, 600), image: const Size(1600, 1000));
      expect(c.fitted, isTrue);
      expect(c.zoom, closeTo(0.6, 1e-9));
      expect(c.scaledSize.width, closeTo(960, 1e-6));
      expect(c.scaledSize.height, closeTo(600, 1e-6));
      expect(c.imageRect.left, closeTo(20, 1e-6));
      expect(c.imageRect.top, closeTo(0, 1e-6));
      expect(c.canPan, isFalse);
      expect(c.isActual, isFalse);
    });

    test('small images are never enlarged by fit on any DPR', () {
      for (final dpr in <double>[1.0, 1.25, 1.5, 1.75, 2.0]) {
        final c = _controller(viewport: const Size(1000, 700), image: const Size(64, 48), dpr: dpr);
        expect(c.zoom, 1.0, reason: 'DPR $dpr fit must stay at 100% physical');
        expect(c.imageRect.width * dpr, closeTo(64, 1e-6));
        expect(c.imageRect.height * dpr, closeTo(48, 1e-6));
      }
    });

    test('100% is one source pixel per device pixel at DPR 1, 1.25, 1.5, 1.75, 2', () {
      for (final dpr in <double>[1.0, 1.25, 1.5, 1.75, 2.0]) {
        final c = _controller(viewport: const Size(1000, 700), image: const Size(1600, 1000), dpr: dpr);
        c.actualSize();
        expect(c.zoom, 1.0);
        expect(c.isActual, isTrue);
        expect(c.imageRect.width * dpr, closeTo(1600, 1e-6), reason: 'DPR $dpr width');
        expect(c.imageRect.height * dpr, closeTo(1000, 1e-6), reason: 'DPR $dpr height');
        // Snapped logical origin times DPR is an integer physical coordinate.
        expect((c.imageRect.left * dpr - (c.imageRect.left * dpr).round()).abs(), lessThan(1e-6));
        expect((c.imageRect.top * dpr - (c.imageRect.top * dpr).round()).abs(), lessThan(1e-6));
      }
    });

    test('moving across DPR keeps physical zoom and the source point at centre', () {
      final c = _controller(viewport: const Size(800, 600), image: const Size(2400, 1600), dpr: 1.25);
      c.setZoomPhysical(2.0);
      c.panBy(const Offset(-240, 130));
      final sourceAtCentre = c.viewportToImage(const Offset(400, 300));
      final centreBefore = c.centerNormalized;
      final zoomBefore = c.zoom;
      c.setDevicePixelRatio(2.0);
      expect(c.zoom, zoomBefore);
      expect(c.fitted, isFalse);
      expect(c.centerNormalized.dx, closeTo(centreBefore.dx, 1e-9));
      expect(c.centerNormalized.dy, closeTo(centreBefore.dy, 1e-9));
      final sourceAfter = c.viewportToImage(const Offset(400, 300));
      expect(sourceAfter.dx, closeTo(sourceAtCentre.dx, 1.05));
      expect(sourceAfter.dy, closeTo(sourceAtCentre.dy, 1.05));
      expect(c.imageRect.width * 2.0, closeTo(2400 * 2.0, 1e-6));
    });

    test('fitted view refits when DPR or viewport changes', () {
      final c = _controller(viewport: const Size(1000, 700), image: const Size(1600, 1000), dpr: 1);
      final before = c.zoom;
      c.setDevicePixelRatio(1.5);
      expect(c.fitted, isTrue);
      expect(c.zoom, greaterThan(before));
      expect(c.zoom, closeTo(1500 / 1600, 1e-9)); // 1500x1050 physical, width-limited
      final fitted = c.zoom;
      c.setViewport(const Size(1000, 500));
      expect(c.fitted, isTrue);
      expect(c.zoom, lessThan(fitted));
      expect(c.centerNormalized, const Offset(0.5, 0.5));
    });

    test('pointer-anchored wheel-style zoom keeps the source point under the pointer', () {
      final c = _controller(viewport: const Size(1000, 600), image: const Size(1600, 1000));
      const focal = Offset(700, 180);
      final before = c.viewportToImage(focal);
      c.zoomBy(2.25, focalPoint: focal);
      final after = c.viewportToImage(focal);
      expect(after.dx, closeTo(before.dx, 1.10));
      expect(after.dy, closeTo(before.dy, 1.10));
      expect(c.zoom, closeTo(0.6 * 2.25, 1e-9));
      expect(c.fitted, isFalse);
    });

    test('zoom clamps to the supported log range and reports actual state', () {
      final c = _controller();
      c.setZoomPhysical(0.0001);
      expect(c.zoom, ViewerCanvasController.minZoom);
      c.setZoomPhysical(99999);
      expect(c.zoom, ViewerCanvasController.maxZoom);
      c.actualSize();
      expect(c.zoom, 1);
      expect(c.isActual, isTrue);
      c.fit();
      expect(c.fitted, isTrue);
      expect(c.centerNormalized, const Offset(0.5, 0.5));
    });

    test('panning is bounded to the image when it overflows and does nothing when fitted', () {
      final c = _controller(viewport: const Size(800, 600), image: const Size(1600, 1000));
      c.panBy(const Offset(200, 200));
      expect(c.fitted, isTrue);
      expect(c.centerNormalized, const Offset(0.5, 0.5));
      c.setZoomPhysical(3);
      c.panBy(const Offset(100000, 100000));
      final rect = c.imageRect;
      expect(rect.left, lessThanOrEqualTo(0.01));
      expect(rect.top, lessThanOrEqualTo(0.01));
      expect(rect.right, greaterThanOrEqualTo(799.99));
      expect(rect.bottom, greaterThanOrEqualTo(599.99));
      c.panBy(const Offset(-100000, -100000));
      final second = c.imageRect;
      expect(second.left, lessThanOrEqualTo(0.01));
      expect(second.top, lessThanOrEqualTo(0.01));
      expect(second.right, greaterThanOrEqualTo(799.99));
      expect(second.bottom, greaterThanOrEqualTo(599.99));
    });

    test('double click toggles fit and 100% anchored at its pointer', () {
      final c = _controller(viewport: const Size(1000, 600), image: const Size(1600, 1000));
      const focal = Offset(680, 210);
      final source = c.viewportToImage(focal);
      c.toggleActualAt(focal);
      expect(c.zoom, 1.0);
      expect(c.fitted, isFalse);
      expect(c.isActual, isTrue);
      final after = c.viewportToImage(focal);
      expect(after.dx, closeTo(source.dx, 1.05));
      expect(after.dy, closeTo(source.dy, 1.05));
      c.toggleActualAt(focal);
      expect(c.fitted, isTrue);
      expect(c.zoom, closeTo(0.6, 1e-9));
      expect(c.centerNormalized, const Offset(0.5, 0.5));
    });

    test('manual view survives new image dimensions and restored memory', () {
      final c = _controller(viewport: const Size(800, 600), image: const Size(1600, 1000));
      c.setZoomPhysical(1.5);
      c.panBy(const Offset(-100, 40));
      final memory = c.exportMemory();
      c.setContent(const Size(1000, 1600), restore: memory);
      expect(c.zoom, closeTo(1.5, 1e-12));
      expect(c.fitted, isFalse);
      c.fit();
      c.setContent(const Size(1600, 1000), restore: memory);
      expect(c.zoom, closeTo(1.5, 1e-12));
      expect(c.fitted, isFalse);
      expect(c.centerNormalized.dx, closeTo(memory.centerU, 1e-6));
    });

    test('fit zoom survives a rotation view content swap', () {
      final c = _controller(viewport: const Size(1000, 600), image: const Size(1600, 900));
      c.setContent(const Size(1600, 900), quarterTurns: 1);
      expect(c.imageSize, const Size(900, 1600));
      expect(c.zoom, closeTo(600 / 1600, 1e-9));
      expect(c.imageRect.height, closeTo(600, 1e-6));
    });
  });

  group('logarithmic slider mapping', () {
    test('round-trips 25%, 50%, 100%, 200% and 800%', () {
      for (final zoom in <double>[0.25, 0.5, 1, 2, 8]) {
        final value = ViewerCanvasController.sliderValueForZoom(zoom);
        expect(
          ViewerCanvasController.zoomFromSliderValue(value, snap: false),
          closeTo(zoom, 1e-9),
        );
      }
      expect(ViewerCanvasController.zoomFromSliderValue(0), closeTo(0.02, 1e-9));
      expect(ViewerCanvasController.zoomFromSliderValue(1024), closeTo(32, 1e-9));
      expect(
        ViewerCanvasController.zoomFromSliderValue(512, snap: false),
        closeTo(math.sqrt(0.02 * 32), 1e-6),
      );
    });

    test('100% has a small snap only when requested (pointer dragging)', () {
      final center = ViewerCanvasController.sliderValueForZoom(1);
      final slightlyOff = ViewerCanvasController.zoomFromSliderValue(center + 2, snap: false);
      expect(slightlyOff, isNot(closeTo(1, 1e-6)));
      expect(ViewerCanvasController.zoomFromSliderValue(center + 2, snap: true), 1.0);
      final outside = ViewerCanvasController.sliderValueForZoom(1.2);
      expect(
        ViewerCanvasController.zoomFromSliderValue(outside, snap: true),
        closeTo(1.2, 1e-9),
      );
    });

    test('log2 delta zoom keeps 100% and clamps at bounds', () {
      final c = _controller();
      c.actualSize();
      c.zoomByLog2(1);
      expect(c.zoom, closeTo(2, 1e-9));
      c.zoomByLog2(-1);
      expect(c.zoom, closeTo(1, 1e-9));
      c.zoomByLog2(1000);
      expect(c.zoom, ViewerCanvasController.maxZoom);
      c.zoomByLog2(-1000);
      expect(c.zoom, ViewerCanvasController.minZoom);
    });
  });
}
