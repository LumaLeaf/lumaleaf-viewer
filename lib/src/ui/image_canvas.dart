import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lumaleaf_design/lumaleaf_design.dart';

import '../state/canvas_controller.dart';
import '../state/crop_geometry.dart';
import '../state/viewer_tab.dart';

class _CropDrag {
  _CropDrag({
    required this.handle,
    required this.startRect,
    required this.startPointer,
    required this.pointer,
  });

  final CropHandle handle;
  final Rect startRect;
  final Offset startPointer;
  final int pointer;
}

class ImageCanvas extends StatefulWidget {
  const ImageCanvas({
    super.key,
    required this.tab,
    required this.canvas,
    required this.c,
    required this.dark,
    this.cropActive = false,
    this.cropRect,
    this.onCropChanged,
    this.panOverride = false,
    this.onRequestFocus,
    this.focusMode = false,
  });

  final ViewerTab tab;
  final ViewerCanvasController canvas;
  final InkColors c;
  final bool dark;
  final bool cropActive;
  final Rect? cropRect;
  final ValueChanged<Rect>? onCropChanged;
  final bool panOverride;
  final VoidCallback? onRequestFocus;
  final bool focusMode;

  @override
  State<ImageCanvas> createState() => _ImageCanvasState();
}

class _ImageCanvasState extends State<ImageCanvas> {
  bool _panning = false;
  Offset _lastPointer = Offset.zero;
  int? _panPointer;
  _CropDrag? _cropDrag;
  CropHandle _hoverHandle = CropHandle.none;
  Size _viewport = Size.zero;
  bool _syncScheduled = false;
  Offset _doubleTapPoint = Offset.zero;

  @override
  void initState() {
    super.initState();
    _scheduleSync();
  }

