import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lumaleaf_viewer/src/state/canvas_controller.dart';

void main() {
  group('ViewerCanvasController', () {
    test('fits large images inside the padded viewport without upscaling', () {
      final controller = ViewerCanvasController();
      controller.attachImage(const Size(2000, 1000));
      controller.setViewport(const Size(1000, 700));
      expect(controller.fitted, isTrue);
      expect(controller.zoom, closeTo(944 / 2000, 0.0001));
      expect(controller.pan, Offset.zero);
      expect(controller.imageRect.center, const Offset(500, 350));
    });

    test('never upscales a small image when fitting', () {
      final controller = ViewerCanvasController();
      controller.setViewport(const Size(1000, 700));
      controller.attachImage(const Size(64, 48));
      expect(controller.fitZoom, 1);
      expect(controller.zoom, 1);
      expect(controller.actualSize, returnsNormally);
      controller.actualSize();
      expect(controller.isActual, isTrue);
      expect(controller.fitted, isFalse);
    });

    test('anchored zoom keeps the image pixel under the pointer', () {
      final controller = ViewerCanvasController()
        ..setViewport(const Size(1000, 700))
        ..attachImage(const Size(1000, 700));
      const focal = Offset(750, 450);
      final before = controller.viewportToImage(focal);
      controller.setZoom(2, focalPoint: focal);
      final after = controller.viewportToImage(focal);
      expect(after.dx, closeTo(before.dx, 0.001));
      expect(after.dy, closeTo(before.dy, 0.001));
      expect(controller.fitted, isFalse);
      expect(controller.zoom, 2);
    });

    test('anchored zoom out keeps the same point until clamped by the guard', () {
      final controller = ViewerCanvasController()
        ..setViewport(const Size(1000, 700))
        ..attachImage(const Size(1000, 700));
      controller.setZoom(4, focalPoint: const Offset(500, 350));
      const focal = Offset(500, 350);
      final before = controller.viewportToImage(focal);
      controller.setZoom(1.5, focalPoint: focal);
      final after = controller.viewportToImage(focal);
      expect(after.dx, closeTo(before.dx, 0.001));
      expect(after.dy, closeTo(before.dy, 0.001));
    });

    test('zoom is clamped to the supported range', () {
      final controller = ViewerCanvasController()
        ..setViewport(const Size(800, 600))
        ..attachImage(const Size(800, 600));
      controller.setZoom(10000, focalPoint: const Offset(400, 300));
      expect(controller.zoom, ViewerCanvasController.maxZoom);
      controller.setZoom(0.000001, focalPoint: const Offset(400, 300));
      expect(controller.zoom, ViewerCanvasController.minZoom);
    });

    test('fit resets zoom and pan and supports actual size', () {
      final controller = ViewerCanvasController()
        ..setViewport(const Size(800, 600))
        ..attachImage(const Size(1600, 1200));
      final fitZoom = controller.fitZoom;
      controller.actualSize();
      expect(controller.zoom, 1);
      expect(controller.fitted, isFalse);
      expect(
        controller.imageRect,
        const Rect.fromLTWH(-400, -300, 1600, 1200),
      );
      controller.fit();
      expect(controller.fitted, isTrue);
      expect(controller.zoom, fitZoom);
      expect(controller.pan, Offset.zero);
    });

    test('panning is bounded so the image cannot be lost', () {
      final controller = ViewerCanvasController()
        ..setViewport(const Size(500, 400))
        ..attachImage(const Size(100, 100));
      controller.panBy(const Offset(5000, 5000));
      expect(controller.fitted, isFalse);
      final rect = controller.imageRect;
      expect(rect.left, closeTo(500 - 44, 0.001));
      expect(rect.left + rect.width, closeTo(500 - 44 + 100, 0.001));
      controller.panBy(const Offset(-10000, -10000));
      expect(controller.imageRect.right, closeTo(44, 0.001));
    });

    test('a fitted view refits when dimensions change', () {
      final controller = ViewerCanvasController()
        ..setViewport(const Size(1000, 800))
        ..attachImage(const Size(1000, 800));
      expect(controller.zoom, closeTo((800 - 56) / 800, 0.001));
      controller.setViewport(const Size(500, 400));
      expect(controller.zoom, closeTo((400 - 56) / 800, 0.001));
      controller.attachImage(const Size(300, 300));
      expect(controller.zoom, 1);
      expect(controller.pan, Offset.zero);
    });

    test('a manual zoom percentage survives an edit and clamps pan', () {
      final controller = ViewerCanvasController()
        ..setViewport(const Size(800, 600))
        ..attachImage(const Size(1200, 800));
      controller.setZoom(2, focalPoint: const Offset(400, 300));
      controller.panBy(const Offset(120, 30));
      controller.attachImage(const Size(600, 500));
      expect(controller.zoom, 2);
      expect(controller.fitted, isFalse);
      final rect = controller.imageRect;
      expect(rect.width, 1200);
      expect(rect.height, 1000);
    });
  });
}
