import 'package:flutter/material.dart';
import 'package:lumaleaf_design/lumaleaf_design.dart';

import '../models.dart';
import '../state/crop_geometry.dart';
import '../state/viewer_tab.dart';
import 'viewer_widgets.dart';

class EditorSidebar extends StatefulWidget {
  const EditorSidebar({
    super.key,
    required this.c,
    required this.tab,
    required this.cropActive,
    required this.cropPixels,
    required this.onSelectInstance,
    required this.onBeginCrop,
    required this.onCancelCrop,
    required this.onApplyCrop,
    required this.onScale,
    required this.onGrayscale,
    required this.onDuplicate,
    required this.onCollapse,
  });

  final InkColors c;
  final ViewerTab tab;
  final bool cropActive;
  final CropPixels? cropPixels;
  final ValueChanged<String> onSelectInstance;
  final VoidCallback onBeginCrop;
  final VoidCallback onCancelCrop;
  final VoidCallback onApplyCrop;
  final VoidCallback onScale;
  final VoidCallback onGrayscale;
  final VoidCallback onDuplicate;
  final VoidCallback onCollapse;

  @override
  State<EditorSidebar> createState() => _EditorSidebarState();
}

class _EditorSidebarState extends State<EditorSidebar> {
  final _scroll = ScrollController();

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.c;
    final tab = widget.tab;
    final snapshot = tab.opened?.frame.snapshot;
    if (snapshot == null) return const SizedBox.shrink();
    return Container(
      width: M.sidebar,
      decoration: BoxDecoration(
        color: c.sidebar,
        border: Border(right: BorderSide(color: c.sidebarLine)),
      ),
      child: Column(
        children: [
          Container(
            height: 38,
            padding: const EdgeInsets.only(left: 13, right: 5),
            child: Row(
              children: [
                Icon(
                  widget.cropActive ? Icons.crop : Icons.tune,
                  size: 15,
                  color: c.accent,
                ),
                const SizedBox(width: 7),
                Text(
                  widget.cropActive ? '裁剪' : '编辑',
                  style: T.ui12.copyWith(
                    color: c.text,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const Spacer(),
                ViewerIconButton(
                  c: c,
                  icon: Icons.chevron_left,
                  tooltip: '收起侧栏',
                  size: 26,
                  iconSize: 17,
                  onTap: widget.onCollapse,
                ),
              ],
            ),
          ),
          HDivider(color: c.sidebarLine),
          Expanded(
            child: Scrollbar(
              controller: _scroll,
              thumbVisibility: false,
              child: SingleChildScrollView(
                controller: _scroll,
                padding: const EdgeInsets.fromLTRB(12, 13, 12, 14),
                child: widget.cropActive
                    ? _cropPanel(c, snapshot)
                    : _editPanel(c, tab, snapshot),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _sectionTitle(InkColors c, String title, {String? badge}) {
    return Padding(
      padding: const EdgeInsets.only(left: 2, top: 3, bottom: 7),
      child: Row(
        children: [
          Text(
            title,
            style: T.ui11.copyWith(
              color: c.textSecondary,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.6,
            ),
          ),
          if (badge != null) ...[
            const SizedBox(width: 6),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
              decoration: BoxDecoration(
                color: c.accentSoft,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                badge,
                style: T.numSm.copyWith(fontSize: 9, color: c.accent),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _editPanel(
    InkColors c,
    ViewerTab tab,
    ViewerSnapshotView snapshot,
  ) {
    final editable = tab.canEdit;
    final hasSelection = tab.selectedInstance != null;
    final instances = snapshot.instances;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _sectionTitle(c, '图层', badge: '${instances.length}'),
        Text(
          '后绘制的实例位于上方。选中一个图层后，可单独应用灰度或复制。',
          style: T.ui11.copyWith(color: c.textTertiary, height: 1.5),
        ),
        const SizedBox(height: 8),
        if (instances.isEmpty)
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: c.chrome,
              borderRadius: BorderRadius.circular(6),
              border: Border.all(color: c.sidebarLine),
            ),
            child: Text(
              '当前画布没有实例，可以继续导出为一个空工程。',
              style: T.ui11.copyWith(color: c.textSecondary, height: 1.45),
            ),
          )
        else
          for (final instance in instances.reversed)
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: _InstanceRow(
                c: c,
                instance: instance,
                selected: instance.id == tab.selectedInstance?.id,
                onTap: tab.busy
                    ? null
                    : () => widget.onSelectInstance(instance.id),
              ),
            ),
        const SizedBox(height: 11),
        HDivider(color: c.sidebarLine),
        const SizedBox(height: 12),
        _sectionTitle(c, '变换'),
        _SideAction(
          c: c,
          icon: Icons.crop,
          title: '裁剪画布',
          subtitle: '选择要保留的矩形区域',
          enabled: editable && !tab.busy,
          onTap: widget.onBeginCrop,
        ),
        _SideAction(
          c: c,
          icon: Icons.aspect_ratio,
          title: '调整像素尺寸',
          subtitle: '精确有理数 · 最近邻采样',
          enabled: editable && !tab.busy,
          onTap: widget.onScale,
        ),
        const SizedBox(height: 10),
        HDivider(color: c.sidebarLine),
        const SizedBox(height: 12),
        _sectionTitle(c, '色彩与结构'),
        _SideAction(
          c: c,
          icon: Icons.tonality,
          title: '灰度所选图层',
          subtitle: '仅重绑当前实例 · 保留透明度',
          enabled: editable && hasSelection && !tab.busy,
          onTap: widget.onGrayscale,
        ),
        _SideAction(
          c: c,
          icon: Icons.copy_all_outlined,
          title: '向右复制图层',
          subtitle: '共享同一资源 · 画布向右扩展',
          enabled: editable && hasSelection && !tab.busy,
          onTap: widget.onDuplicate,
        ),
        const SizedBox(height: 9),
        Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: c.chrome,
            borderRadius: BorderRadius.circular(6),
            border: Border.all(color: c.sidebarLine),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.only(top: 1),
                child: Icon(Icons.shield_outlined, size: 15, color: c.accent),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '原件保持不变',
                      style: T.ui12.copyWith(
                        color: c.text,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      '编辑只作用于当前会话。导出始终另存为新文件，不会写入已打开的源文件。',
                      style: T.ui11.copyWith(
                        color: c.textSecondary,
                        height: 1.45,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _cropPanel(InkColors c, ViewerSnapshotView snapshot) {
    final pixels = widget.cropPixels;
    final busy = widget.tab.busy;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          '选择要保留的画布区域',
          style: T.ui13.copyWith(color: c.text, fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: 6),
        Text(
          '拖动选区可移动位置，拖动边缘或四角可调整大小。裁剪作用于整个画布，应用后仍可撤销。',
          style: T.ui11.copyWith(color: c.textSecondary, height: 1.55),
        ),
        const SizedBox(height: 12),
        Container(
          padding: const EdgeInsets.all(11),
          decoration: BoxDecoration(
            color: c.chrome,
            borderRadius: BorderRadius.circular(6),
            border: Border.all(color: c.sidebarLine),
          ),
          child: Column(
            children: [
              _kv(c, '当前画布', '${snapshot.width} × ${snapshot.height} px'),
              const SizedBox(height: 8),
              _kv(
                c,
                '裁剪输出',
                pixels == null ? '—' : '${pixels.width} × ${pixels.height} px',
                strong: true,
              ),
              const SizedBox(height: 8),
              _kv(
                c,
                '起点',
                pixels == null ? '—' : '(${pixels.x}, ${pixels.y})',
              ),
              const SizedBox(height: 8),
              _kv(c, '采样', '最近邻 · 仅裁剪'),
            ],
          ),
        ),
        const SizedBox(height: 12),
        ViewerFilledButton(
          c: c,
          label: '应用裁剪',
          icon: Icons.check,
          height: 34,
          onTap: busy ? null : widget.onApplyCrop,
        ),
        const SizedBox(height: 7),
        ViewerOutlinedButton(
          c: c,
          label: '取消',
          icon: Icons.close,
          height: 32,
          padding: EdgeInsets.zero,
          onTap: busy ? null : widget.onCancelCrop,
        ),
        const SizedBox(height: 10),
        Text(
          '按 Esc 取消裁剪',
          textAlign: TextAlign.center,
          style: T.ui11.copyWith(color: c.textTertiary, height: 1.4),
        ),
        const SizedBox(height: 12),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.only(top: 1),
              child: Icon(Icons.info_outline, size: 14, color: c.accent),
            ),
            const SizedBox(width: 7),
            Expanded(
              child: Text(
                '裁剪不会补画或放大像素；落在选区外的实例会被移除。',
                style: T.ui11.copyWith(color: c.textSecondary, height: 1.45),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _kv(InkColors c, String label, String value, {bool strong = false}) {
    return Row(
      children: [
        Expanded(
          child: Text(label, style: T.ui11.copyWith(color: c.textTertiary)),
        ),
        Text(
          value,
          style: T.numSm.copyWith(
            color: strong ? c.accent : c.text,
            fontWeight: strong ? FontWeight.w600 : FontWeight.w500,
          ),
        ),
      ],
    );
  }
}

class _InstanceRow extends StatelessWidget {
  const _InstanceRow({
    required this.c,
    required this.instance,
    required this.selected,
    required this.onTap,
  });

  final InkColors c;
  final ViewerInstanceInfo instance;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(6),
        hoverColor: c.hover,
        child: Ink(
          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 6),
          decoration: BoxDecoration(
            color: selected ? c.accentSoft : c.chrome.withValues(alpha: 0.55),
            borderRadius: BorderRadius.circular(6),
            border: Border.all(
              color: selected ? c.accent.withValues(alpha: 0.55) : c.sidebarLine,
            ),
          ),
          child: Row(
            children: [
              Container(
                width: 24,
                height: 24,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: selected ? c.solid : c.surface,
                  borderRadius: BorderRadius.circular(4),
                  border: Border.all(
                    color: selected ? c.solid : c.chromeLine,
                  ),
                ),
                child: Text(
                  '${instance.order + 1}',
                  style: T.numSm.copyWith(
                    fontSize: 9.5,
                    fontWeight: FontWeight.w700,
                    color: selected ? Colors.white : c.textSecondary,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      instance.id,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: T.numSm.copyWith(
                        color: c.text,
                        fontWeight: FontWeight.w600,
                        fontSize: 10.8,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${instance.resource} · (${instance.x}, ${instance.y})',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: T.ui11.copyWith(
                        fontSize: 10.5,
                        color: c.textTertiary,
                      ),
                    ),
                  ],
                ),
              ),
              if (selected)
                Padding(
                  padding: const EdgeInsets.only(left: 5),
                  child: Icon(Icons.check_circle, size: 14, color: c.accent),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SideAction extends StatelessWidget {
  const _SideAction({
    required this.c,
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.enabled,
    required this.onTap,
  });

  final InkColors c;
  final IconData icon;
  final String title;
  final String subtitle;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 2),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: enabled ? onTap : null,
          borderRadius: BorderRadius.circular(6),
          hoverColor: c.hover,
          child: Ink(
            padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 7),
            child: Row(
              children: [
                Container(
                  width: 28,
                  height: 28,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: enabled ? c.accentSoft : c.chrome,
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Icon(
                    icon,
                    size: 15,
                    color: enabled
                        ? c.accent
                        : c.textTertiary.withValues(alpha: 0.5),
                  ),
                ),
                const SizedBox(width: 9),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: T.ui12.copyWith(
                          color: enabled
                              ? c.text
                              : c.textTertiary.withValues(alpha: 0.6),
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        subtitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: T.ui11.copyWith(
                          fontSize: 10.3,
                          color: enabled
                              ? c.textTertiary
                              : c.textTertiary.withValues(alpha: 0.5),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
