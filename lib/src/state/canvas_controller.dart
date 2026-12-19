import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter/foundation.dart';

/// Viewport zoom and pan. All coordinates use logical viewport pixels; pan is
/// the offset of the image centre from the viewport centre.
class ViewerCanvasController extends ChangeNotifier {
  ViewerCanvasController();

  static const double minZoom = 0.02;
  static const double maxZoom = 32.0;
  static const double fitPadding = 28.0;
  static const double zoomStep = 1.25;
  static const double edgeGuard = 44.0;

  Size _viewport = Size.zero;
  Size _imageSize = Size.zero;
  double _zoom = 1;
  Offset _pan = Offset.zero;
  bool _fitted = true;
  bool _hasImage = false;

  Size get viewport => _viewport;
  Size get imageSize => _imageSize;
  double get zoom => _zoom;
  Offset get pan => _pan;
  bool get fitted => _fitted;
  bool get hasImage => _hasImage;
  bool get isActual => !_fitted && (_zoom - 1).abs() < 0.0001;

  double get fitZoom {
    if (_imageSize.isEmpty || _viewport.isEmpty) return 1;
    final availableWidth = math.max(40.0, _viewport.width - fitPadding * 2);
    final availableHeight = math.max(40.0, _viewport.height - fitPadding * 2);
    final scale = math.min(
      1.0,
      math.min(
        availableWidth / _imageSize.width,
        availableHeight / _imageSize.height,
      ),
    );
    return scale.clamp(minZoom, 1.0);
  }

  Size get scaledSize =>
      Size(_imageSize.width * _zoom, _imageSize.height * _zoom);

  /// Destination rectangle of the image in viewport logical pixels.
  Rect get imageRect {
    final centre = _viewport.center(Offset.zero) + _pan;
    final scaled = scaledSize;
    return Rect.fromCenter(
      center: centre,
      width: scaled.width,
      height: scaled.height,
    );
  }

  Offset viewportToImage(Offset point) {
    final topLeft = imageRect.topLeft;
    return Offset(
      (point.dx - topLeft.dx) / _zoom,
      (point.dy - topLeft.dy) / _zoom,
    );
  }

  Offset imageToViewport(Offset point) =>
      imageRect.topLeft + Offset(point.dx * _zoom, point.dy * _zoom);

  /// Call when the current image dimensions change. A fitted view refits; a
  /// manual view keeps its zoom percentage so inspection is not interrupted.
  void attachImage(Size size) {
    if (size.isEmpty) return;
    if (_hasImage && size == _imageSize) return;
    final first = !_hasImage;
    _imageSize = size;
    _hasImage = true;
    if (first || _fitted) {
      _fitted = true;
      _zoom = fitZoom;
      _pan = Offset.zero;
    } else {
      _zoom = _zoom.clamp(minZoom, maxZoom);
      _clampPan();
    }
    notifyListeners();
  }

  void setViewport(Size size) {
    if (size.isEmpty || size == _viewport) return;
    _viewport = size;
    if (_fitted) {
      _zoom = fitZoom;
      _pan = Offset.zero;
    } else {
      _clampPan();
    }
    notifyListeners();
  }

  void fit() {
    if (!_hasImage) return;
    _fitted = true;
    _zoom = fitZoom;
    _pan = Offset.zero;
    notifyListeners();
  }

  void actualSize() {
    if (!_hasImage) return;
    _fitted = false;
    _zoom = 1;
    _pan = Offset.zero;
    notifyListeners();
  }

  void zoomBy(double factor, {Offset? focalPoint}) {
    if (!_hasImage || _viewport.isEmpty) return;
    if (!factor.isFinite || factor <= 0) return;
    _zoomTo(_zoom * factor, focalPoint: focalPoint);
  }

  void setZoom(double value, {Offset? focalPoint}) {
    if (!_hasImage || _viewport.isEmpty || !value.isFinite) return;
    _zoomTo(value, focalPoint: focalPoint);
  }

  void _zoomTo(double requested, {Offset? focalPoint}) {
    final next = requested.clamp(minZoom, maxZoom).toDouble();
    if ((next - _zoom).abs() < 0.000001 && !_fitted) return;
    final viewportCentre = _viewport.center(Offset.zero);
    final anchor = (focalPoint ?? viewportCentre) - viewportCentre;
    final imagePoint = (anchor - _pan) / _zoom;
    _zoom = next;
    _fitted = false;
    _pan = anchor - imagePoint * next;
    _clampPan();
    notifyListeners();
  }

  void panBy(Offset delta) {
    if (!_hasImage) return;
    final next = _pan + delta;
    if (next == _pan) return;
    _pan = next;
    _fitted = false;
    _clampPan();
    notifyListeners();
  }

  void _clampPan() {
    if (_viewport.isEmpty) return;
    final scaled = scaledSize;
    final guard = math.min(edgeGuard, math.min(_viewport.width, _viewport.height) / 2);
    final maxX = math.max(0.0, scaled.width / 2 + _viewport.width / 2 - guard);
    final maxY = math.max(0.0, scaled.height / 2 + _viewport.height / 2 - guard);
    _pan = Offset(
      _pan.dx.clamp(-maxX, maxX).toDouble(),
      _pan.dy.clamp(-maxY, maxY).toDouble(),
    );
  }
}
