import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter/foundation.dart';

/// A temporary viewport memory, stored per image while the browsing group is
/// alive. Zoom is expressed in physical pixels per source pixel so returning
/// after moving the window between monitors keeps the same physical zoom.
class StoredView {
  const StoredView({
    required this.fitted,
    required this.zoomPhysical,
    required this.centerU,
    required this.centerV,
  });

  final bool fitted;
  final double zoomPhysical;
  final double centerU;
  final double centerV;
}

/// Viewer viewport controller.
///
/// [zoom] is the number of physical display pixels per source image pixel:
/// `zoom == 1` always means true 100%, independent of the system DPR. The
/// painter converts to logical units with `zoom / devicePixelRatio`, snapping
/// the destination origin to the device pixel grid. Pan is stored as the
/// normalized source point under the viewport centre, which survives DPR and
/// viewport changes without moving a different part of the picture to centre.
class ViewerCanvasController extends ChangeNotifier {
  ViewerCanvasController();

  static const double minZoom = 0.02;
  static const double maxZoom = 32.0;
  static const double zoomStep = 1.25;
  static const int sliderResolution = 1024;
  static const double snapLog2Window = 0.045;
  static final double logMin = math.log(minZoom) / math.ln2;
  static final double logMax = math.log(maxZoom) / math.ln2;

  Size _viewport = Size.zero;
  Size _sourceSize = Size.zero;
  int _quarterTurns = 0;
  double _dpr = 1.0;
  double _zoomPhysical = 1.0;
  double _centerU = 0.5;
  double _centerV = 0.5;
  bool _fitted = true;
  bool _hasImage = false;

  Size get viewport => _viewport;
  Size get sourceSize => _sourceSize;
  int get quarterTurns => _quarterTurns;
  bool get rotatedQuarterTurn => _quarterTurns.isOdd;
  bool get hasImage => _hasImage;
  double get devicePixelRatio => _dpr;
  double get zoom => _zoomPhysical;
  double get logicalScale => _zoomPhysical / _dpr;
  bool get fitted => _fitted;
  bool get isActual => !_fitted && (_zoomPhysical - 1).abs() < 0.0001;
  Offset get centerNormalized => Offset(_centerU, _centerV);

  /// Displayed extents in source pixel units after temporary right-angle
  /// rotation. The source image itself is never rewritten by this rotation.
  Size get imageSize => rotatedQuarterTurn
      ? Size(_sourceSize.height, _sourceSize.width)
      : _sourceSize;

  Size get scaledSize {
    final scale = logicalScale;
    final size = imageSize;
    return Size(size.width * scale, size.height * scale);
  }

  double get _fitZoomPhysical {
    if (!_hasImage || _viewport.isEmpty || imageSize.isEmpty) return 1.0;
    final byWidth = _viewport.width * _dpr / imageSize.width;
    final byHeight = _viewport.height * _dpr / imageSize.height;
    // A panorama may need less than the manual slider minimum to fit.
    return math.min(1.0, math.min(byWidth, byHeight));
  }

  /// Fit zoom as a fraction of physical pixels (100% = one device pixel per
  /// source pixel). Small images are never enlarged by fitting.
  double get fitZoom => _fitZoomPhysical;

  /// Destination rectangle in logical viewport pixels, with its origin snapped
  /// to a whole physical device pixel. At [zoom] 1 its physical width/height
  /// equal the source dimensions exactly.
  Rect get imageRect {
    if (!_hasImage || _viewport.isEmpty) return Rect.zero;
    final display = scaledSize;
    final centre = _viewport.center(Offset.zero);
    final leftLogical = centre.dx - _centerU * display.width;
    final topLogical = centre.dy - _centerV * display.height;
    final leftPhysical = (leftLogical * _dpr).roundToDouble();
    final topPhysical = (topLogical * _dpr).roundToDouble();
    final widthPhysical = imageSize.width * _zoomPhysical;
    final heightPhysical = imageSize.height * _zoomPhysical;
    return Rect.fromLTWH(
      leftPhysical / _dpr,
      topPhysical / _dpr,
      widthPhysical / _dpr,
      heightPhysical / _dpr,
    );
  }

  /// Whether left-button drag can move the picture at the current zoom.
  bool get canPan {
    if (!_hasImage || _viewport.isEmpty) return false;
    final display = scaledSize;
    return display.width > _viewport.width + 0.5 ||
        display.height > _viewport.height + 0.5;
  }

  Offset viewportToImage(Offset point) {
    final rect = imageRect;
    final scale = logicalScale;
    return Offset(
      (point.dx - rect.left) / scale,
      (point.dy - rect.top) / scale,
    );
  }

  Offset imageToViewport(Offset point) {
    final rect = imageRect;
    final scale = logicalScale;
    return Offset(rect.left + point.dx * scale, rect.top + point.dy * scale);
  }

  /// Sets the active image and its view-only rotation. A restored view keeps
  /// manual zoom and centre; otherwise the picture starts fitted and centred.
  void setContent(
    Size sourceSize, {
    int quarterTurns = 0,
    StoredView? restore,
    bool fit = true,
  }) {
    if (sourceSize.isEmpty) return;
    _sourceSize = sourceSize;
    _quarterTurns = ((quarterTurns % 4) + 4) % 4;
    _hasImage = true;
    if (restore != null) {
      _fitted = restore.fitted;
      if (restore.fitted) {
        _zoomPhysical = _fitZoomPhysical;
        _centerU = 0.5;
        _centerV = 0.5;
      } else {
        _zoomPhysical = restore.zoomPhysical.clamp(minZoom, maxZoom).toDouble();
        _centerU = restore.centerU.clamp(0.0, 1.0).toDouble();
        _centerV = restore.centerV.clamp(0.0, 1.0).toDouble();
        _clampCenter();
      }
    } else {
      _fitted = true;
      _zoomPhysical = _fitZoomPhysical;
      _centerU = 0.5;
      _centerV = 0.5;
    }
    notifyListeners();
  }

