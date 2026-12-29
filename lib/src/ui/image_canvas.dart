import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:lumaleaf_design/lumaleaf_design.dart';

import '../engine/browser_engine.dart';
import '../persistence.dart';
import '../state/canvas_controller.dart';
import '../state/crop_geometry.dart';
import 'viewer_theme.dart';

enum EdgeSide { previous, next }

/// The single image stage. It owns pointer intent (edge click vs pan vs crop vs
/// double click) using raw desktop pointer events so no gesture recognizer can
/// delay or steal edge navigation. Visual arrows are non-interactive overlays:
/// the whole edge strip is interpreted by this same pointer handler.
class ImageCanvas extends StatefulWidget {
  const ImageCanvas({
    super.key,
    required this.canvas,
    required this.c,
    required this.image,
    required this.dark,
    required this.transparentImage,
    required this.backdrop,
    required this.spaceHeld,
    this.loadRegion,
    this.cancelRegion,
    this.cropActive = false,
    this.cropRect,
    this.onCropChanged,
    this.canPrevious = false,
    this.canNext = false,
    this.showPreviousArrow = false,
    this.showNextArrow = false,
    this.enableEdgeNavigation = false,
    this.onEdgeHover,
    this.onPrevious,
    this.onNext,
    this.onPanStarted,
    this.onDoubleClick,
    this.onFocusRequested,
  });

  final ViewerCanvasController canvas;
  final InkColors c;
  final ui.Image? image;
  final bool dark;
  final bool transparentImage;
  final TransparentBackdrop backdrop;
  final Future<ui.Image?> Function(BrowseRegion)? loadRegion;
  final VoidCallback? cancelRegion;
  final bool spaceHeld;
  final bool cropActive;
  final Rect? cropRect;
  final ValueChanged<Rect>? onCropChanged;
  final bool canPrevious;
  final bool canNext;
  final bool showPreviousArrow;
  final bool showNextArrow;
  final bool enableEdgeNavigation;
  final ValueChanged<EdgeSide?>? onEdgeHover;
  final VoidCallback? onPrevious;
  final VoidCallback? onNext;
  final VoidCallback? onPanStarted;
  final ValueChanged<Offset>? onDoubleClick;
  final VoidCallback? onFocusRequested;

  @override
  State<ImageCanvas> createState() => _ImageCanvasState();
}

class _ImageCanvasState extends State<ImageCanvas> {
  Timer? _detailTimer;
  int _generation = 0;
  ui.Image? _detail;
  BrowseRegion? _region;

  void _scheduleDetail() {
    widget.cancelRegion?.call();
    final ticket = ++_generation;
    _detailTimer?.cancel();
    final load = widget.loadRegion;
    if (load == null) return;
    _detailTimer = Timer(const Duration(milliseconds: 65), () async {
      final base = widget.image;
      if (base == null || !mounted) return;
      final next = visibleRegion(
        widget.canvas,
        math.max(base.width, base.height),
      );
      if (next == _region) return;
      final decoded = next == null ? null : await load(next);
      if (!mounted || ticket != _generation) {
        decoded?.dispose();
        return;
      }
      if (next != null && decoded == null) return;
      setState(() {
        _detail?.dispose();
        _detail = decoded;
        _region = next;
      });
    });
  }

  Size _logicalSize = Size.zero;
  double _lastDpr = 0;

  int? _activePointer;
  Offset? _downPosition;
  Offset? _lastPosition;
  bool _moved = false;
  bool _panning = false;
  bool _panCandidate = false;
  EdgeSide? _downEdge;
  DateTime? _lastClickTime;
  Offset? _lastClickPosition;

  bool _cropDragging = false;
  CropHandle? _cropHandle;
  Rect? _cropStart;
  Offset? _cropDown;
  Offset? _hoverPosition;

  @override
  void initState() {
    super.initState();
    _scheduleDetail();
    widget.canvas.addListener(_onCanvasChanged);
  }

