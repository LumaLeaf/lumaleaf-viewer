import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:lumaleaf_design/lumaleaf_design.dart';

import '../browser/image_cache.dart';
import '../models.dart';
import '../persistence.dart';
import '../state/canvas_controller.dart';
import 'viewer_theme.dart';
import 'viewer_widgets.dart';

enum ViewerChromeMode { empty, viewing, editing }

class ViewerTopBar extends StatelessWidget {
  const ViewerTopBar({
    super.key,
    required this.c,
    required this.mode,
    required this.title,
    required this.bottomBarMode,
    required this.onOpen,
    required this.onRotate,
    required this.onEdit,
    required this.onMore,
    required this.onToggleBottomBar,
    required this.onToggleTheme,
    required this.onMinimize,
    required this.onToggleMaximize,
    required this.onClose,
    required this.maximized,
    this.canRotate = true,
    this.readOnly = false,
    this.canOpen = true,
    this.overlay = false,
    this.onTitlePanStart,
    this.onTitleDoubleTap,
    this.onTitleSecondaryTap,
  });

  final InkColors c;
  final ViewerChromeMode mode;
  final String? title;
  final BottomBarMode bottomBarMode;
  final VoidCallback onOpen;
  final VoidCallback onRotate;
  final VoidCallback onEdit;
  final ValueChanged<BuildContext> onMore;
  final VoidCallback onToggleBottomBar;
  final VoidCallback onToggleTheme;
  final VoidCallback onMinimize;
  final VoidCallback onToggleMaximize;
  final VoidCallback onClose;
  final bool maximized;
  final bool canRotate;
  final bool readOnly;
  final bool canOpen;
  final bool overlay;
  final VoidCallback? onTitlePanStart;
  final VoidCallback? onTitleDoubleTap;
  final VoidCallback? onTitleSecondaryTap;

