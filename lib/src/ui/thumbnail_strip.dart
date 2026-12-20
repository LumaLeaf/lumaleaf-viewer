import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:lumaleaf_design/lumaleaf_design.dart';

import '../browser/thumbnail_controller.dart';
import '../models.dart';
import 'viewer_theme.dart';

/// Virtualized horizontal thumbnail rail. It is built only while open and sits
/// between the canvas and footer in pinned mode, so closing it returns all of
/// its height to the picture. Tiles register on mount; the controller loads
/// only mounted (possibly cache-extended) entries and bounds total cache bytes.
class ThumbnailStrip extends StatefulWidget {
  const ThumbnailStrip({
    super.key,
    required this.c,
    required this.controller,
    required this.paths,
    required this.currentIndex,
    required this.onSelect,
  });

  final InkColors c;
  final ThumbnailController controller;
  final List<String> paths;
  final int currentIndex;
  final ValueChanged<int> onSelect;

  @override
  State<ThumbnailStrip> createState() => _ThumbnailStripState();
}

class _ThumbnailStripState extends State<ThumbnailStrip> {
  final ScrollController _scroll = ScrollController();
  int? _lastCenteredIndex;
  double? _lastViewportWidth;
  bool _centerScheduled = false;

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_onChanged);
    widget.controller.setCurrent(
      widget.currentIndex >= 0 && widget.currentIndex < widget.paths.length
          ? widget.paths[widget.currentIndex]
          : null,
    );
  }

  @override
  void didUpdateWidget(covariant ThumbnailStrip oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.removeListener(_onChanged);
      widget.controller.addListener(_onChanged);
    }
    if (oldWidget.currentIndex != widget.currentIndex ||
        oldWidget.paths.length != widget.paths.length) {
      widget.controller.setCurrent(
        widget.currentIndex >= 0 && widget.currentIndex < widget.paths.length
            ? widget.paths[widget.currentIndex]
            : null,
      );
    }
  }

  @override
  void dispose() {
    widget.controller.removeListener(_onChanged);
    _scroll.dispose();
    super.dispose();
  }

  void _onChanged() {
    if (mounted) setState(() {});
  }

  void _scheduleCenter(int index) {
    if (_centerScheduled) return;
    _centerScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _centerScheduled = false;
      if (!mounted || !_scroll.hasClients) return;
      final target = (index * 92.0).clamp(0.0, _scroll.position.maxScrollExtent);
      _scroll.jumpTo(target);
    });
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.c;
    return Container(
      height: 81,
      decoration: BoxDecoration(
        color: c.chrome,
        border: Border(
          top: BorderSide(color: c.chromeLine.withValues(alpha: 0.55)),
        ),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final width = constraints.maxWidth;
          final side = math.max(8.0, (width - 92.0) / 2);
          if (_lastCenteredIndex != widget.currentIndex ||
              _lastViewportWidth != width) {
            _lastCenteredIndex = widget.currentIndex;
            _lastViewportWidth = width;
            _scheduleCenter(widget.currentIndex);
          }
          return ListView.builder(
            controller: _scroll,
            scrollDirection: Axis.horizontal,
            padding: EdgeInsets.symmetric(horizontal: side, vertical: 10),
            itemExtent: 92,
            itemCount: widget.paths.length,
            itemBuilder: (context, index) {
              return Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: Center(
                  child: _ThumbnailTile(
                    key: ValueKey<String>(widget.paths[index]),
                    c: c,
                    controller: widget.controller,
                    path: widget.paths[index],
                    selected: index == widget.currentIndex,
                    onTap: () => widget.onSelect(index),
                  ),
                ),
              );
            },
          );
        },
      ),
    );
  }
}

class _ThumbnailTile extends StatefulWidget {
  const _ThumbnailTile({
    super.key,
    required this.c,
    required this.controller,
    required this.path,
    required this.selected,
    required this.onTap,
  });

  final InkColors c;
  final ThumbnailController controller;
  final String path;
  final bool selected;
  final VoidCallback onTap;

  @override
  State<_ThumbnailTile> createState() => _ThumbnailTileState();
}

class _ThumbnailTileState extends State<_ThumbnailTile> {
  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_onChanged);
    widget.controller.register(widget.path);
  }

  @override
  void didUpdateWidget(covariant _ThumbnailTile oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.removeListener(_onChanged);
      oldWidget.controller.unregister(oldWidget.path);
      widget.controller.addListener(_onChanged);
      widget.controller.register(widget.path);
    } else if (oldWidget.path != widget.path) {
      widget.controller.unregister(oldWidget.path);
      widget.controller.register(widget.path);
    }
  }

  @override
  void dispose() {
    widget.controller.removeListener(_onChanged);
    widget.controller.unregister(widget.path);
    super.dispose();
  }

  void _onChanged() {
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.c;
    final accent = viewerActiveAccent(c);
    final image = widget.controller.imageFor(widget.path);
    final failed = widget.controller.isFailed(widget.path);
    return Tooltip(
      message: fileNameOf(widget.path),
      waitDuration: const Duration(milliseconds: 450),
      child: Semantics(
        button: true,
        selected: widget.selected,
        label: '缩略图 ${fileNameOf(widget.path)}',
        child: SizedBox(
          width: 84,
          height: 60,
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              onTap: widget.onTap,
              borderRadius: BorderRadius.circular(4),
              focusColor: accent.withValues(alpha: 0.22),
              hoverColor: c.hover,
              child: Ink(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(4),
                  border: Border.all(
                    color: widget.selected
                        ? accent
                        : c.chromeLine.withValues(alpha: 0.55),
                    width: widget.selected ? 2 : 1,
                  ),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(3),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(2),
                    child: image == null
                        ? ColoredBox(
                            color: c.hover,
                            child: Center(
                              child: Icon(
                                failed
                                    ? Icons.broken_image_outlined
                                    : Icons.image_outlined,
                                size: 18,
                                color: c.textTertiary.withValues(alpha: 0.7),
                              ),
                            ),
                          )
                        : Stack(
                            fit: StackFit.expand,
                            children: [
                              if (!widget.controller.isOpaque(widget.path))
                                CustomPaint(
                                  painter: _StripCheckerPainter(
                                    low: viewerCheckerLow(c),
                                    high: viewerCheckerHigh(c),
                                  ),
                                ),
                              RawImage(
                                image: image,
                                fit: BoxFit.contain,
                                filterQuality: FilterQuality.medium,
                              ),
                            ],
                          ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _StripCheckerPainter extends CustomPainter {
  const _StripCheckerPainter({required this.low, required this.high});

  final Color low;
  final Color high;

  @override
  void paint(Canvas canvas, Size size) {
    const cell = 6.0;
    canvas.drawRect(Offset.zero & size, Paint()..color = low);
    final paint = Paint()..color = high;
    for (var y = 0.0; y < size.height; y += cell) {
      for (var x = 0.0; x < size.width; x += cell) {
        final col = (x / cell).round();
        final row = (y / cell).round();
        if (((col + row) & 1) == 1) {
          canvas.drawRect(Rect.fromLTWH(x, y, cell, cell), paint);
        }
      }
    }
  }

  @override
  bool shouldRepaint(covariant _StripCheckerPainter oldDelegate) =>
      oldDelegate.low != low || oldDelegate.high != high;
}