  StoredView exportMemory() => StoredView(
    fitted: _fitted,
    zoomPhysical: _zoomPhysical,
    centerU: _centerU,
    centerV: _centerV,
  );

  void setViewport(Size size) {
    if (size.isEmpty || size == _viewport) return;
    _viewport = size;
    if (_fitted) {
      _zoomPhysical = _fitZoomPhysical;
      _centerU = 0.5;
      _centerV = 0.5;
    } else {
      _clampCenter();
    }
    notifyListeners();
  }

  void setDevicePixelRatio(double value) {
    if (!value.isFinite || value <= 0 || (value - _dpr).abs() < 0.000001) {
      return;
    }
    _dpr = value;
    if (_fitted) {
      _zoomPhysical = _fitZoomPhysical;
      _centerU = 0.5;
      _centerV = 0.5;
    } else {
      // Physical zoom stays identical; displayed logical size changes with
      // DPR and the normalized source centre is preserved/clamped.
      _clampCenter();
    }
    notifyListeners();
  }

  void fit() {
    if (!_hasImage) return;
    _fitted = true;
    _zoomPhysical = _fitZoomPhysical;
    _centerU = 0.5;
    _centerV = 0.5;
    notifyListeners();
  }

  void actualSize() {
    if (!_hasImage) return;
    _fitted = false;
    _zoomPhysical = 1;
    _centerU = 0.5;
    _centerV = 0.5;
    notifyListeners();
  }

  void toggleActualAt(Offset? focalPoint) {
    if (!_hasImage) return;
    if (_fitted) {
      _zoomTo(1.0, focalPoint: focalPoint);
    } else {
      fit();
    }
  }

  void zoomBy(double factor, {Offset? focalPoint}) {
    if (!_hasImage || _viewport.isEmpty) return;
    if (!factor.isFinite || factor <= 0) return;
    _zoomTo(_zoomPhysical * factor, focalPoint: focalPoint);
  }

  void setZoomPhysical(double value, {Offset? focalPoint}) {
    if (!_hasImage || _viewport.isEmpty || !value.isFinite) return;
    _zoomTo(value, focalPoint: focalPoint);
  }

  /// Adjusts by a slider delta measured in log2(zoom). The UI decides when the
  /// slight 100% snap applies (pointer dragging, not keyboard stepping).
  void zoomByLog2(double delta) {
    if (!_hasImage || _viewport.isEmpty || !delta.isFinite || delta == 0) return;
    _zoomTo(_zoomPhysical * math.pow(2, delta).toDouble());
  }

  void _zoomTo(double requested, {Offset? focalPoint}) {
    if (!_hasImage || _viewport.isEmpty) return;
    final next = requested.clamp(minZoom, maxZoom).toDouble();
    if ((next - _zoomPhysical).abs() < 0.0000001 && !_fitted) return;
    final centre = _viewport.center(Offset.zero);
    final anchor = (focalPoint ?? centre) - centre;
    final displayed = scaledSize;
    final sourceAtAnchorU =
        _centerU + (displayed.width <= 0 ? 0 : anchor.dx / displayed.width);
    final sourceAtAnchorV =
        _centerV + (displayed.height <= 0 ? 0 : anchor.dy / displayed.height);
    _zoomPhysical = next;
    _fitted = false;
    final newDisplayed = scaledSize;
    _centerU =
        sourceAtAnchorU -
        (newDisplayed.width <= 0 ? 0 : anchor.dx / newDisplayed.width);
    _centerV =
        sourceAtAnchorV -
        (newDisplayed.height <= 0 ? 0 : anchor.dy / newDisplayed.height);
    _clampCenter();
    notifyListeners();
  }

  void panBy(Offset delta) {
    if (!_hasImage || _viewport.isEmpty || delta == Offset.zero) return;
    if (!canPan) return;
    final displayed = scaledSize;
    if (displayed.width <= 0 || displayed.height <= 0) return;
    final nextU = _centerU - delta.dx / displayed.width;
    final nextV = _centerV - delta.dy / displayed.height;
    final before = Offset(_centerU, _centerV);
    _centerU = nextU;
    _centerV = nextV;
    _fitted = false;
    _clampCenter();
    if (before != Offset(_centerU, _centerV)) notifyListeners();
  }

  void _clampCenter() {
    if (!_hasImage || _viewport.isEmpty) return;
    final displayed = scaledSize;
    double clampAxis(double center, double displayWidth, double viewportWidth) {
      if (displayWidth <= viewportWidth + 0.5) return 0.5;
      final half = 0.5 * viewportWidth / displayWidth;
      return center.clamp(half, 1.0 - half).toDouble();
    }

    _centerU = clampAxis(_centerU, displayed.width, _viewport.width);
    _centerV = clampAxis(_centerV, displayed.height, _viewport.height);
  }

  static double zoomFromSliderValue(double value, {bool snap = true}) {
    final raw = logMin + (logMax - logMin) * (value / sliderResolution);
    final log = snap && raw.abs() <= snapLog2Window ? 0.0 : raw;
    return math.pow(2, log).toDouble().clamp(minZoom, maxZoom);
  }

  static double sliderValueForZoom(double zoom) {
    final log = math.log(zoom.clamp(minZoom, maxZoom)) / math.ln2;
    return ((log - logMin) / (logMax - logMin) * sliderResolution).clamp(
      0.0,
      sliderResolution.toDouble(),
    );
  }
}