  @override
  Widget build(BuildContext context) {
    final dark = c.surface.computeLuminance() < .4;
    final isEditing = mode == ViewerChromeMode.editing;
    final isViewing = mode == ViewerChromeMode.viewing;
    final rightWidth = isEditing
        ? 138.0
        : (isViewing ? 32 + 32 + 16 + 138 : 32 + 16 + 138);
    final leftWidth = isEditing ? 82.0 : (isViewing ? 190.0 : 156.0);
    return LayoutBuilder(
      builder: (context, constraints) {
        final maxTitle = math.max(
          68.0,
          constraints.maxWidth - 2 * math.max(leftWidth, rightWidth) - 20.0,
        );
        return Container(
          height: 40,
          decoration: BoxDecoration(
            color: c.chrome,
            boxShadow: overlay
                ? const <BoxShadow>[
                    BoxShadow(
                      color: Color(0x1F000000),
                      blurRadius: 10,
                      offset: Offset(0, 2),
                    ),
                  ]
                : null,
          ),
          child: Stack(
            children: [
              Positioned.fill(
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onPanStart: (_) => onTitlePanStart?.call(),
                  onDoubleTap: onTitleDoubleTap,
                  onSecondaryTapDown: (_) => onTitleSecondaryTap?.call(),
                  child: const SizedBox.expand(),
                ),
              ),
              if (!isViewing)
                Align(
                  alignment: Alignment.centerLeft,
                  child: Padding(
                    padding: const EdgeInsets.only(left: 12),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        BrandMark(size: 20, accent: viewerMarkAccent(dark)),
                        const SizedBox(width: 8),
                        if (mode == ViewerChromeMode.empty)
                          Text(
                            'LumaLeaf Viewer',
                            style: T.ui12.copyWith(
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                              letterSpacing: -0.1,
                              color: c.text,
                            ),
                          )
                        else
                          Text(
                            '编辑模式',
                            style: T.ui12.copyWith(
                              fontWeight: FontWeight.w600,
                              color: c.textSecondary,
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              if (isViewing)
                Align(
                  alignment: Alignment.centerLeft,
                  child: Padding(
                    padding: const EdgeInsets.only(left: 10),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        BrandMark(size: 20, accent: viewerMarkAccent(dark)),
                        const SizedBox(width: 4),
                        ViewerIconButton(
                          c: c,
                          icon: Icons.folder_open_outlined,
                          tooltip: '打开图片（Ctrl+O）',
                          size: 32,
                          iconSize: 17,
                          enabled: canOpen,
                          onTap: onOpen,
                        ),
                        const SizedBox(width: 1),
                        ViewerIconButton(
                          c: c,
                          icon: Icons.rotate_right,
                          tooltip: '临时旋转 90°（R）— 仅查看，不改原件',
                          size: 32,
                          iconSize: 17,
                          enabled: canRotate,
                          onTap: onRotate,
                        ),
                        const SizedBox(width: 2),
                        ViewerTextButton(
                          c: c,
                          label: readOnly ? '只读' : '编辑',
                          leading: readOnly
                              ? Icons.visibility_outlined
                              : Icons.edit_outlined,
                          tooltip: readOnly ? '此格式仅支持浏览' : '进入编辑（E）',
                          enabled: canRotate && !readOnly,
                          height: 30,
                          padding: const EdgeInsets.symmetric(horizontal: 8),
                          fontSize: 13,
                          onTap: onEdit,
                        ),
                        const SizedBox(width: 1),
                        Builder(
                          builder: (anchorContext) => ViewerIconButton(
                            c: c,
                            icon: Icons.more_horiz,
                            tooltip: '更多',
                            size: 32,
                            iconSize: 19,
                            onTap: () => onMore(anchorContext),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              if (title != null && !isEditing)
                Center(
                  child: IgnorePointer(
                    child: SizedBox(
                      width: maxTitle,
                      child: Text(
                        title!,
                        textAlign: TextAlign.center,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: T.ui12.copyWith(
                          fontSize: 13,
                          fontWeight: FontWeight.w500,
                          letterSpacing: 0.1,
                          color: c.text,
                        ),
                      ),
                    ),
                  ),
                ),
              if (title != null && isEditing)
                Center(
                  child: IgnorePointer(
                    child: SizedBox(
                      width: maxTitle,
                      child: Text(
                        title!,
                        textAlign: TextAlign.center,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: T.ui12.copyWith(
                          fontSize: 13,
                          fontWeight: FontWeight.w500,
                          color: c.textSecondary,
                        ),
                      ),
                    ),
                  ),
                ),
              Align(
                alignment: Alignment.centerRight,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (isViewing) ...[
                      ViewerIconButton(
                        c: c,
                        icon: bottomBarMode == BottomBarMode.pinned
                            ? Icons.vertical_align_bottom
                            : Icons.horizontal_rule,
                        tooltip: bottomBarMode == BottomBarMode.pinned
                            ? '底栏：固定显示（A 切换为自动隐藏）'
                            : '底栏：自动隐藏（A 切换为固定显示）',
                        size: 32,
                        iconSize: 18,
                        onTap: onToggleBottomBar,
                      ),
                      const SizedBox(width: 2),
                    ],
                    ViewerIconButton(
                      c: c,
                      icon: dark
                          ? Icons.light_mode_outlined
                          : Icons.dark_mode_outlined,
                      tooltip: dark ? '切换到浅色外观（L）' : '切换到深色外观（L）',
                      size: 32,
                      iconSize: 17,
                      onTap: onToggleTheme,
                    ),
                    const SizedBox(width: 7),
                    Container(width: 1, height: 15, color: c.chromeLine),
                    const SizedBox(width: 7),
                    _WindowButton(
                      c: c,
                      icon: Icons.remove,
                      tooltip: '最小化',
                      onTap: onMinimize,
                    ),
                    _WindowButton(
                      c: c,
                      icon: maximized ? Icons.filter_none : Icons.crop_square,
                      tooltip: maximized ? '还原' : '最大化',
                      smallIcon: true,
                      onTap: onToggleMaximize,
                    ),
                    _WindowButton(
                      c: c,
                      icon: Icons.close,
                      tooltip: '关闭窗口',
                      close: true,
                      onTap: onClose,
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _WindowButton extends StatefulWidget {
  const _WindowButton({
    required this.c,
    required this.icon,
    required this.tooltip,
    required this.onTap,
    this.close = false,
    this.smallIcon = false,
  });

  final InkColors c;
  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;
  final bool close;
  final bool smallIcon;

  @override
  State<_WindowButton> createState() => _WindowButtonState();
}

class _WindowButtonState extends State<_WindowButton> {
  bool _focused = false;
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final c = widget.c;
    final closeHover = widget.close && _hovered;
    final accent = viewerActiveAccent(c);
    return Tooltip(
      message: widget.tooltip,
      child: Semantics(
        button: true,
        label: widget.tooltip,
        child: MouseRegion(
          onEnter: (_) => setState(() => _hovered = true),
          onExit: (_) => setState(() => _hovered = false),
          child: SizedBox(
            width: 46,
            height: 40,
            child: Material(
              color: closeHover ? const Color(0xFFC42B1C) : Colors.transparent,
              child: InkWell(
                onTap: widget.onTap,
                onFocusChange: (value) {
                  if (_focused != value && mounted) {
                    setState(() => _focused = value);
                  }
                },
                hoverColor: widget.close ? const Color(0xFFC42B1C) : c.hover,
                focusColor: Colors.transparent,
                highlightColor: widget.close
                    ? const Color(0xFFA9271A)
                    : c.pressed,
                child: Ink(
                  decoration: _focused
                      ? BoxDecoration(
                          border: Border.all(color: accent, width: 1.5),
                        )
                      : null,
                  child: Icon(
                    widget.icon,
                    size: widget.smallIcon ? 13.5 : 15,
                    color: closeHover ? Colors.white : c.textSecondary,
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

/// Footer with meta on the left and view controls on the right.
class ViewerBottomBar extends StatelessWidget {
  const ViewerBottomBar({
    super.key,
    required this.c,
    required this.dark,
    required this.image,
    required this.index,
    required this.total,
    required this.loading,
    required this.stripOpen,
    required this.canvas,
    required this.backdrop,
    required this.sliderDragActive,
    required this.sliderFocused,
    required this.sliderFocusNode,
    required this.playing,
    required this.onTogglePlayback,
    required this.onStepFrame,
    required this.onToggleStrip,
    required this.onFit,
    required this.onActual,
    required this.onZoomOut,
    required this.onZoomIn,
    required this.onZoomPreset,
    required this.onCustomZoom,
    required this.onSliderChanged,
    required this.onSliderStart,
    required this.onSliderEnd,
    required this.onCycleBackdrop,
    required this.onToggleFocus,
    this.onPopupOpened,
    this.onPopupClosed,
    this.overlay = false,
  });

  final InkColors c;
  final bool dark;
  final BrowserImageRecord image;
  final int index;
  final int total;
  final bool loading;
  final bool stripOpen;
  final ViewerCanvasController canvas;
  final TransparentBackdrop backdrop;
  final bool sliderDragActive;
  final bool sliderFocused;
  final FocusNode sliderFocusNode;
  final bool playing;
  final VoidCallback onTogglePlayback;
  final ValueChanged<int> onStepFrame;
  final VoidCallback onToggleStrip;
  final VoidCallback onFit;
  final VoidCallback onActual;
  final VoidCallback onZoomOut;
  final VoidCallback onZoomIn;
  final ValueChanged<double> onZoomPreset;
  final VoidCallback onCustomZoom;
  final ValueChanged<double> onSliderChanged;
  final VoidCallback onSliderStart;
  final VoidCallback onSliderEnd;
  final VoidCallback onCycleBackdrop;
  final VoidCallback onToggleFocus;
  final VoidCallback? onPopupOpened;
  final VoidCallback? onPopupClosed;
  final bool overlay;

  String _formatLabel(BrowserImageRecord image) =>
      switch (image.snapshot.diagnostics.source) {
        ViewerSourceFormat.png => 'PNG',
        ViewerSourceFormat.jpeg => 'JPEG',
        ViewerSourceFormat.apng ||
        ViewerSourceFormat.gif ||
        ViewerSourceFormat.webp ||
        ViewerSourceFormat.tiff ||
        ViewerSourceFormat.bmp => image.snapshot.diagnostics.source.label,
        ViewerSourceFormat.qwir => 'QWIR',
        ViewerSourceFormat.qwb => 'QWB',
        ViewerSourceFormat.rgba => 'RGBA',
        ViewerSourceFormat.unknown => 'IMG',
      };

  @override
  Widget build(BuildContext context) {
    final accent = viewerActiveAccent(c);
    final zoom = canvas.zoom;
    final percent = formatZoomPercent(zoom);
    return Container(
      height: 36,
      decoration: BoxDecoration(
        color: c.chrome,
        boxShadow: overlay
            ? const <BoxShadow>[
                BoxShadow(
                  color: Color(0x33000000),
                  blurRadius: 12,
                  offset: Offset(0, -2),
                ),
              ]
            : null,
      ),
      padding: const EdgeInsets.symmetric(horizontal: 8),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final sliderWidth = constraints.maxWidth < 1050
              ? 80.0
              : (constraints.maxWidth < 1300 ? 112.0 : 144.0);
          final muted = c.textSecondary;
          final facts = image.snapshot.diagnostics;
          final sequence = facts.frameCount > 1;
          final unit = facts.animated ? '帧' : '页';
          return Row(
            children: [
              Expanded(
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (total > 1) ...[
                      ViewerTextButton(
                        key: const ValueKey<String>('footer-thumbnails'),
                        c: c,
                        label: '${index + 1} / $total',
                        leading: Icons.view_carousel_outlined,
                        active: stripOpen,
                        tooltip: '缩略图（T）',
                        height: 28,
                        fontSize: 12,
                        padding: const EdgeInsets.symmetric(horizontal: 6),
                        onTap: onToggleStrip,
                      ),
                      const SizedBox(width: 4),
                      Container(width: 1, height: 14, color: c.chromeLine),
                      const SizedBox(width: 10),
                    ],
                    Tooltip(
                      message: '格式：${_formatLabel(image)}',
                      child: Text(
                        _formatLabel(image),
                        style: T.ui11.copyWith(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 0.35,
                          color: muted,
                        ),
                      ),
                    ),
                    if (sequence) ...[
                      const SizedBox(width: 6),
                      if (facts.animated)
                        ViewerIconButton(
                          c: c,
                          size: 26,
                          iconSize: 16,
                          icon: playing ? Icons.pause : Icons.play_arrow,
                          tooltip: playing ? '暂停动画' : '播放动画',
                          enabled: !loading,
                          onTap: onTogglePlayback,
                        ),
                      ViewerIconButton(
                        c: c,
                        size: 26,
                        iconSize: 16,
                        icon: Icons.chevron_left,
                        tooltip: '上一$unit',
                        enabled: !loading && facts.frameIndex > 0,
                        onTap: () => onStepFrame(-1),
                      ),
                      Text(
                        '${facts.frameIndex + 1} / ${facts.frameCount} $unit',
                        style: T.numSm.copyWith(fontSize: 11.5, color: muted),
                      ),
                      ViewerIconButton(
                        c: c,
                        size: 26,
                        iconSize: 16,
                        icon: Icons.chevron_right,
                        tooltip: '下一$unit',
                        enabled:
                            !loading && facts.frameIndex + 1 < facts.frameCount,
                        onTap: () => onStepFrame(1),
                      ),
                    ],
                    if (!sequence || constraints.maxWidth >= 1050) ...[
                      const SizedBox(width: 12),
                      Icon(Icons.aspect_ratio, size: 13, color: muted),
                      const SizedBox(width: 4),
                      Text(
                        '${image.width} × ${image.height}',
                        style: T.numSm.copyWith(fontSize: 11.5, color: muted),
                      ),
                      const SizedBox(width: 12),
                      Icon(
                        Icons.insert_drive_file_outlined,
                        size: 13,
                        color: muted,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        formatBytes(image.fileSize),
                        style: T.numSm.copyWith(fontSize: 11.5, color: muted),
                      ),
                    ],
                    if (!image.opaque) ...[
                      const SizedBox(width: 4),
                      ViewerIconButton(
                        c: c,
                        icon: switch (backdrop) {
                          TransparentBackdrop.checker => Icons.grid_on,
                          TransparentBackdrop.white => Icons.crop_square,
                          TransparentBackdrop.black =>
                            Icons.check_box_outline_blank,
                        },
                        tooltip: '透明背景：${_backdropLabel(backdrop)}（B 切换）',
                        size: 26,
                        iconSize: 14,
                        onTap: onCycleBackdrop,
                      ),
                    ],
                    if (loading) ...[
                      const SizedBox(width: 8),
                      SizedBox(
                        width: 11,
                        height: 11,
                        child: CircularProgressIndicator(
                          strokeWidth: 1.4,
                          color: muted,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 6),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  ViewerIconButton(
                    key: const ValueKey<String>('footer-fit'),
                    c: c,
                    icon: Icons.fit_screen_outlined,
                    tooltip: '适应窗口（Ctrl+0）',
                    active: canvas.fitted,
                    size: 28,
                    iconSize: 16,
                    onTap: onFit,
                  ),
                  const SizedBox(width: 1),
                  ViewerTextButton(
                    key: const ValueKey<String>('footer-actual'),
                    c: c,
                    label: '1:1',
                    mono: true,
                    tooltip: '实际像素：1 源像素 = 1 物理像素（Ctrl+1）',
                    active: canvas.isActual,
                    height: 28,
                    padding: const EdgeInsets.symmetric(horizontal: 5),
                    fontSize: 12,
                    onTap: onActual,
                  ),
                  const SizedBox(width: 2),
                  PopupMenuButton<double>(
                    key: const ValueKey<String>('footer-zoom-menu'),
                    tooltip: '缩放比例与预设',
                    onOpened: onPopupOpened,
                    onCanceled: onPopupClosed,
                    onSelected: (value) {
                      onPopupClosed?.call();
                      if (value < 0) {
                        onCustomZoom();
                      } else {
                        onZoomPreset(value);
                      }
                    },
                    itemBuilder: (context) => <PopupMenuEntry<double>>[
                      for (final preset in const <double>[
                        0.25,
                        0.5,
                        1,
                        2,
                        4,
                        8,
                      ])
                        PopupMenuItem<double>(
                          value: preset,
                          height: 30,
                          padding: const EdgeInsets.symmetric(horizontal: 12),
                          child: SizedBox(
                            width: 148,
                            child: Row(
                              children: [
                                SizedBox(
                                  width: 18,
                                  child: (zoom - preset).abs() < 0.0005
                                      ? Icon(
                                          Icons.check,
                                          size: 14,
                                          color: accent,
                                        )
                                      : null,
                                ),
                                Text(
                                  '${(preset * 100).round()}%',
                                  style: T.ui12.copyWith(
                                    color: c.text,
                                    fontWeight: (zoom - preset).abs() < 0.0005
                                        ? FontWeight.w600
                                        : FontWeight.w400,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      const PopupMenuDivider(height: 8),
                      PopupMenuItem<double>(
                        value: -1,
                        height: 32,
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        child: SizedBox(
                          width: 148,
                          child: Row(
                            children: [
                              Icon(
                                Icons.tune,
                                size: 14,
                                color: c.textSecondary,
                              ),
                              const SizedBox(width: 7),
                              Text(
                                '自定义比例…',
                                style: T.ui12.copyWith(color: c.text),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                    child: Container(
                      width: 90,
                      height: 28,
                      padding: const EdgeInsets.symmetric(horizontal: 6),
                      decoration: BoxDecoration(
                        color: c.hover,
                        borderRadius: BorderRadius.circular(5),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Expanded(
                            child: Align(
                              alignment: Alignment.centerLeft,
                              child: FittedBox(
                                fit: BoxFit.scaleDown,
                                alignment: Alignment.centerLeft,
                                child: Text(
                                  percent,
                                  maxLines: 1,
                                  softWrap: false,
                                  style: T.numSm.copyWith(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w500,
                                    color: c.textSecondary,
                                  ),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 2),
                          Icon(Icons.expand_more, size: 14, color: muted),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: 4),
                  ViewerIconButton(
                    key: const ValueKey<String>('footer-zoom-out'),
                    c: c,
                    icon: Icons.remove,
                    tooltip: '缩小（Ctrl+-）',
                    size: 28,
                    iconSize: 17,
                    onTap: onZoomOut,
                  ),
                  SizedBox(
                    width: sliderWidth,
                    height: 30,
                    child: Center(
                      child: Container(
                        height: 28,
                        padding: const EdgeInsets.symmetric(horizontal: 2),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(6),
                          border: sliderFocused
                              ? Border.all(color: accent, width: 1.4)
                              : null,
                        ),
                        child: SliderTheme(
                          data: SliderTheme.of(context).copyWith(
                            trackHeight: 3,
                            activeTrackColor: accent,
                            inactiveTrackColor: dark
                                ? const Color(0xFF4A4C53)
                                : const Color(0xFFB5B8BF),
                            thumbColor: accent,
                            overlayColor: accent.withValues(alpha: 0.12),
                            tickMarkShape: SliderTickMarkShape.noTickMark,
                            thumbShape: const RoundSliderThumbShape(
                              enabledThumbRadius: 5.5,
                              elevation: 0,
                              pressedElevation: 0,
                            ),
                            overlayShape: const RoundSliderOverlayShape(
                              overlayRadius: 11,
                            ),
                            showValueIndicator: ShowValueIndicator.never,
                            year2023: false,
                            padding: const EdgeInsets.symmetric(horizontal: 3),
                          ),
                          child: Slider(
                            key: const ValueKey<String>('zoom-slider'),
                            focusNode: sliderFocusNode,
                            value: ViewerCanvasController.sliderValueForZoom(
                              zoom,
                            ),
                            min: 0,
                            max: ViewerCanvasController.sliderResolution
                                .toDouble(),
                            divisions: ViewerCanvasController.sliderResolution,
                            onChangeStart: (_) => onSliderStart(),
                            onChanged: onSliderChanged,
                            onChangeEnd: (_) => onSliderEnd(),
                            semanticFormatterCallback: (value) =>
                                '缩放 ${formatZoomPercent(ViewerCanvasController.zoomFromSliderValue(value, snap: sliderDragActive))}',
                          ),
                        ),
                      ),
                    ),
                  ),
                  ViewerIconButton(
                    key: const ValueKey<String>('footer-zoom-in'),
                    c: c,
                    icon: Icons.add,
                    tooltip: '放大（Ctrl++）',
                    size: 28,
                    iconSize: 17,
                    onTap: onZoomIn,
                  ),
                  const SizedBox(width: 5),
                  ViewerIconButton(
                    key: const ValueKey<String>('footer-focus'),
                    c: c,
                    icon: Icons.fullscreen,
                    tooltip: '专注模式（F11）',
                    size: 28,
                    iconSize: 18,
                    onTap: onToggleFocus,
                  ),
                ],
              ),
            ],
          );
        },
      ),
    );
  }

  static String _backdropLabel(TransparentBackdrop backdrop) =>
      switch (backdrop) {
        TransparentBackdrop.checker => '棋盘格',
        TransparentBackdrop.white => '白色',
        TransparentBackdrop.black => '黑色',
      };
}

class EditToolbar extends StatelessWidget {
  const EditToolbar({
    super.key,
    required this.c,
    required this.sessionBusy,
    required this.canUndo,
    required this.canEditCurrent,
    required this.cropActive,
    required this.showingOriginal,
    required this.canCompare,
    required this.isDirty,
    required this.layersAvailable,
    required this.layerCount,
    required this.selectedLayerLabel,
    required this.dimensionsLabel,
    required this.canSave,
    required this.onExit,
    required this.onUndo,
    required this.onAngle,
    required this.precision,
    required this.onRotateLeft,
    required this.onRotateRight,
    required this.onCrop,
    required this.onResize,
    required this.onGrayscale,
    required this.onCompare,
    required this.onLayers,
    required this.onSaveCopy,
    required this.onCancelCrop,
    required this.onApplyCrop,
  });

  final InkColors c;
  final bool sessionBusy;
  final bool canUndo;
  final bool canEditCurrent;
  final bool cropActive;
  final bool showingOriginal;
  final bool canCompare;
  final bool isDirty;
  final bool layersAvailable;
  final int layerCount;
  final String selectedLayerLabel;
  final String dimensionsLabel;
  final bool canSave;
  final VoidCallback onExit;
  final VoidCallback onUndo;
  final VoidCallback onAngle;
  final bool precision;
  final VoidCallback onRotateLeft;
  final VoidCallback onRotateRight;
  final VoidCallback onCrop;
  final VoidCallback onResize;
  final VoidCallback onGrayscale;
  final VoidCallback onCompare;
  final ValueChanged<BuildContext> onLayers;
  final VoidCallback onSaveCopy;
  final VoidCallback onCancelCrop;
  final VoidCallback onApplyCrop;

  @override
  Widget build(BuildContext context) {
    final accent = viewerActiveAccent(c);
    final editsEnabled = !sessionBusy && canEditCurrent && !cropActive;
    final warning = viewerWarningText(c);
    return Container(
      height: 40,
      decoration: BoxDecoration(
        color: c.chrome,
        border: Border(
          top: BorderSide(color: c.chromeLine.withValues(alpha: 0.45)),
        ),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 10),
      child: Row(
        children: [
          ViewerTextButton(
            key: const ValueKey<String>('edit-exit'),
            c: c,
            label: '退出编辑',
            leading: Icons.arrow_back,
            tooltip: '返回看图（Esc）',
            enabled: !sessionBusy,
            height: 30,
            padding: const EdgeInsets.symmetric(horizontal: 6),
            fontSize: 12,
            onTap: onExit,
          ),
          const SizedBox(width: 2),
          ViewerIconButton(
            key: const ValueKey<String>('edit-undo'),
            c: c,
            icon: Icons.undo,
            tooltip: '撤销上一步（Ctrl+Z）',
            enabled: canUndo,
            size: 30,
            iconSize: 17,
            onTap: onUndo,
          ),
          _ToolDivider(c: c),
          _EditIcon(
            key: const ValueKey<String>('edit-rotate-left'),
            c: c,
            icon: Icons.rotate_left,
            tooltip: '实际编辑：向左旋转 90°',
            enabled: editsEnabled,
            onTap: onRotateLeft,
          ),
          _EditIcon(
            key: const ValueKey<String>('edit-rotate-right'),
            c: c,
            icon: Icons.rotate_right,
            tooltip: '实际编辑：向右旋转 90°',
            enabled: editsEnabled,
            onTap: onRotateRight,
          ),
          if (!precision)
            _EditIcon(
              key: const ValueKey<String>('edit-angle'),
              c: c,
              icon: Icons.straighten,
              tooltip: '精细旋转',
              enabled: editsEnabled,
              onTap: onAngle,
            ),
          _EditIcon(
            key: const ValueKey<String>('edit-crop'),
            c: c,
            icon: Icons.crop,
            tooltip: cropActive ? '正在裁剪：按 Enter 应用，Esc 取消' : '裁剪（C）',
            active: cropActive,
            enabled: !sessionBusy && (canEditCurrent || cropActive),
            onTap: onCrop,
          ),
          if (!precision)
            _EditLabelAction(
              key: const ValueKey<String>('edit-resize'),
              c: c,
              icon: Icons.aspect_ratio,
              label: '尺寸',
              tooltip: '调整像素尺寸',
              enabled: editsEnabled,
              onTap: onResize,
            ),
          if (!precision)
            _EditLabelAction(
              key: const ValueKey<String>('edit-grayscale'),
              c: c,
              icon: Icons.tonality_outlined,
              label: '灰度',
              tooltip: layerCount > 1 ? '将所选图层转换为灰度' : '将图像转换为灰度',
              enabled: editsEnabled,
              onTap: onGrayscale,
            ),
          if (precision)
            Text(' 16 位 PNG  ', style: T.ui12.copyWith(color: accent)),
          _EditLabelAction(
            key: const ValueKey<String>('edit-compare'),
            c: c,
            icon: Icons.compare,
            label: showingOriginal ? '返回编辑' : '原图',
            tooltip: showingOriginal ? '回到编辑结果' : '按住前先查看：对比原图',
            active: showingOriginal,
            enabled: !sessionBusy && (canCompare || showingOriginal),
            onTap: onCompare,
          ),
          if (layersAvailable) ...[
            Builder(
              builder: (anchorContext) => ViewerTextButton(
                key: const ValueKey<String>('edit-layers'),
                c: c,
                label: '图层 $layerCount',
                leading: Icons.layers_outlined,
                tooltip: '工程图层（$layerCount）：$selectedLayerLabel',
                enabled: !sessionBusy && canEditCurrent && !cropActive,
                height: 30,
                padding: const EdgeInsets.symmetric(horizontal: 6),
                fontSize: 12,
                onTap: () => onLayers(anchorContext),
              ),
            ),
          ],
          const Spacer(),
          Text(
            dimensionsLabel,
            style: T.numSm.copyWith(fontSize: 11.5, color: c.textSecondary),
          ),
          const SizedBox(width: 12),
          if (cropActive) ...[
            Text(
              '裁剪预览 · Enter 应用 / Esc 取消',
              style: T.ui11.copyWith(fontSize: 11, color: warning),
            ),
            const SizedBox(width: 8),
          ] else if (showingOriginal)
            Text(
              '原图对比 · 未应用的编辑仍保留',
              style: T.ui11.copyWith(fontSize: 11, color: accent),
            )
          else
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 6,
                  height: 6,
                  decoration: BoxDecoration(
                    color: isDirty ? warning : c.textTertiary,
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 6),
                Text(
                  isDirty ? '有未导出的编辑' : '尚未改动',
                  style: T.ui11.copyWith(
                    fontSize: 11,
                    color: isDirty ? warning : c.textSecondary,
                  ),
                ),
              ],
            ),
          if (cropActive) ...[
            const SizedBox(width: 8),
            ViewerOutlinedButton(
              key: const ValueKey<String>('crop-cancel'),
              c: c,
              label: '取消',
              height: 28,
              onTap: sessionBusy ? null : onCancelCrop,
            ),
            const SizedBox(width: 8),
            ViewerFilledButton(
              key: const ValueKey<String>('crop-apply'),
              c: c,
              label: '应用裁剪',
              height: 28,
              padding: const EdgeInsets.symmetric(horizontal: 11),
              onTap: sessionBusy ? null : onApplyCrop,
            ),
          ] else ...[
            const SizedBox(width: 10),
            Tooltip(
              message: canSave
                  ? '把当前编辑结果另存为新副本，然后返回看图；原件永远不会写入'
                  : (showingOriginal ? '返回编辑结果后再另存副本' : '当前无法另存副本'),
              child: ViewerFilledButton(
                key: const ValueKey<String>('edit-save-copy'),
                c: c,
                label: '另存副本…',
                height: 28,
                padding: const EdgeInsets.symmetric(horizontal: 11),
                onTap: canSave ? onSaveCopy : null,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _ToolDivider extends StatelessWidget {
  const _ToolDivider({required this.c});
  final InkColors c;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 7),
    child: Container(width: 1, height: 16, color: c.chromeLine),
  );
}

class _EditIcon extends StatelessWidget {
  const _EditIcon({
    super.key,
    required this.c,
    required this.icon,
    required this.tooltip,
    required this.enabled,
    required this.onTap,
    this.active = false,
  });

  final InkColors c;
  final IconData icon;
  final String tooltip;
  final bool enabled;
  final VoidCallback onTap;
  final bool active;

  @override
  Widget build(BuildContext context) => ViewerIconButton(
    c: c,
    icon: icon,
    tooltip: tooltip,
    enabled: enabled,
    active: active,
    size: 30,
    iconSize: 17,
    onTap: onTap,
  );
}

class _EditLabelAction extends StatelessWidget {
  const _EditLabelAction({
    super.key,
    required this.c,
    required this.icon,
    required this.label,
    required this.tooltip,
    required this.enabled,
    required this.onTap,
    this.active = false,
  });

  final InkColors c;
  final IconData icon;
  final String label;
  final String tooltip;
  final bool enabled;
  final VoidCallback onTap;
  final bool active;

  @override
  Widget build(BuildContext context) => Tooltip(
    message: tooltip,
    child: ViewerTextButton(
      c: c,
      label: label,
      leading: icon,
      active: active,
      enabled: enabled,
      height: 30,
      padding: const EdgeInsets.symmetric(horizontal: 6),
      fontSize: 12,
      onTap: onTap,
    ),
  );
}

/// Quiet launch surface. It contains only the product illustration, the open
/// action and the drop hint. Theme and window controls remain in the top bar.
class EmptyCanvas extends StatelessWidget {
  const EmptyCanvas({super.key, required this.c, required this.onOpen});

  final InkColors c;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: viewerEmptyBackdrop(c),
      child: Center(
        child: Padding(
          padding: EdgeInsets.only(
            bottom: MediaQuery.sizeOf(context).height * 0.035,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(
                width: 122,
                height: 96,
                child: CustomPaint(
                  painter: _EmptyScenePainter(
                    accent: viewerActiveAccent(c),
                    soft: c.accentSoft,
                  ),
                ),
              ),
              const SizedBox(height: 24),
              _OpenPictureButton(c: c, onTap: onOpen),
              const SizedBox(height: 16),
              Text(
                '或将图片拖到窗口中',
                style: T.ui12.copyWith(
                  fontSize: 13,
                  color: c.textSecondary,
                  fontWeight: FontWeight.w400,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _OpenPictureButton extends StatefulWidget {
  const _OpenPictureButton({required this.c, required this.onTap});

  final InkColors c;
  final VoidCallback onTap;

  @override
  State<_OpenPictureButton> createState() => _OpenPictureButtonState();
}

class _OpenPictureButtonState extends State<_OpenPictureButton> {
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final c = widget.c;
    return Semantics(
      button: true,
      label: '打开图片',
      child: SizedBox(
        width: 204,
        height: 40,
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            key: const ValueKey<String>('empty-open'),
            onTap: widget.onTap,
            onFocusChange: (value) {
              if (_focused != value && mounted) {
                setState(() => _focused = value);
              }
            },
            borderRadius: BorderRadius.circular(7),
            focusColor: Colors.transparent,
            hoverColor: const Color(0x22000000),
            splashFactory: NoSplash.splashFactory,
            child: Ink(
              decoration: BoxDecoration(
                color: c.solid,
                borderRadius: BorderRadius.circular(7),
                border: _focused ? Border.all(color: c.accent, width: 2) : null,
              ),
              padding: const EdgeInsets.symmetric(horizontal: 17),
              child: Row(
                children: [
                  const Icon(
                    Icons.folder_open_outlined,
                    size: 18,
                    color: Colors.white,
                  ),
                  const SizedBox(width: 9),
                  Text(
                    '打开图片',
                    style: T.ui12.copyWith(
                      fontSize: 14,
                      color: Colors.white,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const Spacer(),
                  Text(
                    'Ctrl+O',
                    style: T.ui11.copyWith(
                      fontSize: 11.5,
                      color: const Color(0xFFD1EDE5),
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _EmptyScenePainter extends CustomPainter {
  const _EmptyScenePainter({required this.accent, required this.soft});

  final Color accent;
  final Color soft;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final line = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.3
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    Rect card(double left, double top, double width, double height) =>
        Rect.fromLTWH(left, top, width, height);

    // Rear leaf-fold card, slightly lifted to echo the Viewer mark.
    canvas.save();
    canvas.translate(w * .34, h * .42);
    canvas.rotate(-0.13);
    final rear = card(-30, -27, 68, 58);
    canvas.drawRRect(
      RRect.fromRectAndRadius(rear, const Radius.circular(8)),
      line..color = accent.withValues(alpha: .42),
    );
    canvas.restore();
    canvas.save();
    canvas.translate(w * .40, h * .45);
    canvas.rotate(-0.07);
    final middle = card(-27, -25, 66, 56);
    canvas.drawRRect(
      RRect.fromRectAndRadius(middle, const Radius.circular(8)),
      line..color = accent.withValues(alpha: .68),
    );
    canvas.restore();

    final front = RRect.fromRectAndRadius(
      card(w * .36, h * .39, 68, 56),
      const Radius.circular(8),
    );
    canvas.drawRRect(front, Paint()..color = soft);
    final frontRect = front.outerRect;
    canvas.save();
    canvas.clipRRect(front);
    final mountain = Path()
      ..moveTo(frontRect.left - 2, frontRect.bottom - 6)
      ..lineTo(frontRect.left + 19, frontRect.top + 26)
      ..lineTo(frontRect.left + 31, frontRect.top + 38)
      ..lineTo(frontRect.left + 45, frontRect.top + 23)
      ..lineTo(frontRect.right + 3, frontRect.bottom - 3)
      ..close();
    canvas.drawPath(mountain, Paint()..color = accent.withValues(alpha: .82));
    final second = Path()
      ..moveTo(frontRect.left + 25, frontRect.bottom)
      ..lineTo(frontRect.left + 47, frontRect.top + 38)
      ..lineTo(frontRect.right + 3, frontRect.bottom)
      ..close();
    canvas.drawPath(second, Paint()..color = accent.withValues(alpha: .46));
    canvas.drawCircle(
      Offset(frontRect.right - 17, frontRect.top + 15),
      6.2,
      Paint()..color = accent,
    );
    canvas.restore();
    canvas.drawRRect(front, line..color = accent);
  }

  @override
  bool shouldRepaint(covariant _EmptyScenePainter oldDelegate) =>
      oldDelegate.accent != accent || oldDelegate.soft != soft;
}

class DropOverlay extends StatelessWidget {
  const DropOverlay({super.key, required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    return Positioned.fill(
      child: IgnorePointer(
        child: Padding(
          padding: const EdgeInsets.all(8),
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: const Color(0xEB12191B),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: const Color(0xFF40DCB0), width: 2),
            ),
            child: Center(
              child: Text(
                message,
                style: T.ui13.copyWith(
                  fontSize: 16,
                  color: Colors.white,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class ViewerToast extends StatelessWidget {
  const ViewerToast({
    super.key,
    required this.c,
    required this.message,
    this.onClose,
  });

  final InkColors c;
  final String message;
  final VoidCallback? onClose;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: Container(
        constraints: const BoxConstraints(maxWidth: 620),
        padding: EdgeInsets.fromLTRB(14, 8, onClose == null ? 14 : 6, 8),
        decoration: BoxDecoration(
          color: viewerToastSurface(c),
          borderRadius: BorderRadius.circular(7),
          border: Border.all(color: c.chromeLine.withValues(alpha: 0.8)),
          boxShadow: const <BoxShadow>[
            BoxShadow(
              color: Color(0x33000000),
              blurRadius: 14,
              offset: Offset(0, 3),
            ),
          ],
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Flexible(
              child: Text(
                message,
                style: T.ui12.copyWith(
                  fontSize: 12.5,
                  color: viewerToastText(c),
                  height: 1.25,
                ),
              ),
            ),
            if (onClose != null) ...[
              const SizedBox(width: 4),
              ViewerIconButton(
                c: c,
                icon: Icons.close,
                tooltip: '关闭提示',
                size: 24,
                iconSize: 13,
                onTap: onClose,
              ),
            ],
          ],
        ),
      ),
    );
  }
}
