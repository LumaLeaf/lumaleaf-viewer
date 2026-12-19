import 'package:flutter/material.dart';
import 'package:lumaleaf_design/lumaleaf_design.dart';

import '../models.dart';
import '../persistence.dart';
import 'chrome.dart';
import 'dialogs.dart';
import 'viewer_theme.dart';
import 'viewer_widgets.dart';

class HomeView extends StatefulWidget {
  const HomeView({
    super.key,
    required this.c,
    required this.recents,
    required this.onOpenPicker,
    required this.onOpenPath,
    required this.onRemoveRecent,
    required this.onClearRecents,
    required this.onOpenShortcuts,
    required this.onOpenSettings,
    this.openError,
    this.onDismissError,
    this.opening = false,
    this.now,
  });

  final InkColors c;
  final List<RecentImage> recents;
  final VoidCallback onOpenPicker;
  final ValueChanged<String> onOpenPath;
  final ValueChanged<String> onRemoveRecent;
  final VoidCallback onClearRecents;
  final VoidCallback onOpenShortcuts;
  final VoidCallback onOpenSettings;
  final String? openError;
  final VoidCallback? onDismissError;
  final bool opening;
  final DateTime Function()? now;

  @override
  State<HomeView> createState() => HomeViewState();
}

class HomeViewState extends State<HomeView> {
  final _query = TextEditingController();
  final _searchFocus = FocusNode();
  final _recentsScroll = ScrollController();
  bool _searching = false;

  @override
  void initState() {
    super.initState();
    _query.addListener(_changed);
    _searchFocus.addListener(_focusChanged);
  }

  @override
  void dispose() {
    _query.removeListener(_changed);
    _searchFocus.removeListener(_focusChanged);
    _query.dispose();
    _searchFocus.dispose();
    _recentsScroll.dispose();
    super.dispose();
  }

  void _changed() => setState(() {});

  void _focusChanged() {
    if (mounted) setState(() {});
  }