  @override
  void didUpdateWidget(covariant ImageCanvas oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.image != widget.image ||
        (oldWidget.loadRegion == null) != (widget.loadRegion == null)) {
      oldWidget.cancelRegion?.call();
      _detail?.dispose();
      _detail = null;
      _region = null;
      _scheduleDetail();
    }
    if (oldWidget.canvas != widget.canvas) {
      oldWidget.canvas.removeListener(_onCanvasChanged);
      widget.canvas.addListener(_onCanvasChanged);
    }
  }

  @override
  void dispose() {
    widget.canvas.removeListener(_onCanvasChanged);
    widget.cancelRegion?.call();
    _detailTimer?.cancel();
    _detail?.dispose();
    super.dispose();
  }

  void _onCanvasChanged() {
    _scheduleDetail();
    if (mounted) setState(() {});
  }

  double _edgeWidth() {
    final width = widget.canvas.viewport.width > 0
        ? widget.canvas.viewport.width
        : _logicalSize.width;
    return (width * 0.07).clamp(54.5, 100.0).toDouble();
  }

  EdgeSide? _edgeAt(Offset local) {
    if (!widget.enableEdgeNavigation || widget.cropActive) return null;
    final width = _logicalSize.width;
    final zone = _edgeWidth();
    if (local.dx < 0 || local.dx > width) return null;
    if (widget.canPrevious && local.dx <= zone) return EdgeSide.previous;
    if (widget.canNext && local.dx >= width - zone) return EdgeSide.next;
    return null;
  }

  void _notifyHover(EdgeSide? side) {
    widget.onEdgeHover?.call(side);
  }

  void _activateEdge(EdgeSide side) {
    if (!widget.enableEdgeNavigation) return;
    if (side == EdgeSide.previous) {
      if (widget.canPrevious) widget.onPrevious?.call();
    } else {
      if (widget.canNext) widget.onNext?.call();
    }
  }

  void _onHover(PointerHoverEvent event) {
    _hoverPosition = event.localPosition;
    if (widget.cropActive) setState(() {});
    _notifyHover(_edgeAt(event.localPosition));
  }

  void _onExit(PointerExitEvent event) {
    _notifyHover(null);
  }

  void _onDown(PointerDownEvent event) {
    final buttons = event.buttons;
    if (buttons & kBackMouseButton != 0) {
      if (widget.enableEdgeNavigation && widget.canPrevious) {
        widget.onPrevious?.call();
      }
      return;
    }
    if (buttons & kForwardMouseButton != 0) {
      if (widget.enableEdgeNavigation && widget.canNext) {
        widget.onNext?.call();
      }
      return;
    }
    final primary = buttons & kPrimaryMouseButton != 0;
    final middle = buttons & kMiddleMouseButton != 0;
    if (!primary && !middle) return;
    widget.onFocusRequested?.call();
    if (widget.cropActive) {
      if (!primary) return;
      _beginCrop(event.pointer, event.localPosition);
      return;
    }
    if (middle) {
      if (!widget.canvas.canPan) return;
      _activePointer = event.pointer;
      _downPosition = event.localPosition;
      _lastPosition = event.localPosition;
      _moved = true;
      _panning = true;
      _panCandidate = true;
      _downEdge = null;
      widget.onPanStarted?.call();
      setState(() {});
      return;
    }
    _activePointer = event.pointer;
    _downPosition = event.localPosition;
    _lastPosition = event.localPosition;
    _moved = false;
    _panning = false;
    _panCandidate = true;
    _downEdge = _edgeAt(event.localPosition);
    if (widget.spaceHeld && widget.canvas.canPan) {
      _moved = true;
      _panning = true;
      _downEdge = null;
      widget.onPanStarted?.call();
      setState(() {});
    }
  }

  void _onMove(PointerMoveEvent event) {
    if (event.pointer != _activePointer) return;
    if (widget.cropActive) {
      if (_cropDragging) _updateCrop(event.localPosition);
      return;
    }
    final last = _lastPosition;
    final down = _downPosition;
    if (last == null || down == null) return;
    if (!_moved) {
      if ((event.localPosition - down).distance < 5.0) return;
      _moved = true;
      _downEdge = null;
      if (_panCandidate && widget.canvas.canPan) {
        _panning = true;
        widget.onPanStarted?.call();
      }
      setState(() {});
    }
    if (_panning) {
      widget.canvas.panBy(event.localPosition - last);
      _lastPosition = event.localPosition;
    }
  }

  void _onUp(PointerUpEvent event) {
    if (event.pointer != _activePointer) return;
    if (widget.cropActive) {
      _cropDragging = false;
      _cropHandle = null;
      _cropStart = null;
      _cropDown = null;
      _activePointer = null;
      setState(() {});
      return;
    }
    final edge = _downEdge;
    final moved = _moved;
    final local = event.localPosition;
    _activePointer = null;
    _downPosition = null;
    _lastPosition = null;
    _downEdge = null;
    _panCandidate = false;
    final wasPanning = _panning;
    _panning = false;
    _moved = false;
    if (mounted) setState(() {});
    if (wasPanning) return;
    if (!moved) {
      if (edge != null) {
        _lastClickTime = null;
        _activateEdge(edge);
        _notifyHover(_edgeAt(local));
        return;
      }
      final now = DateTime.now();
      final lastTime = _lastClickTime;
      final lastPos = _lastClickPosition;
      if (lastTime != null &&
          lastPos != null &&
          now.difference(lastTime) <= const Duration(milliseconds: 360) &&
          (local - lastPos).distance <= 6) {
        _lastClickTime = null;
        _lastClickPosition = null;
        widget.onDoubleClick?.call(local);
      } else {
        _lastClickTime = now;
        _lastClickPosition = local;
      }
    }
  }

  void _onCancel(PointerCancelEvent event) {
    if (event.pointer != _activePointer) return;
    _clearPointer();
  }

  void _clearPointer() {
    _activePointer = null;
    _downPosition = null;
    _lastPosition = null;
    _moved = false;
    _panning = false;
    _panCandidate = false;
    _downEdge = null;
    _cropDragging = false;
    _cropHandle = null;
    _cropStart = null;
    _cropDown = null;
  }

  void _onSignal(PointerSignalEvent event) {
    if (event is! PointerScrollEvent) return;
    final delta = event.scrollDelta;
    if (delta.dy != 0) {
      widget.onPanStarted?.call();
      final factor = math.pow(1.0015, -delta.dy).toDouble();
      widget.canvas.zoomBy(factor, focalPoint: event.localPosition);
    } else if (delta.dx != 0 && !widget.cropActive) {
      widget.onPanStarted?.call();
      widget.canvas.panBy(Offset(-delta.dx, 0));
    }
  }

  Rect? _cropViewport() {
    final crop = widget.cropRect;
    if (crop == null || widget.canvas.viewport.isEmpty) return null;
    return cropViewportRect(
      crop,
      widget.canvas.imageRect,
      widget.canvas.imageSize,
    );
  }

  void _beginCrop(int pointer, Offset local) {
    final viewport = _cropViewport();
    final crop = widget.cropRect;
    if (viewport == null || crop == null) return;
    final handle = hitTestCrop(viewport, local, tolerance: 11);
    if (handle == CropHandle.none) return;
    _activePointer = pointer;
    _cropDragging = true;
    _cropHandle = handle;
    _cropStart = crop;
    _cropDown = local;
    setState(() {});
  }

  void _updateCrop(Offset local) {
    final handle = _cropHandle;
    final start = _cropStart;
    final down = _cropDown;
    final imageRect = widget.canvas.imageRect;
    if (handle == null || start == null || down == null) {
      return;
    }
    if (imageRect.width <= 0 || imageRect.height <= 0) return;
    final delta = local - down;
    final deltaPixels = Offset(
      delta.dx * widget.canvas.imageSize.width / imageRect.width,
      delta.dy * widget.canvas.imageSize.height / imageRect.height,
    );
    final width = widget.canvas.sourceSize.width.round();
    final height = widget.canvas.sourceSize.height.round();
    final next = handle == CropHandle.move
        ? moveCropRect(start, deltaPixels, width, height)
        : resizeCropRect(start, handle, deltaPixels, width, height);
    widget.onCropChanged?.call(next);
  }

  MouseCursor _cursor() {
    if (widget.cropActive) {
      final viewport = _cropViewport();
      if (_cropDragging && _cropHandle != null) {
        return cropHandleCursor(_cropHandle!);
      }
      final hover = _hoverPosition;
      if (viewport != null && hover != null) {
        final handle = hitTestCrop(viewport, hover, tolerance: 9);
        if (handle != CropHandle.none) return cropHandleCursor(handle);
      }
      return SystemMouseCursors.basic;
    }
    if (_panning) return SystemMouseCursors.grabbing;
    if (widget.spaceHeld || widget.canvas.canPan) {
      return SystemMouseCursors.grab;
    }
    return SystemMouseCursors.basic;
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final size = constraints.biggest;
        final dpr = MediaQuery.devicePixelRatioOf(context);
        final needsMetricsSync = _logicalSize != size || _lastDpr != dpr;
        _logicalSize = size;
        _lastDpr = dpr;
        if (needsMetricsSync) {
          // Layout geometry cannot call ChangeNotifier.notifyListeners during
          // build; sync the controller's logical viewport and DPR right after
          // this frame. Until then the painter draws only the neutral backdrop.
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (!mounted) return;
            widget.canvas.setDevicePixelRatio(dpr);
            widget.canvas.setViewport(size);
          });
        }
        final zone = _edgeWidth();
        return Stack(
          fit: StackFit.expand,
          clipBehavior: Clip.hardEdge,
          children: [
            Positioned.fill(
              child: MouseRegion(
                cursor: _cursor(),
                onExit: _onExit,
                child: Listener(
                  behavior: HitTestBehavior.opaque,
                  onPointerHover: _onHover,
                  onPointerDown: _onDown,
                  onPointerMove: _onMove,
                  onPointerUp: _onUp,
                  onPointerCancel: _onCancel,
                  onPointerSignal: _onSignal,
                  child: ClipRect(
                    child: CustomPaint(
                      painter: _ViewerPainter(
                        canvas: widget.canvas,
                        c: widget.c,
                        image: widget.image,
                        region: _region,
                        detail: _detail,
                        dark: widget.dark,
                        transparentImage: widget.transparentImage,
                        backdrop: widget.backdrop,
                        cropActive: widget.cropActive,
                        cropRect: widget.cropRect,
                      ),
                      child: const SizedBox.expand(),
                    ),
                  ),
                ),
              ),
            ),
            if (widget.canPrevious)
              Positioned(
                left: 0,
                top: 0,
                bottom: 0,
                width: zone,
                child: IgnorePointer(
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: Padding(
                      padding: const EdgeInsets.only(left: 12),
                      child: _EdgeArrow(
                        visible: widget.showPreviousArrow,
                        icon: Icons.chevron_left_rounded,
                      ),
                    ),
                  ),
                ),
              ),
            if (widget.canNext)
              Positioned(
                right: 0,
                top: 0,
                bottom: 0,
                width: zone,
                child: IgnorePointer(
                  child: Align(
                    alignment: Alignment.centerRight,
                    child: Padding(
                      padding: const EdgeInsets.only(right: 12),
                      child: _EdgeArrow(
                        visible: widget.showNextArrow,
                        icon: Icons.chevron_right_rounded,
                      ),
                    ),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}

class _EdgeArrow extends StatelessWidget {
  const _EdgeArrow({required this.visible, required this.icon});

  final bool visible;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return AnimatedOpacity(
      opacity: visible ? 1 : 0,
      duration: const Duration(milliseconds: 120),
      curve: Curves.easeOut,
      child: Container(
        width: 34,
        height: 48,
        decoration: BoxDecoration(
          color: const Color(0xCC17191D),
          borderRadius: BorderRadius.circular(8),
          boxShadow: const <BoxShadow>[
            BoxShadow(
              color: Color(0x26000000),
              blurRadius: 7,
              offset: Offset(0, 2),
            ),
          ],
        ),
        alignment: Alignment.center,
        child: Icon(icon, color: const Color(0xFFF7F7F8), size: 27),
      ),
    );
  }
}

/// Undo the display rotation before selecting pixels on the SDK grid.
BrowseRegion? visibleRegion(ViewerCanvasController canvas, int previewEdge) {
  final size = canvas.sourceSize;
  final visible = canvas.imageRect.intersect(Offset.zero & canvas.viewport);
  if (visible.isEmpty || size.isEmpty) return null;
  Offset unrotate(Offset point) {
    final p = canvas.viewportToImage(point);
    return switch (canvas.quarterTurns) {
      1 => Offset(p.dy, size.height - p.dx),
      2 => Offset(size.width - p.dx, size.height - p.dy),
      3 => Offset(size.width - p.dy, p.dx),
      _ => p,
    };
  }

  final box = Rect.fromPoints(
    unrotate(visible.topLeft),
    unrotate(visible.bottomRight),
  );
  // Bound the output even on ultra-wide displays. Above 100% the painter
  // enlarges native pixels without asking the decoder for duplicate samples.
  const den = 65536;
  final scale = math.min(1.0, math.min(canvas.zoom, 4094 / box.longestSide));
  final num = math.max(1, (scale * den).floor());
  final factor = num / den;
  if (size.longestSide * factor <= previewEdge) return null;
  final x = math.max(0, (box.left * factor).floor());
  final y = math.max(0, (box.top * factor).floor());
  final endX = math.min(
    (size.width * factor).round(),
    (box.right * factor).ceil(),
  );
  final endY = math.min(
    (size.height * factor).round(),
    (box.bottom * factor).ceil(),
  );
  if (endX <= x || endY <= y) return null;
  return (x: x, y: y, width: endX - x, height: endY - y, num: num, den: den);
}

class _ViewerPainter extends CustomPainter {
  final BrowseRegion? region;
  final ui.Image? detail;
  _ViewerPainter({
    required this.region,
    required this.detail,
    required this.canvas,
    required this.c,
    required this.image,
    required this.dark,
    required this.transparentImage,
    required this.backdrop,
    required this.cropActive,
    required this.cropRect,
  });

  final ViewerCanvasController canvas;
  final InkColors c;
  final ui.Image? image;
  final bool dark;
  final bool transparentImage;
  final TransparentBackdrop backdrop;
  final bool cropActive;
  final Rect? cropRect;

  @override
  void paint(Canvas canvasPainter, Size size) {
    final paint = Paint()..color = viewerCanvasBackdrop(c);
    canvasPainter.drawRect(Offset.zero & size, paint);
    final image = this.image;
    if (image == null || !canvas.hasImage || canvas.viewport.isEmpty) return;
    final rect = canvas.imageRect;
    final visible = rect.intersect(Offset.zero & size);
    if (visible.isEmpty) return;

    if (transparentImage) {
      canvasPainter.save();
      canvasPainter.clipRect(rect);
      if (backdrop == TransparentBackdrop.checker) {
        _paintChecker(canvasPainter, rect, visible);
      } else {
        canvasPainter.drawRect(
          rect,
          Paint()
            ..color = backdrop == TransparentBackdrop.white
                ? const Color(0xFFFFFFFF)
                : const Color(0xFF000000),
        );
      }
      canvasPainter.restore();
    }

    final sourceSize = canvas.sourceSize;
    final turns = canvas.quarterTurns % 4;
    final scale = canvas.logicalScale;
    final dstWidth = sourceSize.width * scale;
    final dstHeight = sourceSize.height * scale;
    canvasPainter.save();
    canvasPainter.translate(rect.center.dx, rect.center.dy);
    if (turns != 0) canvasPainter.rotate(turns * math.pi / 2);
    final destination = Rect.fromCenter(
      center: Offset.zero,
      width: dstWidth,
      height: dstHeight,
    );
    final source = Rect.fromLTWH(
      0,
      0,
      image.width.toDouble(),
      image.height.toDouble(),
    );
    final imagePaint = Paint()
      ..isAntiAlias = false
      ..filterQuality = canvas.zoom >= 0.999999
          ? FilterQuality.none
          : FilterQuality.medium;
    final tile = detail;
    final area = region;
    if (tile == null || area == null) {
      canvasPainter.drawImageRect(image, source, destination, imagePaint);
    } else {
      final step = scale * area.den / area.num;
      final target = Rect.fromLTWH(
        destination.left + area.x * step,
        destination.top + area.y * step,
        area.width * step,
        area.height * step,
      );
      // Exclude the old pixels underneath transparent detail.
      canvasPainter.save();
      canvasPainter.clipRect(
        target,
        clipOp: ui.ClipOp.difference,
        doAntiAlias: false,
      );
      canvasPainter.drawImageRect(image, source, destination, imagePaint);
      canvasPainter.restore();
      canvasPainter.clipRect(destination, doAntiAlias: false);
      canvasPainter.drawImageRect(
        tile,
        Rect.fromLTWH(0, 0, tile.width.toDouble(), tile.height.toDouble()),
        target,
        imagePaint,
      );
    }
    canvasPainter.restore();

    if (cropActive && cropRect != null) {
      _paintCrop(canvasPainter, rect);
    }
  }

  void _paintChecker(Canvas canvasPainter, Rect rect, Rect visible) {
    const cell = 8.0;
    final low = Paint()..color = viewerCheckerLow(c);
    final high = Paint()..color = viewerCheckerHigh(c);
    canvasPainter.drawRect(visible, low);
    final firstCol = ((visible.left - rect.left) / cell).floor() - 1;
    final lastCol = ((visible.right - rect.left) / cell).ceil();
    final firstRow = ((visible.top - rect.top) / cell).floor() - 1;
    final lastRow = ((visible.bottom - rect.top) / cell).ceil();
    for (var row = firstRow; row <= lastRow; row++) {
      for (var col = firstCol; col <= lastCol; col++) {
        if (((row + col) & 1) == 0) continue;
        final tile = Rect.fromLTWH(
          rect.left + col * cell,
          rect.top + row * cell,
          cell,
          cell,
        );
        if (tile.overlaps(visible)) canvasPainter.drawRect(tile, high);
      }
    }
  }

  void _paintCrop(Canvas canvasPainter, Rect imageRect) {
    final crop = cropRect;
    if (crop == null) return;
    final viewport = cropViewportRect(crop, imageRect, canvas.imageSize);
    final shade = Path()
      ..fillType = PathFillType.evenOdd
      ..addRect(imageRect)
      ..addRect(viewport);
    canvasPainter.drawPath(shade, Paint()..color = const Color(0x99000000));
    final accent = const Color(0xFF40DCB0);
    final line = Paint()
      ..color = accent
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6;
    canvasPainter.drawRect(viewport, line);
    // Rule-of-thirds guides stay very quiet so pixel inspection is not noisy.
    final guide = Paint()
      ..color = const Color(0x59FFFFFF)
      ..strokeWidth = 1;
    for (var i = 1; i < 3; i++) {
      final x = viewport.left + viewport.width * i / 3;
      final y = viewport.top + viewport.height * i / 3;
      canvasPainter.drawLine(
        Offset(x, viewport.top),
        Offset(x, viewport.bottom),
        guide,
      );
      canvasPainter.drawLine(
        Offset(viewport.left, y),
        Offset(viewport.right, y),
        guide,
      );
    }
    final handleFill = Paint()..color = const Color(0xFFFFFFFF);
    final handleStroke = Paint()
      ..color = const Color(0xFF202125)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2;
    final points = <Offset>[
      viewport.topLeft,
      viewport.topCenter,
      viewport.topRight,
      viewport.centerRight,
      viewport.bottomRight,
      viewport.bottomCenter,
      viewport.bottomLeft,
      viewport.centerLeft,
    ];
    for (final point in points) {
      final handle = Rect.fromCenter(center: point, width: 8, height: 8);
      canvasPainter.drawRect(handle, handleFill);
      canvasPainter.drawRect(handle, handleStroke);
    }
  }

  @override
  bool shouldRepaint(covariant _ViewerPainter oldDelegate) => true;
}