  @override
  void didUpdateWidget(covariant ImageCanvas oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.tab != widget.tab) {
      _panning = false;
      _panPointer = null;
      _cropDrag = null;
      _hoverHandle = CropHandle.none;
      _lastPointer = Offset.zero;
    }
    _scheduleSync();
  }

  void _scheduleSync() {
    if (_syncScheduled) return;
    _syncScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _syncScheduled = false;
      if (!mounted) return;
      final canvas = widget.canvas;
      if (!_viewport.isEmpty) canvas.setViewport(_viewport);
      if (widget.tab.displayedImage != null) {
        canvas.attachImage(widget.tab.displayPixelSize);
      }
    });
  }

  MouseCursor get _cursor {
    if (widget.cropActive && widget.cropRect != null) {
      final active = _cropDrag?.handle ?? _hoverHandle;
      if (active != CropHandle.none) return cropHandleCursor(active);
      return SystemMouseCursors.precise;
    }
    if (_panning) return SystemMouseCursors.grabbing;
    if (widget.panOverride) return SystemMouseCursors.grab;
    return SystemMouseCursors.basic;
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

  void _onPointerDown(PointerDownEvent event) {
    widget.onRequestFocus?.call();
    if (widget.cropActive) {
      final crop = widget.cropRect;
      final cropViewport = _cropViewport();
      if (crop == null || cropViewport == null) return;
      final handle = hitTestCrop(cropViewport, event.localPosition);
      if (handle == CropHandle.none) return;
      setState(() {
        _hoverHandle = handle;
        _cropDrag = _CropDrag(
          handle: handle,
          startRect: crop,
          startPointer: event.localPosition,
          pointer: event.pointer,
        );
      });
      return;
    }
    final middle = event.buttons & kMiddleMouseButton != 0;
    if (!(widget.panOverride || middle)) return;
    setState(() {
      _panning = true;
      _panPointer = event.pointer;
      _lastPointer = event.localPosition;
    });
  }

  void _onPointerMove(PointerMoveEvent event) {
    final cropDrag = _cropDrag;
    if (cropDrag != null && cropDrag.pointer == event.pointer) {
      final delta = (event.localPosition - cropDrag.startPointer) /
          widget.canvas.zoom;
      final image = widget.canvas.imageSize;
      final next = resizeCropRect(
        cropDrag.startRect,
        cropDrag.handle,
        delta,
        image.width.round(),
        image.height.round(),
      );
      widget.onCropChanged?.call(next);
      return;
    }
    if (!_panning || event.pointer != _panPointer) return;
    final delta = event.localPosition - _lastPointer;
    _lastPointer = event.localPosition;
    widget.canvas.panBy(delta);
  }

  void _endPointer(int pointer) {
    if (_cropDrag?.pointer == pointer || _panPointer == pointer) {
      setState(() {
        if (_cropDrag?.pointer == pointer) _cropDrag = null;
        if (_panPointer == pointer) {
          _panPointer = null;
          _panning = false;
        }
      });
    }
  }

  void _onPointerSignal(PointerSignalEvent event) {
    if (event is! PointerScrollEvent) return;
    if (event.scrollDelta.dy == 0) {
      if (event.scrollDelta.dx != 0) {
        widget.canvas.panBy(Offset(-event.scrollDelta.dx, 0));
      }
      return;
    }
    final factor = math.pow(1.0015, -event.scrollDelta.dy).toDouble();
    widget.canvas.zoomBy(factor, focalPoint: event.localPosition);
  }

  void _onHover(PointerHoverEvent event) {
    if (!widget.cropActive || _cropDrag != null) return;
    final cropViewport = _cropViewport();
    final next = cropViewport == null
        ? CropHandle.none
        : hitTestCrop(cropViewport, event.localPosition);
    if (next != _hoverHandle) setState(() => _hoverHandle = next);
  }

  void _clearHover() {
    if (_hoverHandle != CropHandle.none) {
      setState(() => _hoverHandle = CropHandle.none);
    }
  }

  void _onDoubleTap() {
    if (widget.cropActive) return;
    final canvas = widget.canvas;
    if (canvas.fitted) {
      canvas.setZoom(1.0, focalPoint: _doubleTapPoint);
    } else {
      canvas.fit();
    }
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        _viewport = Size(constraints.maxWidth, constraints.maxHeight);
        _scheduleSync();
        final image = widget.tab.displayedImage;
        return MouseRegion(
          cursor: _cursor,
          onHover: _onHover,
          onExit: (_) => _clearHover(),
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onDoubleTapDown: (details) =>
                _doubleTapPoint = details.localPosition,
            onDoubleTap: _onDoubleTap,
            child: Listener(
              behavior: HitTestBehavior.opaque,
              onPointerDown: _onPointerDown,
              onPointerMove: _onPointerMove,
              onPointerUp: (event) => _endPointer(event.pointer),
              onPointerCancel: (event) => _endPointer(event.pointer),
              onPointerSignal: _onPointerSignal,
              child: RepaintBoundary(
                child: CustomPaint(
                  painter: _CanvasPainter(
                    canvas: widget.canvas,
                    image: image,
                    cropRect: widget.cropRect,
                    cropActive: widget.cropActive,
                    c: widget.c,
                    dark: widget.dark,
                    focusMode: widget.focusMode,
                  ),
                  size: Size.infinite,
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _CanvasPainter extends CustomPainter {
  const _CanvasPainter({
    required this.canvas,
    required this.image,
    required this.cropRect,
    required this.cropActive,
    required this.c,
    required this.dark,
    required this.focusMode,
  });

  final ViewerCanvasController canvas;
  final ui.Image? image;
  final Rect? cropRect;
  final bool cropActive;
  final InkColors c;
  final bool dark;
  final bool focusMode;

  @override
  void paint(ui.Canvas context, Size size) {
    final current = image;
    if (current == null || canvas.imageSize.isEmpty || size.isEmpty) return;
    final rect = canvas.imageRect;
    if (rect.isEmpty) return;

    // Soft lift keeps the bitmap distinct from the surrounding workspace.
    context.drawRect(
      rect.shift(const Offset(0, 5)),
      Paint()
        ..color = Colors.black.withValues(alpha: dark ? 0.36 : 0.18)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 18),
    );

    // Alpha checkerboard scaled with the viewport, never with source pixels.
    const cell = 8.0;
    final light = dark ? const Color(0xFF494B52) : const Color(0xFFF7F7F8);
    final shade = dark ? const Color(0xFF383A40) : const Color(0xFFDCDEE2);
    final lightPaint = Paint()..color = light;
    final shadePaint = Paint()..color = shade;
    context.save();
    context.clipRect(rect);
    final columns = (rect.width / cell).ceil();
    final rows = (rect.height / cell).ceil();
    for (var row = 0; row < rows; row++) {
      for (var column = 0; column < columns; column++) {
        context.drawRect(
          Rect.fromLTWH(
            rect.left + column * cell,
            rect.top + row * cell,
            cell,
            cell,
          ),
          (row + column).isEven ? lightPaint : shadePaint,
        );
      }
    }
    context.restore();

    // The decoded pixels are never re-encoded for display. The engine draws
    // raw RGBA directly; zoom only changes the destination rectangle.
    context.drawImageRect(
      current,
      Rect.fromLTWH(0, 0, current.width.toDouble(), current.height.toDouble()),
      rect,
      Paint()
        ..filterQuality = FilterQuality.medium
        ..isAntiAlias = false,
    );
    context.drawRect(
      rect,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..color = (dark ? Colors.white : Colors.black).withValues(alpha: 0.10),
    );

    if (cropActive && cropRect != null) {
      _paintCrop(context, rect, cropRect!);
    }
  }

  void _paintCrop(ui.Canvas context, Rect imageRect, Rect crop) {
    final selection = cropViewportRect(crop, imageRect, canvas.imageSize);
    final scrim = Path()
      ..fillType = PathFillType.evenOdd
      ..addRect(imageRect)
      ..addRect(selection);
    context.drawPath(
      scrim,
      Paint()..color = Colors.black.withValues(alpha: dark ? 0.60 : 0.52),
    );

    final rulePaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.36)
      ..strokeWidth = 1;
    for (var i = 1; i <= 2; i++) {
      final x = selection.left + selection.width * i / 3;
      final y = selection.top + selection.height * i / 3;
      context.drawLine(
        Offset(x, selection.top),
        Offset(x, selection.bottom),
        rulePaint,
      );
      context.drawLine(
        Offset(selection.left, y),
        Offset(selection.right, y),
        rulePaint,
      );
    }

    final accent = c.accent;
    final border = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6
      ..color = accent;
    context.drawRect(selection, border);

    final handleCentres = <Offset>[
      selection.topLeft,
      selection.topCenter,
      selection.topRight,
      selection.centerRight,
      selection.bottomRight,
      selection.bottomCenter,
      selection.bottomLeft,
      selection.centerLeft,
    ];
    final handleFill = Paint()..color = Colors.white;
    final handleStroke = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.4
      ..color = accent;
    for (final centre in handleCentres) {
      final handle = RRect.fromRectAndRadius(
        Rect.fromCenter(center: centre, width: 8, height: 8),
        const Radius.circular(2),
      );
      context.drawRRect(handle, handleFill);
      context.drawRRect(handle, handleStroke);
    }
  }

  @override
  bool shouldRepaint(covariant _CanvasPainter oldDelegate) => true;
}