  /// Invoked by the screen's Ctrl+K shortcut.
  void focusSearch() {
    setState(() => _searching = true);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _searchFocus.requestFocus();
    });
  }

  void _toggleSearch() {
    if (_searching) {
      _query.clear();
      _searchFocus.unfocus();
      setState(() => _searching = false);
    } else {
      focusSearch();
    }
  }

  List<RecentImage> get _matches {
    final q = _query.text.trim().toLowerCase();
    if (q.isEmpty) return widget.recents;
    return [
      for (final entry in widget.recents)
        if (entry.title.toLowerCase().contains(q) ||
            entry.path.toLowerCase().contains(q))
          entry,
    ];
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.c;
    return ColoredBox(
      color: c.surface,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final compact = constraints.maxWidth < 860;
          final gap = compact ? 24.0 : (constraints.maxWidth < 1120 ? 36.0 : 54.0);
          final body = compact
              ? Column(
                  children: [
                    Expanded(child: _recentsPane(c)),
                    SizedBox(height: gap),
                    SizedBox(height: 360, child: _dropPane(c)),
                  ],
                )
              : Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(flex: 5, child: _recentsPane(c)),
                    SizedBox(width: gap),
                    Expanded(flex: 6, child: _dropPane(c)),
                  ],
                );
          return Padding(
            padding: EdgeInsets.fromLTRB(
              constraints.maxWidth < 1000 ? 28 : 54,
              22,
              constraints.maxWidth < 1000 ? 28 : 54,
              8,
            ),
            child: Column(
              children: [
                Expanded(child: body),
                const SizedBox(height: 10),
                _footer(c),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _recentsPane(InkColors c) {
    final matches = _matches;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '最近查看',
                    style: T.ui20.copyWith(
                      fontSize: 22,
                      fontWeight: FontWeight.w700,
                      color: c.text,
                      letterSpacing: -0.3,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    widget.recents.isEmpty
                        ? '打开过的图片会出现在这里，方便继续查看。'
                        : '记录只保留在这台电脑上',
                    style: T.ui12.copyWith(color: c.textSecondary),
                  ),
                ],
              ),
            ),
            if (widget.recents.isNotEmpty) ...[
              ViewerIconButton(
                c: c,
                icon: Icons.search,
                tooltip: '搜索最近图片 (Ctrl+K)',
                active: _searching,
                onTap: _toggleSearch,
              ),
              PopupMenuButton<String>(
                tooltip: '最近记录选项',
                padding: EdgeInsets.zero,
                color: c.surface,
                position: PopupMenuPosition.under,
                onSelected: (value) {
                  if (value == 'clear') widget.onClearRecents();
                },
                itemBuilder: (_) => [
                  PopupMenuItem<String>(
                    value: 'clear',
                    height: 34,
                    child: Row(
                      children: [
                        Icon(Icons.delete_sweep_outlined, size: 15, color: c.textSecondary),
                        const SizedBox(width: 8),
                        Text('清除最近记录', style: T.ui12.copyWith(color: c.text)),
                      ],
                    ),
                  ),
                ],
                icon: Icon(Icons.more_horiz, size: 18, color: c.textSecondary),
                style: IconButton.styleFrom(
                  fixedSize: const Size(28, 28),
                  minimumSize: Size.zero,
                  padding: EdgeInsets.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
              ),
            ],
          ],
        ),
        if (_searching) ...[
          const SizedBox(height: 12),
          SizedBox(
            height: 34,
            child: TextField(
              controller: _query,
              focusNode: _searchFocus,
              autofocus: true,
              style: T.ui12.copyWith(color: c.text),
              decoration: viewerInputDecoration(
                c,
                hint: '搜索文件名或路径',
              ).copyWith(
                prefixIcon: Icon(Icons.search, size: 16, color: c.textTertiary),
                prefixIconConstraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                suffixIcon: _query.text.isEmpty
                    ? null
                    : ViewerIconButton(
                        c: c,
                        icon: Icons.close,
                        tooltip: '清空搜索',
                        size: 24,
                        iconSize: 13,
                        onTap: _query.clear,
                      ),
                suffixIconConstraints: const BoxConstraints(minWidth: 28, minHeight: 28),
              ),
              onSubmitted: (_) {
                if (matches.length == 1) widget.onOpenPath(matches.single.path);
              },
            ),
          ),
        ],
        const SizedBox(height: 13),
        Expanded(
          child: widget.recents.isEmpty
              ? _emptyRecents(c)
              : matches.isEmpty
              ? _noMatches(c)
              : Scrollbar(
                  controller: _recentsScroll,
                  child: ListView.separated(
                    controller: _recentsScroll,
                    padding: const EdgeInsets.only(right: 6, bottom: 8),
                    itemCount: matches.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 7),
                    itemBuilder: (_, index) {
                      final entry = matches[index];
                      return _RecentRow(
                        key: ValueKey<String>(entry.path),
                        c: c,
                        entry: entry,
                        now: widget.now?.call(),
                        onOpen: () => widget.onOpenPath(entry.path),
                        onRemove: () => widget.onRemoveRecent(entry.path),
                      );
                    },
                  ),
                ),
        ),
      ],
    );
  }

  Widget _emptyRecents(InkColors c) {
    return Center(
      child: Container(
        constraints: const BoxConstraints(maxWidth: 370),
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
        decoration: BoxDecoration(
          color: c.chrome.withValues(alpha: 0.5),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: c.chromeLine),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 44,
              height: 44,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: c.accentSoft,
                shape: BoxShape.circle,
              ),
              child: Icon(Icons.history, size: 21, color: c.accent),
            ),
            const SizedBox(height: 12),
            Text(
              '还没有最近查看的图片',
              style: T.ui13.copyWith(color: c.text, fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 5),
            Text(
              '打开一张图片后，入口、尺寸和查看时间会保留在这里。',
              textAlign: TextAlign.center,
              style: T.ui11.copyWith(color: c.textSecondary, height: 1.5),
            ),
          ],
        ),
      ),
    );
  }

  Widget _noMatches(InkColors c) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.search_off, size: 27, color: c.textTertiary),
          const SizedBox(height: 8),
          Text(
            '没有匹配“${_query.text.trim()}”的最近图片',
            style: T.ui12.copyWith(color: c.textSecondary),
          ),
        ],
      ),
    );
  }

  Widget _dropPane(InkColors c) {
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 540, maxHeight: 440),
        child: Container(
          decoration: BoxDecoration(
            color: c.surface,
            borderRadius: BorderRadius.circular(12),
            boxShadow: [
              BoxShadow(
                color: c.surface.computeLuminance() < .4
                    ? const Color(0x30000000)
                    : const Color(0x14000000),
                blurRadius: 22,
                offset: const Offset(0, 6),
              ),
            ],
          ),
          child: CustomPaint(
            painter: DashedRectPainter(color: c.chromeLine, radius: 12),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 24),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 66,
                    height: 66,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: c.accentSoft,
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      Icons.photo_library_outlined,
                      size: 29,
                      color: c.accent,
                    ),
                  ),
                  const SizedBox(height: 15),
                  Text(
                    '把图片拖到这里',
                    style: T.ui20.copyWith(
                      fontSize: 21,
                      fontWeight: FontWeight.w700,
                      color: c.text,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    '查看细节、裁剪与旋转，原件保持不变。',
                    textAlign: TextAlign.center,
                    style: T.ui13.copyWith(
                      color: c.textSecondary,
                      height: 1.5,
                    ),
                  ),
                  const SizedBox(height: 17),
                  ViewerFilledButton(
                    c: c,
                    label: widget.opening ? '正在打开…' : '选择图片…',
                    icon: Icons.folder_open_outlined,
                    height: 40,
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    onTap: widget.opening ? null : widget.onOpenPicker,
                  ),
                  const SizedBox(height: 11),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      KeyCap(label: 'Ctrl O', c: c),
                      const SizedBox(width: 7),
                      Text(
                        '也可以从左侧最近记录继续',
                        style: T.ui11.copyWith(color: c.textTertiary),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Container(width: 46, height: 1, color: c.chromeLine),
                  const SizedBox(height: 12),
                  Wrap(
                    alignment: WrapAlignment.center,
                    spacing: 5,
                    runSpacing: 4,
                    children: [
                      Icon(Icons.image_outlined, size: 13, color: c.textTertiary),
                      Text(
                        '支持静态 8 位 PNG · 8 位 JPEG · QWIR / QWB 工程',
                        textAlign: TextAlign.center,
                        style: T.ui11.copyWith(color: c.textTertiary),
                      ),
                    ],
                  ),
                  if (widget.openError != null) ...[
                    const SizedBox(height: 13),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.fromLTRB(10, 8, 4, 8),
                      decoration: BoxDecoration(
                        color: viewerDangerSurface(c),
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(
                          color: viewerDangerText(c).withValues(alpha: 0.22),
                        ),
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Padding(
                            padding: const EdgeInsets.only(top: 1),
                            child: Icon(
                              Icons.error_outline,
                              size: 15,
                              color: viewerDangerText(c),
                            ),
                          ),
                          const SizedBox(width: 7),
                          Expanded(
                            child: Text(
                              widget.openError!,
                              style: T.ui11.copyWith(
                                color: viewerDangerText(c),
                                height: 1.45,
                              ),
                            ),
                          ),
                          ViewerIconButton(
                            c: c,
                            icon: Icons.close,
                            tooltip: '关闭错误提示',
                            size: 24,
                            iconSize: 13,
                            onTap: widget.onDismissError,
                          ),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _footer(InkColors c) {
    return Row(
      children: [
        Icon(Icons.lock_outline, size: 12, color: c.textTertiary),
        const SizedBox(width: 5),
        Text(
          '本地处理 · 无需账户 · 不上传图片',
          style: T.ui11.copyWith(color: c.textTertiary),
        ),
        const Spacer(),
        KeyCap(label: 'Ctrl O', c: c),
        const SizedBox(width: 5),
        Text('打开', style: T.ui11.copyWith(color: c.textTertiary)),
        const SizedBox(width: 12),
        KeyCap(label: 'F1', c: c),
        const SizedBox(width: 5),
        Text('快捷键', style: T.ui11.copyWith(color: c.textTertiary)),
        const SizedBox(width: 12),
        KeyCap(label: 'Ctrl K', c: c),
        const SizedBox(width: 5),
        Text('搜索', style: T.ui11.copyWith(color: c.textTertiary)),
      ],
    );
  }
}

class _RecentRow extends StatelessWidget {
  const _RecentRow({
    super.key,
    required this.c,
    required this.entry,
    required this.onOpen,
    required this.onRemove,
    this.now,
  });

  final InkColors c;
  final RecentImage entry;
  final DateTime? now;
  final VoidCallback onOpen;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onOpen,
        borderRadius: BorderRadius.circular(6),
        hoverColor: c.hover,
        child: Ink(
          padding: const EdgeInsets.fromLTRB(10, 8, 5, 8),
          decoration: BoxDecoration(
            color: c.surface,
            borderRadius: BorderRadius.circular(6),
            border: Border.all(color: c.chromeLine),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: .035),
                blurRadius: 4,
                offset: const Offset(0, 1),
              ),
            ],
          ),
          child: Row(
            children: [
              Container(
                width: 40,
                height: 40,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: c.accentSoft,
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      formatIcon(entry.source),
                      size: 15,
                      color: c.accent,
                    ),
                    const SizedBox(height: 1),
                    Text(
                      entry.source.badge,
                      style: T.numSm.copyWith(
                        fontSize: 8,
                        height: 1.05,
                        fontWeight: FontWeight.w700,
                        color: c.accent,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      entry.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: T.ui13.copyWith(
                        color: c.text,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      entry.width > 0 && entry.height > 0
                          ? '${entry.width} × ${entry.height} px · ${humanAge(entry.updatedAt, now: now)}'
                          : humanAge(entry.updatedAt, now: now),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: T.ui11.copyWith(color: c.textTertiary),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 4),
              ViewerIconButton(
                c: c,
                icon: Icons.close,
                tooltip: '从最近记录移除',
                size: 26,
                iconSize: 13,
                onTap: onRemove,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
