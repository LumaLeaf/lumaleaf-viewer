import 'package:flutter/material.dart';
import 'package:lumaleaf_design/lumaleaf_design.dart';
import 'package:window_manager/window_manager.dart';

import '../models.dart';
import '../state/canvas_controller.dart';
import '../state/viewer_tab.dart';
import 'viewer_theme.dart';
import 'viewer_widgets.dart';

class ViewerTitleBar extends StatelessWidget {
  const ViewerTitleBar({
    super.key,
    required this.c,
    required this.dark,
    required this.home,
    this.titles = const <String>[],
    this.formats = const <ViewerSourceFormat>[],
    this.dirty = const <bool>[],
    this.active = 0,
    this.hasWindowControls = true,
    this.maximized = false,
    this.onSelect,
    this.onClose,
    this.onTabMenu,
    this.onHome,
    this.onAdd,
    this.onToggleDark,
    this.onSettings,
    this.onMinimize,
    this.onMaximize,
    this.onWindowClose,
  });

  final InkColors c;
  final bool dark;
  final bool home;
  final List<String> titles;
  final List<ViewerSourceFormat> formats;
  final List<bool> dirty;
  final int active;
  final bool hasWindowControls;
  final bool maximized;
  final ValueChanged<int>? onSelect;
  final ValueChanged<int>? onClose;
  final void Function(int index, Offset globalPosition)? onTabMenu;
  final VoidCallback? onHome;
  final VoidCallback? onAdd;
  final VoidCallback? onToggleDark;
  final VoidCallback? onSettings;
  final VoidCallback? onMinimize;
  final VoidCallback? onMaximize;
  final VoidCallback? onWindowClose;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onPanStart: hasWindowControls
          ? (_) => windowManager.startDragging()
          : null,
      child: Material(
        color: home ? c.surface : c.chrome,
        child: Container(
          height: home ? 62 : 44,
          decoration: BoxDecoration(
            border: Border(bottom: BorderSide(color: c.chromeLine)),
          ),
          child: home ? _homeBar() : _tabsBar(),
        ),
      ),
    );
  }

  Widget _homeBar() {
    return Padding(
      padding: const EdgeInsets.only(left: 26, right: 4),
      child: Row(
        children: [
          BrandMark(size: 33, accent: viewerMarkAccent(c.isDarkLike)),
          const SizedBox(width: 10),
          Text(
            'LumaLeaf',
            style: T.ui12.copyWith(
              fontWeight: FontWeight.w700,
              fontSize: 22,
              letterSpacing: -1,
              color: c.text,
            ),
          ),
          const SizedBox(width: 9),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
            decoration: BoxDecoration(
              color: c.accentSoft,
              borderRadius: BorderRadius.circular(5),
            ),
            child: Text(
              'Viewer',
              style: T.ui11.copyWith(
                color: c.accent,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.3,
              ),
            ),
          ),
          const Spacer(),
          ViewerIconButton(
            c: c,
            icon: dark ? Icons.light_mode_outlined : Icons.dark_mode_outlined,
            tooltip: dark ? '切换到浅色外观' : '切换到深色外观',
            onTap: onToggleDark,
          ),
          const SizedBox(width: 3),
          ViewerIconButton(
            c: c,
            icon: Icons.settings_outlined,
            tooltip: '设置与快捷键',
            onTap: onSettings,
          ),
          if (hasWindowControls) ...[
            const SizedBox(width: 10),
            _windowButtons(height: 62),
          ],
        ],
      ),
    );
  }

  Widget _tabsBar() {
    return Row(
      children: [
        const SizedBox(width: 6),
        ViewerIconButton(
          c: c,
          icon: Icons.home_outlined,
          tooltip: '主页',
          onTap: onHome,
        ),
        const SizedBox(width: 6),
        Expanded(
          child: ViewerTabStrip(
            c: c,
            titles: titles,
            formats: formats,
            dirty: dirty,
            active: active,
            onSelect: onSelect,
            onClose: onClose,
            onTabMenu: onTabMenu,
            onAdd: onAdd,
          ),
        ),
        ViewerIconButton(
          c: c,
          icon: dark ? Icons.light_mode_outlined : Icons.dark_mode_outlined,
          tooltip: dark ? '切换到浅色外观' : '切换到深色外观',
          onTap: onToggleDark,
        ),
        if (hasWindowControls) ...[
          const SizedBox(width: 8),
          _windowButtons(height: 44),
        ] else
          const SizedBox(width: 8),
      ],
    );
  }

  Widget _windowButtons({required double height}) {
    return Row(
      children: [
        VerticalDivider(
          width: 20,
          indent: height * .26,
          endIndent: height * .26,
          color: c.chromeLine,
        ),
        _WindowButton(
          c: c,
          icon: Icons.remove,
          tooltip: '最小化',
          height: height,
          onTap: onMinimize,
        ),
        _WindowButton(
          c: c,
          icon: maximized ? Icons.filter_none : Icons.crop_square,
          tooltip: maximized ? '还原' : '最大化',
          height: height,
          onTap: onMaximize,
        ),
        _WindowButton(
          c: c,
          icon: Icons.close,
          tooltip: '关闭窗口',
          height: height,
          close: true,
          onTap: onWindowClose,
        ),
      ],
    );
  }
}

