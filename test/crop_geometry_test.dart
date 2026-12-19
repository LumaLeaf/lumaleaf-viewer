import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lumaleaf_viewer/src/state/crop_geometry.dart';

void main() {
  group('crop geometry', () {
    test('starts with an 8 percent inset and whole pixels', () {
      expect(initialCropRect(100, 50), const Rect.fromLTWH(4, 4, 92, 42));
      expect(initialCropRect(1, 1), const Rect.fromLTWH(0, 0, 1, 1));
      expect(initialCropRect(2, 2), const Rect.fromLTWH(0, 0, 2, 2));
      expect(initialCropRect(0, 10), Rect.zero);
    });

    test('moves within the canvas without changing size', () {
      const start = Rect.fromLTWH(10, 12, 30, 20);
      final moved = moveCropRect(start, const Offset(-100, 100), 100, 80);
      expect(moved, const Rect.fromLTWH(0, 60, 30, 20));
      expect(moved.width, start.width);
      expect(moved.height, start.height);
    });

    test('resizes edges while keeping at least one pixel', () {
      const start = Rect.fromLTWH(10, 10, 30, 20);
      expect(
        resizeCropRect(start, CropHandle.right, const Offset(500, 0), 100, 100),
        const Rect.fromLTWH(10, 10, 90, 20),
      );
      expect(
        resizeCropRect(start, CropHandle.left, const Offset(-500, 0), 100, 100),
        const Rect.fromLTWH(0, 10, 40, 20),
      );
      expect(
        resizeCropRect(start, CropHandle.right, const Offset(-500, 0), 100, 100),
        const Rect.fromLTWH(10, 10, 1, 20),
      );
      expect(
        resizeCropRect(start, CropHandle.topLeft, const Offset(22, 15), 100, 100),
        const Rect.fromLTWH(32, 25, 8, 5),
      );
      expect(
        resizeCropRect(start, CropHandle.left, const Offset(500, 0), 100, 100),
        const Rect.fromLTWH(39, 10, 1, 20),
      );
      expect(
        resizeCropRect(start, CropHandle.bottom, const Offset(0, 500), 100, 100),
        const Rect.fromLTWH(10, 10, 30, 90),
      );
      expect(
        resizeCropRect(start, CropHandle.move, const Offset(5, 5), 100, 100),
        const Rect.fromLTWH(15, 15, 30, 20),
      );
      expect(
        resizeCropRect(start, CropHandle.none, const Offset(5, 5), 100, 100),
        start,
      );
    });

    test('converts fractional selections to valid integer crop pixels', () {
      const rect = Rect.fromLTRB(10.4, 4.6, 40.5, 24.2);
      expect(
        integerCropRect(rect, 100, 80),
        (x: 10, y: 5, width: 31, height: 19),
      );
      expect(
        integerCropRect(const Rect.fromLTRB(-4, -4, 0.2, 0.2), 100, 80),
        (x: 0, y: 0, width: 1, height: 1),
      );
      expect(
        integerCropRect(const Rect.fromLTRB(98.6, 78.6, 200, 200), 100, 80),
        (x: 99, y: 79, width: 1, height: 1),
      );
    });

    test('hit tests corners before edges and interior', () {
      const crop = Rect.fromLTWH(100, 50, 300, 200);
      expect(hitTestCrop(crop, const Offset(100, 50)), CropHandle.topLeft);
      expect(hitTestCrop(crop, const Offset(405, 55)), CropHandle.topRight);
      expect(hitTestCrop(crop, const Offset(398, 246)), CropHandle.bottomRight);
      expect(hitTestCrop(crop, const Offset(95, 252)), CropHandle.bottomLeft);
      expect(hitTestCrop(crop, const Offset(250, 48)), CropHandle.top);
      expect(hitTestCrop(crop, const Offset(252, 252)), CropHandle.bottom);
      expect(hitTestCrop(crop, const Offset(102, 150)), CropHandle.left);
      expect(hitTestCrop(crop, const Offset(402, 150)), CropHandle.right);
      expect(hitTestCrop(crop, const Offset(250, 150)), CropHandle.move);
      expect(hitTestCrop(crop, const Offset(20, 20)), CropHandle.none);
    });

    test('maps crop pixels into viewport coordinates at any zoom', () {
      const imageViewport = Rect.fromLTWH(100, 50, 800, 600);
      const cropPixels = Rect.fromLTWH(40, 20, 160, 120);
      final mapped = cropViewportRect(
        cropPixels,
        imageViewport,
        const Size(1000, 1000),
      );
      expect(mapped.left, closeTo(132, 0.001));
      expect(mapped.top, closeTo(62, 0.001));
      expect(mapped.width, closeTo(128, 0.001));
      expect(mapped.height, closeTo(72, 0.001));
    });

    test('offers directional cursors for crop handles', () {
      expect(cropHandleCursor(CropHandle.left), SystemMouseCursors.resizeLeftRight);
      expect(cropHandleCursor(CropHandle.top), SystemMouseCursors.resizeUpDown);
      expect(cropHandleCursor(CropHandle.move), SystemMouseCursors.move);
      expect(cropHandleCursor(CropHandle.none), SystemMouseCursors.basic);
    });
  });
}
