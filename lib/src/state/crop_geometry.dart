import 'dart:math' as math;

import 'package:flutter/services.dart';

enum CropHandle {
  topLeft,
  top,
  topRight,
  right,
  bottomRight,
  bottom,
  bottomLeft,
  left,
  move,
  none,
}

typedef CropPixels = ({int x, int y, int width, int height});

/// Initial crop selection: 8% inset on each side, in whole image pixels.
Rect initialCropRect(int width, int height) {
  if (width <= 0 || height <= 0) return Rect.zero;
  final inset = (math.min(width, height) * 0.08).round();
  final w = math.max(1, width - inset * 2);
  final h = math.max(1, height - inset * 2);
  return Rect.fromLTWH(
    ((width - w) / 2).roundToDouble(),
    ((height - h) / 2).roundToDouble(),
    w.toDouble(),
    h.toDouble(),
  );
}

bool _movesLeft(CropHandle handle) =>
    handle == CropHandle.topLeft ||
    handle == CropHandle.left ||
    handle == CropHandle.bottomLeft;

bool _movesRight(CropHandle handle) =>
    handle == CropHandle.topRight ||
    handle == CropHandle.right ||
    handle == CropHandle.bottomRight;

bool _movesTop(CropHandle handle) =>
    handle == CropHandle.topLeft ||
    handle == CropHandle.top ||
    handle == CropHandle.topRight;

bool _movesBottom(CropHandle handle) =>
    handle == CropHandle.bottomLeft ||
    handle == CropHandle.bottom ||
    handle == CropHandle.bottomRight;

Rect moveCropRect(Rect start, Offset delta, int width, int height) {
  final dx = delta.dx.clamp(-start.left, width - start.right).toDouble();
  final dy = delta.dy.clamp(-start.top, height - start.bottom).toDouble();
  return start.shift(Offset(dx, dy));
}

Rect resizeCropRect(
  Rect start,
  CropHandle handle,
  Offset delta,
  int width,
  int height,
) {
  if (handle == CropHandle.none) return start;
  if (handle == CropHandle.move) return moveCropRect(start, delta, width, height);
  var left = start.left;
  var top = start.top;
  var right = start.right;
  var bottom = start.bottom;
  if (_movesLeft(handle)) {
    left = (start.left + delta.dx).clamp(0.0, right - 1.0).toDouble();
  }
  if (_movesRight(handle)) {
    right = (start.right + delta.dx).clamp(left + 1.0, width.toDouble()).toDouble();
  }
  if (_movesTop(handle)) {
    top = (start.top + delta.dy).clamp(0.0, bottom - 1.0).toDouble();
  }
  if (_movesBottom(handle)) {
    bottom = (start.bottom + delta.dy)
        .clamp(top + 1.0, height.toDouble())
        .toDouble();
  }
  return Rect.fromLTRB(left, top, right, bottom);
}

CropPixels integerCropRect(Rect rect, int width, int height) {
  final left = rect.left.round().clamp(0, math.max(0, width - 1)).toInt();
  final top = rect.top.round().clamp(0, math.max(0, height - 1)).toInt();
  final right = rect.right.round().clamp(left + 1, width).toInt();
  final bottom = rect.bottom.round().clamp(top + 1, height).toInt();
  return (x: left, y: top, width: right - left, height: bottom - top);
}

/// Screen-space hit testing. [cropViewport] is the selection rectangle in
/// logical viewport pixels. Corners win over edges, edges over the interior.
CropHandle hitTestCrop(
  Rect cropViewport,
  Offset point, {
  double tolerance = 11,
}) {
  bool near(Offset target) =>
      (point.dx - target.dx).abs() <= tolerance &&
      (point.dy - target.dy).abs() <= tolerance;
  if (near(cropViewport.topLeft)) return CropHandle.topLeft;
  if (near(cropViewport.topRight)) return CropHandle.topRight;
  if (near(cropViewport.bottomRight)) return CropHandle.bottomRight;
  if (near(cropViewport.bottomLeft)) return CropHandle.bottomLeft;
  final withinX =
      point.dx >= cropViewport.left - tolerance &&
      point.dx <= cropViewport.right + tolerance;
  final withinY =
      point.dy >= cropViewport.top - tolerance &&
      point.dy <= cropViewport.bottom + tolerance;
  if (withinX && (point.dy - cropViewport.top).abs() <= tolerance) {
    return CropHandle.top;
  }
  if (withinX && (point.dy - cropViewport.bottom).abs() <= tolerance) {
    return CropHandle.bottom;
  }
  if (withinY && (point.dx - cropViewport.left).abs() <= tolerance) {
    return CropHandle.left;
  }
  if (withinY && (point.dx - cropViewport.right).abs() <= tolerance) {
    return CropHandle.right;
  }
  if (cropViewport.contains(point)) return CropHandle.move;
  return CropHandle.none;
}

Rect cropViewportRect(Rect cropPixels, Rect imageViewport, Size imagePixels) {
  if (imagePixels.isEmpty) return Rect.zero;
  final sx = imageViewport.width / imagePixels.width;
  final sy = imageViewport.height / imagePixels.height;
  return Rect.fromLTRB(
    imageViewport.left + cropPixels.left * sx,
    imageViewport.top + cropPixels.top * sy,
    imageViewport.left + cropPixels.right * sx,
    imageViewport.top + cropPixels.bottom * sy,
  );
}

/// Cursor shape for a crop handle on desktop pointers.
MouseCursor cropHandleCursor(CropHandle handle) => switch (handle) {
  CropHandle.topLeft ||
  CropHandle.bottomRight => SystemMouseCursors.resizeUpLeftDownRight,
  CropHandle.topRight ||
  CropHandle.bottomLeft => SystemMouseCursors.resizeUpRightDownLeft,
  CropHandle.top || CropHandle.bottom => SystemMouseCursors.resizeUpDown,
  CropHandle.left || CropHandle.right => SystemMouseCursors.resizeLeftRight,
  CropHandle.move => SystemMouseCursors.move,
  CropHandle.none => SystemMouseCursors.basic,
};