extension on InkColors {
  bool get isDarkLike => surface.computeLuminance() < .4;
}

class _WindowButton extends StatelessWidget {
  const _WindowButton({
    required this.c,
    required this.icon,
    required this.tooltip,
    required this.height,
    required this.onTap,
    this.close = false,
  });

  final InkColors c;
  final IconData icon;
  final String tooltip;
  final double height;
  final VoidCallback? onTap;
  final bool close;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Semantics(
        button: true,
        label: tooltip,
        child: SizedBox(
          width: 42,
          height: height,
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              onTap: onTap,
              hoverColor: close ? const Color(0xFFC42B1C) : c.hover,
              highlightColor: close ? const Color(0xFFA9271A) : c.pressed,
              child: Ink(
                height: height,
                child: Icon(
                  icon,
                  size: close ? 14 : 13,
                  color: c.textSecondary,
                  fill: close ? 1 : 0,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class ViewerTabStrip extends StatelessWidget {
  const ViewerTabStrip({
    super.key,
    required this.c,
    required this.titles,
    required this.formats,
    required this.dirty,
    required this.active,
    this.onSelect,
    this.onClose,
    this.onTabMenu,
    this.onAdd,
  });

  final InkColors c;
  final List<String> titles;
  final List<ViewerSourceFormat> formats;
  final List<bool> dirty;
  final int active;
  final ValueChanged<int>? onSelect;
  final ValueChanged<int>? onClose;
  final void Function(int index, Offset globalPosition)? onTabMenu;
  final VoidCallback? onAdd;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final addWidth = onAdd == null ? 0.0 : 32.0;
        final roomForTabs = (constraints.maxWidth - addWidth).clamp(0.0, double.infinity);
        final minWidth = 118.0;
        final overflow = titles.isNotEmpty && titles.length * minWidth > roomForTabs;
        final overflowWidth = overflow ? 30.0 : 0.0;
        final room = (roomForTabs - overflowWidth).clamp(0.0, double.infinity);
        final visibleCount = overflow
            ? ((room - 30) / minWidth).floor().clamp(1, titles.length)
            : titles.length;
        final first = visibleCount == 0
            ? 0
            : (active - visibleCount + 1).clamp(0, titles.length - visibleCount);
        final tabWidth = visibleCount == 0
            ? 0.0
            : (room / visibleCount).clamp(60.0, 214.0);
        return SizedBox(
          height: 44,
          child: Row(
            children: [
              for (var i = first; i < first + visibleCount; i++)
                SizedBox(
                  width: tabWidth,
                  child: _TabItem(
                    c: c,
                    title: titles[i],
                    format: formats.elementAtOrNull(i) ?? ViewerSourceFormat.unknown,
                    dirty: dirty.elementAtOrNull(i) ?? false,
                    selected: active == i,
                    onSelect: onSelect == null ? null : () => onSelect!(i),
                    onClose: onClose == null ? null : () => onClose!(i),
                    onMenu: onTabMenu == null
                        ? null
                        : (position) => onTabMenu!(i, position),
                  ),
                ),
              if (overflow)
                PopupMenuButton<int>(
                  tooltip: '所有标签',
                  color: c.surface,
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(maxWidth: 300, maxHeight: 360),
                  icon: Icon(Icons.expand_more, size: 18, color: c.textSecondary),
                  onSelected: onSelect,
                  itemBuilder: (_) => [
                    for (var i = 0; i < titles.length; i++)
                      PopupMenuItem<int>(
                        value: i,
                        height: 36,
                        child: Row(
                          children: [
                            SizedBox(
                              width: 22,
                              child: i == active
                                  ? Icon(Icons.check, size: 15, color: c.accent)
                                  : null,
                            ),
                            Icon(
                              formatIcon(formats.elementAtOrNull(i)),
                              size: 14,
                              color: i == active ? c.accent : c.textSecondary,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                titles[i],
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: T.ui12.copyWith(
                                  color: c.text,
                                  fontWeight: i == active
                                      ? FontWeight.w600
                                      : FontWeight.w400,
                                ),
                              ),
                            ),
                            if (dirty.elementAtOrNull(i) == true)
                              _DirtyDot(c: c),
                          ],
                        ),
                      ),
                  ],
                ),
              if (onAdd != null && constraints.maxWidth >= 70) ...[
                const SizedBox(width: 2),
                ViewerIconButton(
                  c: c,
                  icon: Icons.add,
                  tooltip: '打开图片 (Ctrl+O)',
                  size: 28,
                  iconSize: 17,
                  onTap: onAdd,
                ),
              ],
            ],
          ),
        );
      },
    );
  }
}

IconData formatIcon(ViewerSourceFormat? format) => switch (format) {
  ViewerSourceFormat.qwir || ViewerSourceFormat.qwb => Icons.layers_outlined,
  _ => Icons.image_outlined,
};

class _DirtyDot extends StatelessWidget {
  const _DirtyDot({required this.c});
  final InkColors c;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: '有未导出的更改',
      child: Container(
        width: 6,
        height: 6,
        margin: const EdgeInsets.symmetric(horizontal: 5),
        decoration: BoxDecoration(color: c.accent, shape: BoxShape.circle),
      ),
    );
  }
}

class _TabItem extends StatelessWidget {
  const _TabItem({
    required this.c,
    required this.title,
    required this.format,
    required this.dirty,
    required this.selected,
    required this.onSelect,
    required this.onClose,
    required this.onMenu,
  });

  final InkColors c;
  final String title;
  final ViewerSourceFormat format;
  final bool dirty;
  final bool selected;
  final VoidCallback? onSelect;
  final VoidCallback? onClose;
  final ValueChanged<Offset>? onMenu;

  @override
  Widget build(BuildContext context) {
    final foreground = selected ? c.text : c.textSecondary;
    return Padding(
      padding: const EdgeInsets.only(top: 5, right: 3),
      child: Material(
        color: selected ? c.surface : c.chrome,
        clipBehavior: Clip.antiAlias,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(7)),
        ),
        child: GestureDetector(
          onTertiaryTapUp: onClose == null ? null : (_) => onClose!(),
          onSecondaryTapDown: onMenu == null
              ? null
              : (details) => onMenu!(details.globalPosition),
          child: Semantics(
            selected: selected,
            button: true,
            label: title,
            child: InkWell(
              onTap: onSelect,
              hoverColor: selected ? Colors.transparent : c.hover,
              highlightColor: selected ? Colors.transparent : c.pressed,
              child: Ink(
                decoration: BoxDecoration(
                  border: Border(
                    top: BorderSide(
                      width: 2,
                      color: selected ? c.accent : Colors.transparent,
                    ),
                  ),
                ),
                padding: const EdgeInsets.only(left: 10, right: 4),
                child: Row(
                  children: [
                    Icon(
                      formatIcon(format),
                      size: 15,
                      color: selected ? c.accent : c.textTertiary,
                    ),
                    const SizedBox(width: 7),
                    Expanded(
                      child: Tooltip(
                        message: title,
                        child: Text(
                          title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: T.ui12.copyWith(
                            fontSize: 12.5,
                            color: foreground,
                            fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
                          ),
                        ),
                      ),
                    ),
                    if (dirty) _DirtyDot(c: c),
                    if (onClose != null)
                      Tooltip(
                        message: '关闭标签',
                        child: Material(
                          color: Colors.transparent,
                          child: InkWell(
                            onTap: onClose,
                            borderRadius: BorderRadius.circular(4),
                            hoverColor: c.hover,
                            child: SizedBox(
                              width: 22,
                              height: 22,
                              child: Icon(
                                Icons.close,
                                size: 13,
                                color: selected ? c.textSecondary : c.textTertiary,
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class ViewerToolbar extends StatelessWidget {
  const ViewerToolbar({
    super.key,
    required this.c,
    required this.tab,
    required this.canvas,
    required this.sidebarOpen,
    required this.handTool,
    required this.cropActive,
    required this.onToggleSidebar,
    required this.onZoomOut,
    required this.onZoomIn,
    required this.onFit,
    required this.onActual,
    required this.onPickZoom,
    required this.onToggleHand,
    required this.onToggleOriginal,
    required this.onUndo,
    required this.onRotateLeft,
    required this.onRotateRight,
    required this.onBeginCrop,
    required this.onExport,
    required this.onProperties,
    required this.onShortcuts,
    required this.onFocus,
  });

  final InkColors c;
  final ViewerTab tab;
  final ViewerCanvasController canvas;
  final bool sidebarOpen;
  final bool handTool;
  final bool cropActive;
  final VoidCallback onToggleSidebar;
  final VoidCallback onZoomOut;
  final VoidCallback onZoomIn;
  final VoidCallback onFit;
  final VoidCallback onActual;
  final ValueChanged<double> onPickZoom;
  final VoidCallback onToggleHand;
  final VoidCallback onToggleOriginal;
  final VoidCallback onUndo;
  final VoidCallback onRotateLeft;
  final VoidCallback onRotateRight;
  final VoidCallback onBeginCrop;
  final VoidCallback onExport;
  final VoidCallback onProperties;
  final VoidCallback onShortcuts;
  final VoidCallback onFocus;

  @override
  Widget build(BuildContext context) {
    final editable = tab.canEdit && !cropActive;
    final exportEnabled =
        !tab.loading &&
        !tab.failed &&
        !tab.busy &&
        !cropActive &&
        !tab.showingOriginal &&
        tab.document != null;
    return Container(
      height: M.toolbar,
      color: c.chrome,
      padding: const EdgeInsets.symmetric(horizontal: 8),
      child: Row(
        children: [
          ViewerIconButton(
            c: c,
            icon: Icons.view_sidebar_outlined,
            tooltip: sidebarOpen ? '收起编辑侧栏' : '展开编辑侧栏',
            active: sidebarOpen,
            onTap: onToggleSidebar,
          ),
          VDivider(color: c.chromeLine),
          ViewerIconButton(
            c: c,
            icon: Icons.remove,
            tooltip: '缩小 (Ctrl+-)',
            iconSize: 15,
            enabled: tab.opened != null,
            onTap: onZoomOut,
          ),
          PopupMenuButton<double>(
            tooltip: '选择缩放比例',
            padding: EdgeInsets.zero,
            position: PopupMenuPosition.under,
            color: c.surface,
            onSelected: onPickZoom,
            itemBuilder: (_) => [
              for (final value in const <double>[0.25, 0.5, 1, 2, 4])
                PopupMenuItem<double>(
                  value: value,
                  height: 32,
                  child: Text(
                    formatZoomPercent(value),
                    style: T.numSm.copyWith(
                      color: (value - 1).abs() < .001 ? c.accent : c.text,
                    ),
                  ),
                ),
            ],
            child: Container(
              width: 56,
              height: 26,
              alignment: Alignment.center,
              child: Text(
                formatZoomPercent(canvas.zoom),
                style: T.num.copyWith(color: c.text, fontWeight: FontWeight.w600),
              ),
            ),
          ),
          ViewerIconButton(
            c: c,
            icon: Icons.add,
            tooltip: '放大 (Ctrl+=)',
            iconSize: 15,
            enabled: tab.opened != null,
            onTap: onZoomIn,
          ),
          const SizedBox(width: 4),
          ViewerTextButton(
            c: c,
            label: '适应',
            active: canvas.fitted,
            enabled: tab.opened != null,
            onTap: onFit,
          ),
          ViewerTextButton(
            c: c,
            label: '100%',
            active: canvas.isActual,
            enabled: tab.opened != null,
            mono: true,
            onTap: onActual,
          ),
          VDivider(color: c.chromeLine),
          ViewerIconButton(
            c: c,
            icon: Icons.pan_tool_outlined,
            tooltip: '抓手工具 (H，或按住空格拖动画布)',
            active: handTool,
            enabled: editable,
            onTap: onToggleHand,
          ),
          ViewerTextButton(
            c: c,
            label: '原图',
            active: tab.showingOriginal,
            enabled: tab.canCompare && !cropActive,
            padding: const EdgeInsets.symmetric(horizontal: 8),
            onTap: onToggleOriginal,
          ),
          VDivider(color: c.chromeLine),
          ViewerIconButton(
            c: c,
            icon: Icons.undo,
            tooltip: '撤销上一步 (Ctrl+Z)',
            enabled: tab.canUndo && !cropActive,
            onTap: onUndo,
          ),
          ViewerIconButton(
            c: c,
            icon: Icons.rotate_left,
            tooltip: '向左旋转 90°',
            enabled: editable && tab.opened != null,
            onTap: onRotateLeft,
          ),
          ViewerIconButton(
            c: c,
            icon: Icons.rotate_right,
            tooltip: '向右旋转 90°',
            enabled: editable && tab.opened != null,
            onTap: onRotateRight,
          ),
          ViewerIconButton(
            c: c,
            icon: Icons.crop,
            tooltip: '裁剪画布',
            active: cropActive,
            enabled: editable && tab.opened != null,
            onTap: onBeginCrop,
          ),
          const Spacer(),
          ViewerFilledButton(
            c: c,
            label: '导出',
            icon: Icons.file_download_outlined,
            height: 30,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            onTap: exportEnabled ? onExport : null,
          ),
          const SizedBox(width: 2),
          PopupMenuButton<String>(
            tooltip: '更多',
            padding: EdgeInsets.zero,
            color: c.surface,
            position: PopupMenuPosition.under,
            onSelected: (value) {
              switch (value) {
                case 'properties':
                  onProperties();
                case 'shortcuts':
                  onShortcuts();
                case 'focus':
                  onFocus();
              }
            },
            itemBuilder: (_) => [
              _menuItem('properties', Icons.info_outline, '图片属性与诊断'),
              _menuItem('shortcuts', Icons.keyboard_outlined, '键盘快捷键', 'F1'),
              _menuItem('focus', Icons.fullscreen, '专注查看', 'F11'),
            ],
            icon: Icon(Icons.more_horiz, size: 18, color: c.textSecondary),
          ),
        ],
      ),
    );
  }

  PopupMenuItem<String> _menuItem(
    String value,
    IconData icon,
    String label, [
    String? shortcut,
  ]) {
    return PopupMenuItem<String>(
      value: value,
      height: 34,
      child: Row(
        children: [
          Icon(icon, size: 15, color: c.textSecondary),
          const SizedBox(width: 9),
          Expanded(child: Text(label, style: T.ui12.copyWith(color: c.text))),
          if (shortcut != null) ...[
            const SizedBox(width: 16),
            Text(shortcut, style: T.numSm.copyWith(color: c.textTertiary)),
          ],
        ],
      ),
    );
  }
}

class ViewerStatusBar extends StatelessWidget {
  const ViewerStatusBar({
    super.key,
    required this.c,
    required this.tab,
    required this.cropActive,
  });

  final InkColors c;
  final ViewerTab tab;
  final bool cropActive;

  @override
  Widget build(BuildContext context) {
    final snapshot = tab.opened?.frame.snapshot;
    if (snapshot == null) return const SizedBox(height: 26);
    final source = snapshot.diagnostics.source;
    String note;
    Color noteColor;
    if (cropActive) {
      note = '裁剪模式 · 拖动选区或边缘';
      noteColor = c.accent;
    } else if (tab.showingOriginal) {
      note = '正在查看原图';
      noteColor = c.accent;
    } else if (tab.isDirty) {
      note = '有未导出的更改';
      noteColor = c.accent;
    } else if (tab.lastExportPath != null) {
      note = '已导出 ${fileNameOf(tab.lastExportPath!)}';
      noteColor = c.textSecondary;
    } else if (snapshot.diagnostics.lossySource) {
      note = 'JPEG 有损来源';
      noteColor = viewerWarningText(c);
    } else {
      note = '原件未改动';
      noteColor = c.textTertiary;
    }
    return Container(
      height: M.statusBar,
      color: c.chrome,
      padding: const EdgeInsets.symmetric(horizontal: 10),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
            decoration: BoxDecoration(
              border: Border.all(color: c.chromeLine),
              borderRadius: BorderRadius.circular(3),
            ),
            child: Text(
              source.badge,
              style: T.numSm.copyWith(
                fontSize: 8.5,
                color: c.textSecondary,
                height: 1.1,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          const SizedBox(width: 7),
          Flexible(
            child: Text(
              tab.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: T.ui11.copyWith(color: c.textTertiary),
            ),
          ),
          const SizedBox(width: 9),
          _dot(),
          const SizedBox(width: 9),
          Text(note, style: T.ui11.copyWith(color: noteColor)),
          const Spacer(),
          Text(
            '${snapshot.width} × ${snapshot.height} px',
            style: T.numSm.copyWith(color: c.textSecondary),
          ),
          const SizedBox(width: 14),
          Text(
            formatBytes(tab.opened!.fileSize),
            style: T.numSm.copyWith(color: c.textTertiary),
          ),
        ],
      ),
    );
  }

  Widget _dot() => Container(
    width: 3,
    height: 3,
    decoration: BoxDecoration(color: c.textTertiary, shape: BoxShape.circle),
  );
}
