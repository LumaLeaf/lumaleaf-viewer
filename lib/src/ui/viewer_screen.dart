import 'dart:async';
import 'dart:io';

import 'package:desktop_drop/desktop_drop.dart';
import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lumaleaf_design/lumaleaf_design.dart';
import 'package:window_manager/window_manager.dart';

import '../engine/viewer_engine.dart';
import '../models.dart';
import '../persistence.dart';
import '../state/canvas_controller.dart';
import '../state/crop_geometry.dart';
import '../state/viewer_tab.dart';
import '../viewer_exception.dart';
import 'chrome.dart';
import 'dialogs.dart';
import 'editor_sidebar.dart';
import 'home_view.dart';
import 'image_canvas.dart';
import 'viewer_theme.dart';
import 'viewer_widgets.dart';

typedef PickImageFiles = Future<List<String>> Function();
typedef PickSavePath =
    Future<String?> Function(String suggestedName, List<String> extensions);

Future<List<String>> defaultPickImageFiles() async {
  const group = XTypeGroup(
    label: '图片与工程',
    extensions: viewerOpenExtensions,
  );
  final files = await openFiles(acceptedTypeGroups: const <XTypeGroup>[group]);
  return <String>[for (final file in files) file.path];
}

Future<String?> defaultPickSavePath(
  String suggestedName,
  List<String> extensions,
) async {
  final extension = extensions.isEmpty ? 'png' : extensions.first;
  final group = XTypeGroup(
    label: extension.toUpperCase(),
    extensions: extensions,
  );
  final location = await getSaveLocation(
    acceptedTypeGroups: <XTypeGroup>[group],
    suggestedName: suggestedName,
  );
  return location?.path;
}

class ViewerScreen extends StatefulWidget {
  const ViewerScreen({
    super.key,
    required this.backend,
    required this.store,
    this.initialPaths = const <String>[],
    this.initialDark = false,
    this.nativeWindow = false,
    this.enableDrop = true,
    this.pickFiles,
    this.pickSavePath,
    this.now,
  });

  final ViewerBackend backend;
  final ViewerStore store;
  final List<String> initialPaths;
  final bool initialDark;
  final bool nativeWindow;
  final bool enableDrop;
  final PickImageFiles? pickFiles;
  final PickSavePath? pickSavePath;
  final DateTime Function()? now;

  @override
  State<ViewerScreen> createState() => _ViewerScreenState();
}

class _ViewerScreenState extends State<ViewerScreen>
    with WidgetsBindingObserver, WindowListener {
  static const int _maxRecentEntries = 40;

  final _tabs = <ViewerTab>[];
  final _canvases = <ViewerTab, ViewerCanvasController>{};
  final _closedPaths = <String>[];
  final _focusNode = FocusNode(debugLabel: 'Viewer shortcuts');
  final _homeKey = GlobalKey<HomeViewState>();

  List<RecentImage> _recents = const <RecentImage>[];
  ViewerEngineInfo? _engine;
  int _active = 0;
  bool _showHome = true;
  bool _loaded = false;
  bool _dark = false;
  bool _darkEdited = false;
  bool _openingPicker = false;
  bool _dragging = false;
  bool _sidebarOpen = true;
  bool _focusMode = false;
  bool _cropActive = false;
  Rect? _cropRect;
  bool _handTool = false;
  bool _spaceDown = false;
  String? _homeError;

  bool _windowMaximized = false;
  bool _preventCloseSet = false;
  bool _closingWindow = false;

  DateTime _now() => widget.now?.call() ?? DateTime.now();

  ViewerTab? get _activeTab {
    if (_showHome || _tabs.isEmpty) return null;
    final index = _active.clamp(0, _tabs.length - 1);
    return _tabs[index];
  }

  List<ViewerTab> get _dirtyTabs => [
    for (final tab in _tabs)
      if (tab.isDirty) tab,
  ];

  @override
  void initState() {
    super.initState();
    _dark = widget.initialDark;
    WidgetsBinding.instance.addObserver(this);
    _focusNode.addListener(_onFocusChanged);
    if (widget.nativeWindow) {
      windowManager.addListener(this);
    }
    unawaited(_initialize());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _focusNode.removeListener(_onFocusChanged);
    if (widget.nativeWindow) {
      try {
        windowManager.removeListener(this);
      } catch (_) {}
    }
    for (final tab in List<ViewerTab>.of(_tabs)) {
      _detachTabObject(tab);
    }
    _canvases.clear();
    _tabs.clear();
    _focusNode.dispose();
    super.dispose();
  }

  Future<void> _initialize() async {
    ViewerStoredState stored = const ViewerStoredState();
    try {
      stored = await widget.store.load();
    } catch (_) {
      // A malformed or unreadable preference file must not block viewing.
    }
    if (!mounted) return;
    setState(() {
      if (!_darkEdited) _dark = widget.initialDark || stored.dark;
      _recents = List<RecentImage>.of(stored.recents.take(_maxRecentEntries));
      _loaded = true;
    });
    if (widget.initialPaths.isNotEmpty) {
      await _openPaths(widget.initialPaths);
    }
    _focusRoot();
  }

  void _onFocusChanged() {
    if (!_focusNode.hasFocus && _spaceDown && mounted) {
      setState(() => _spaceDown = false);
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed && _spaceDown && mounted) {
      setState(() => _spaceDown = false);
    }
  }

  void _focusRoot() {
    if (!mounted) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && !_focusNode.hasFocus) _focusNode.requestFocus();
    });
  }

  void _persistState() {
    unawaited(
      widget.store.save(ViewerStoredState(dark: _dark, recents: _recents)),
    );
  }

  void _toggleDark() {
    _darkEdited = true;
    setState(() => _dark = !_dark);
    _persistState();
  }

  String get _storeLocation {
    final store = widget.store;
    if (store is FileViewerStore) return store.file.path;
    return '当前会话使用内存设置（未写入磁盘）。';
  }

  void _remember(ViewerTab tab) {
    final opened = tab.opened;
    if (opened == null) return;
    final snapshot = opened.frame.snapshot;
    final entry = RecentImage(
      path: tab.path,
      title: fileNameOf(tab.path),
      width: snapshot.width,
      height: snapshot.height,
      source: snapshot.diagnostics.source,
      updatedAt: _now(),
    );
    final key = pathKey(tab.path);
    setState(() {
      _recents = <RecentImage>[
        entry,
        for (final old in _recents)
          if (pathKey(old.path) != key) old,
      ].take(_maxRecentEntries).toList(growable: false);
    });
    _persistState();
  }

  void _removeRecent(String path) {
    final key = pathKey(path);
    setState(() {
      _recents = [
        for (final entry in _recents)
          if (pathKey(entry.path) != key) entry,
      ];
    });
    _persistState();
  }

  void _clearRecents() {
    setState(() => _recents = const <RecentImage>[]);
    _persistState();
  }

  ViewerCanvasController _canvasFor(ViewerTab tab) =>
      _canvases.putIfAbsent(tab, () {
        final controller = ViewerCanvasController();
        controller.addListener(_onCanvasChanged);
        return controller;
      });

  void _onCanvasChanged() {
    if (mounted) setState(() {});
  }

  void _onTabChanged() {
    if (!mounted) return;
    _syncPreventClose();
    setState(() {});
  }

  void _syncPreventClose() {
    if (!widget.nativeWindow) return;
    final shouldPrevent = _dirtyTabs.isNotEmpty;
    if (shouldPrevent == _preventCloseSet) return;
    _preventCloseSet = shouldPrevent;
    unawaited(
      windowManager.setPreventClose(shouldPrevent).catchError((Object _) {}),
    );
  }

  void _detachTabObject(ViewerTab tab) {
    tab.removeListener(_onTabChanged);
    final canvas = _canvases.remove(tab);
    if (canvas != null) {
      canvas.removeListener(_onCanvasChanged);
      canvas.dispose();
    }
    _tabs.remove(tab);
    tab.dispose();
  }

  Future<void> _openPaths(List<String> rawPaths) async {
    final incoming = <String>[];
    final seen = <String>{};
    for (final raw in rawPaths) {
      final path = raw.trim();
      if (path.isEmpty) continue;
      final key = pathKey(path);
      if (!seen.add(key)) continue;
      incoming.add(path);
    }
    if (incoming.isEmpty || !mounted) return;

    var failures = 0;
    ViewerException? firstFailure;
    for (final path in incoming) {
      if (!mounted) return;
      final key = pathKey(path);
      final existing = _tabs.indexWhere((tab) => pathKey(tab.path) == key);
      if (existing >= 0) {
        _selectTab(existing);
        continue;
      }
      final tab = ViewerTab.pending(path: path, backend: widget.backend);
      final canvas = _canvasFor(tab);
      tab.addListener(_onTabChanged);
      setState(() {
        _tabs.add(tab);
        _active = _tabs.length - 1;
        _showHome = false;
        _homeError = null;
        _focusMode = false;
        _cropActive = false;
        _cropRect = null;
        _handTool = false;
        _spaceDown = false;
        canvas.attachImage(Size.zero);
      });
      await tab.ready;
      if (!mounted) return;
      if (!_tabs.contains(tab)) continue;
      if (tab.failed) {
        failures++;
        firstFailure ??= tab.error;
        final removedIndex = _tabs.indexOf(tab);
        final wasActive = removedIndex == _active;
        _detachTabObject(tab);
        setState(() {
          if (_tabs.isEmpty) {
            _active = 0;
            _showHome = true;
            _focusMode = false;
          } else if (wasActive || _active >= _tabs.length) {
            _active = (removedIndex - 1).clamp(0, _tabs.length - 1);
          } else if (removedIndex < _active) {
            _active -= 1;
          }
        });
        continue;
      }
      _engine = tab.opened?.engine;
      _remember(tab);
    }
    if (!mounted) return;
    if (failures > 0) {
      final base = firstFailure?.friendlyMessage ?? '文件无法打开。';
      final message = failures == 1
          ? base
          : '$failures 个文件无法打开。$base';
      if (_tabs.isEmpty || _showHome) {
        setState(() => _homeError = message);
      }
      _showSnack(message, error: true);
    }
    _syncPreventClose();
    _focusRoot();
  }

  Future<void> _chooseFiles() async {
    if (_openingPicker) return;
    List<String> paths;
    try {
      paths = await (widget.pickFiles?.call() ?? defaultPickImageFiles());
    } catch (error) {
      if (!mounted) return;
      _showSnack('无法打开文件选择器。请检查系统对话框是否被其他窗口遮挡。', error: true);
      return;
    }
    if (!mounted || paths.isEmpty) {
      _focusRoot();
      return;
    }
    setState(() {
      _openingPicker = true;
      _homeError = null;
    });
    try {
      await _openPaths(paths);
    } finally {
      if (mounted) setState(() => _openingPicker = false);
      _focusRoot();
    }
  }

  void _selectTab(int index) {
    if (index < 0 || index >= _tabs.length) return;
    setState(() {
      _active = index;
      _showHome = false;
      _cropActive = false;
      _cropRect = null;
      _handTool = false;
      _spaceDown = false;
    });
    _focusRoot();
  }

  void _goHome() {
    setState(() {
      _showHome = true;
      _focusMode = false;
      _cropActive = false;
      _cropRect = null;
      _handTool = false;
      _spaceDown = false;
    });
    _focusRoot();
  }

  Future<bool> _runEdit(
    ViewerTab tab,
    Future<void> Function() action,
  ) async {
    try {
      await action();
      if (!mounted) return true;
      _remember(tab);
      return true;
    } catch (error) {
      if (mounted) _showSnack(asViewerException(error).friendlyMessage, error: true);
      return false;
    }
  }

  Future<void> _undo(ViewerTab tab) async {
    if (!tab.canUndo || _cropActive) return;
    await _runEdit(tab, tab.undo);
  }

  Future<void> _rotate(ViewerTab tab, {required bool clockwise}) async {
    if (!tab.canEdit || _cropActive) return;
    await _runEdit(tab, () => tab.rotate(clockwise: clockwise));
  }

  Future<void> _grayscale(ViewerTab tab) async {
    if (!tab.canEdit || _cropActive) return;
    await _runEdit(tab, tab.grayscaleSelected);
  }

  Future<void> _duplicate(ViewerTab tab) async {
    if (!tab.canEdit || _cropActive) return;
    await _runEdit(tab, tab.duplicateSelected);
  }

  Future<void> _toggleOriginal(ViewerTab tab) async {
    if (!tab.canCompare || _cropActive) return;
    try {
      await tab.toggleOriginal();
    } catch (error) {
      if (mounted) _showSnack(asViewerException(error).friendlyMessage, error: true);
    }
  }

  Future<void> _openScaleDialog(ViewerTab tab) async {
    final snapshot = tab.opened?.frame.snapshot;
    if (snapshot == null || !tab.canEdit || _cropActive) return;
    final ratio = await showScaleDialog(
      context,
      c: viewerColors(_dark),
      snapshot: snapshot,
    );
    _focusRoot();
    if (ratio == null || !mounted) return;
    await _runEdit(
      tab,
      () => tab.scale(numerator: ratio.numerator, denominator: ratio.denominator),
    );
  }

  void _beginCrop(ViewerTab tab) {
    final snapshot = tab.opened?.frame.snapshot;
    if (snapshot == null || !tab.canEdit) return;
    setState(() {
      _cropActive = true;
      _cropRect = initialCropRect(snapshot.width, snapshot.height);
      _handTool = false;
      _spaceDown = false;
      _focusMode = false;
    });
    _focusRoot();
  }

  void _cancelCrop() {
    if (!_cropActive) return;
    setState(() {
      _cropActive = false;
      _cropRect = null;
    });
    _focusRoot();
  }

  Future<void> _applyCrop(ViewerTab tab) async {
    final snapshot = tab.opened?.frame.snapshot;
    final crop = _cropRect;
    if (!_cropActive || snapshot == null || crop == null) return;
    if (tab.busy) return;
    final pixels = integerCropRect(crop, snapshot.width, snapshot.height);
    final applied = await _runEdit(
      tab,
      () => tab.crop(
        x: pixels.x,
        y: pixels.y,
        width: pixels.width,
        height: pixels.height,
      ),
    );
    if (!mounted) return;
    if (applied && _activeTab == tab) {
      setState(() {
        _cropActive = false;
        _cropRect = null;
      });
      _focusRoot();
    }
  }

  Future<bool> _exportTab(ViewerTab tab) async {
    final snapshot = tab.opened?.frame.snapshot;
    if (snapshot == null || tab.document == null) return false;
    if (tab.busy) return false;
    if (_cropActive) {
      _showSnack('请先应用或取消裁剪，再进行导出。', error: true);
      return false;
    }
    if (tab.showingOriginal) {
      _showSnack('正在查看原图。请切回当前编辑再导出。', error: true);
      return false;
    }
    final format = await showExportDialog(
      context,
      c: viewerColors(_dark),
      snapshot: snapshot,
    );
    _focusRoot();
    if (format == null || !mounted) return false;
    final suggested = suggestedExportName(tab.path, format);
    String? selected;
    try {
      selected = await (widget.pickSavePath?.call(
            suggested,
            <String>[format.extension],
          ) ??
          defaultPickSavePath(suggested, <String>[format.extension]));
    } catch (error) {
      if (mounted) {
        _showSnack('无法打开保存对话框。请检查系统对话框是否被其他窗口遮挡。', error: true);
      }
      return false;
    }
    if (selected == null || selected.trim().isEmpty || !mounted) {
      _focusRoot();
      return false;
    }
    final target = withExtension(selected.trim(), format.extension);
    if (isSameFilePath(target, tab.path)) {
      _showSnack('为保护原件，请选择新的文件名或位置。', error: true);
      return false;
    }
    try {
      final saved = await tab.exportTo(format, target);
      if (!mounted) return true;
      _remember(tab);
      _showSnack('已导出 ${fileNameOf(saved)}');
      _focusRoot();
      return true;
    } catch (error) {
      if (mounted) {
        _showSnack(asViewerException(error).friendlyMessage, error: true);
      }
      return false;
    }
  }

  Future<bool> _closeTabAt(int index, {bool skipConfirm = false}) async {
    if (index < 0 || index >= _tabs.length) return false;
    final tab = _tabs[index];
    if (tab.isDirty && !skipConfirm) {
      final action = await showCloseDirtyDialog(
        context,
        c: viewerColors(_dark),
        title: tab.title,
      );
      if (!mounted || action == CloseDirtyResult.cancel) {
        _focusRoot();
        return false;
      }
      if (action == CloseDirtyResult.export) {
        _selectTab(index);
        final saved = await _exportTab(tab);
        if (!saved || !mounted) return false;
      }
    }
    if (!mounted || !_tabs.contains(tab)) return false;
    final removedIndex = _tabs.indexOf(tab);
    final wasActive = removedIndex == _active;
    _detachTabObject(tab);
    _closedPaths.removeWhere((path) => pathKey(path) == pathKey(tab.path));
    _closedPaths.add(tab.path);
    if (_closedPaths.length > 12) _closedPaths.removeAt(0);
    setState(() {
      if (_tabs.isEmpty) {
        _active = 0;
        _showHome = true;
        _focusMode = false;
        _cropActive = false;
        _cropRect = null;
        _handTool = false;
        _spaceDown = false;
      } else if (wasActive || _active >= _tabs.length) {
        _active = (removedIndex - 1).clamp(0, _tabs.length - 1);
      } else if (removedIndex < _active) {
        _active -= 1;
      }
      if (!_showHome && _tabs[_active].opened == null) {
        _cropActive = false;
        _cropRect = null;
      }
    });
    _syncPreventClose();
    _focusRoot();
    return true;
  }

  Future<void> _reopenClosedTab() async {
    while (_closedPaths.isNotEmpty) {
      final path = _closedPaths.removeLast();
      if (!File(path).existsSync()) continue;
      await _openPaths(<String>[path]);
      return;
    }
  }

  void _cycleTab(int delta) {
    if (_tabs.length < 2) return;
    final current = _showHome ? (delta > 0 ? -1 : 0) : _active;
    final next = (current + delta) % _tabs.length;
    _selectTab(next < 0 ? next + _tabs.length : next);
  }

  void _toggleHand() {
    final tab = _activeTab;
    if (tab == null || !tab.canEdit || _cropActive) return;
    setState(() => _handTool = !_handTool);
    _focusRoot();
  }

  void _toggleFocus() {
    final tab = _activeTab;
    if (tab == null || tab.opened == null) return;
    setState(() {
      _focusMode = !_focusMode;
      if (_focusMode) {
        _cropActive = false;
        _cropRect = null;
        _handTool = false;
        _spaceDown = false;
      }
    });
    _focusRoot();
  }

  Future<void> _showShortcuts() async {
    await showShortcutsDialog(context, c: viewerColors(_dark));
    _focusRoot();
  }

  Future<void> _showSettings() async {
    await showSettingsDialog(
      context,
      c: viewerColors(_dark),
      dark: _dark,
      onDarkChanged: (value) {
        if (!mounted || value == _dark) return;
        _darkEdited = true;
        setState(() => _dark = value);
        _persistState();
      },
      engine: _activeTab?.opened?.engine ?? _engine,
      storePath: _storeLocation,
    );
    _focusRoot();
  }

  Future<void> _showProperties(ViewerTab tab) async {
    await showImagePropertiesDialog(
      context,
      c: viewerColors(_dark),
      tab: tab,
    );
    _focusRoot();
  }

  Future<void> _minimizeWindow() async {
    if (!widget.nativeWindow) return;
    try {
      await windowManager.minimize();
    } catch (_) {}
  }

  Future<void> _toggleMaximize() async {
    if (!widget.nativeWindow) return;
    try {
      if (await windowManager.isMaximized()) {
        await windowManager.unmaximize();
      } else {
        await windowManager.maximize();
      }
    } catch (_) {}
  }

  Future<void> _handleWindowClose() async {
    if (_closingWindow) return;
    _closingWindow = true;
    try {
      if (_dirtyTabs.isNotEmpty) {
        final action = await showCloseDirtyDialog(
          context,
          c: viewerColors(_dark),
          title: '',
          multiple: true,
        );
        _focusRoot();
        if (!mounted || action != CloseDirtyResult.discard) return;
      }
      if (!widget.nativeWindow) return;
      for (final tab in List<ViewerTab>.of(_tabs)) {
        _detachTabObject(tab);
      }
      _tabs.clear();
      _canvases.clear();
      _preventCloseSet = false;
      try {
        await windowManager.setPreventClose(false);
        await windowManager.close();
      } catch (_) {}
    } finally {
      _closingWindow = false;
    }
  }

  @override
  void onWindowClose() {
    if (_dirtyTabs.isNotEmpty) unawaited(_handleWindowClose());
  }

  @override
  void onWindowMaximize() {
    if (mounted) setState(() => _windowMaximized = true);
  }

  @override
  void onWindowUnmaximize() {
    if (mounted) setState(() => _windowMaximized = false);
  }

  void _showSnack(String message, {bool error = false}) {
    if (!mounted) return;
    final c = viewerColors(_dark);
    final messenger = ScaffoldMessenger.of(context);
    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(
      SnackBar(
        backgroundColor: c.surface,
        behavior: SnackBarBehavior.floating,
        margin: const EdgeInsets.fromLTRB(24, 0, 24, 22),
        elevation: 8,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(7),
          side: BorderSide(
            color: error
                ? viewerDangerText(c).withValues(alpha: 0.35)
                : c.chromeLine,
          ),
        ),
        duration: Duration(seconds: error ? 8 : 4),
        showCloseIcon: true,
        closeIconColor: c.textSecondary,
        content: Row(
          children: [
            Icon(
              error ? Icons.error_outline : Icons.check_circle_outline,
              size: 17,
              color: error ? viewerDangerText(c) : c.accent,
            ),
            const SizedBox(width: 9),
            Expanded(
              child: Text(
                message,
                style: T.ui12.copyWith(
                  color: error ? viewerDangerText(c) : c.text,
                  height: 1.45,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    final focused = FocusManager.instance.primaryFocus;
    if (focused != null &&
        focused.context?.findAncestorStateOfType<EditableTextState>() != null) {
      return KeyEventResult.ignored;
    }
    final keyboard = HardwareKeyboard.instance;
    final ctrl = keyboard.isControlPressed;
    final shift = keyboard.isShiftPressed;
    final alt = keyboard.isAltPressed;
    final key = event.logicalKey;
    final tab = _activeTab;

    if (key == LogicalKeyboardKey.space && !ctrl && !alt && !shift) {
      if (tab == null || _cropActive || tab.showingOriginal || !tab.canEdit) {
        return KeyEventResult.ignored;
      }
      if (event is KeyDownEvent) {
        if (!_spaceDown) setState(() => _spaceDown = true);
        return KeyEventResult.handled;
      }
      if (event is KeyUpEvent) {
        if (_spaceDown) setState(() => _spaceDown = false);
        return KeyEventResult.handled;
      }
      return _spaceDown ? KeyEventResult.handled : KeyEventResult.ignored;
    }
    if (event is KeyRepeatEvent) {
      return (key == LogicalKeyboardKey.equal ||
              key == LogicalKeyboardKey.minus ||
              key == LogicalKeyboardKey.numpadAdd ||
              key == LogicalKeyboardKey.numpadSubtract)
          ? KeyEventResult.handled
          : KeyEventResult.ignored;
    }
    if (event is! KeyDownEvent) return KeyEventResult.ignored;

    if (ctrl && !alt) {
      if (key == LogicalKeyboardKey.keyO) {
        unawaited(_chooseFiles());
        return KeyEventResult.handled;
      }
      if (key == LogicalKeyboardKey.keyS) {
        if (tab != null) unawaited(_exportTab(tab));
        return KeyEventResult.handled;
      }
      if (key == LogicalKeyboardKey.keyW) {
        if (!_showHome && _tabs.isNotEmpty) {
          unawaited(_closeTabAt(_active));
        }
        return KeyEventResult.handled;
      }
      if (key == LogicalKeyboardKey.keyT && shift) {
        unawaited(_reopenClosedTab());
        return KeyEventResult.handled;
      }
      if (key == LogicalKeyboardKey.tab) {
        _cycleTab(shift ? -1 : 1);
        return KeyEventResult.handled;
      }
      if (key == LogicalKeyboardKey.keyK && !shift) {
        if (_showHome) _homeKey.currentState?.focusSearch();
        return KeyEventResult.handled;
      }
      if (tab != null) {
        final canvas = _canvases[tab];
        if (canvas != null) {
          if (key == LogicalKeyboardKey.digit0 || key == LogicalKeyboardKey.numpad0) {
            canvas.fit();
            return KeyEventResult.handled;
          }
          if (key == LogicalKeyboardKey.digit1 || key == LogicalKeyboardKey.numpad1) {
            canvas.actualSize();
            return KeyEventResult.handled;
          }
          if (key == LogicalKeyboardKey.equal ||
              key == LogicalKeyboardKey.add ||
              key == LogicalKeyboardKey.numpadAdd) {
            canvas.zoomBy(ViewerCanvasController.zoomStep);
            return KeyEventResult.handled;
          }
          if (key == LogicalKeyboardKey.minus ||
              key == LogicalKeyboardKey.numpadSubtract) {
            canvas.zoomBy(1 / ViewerCanvasController.zoomStep);
            return KeyEventResult.handled;
          }
        }
        if (key == LogicalKeyboardKey.keyZ && shift == false) {
          if (!_cropActive && tab.canUndo) {
            unawaited(_undo(tab));
            return KeyEventResult.handled;
          }
        }
      }
      return KeyEventResult.ignored;
    }
    if (alt) return KeyEventResult.ignored;

    if (key == LogicalKeyboardKey.f11) {
      if (tab != null) _toggleFocus();
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.f1) {
      unawaited(_showShortcuts());
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.escape) {
      if (_cropActive) {
        _cancelCrop();
        return KeyEventResult.handled;
      }
      if (_focusMode) {
        setState(() {
          _focusMode = false;
          _handTool = false;
          _spaceDown = false;
        });
        _focusRoot();
        return KeyEventResult.handled;
      }
      if (_handTool) {
        setState(() => _handTool = false);
        return KeyEventResult.handled;
      }
      return KeyEventResult.ignored;
    }
    if (tab == null) return KeyEventResult.ignored;
    if (!shift && key == LogicalKeyboardKey.keyH) {
      _toggleHand();
      return KeyEventResult.handled;
    }
    if (!shift && key == LogicalKeyboardKey.keyO) {
      if (tab.canCompare && !_cropActive) {
        unawaited(_toggleOriginal(tab));
        return KeyEventResult.handled;
      }
    }
    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) {
    final c = viewerColors(_dark);
    final tab = _activeTab;
    final Widget content;
    if (tab == null) {
      content = _buildHome(c);
    } else if (_focusMode) {
      content = _buildFocus(c, tab);
    } else {
      content = _buildDocument(c, tab);
    }
    final Widget body = Stack(
      children: [
        Positioned.fill(child: content),
        if (_dragging) Positioned.fill(child: _dragOverlay(c)),
      ],
    );
    return Theme(
      data: viewerTheme(_dark, c),
      child: Focus(
        focusNode: _focusNode,
        autofocus: true,
        onKeyEvent: _onKey,
        child: Material(
          color: c.surface,
          child: Scaffold(
            backgroundColor: c.surface,
            body: widget.enableDrop
                ? DropTarget(
                    onDragEntered: (_) {
                      if (!_dragging) setState(() => _dragging = true);
                    },
                    onDragExited: (_) {
                      if (_dragging) setState(() => _dragging = false);
                    },
                    onDragDone: (details) {
                      if (_dragging) setState(() => _dragging = false);
                      final paths = <String>[
                        for (final file in details.files) file.path,
                      ];
                      if (paths.isNotEmpty) unawaited(_openPaths(paths));
                    },
                    child: body,
                  )
                : body,
          ),
        ),
      ),
    );
  }

  Widget _buildHome(InkColors c) {
    return Column(
      children: [
        ViewerTitleBar(
          c: c,
          dark: _dark,
          home: true,
          hasWindowControls: widget.nativeWindow,
          maximized: _windowMaximized,
          onToggleDark: _toggleDark,
          onSettings: () => unawaited(_showSettings()),
          onMinimize: () => unawaited(_minimizeWindow()),
          onMaximize: () => unawaited(_toggleMaximize()),
          onWindowClose: () => unawaited(_handleWindowClose()),
        ),
        Expanded(
          child: HomeView(
            key: _homeKey,
            c: c,
            recents: _recents,
            opening: _openingPicker || !_loaded,
            openError: _homeError,
            onDismissError: () => setState(() => _homeError = null),
            onOpenPicker: () => unawaited(_chooseFiles()),
            onOpenPath: (path) => unawaited(_openPaths(<String>[path])),
            onRemoveRecent: _removeRecent,
            onClearRecents: _clearRecents,
            onOpenShortcuts: () => unawaited(_showShortcuts()),
            onOpenSettings: () => unawaited(_showSettings()),
            now: _now,
          ),
        ),
      ],
    );
  }

  Widget _buildDocument(InkColors c, ViewerTab tab) {
    final canvas = _canvasFor(tab);
    final opened = tab.opened != null;
    final cropPixels = _cropActive && _cropRect != null && tab.snapshot != null
        ? integerCropRect(
            _cropRect!,
            tab.snapshot!.width,
            tab.snapshot!.height,
          )
        : null;
    return Column(
      children: [
        ViewerTitleBar(
          c: c,
          dark: _dark,
          home: false,
          titles: [for (final t in _tabs) t.title],
          formats: [
            for (final t in _tabs)
              t.snapshot?.diagnostics.source ?? ViewerSourceFormat.unknown,
          ],
          dirty: [for (final t in _tabs) t.isDirty],
          active: _active,
          hasWindowControls: widget.nativeWindow,
          maximized: _windowMaximized,
          onSelect: _selectTab,
          onClose: (index) => unawaited(_closeTabAt(index)),
          onHome: _goHome,
          onAdd: () => unawaited(_chooseFiles()),
          onToggleDark: _toggleDark,
          onMinimize: () => unawaited(_minimizeWindow()),
          onMaximize: () => unawaited(_toggleMaximize()),
          onWindowClose: () => unawaited(_handleWindowClose()),
        ),
        ViewerToolbar(
          c: c,
          tab: tab,
          canvas: canvas,
          sidebarOpen: _sidebarOpen,
          handTool: _handTool,
          cropActive: _cropActive,
          onToggleSidebar: () => setState(() => _sidebarOpen = !_sidebarOpen),
          onZoomOut: () => canvas.zoomBy(1 / ViewerCanvasController.zoomStep),
          onZoomIn: () => canvas.zoomBy(ViewerCanvasController.zoomStep),
          onFit: canvas.fit,
          onActual: canvas.actualSize,
          onPickZoom: (value) => canvas.setZoom(value),
          onToggleHand: _toggleHand,
          onToggleOriginal: () => unawaited(_toggleOriginal(tab)),
          onUndo: () => unawaited(_undo(tab)),
          onRotateLeft: () => unawaited(_rotate(tab, clockwise: false)),
          onRotateRight: () => unawaited(_rotate(tab, clockwise: true)),
          onBeginCrop: () => _beginCrop(tab),
          onExport: () => unawaited(_exportTab(tab)),
          onProperties: () => unawaited(_showProperties(tab)),
          onShortcuts: () => unawaited(_showShortcuts()),
          onFocus: _toggleFocus,
        ),
        Expanded(
          child: Row(
            children: [
              if (_sidebarOpen && opened)
                EditorSidebar(
                  c: c,
                  tab: tab,
                  cropActive: _cropActive,
                  cropPixels: cropPixels,
                  onSelectInstance: tab.selectInstance,
                  onBeginCrop: () => _beginCrop(tab),
                  onCancelCrop: _cancelCrop,
                  onApplyCrop: () => unawaited(_applyCrop(tab)),
                  onScale: () => unawaited(_openScaleDialog(tab)),
                  onGrayscale: () => unawaited(_grayscale(tab)),
                  onDuplicate: () => unawaited(_duplicate(tab)),
                  onCollapse: () => setState(() => _sidebarOpen = false),
                ),
              Expanded(child: _canvasArea(c, tab, canvas, cropPixels)),
            ],
          ),
        ),
        ViewerStatusBar(c: c, tab: tab, cropActive: _cropActive),
      ],
    );
  }

  Widget _canvasArea(
    InkColors c,
    ViewerTab tab,
    ViewerCanvasController canvas,
    CropPixels? cropPixels,
  ) {
    if (tab.loading || tab.opened == null || tab.image == null) {
      return ColoredBox(
        color: viewerCanvasBackdrop(c),
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(
                width: 26,
                height: 26,
                child: CircularProgressIndicator(strokeWidth: 2, color: c.accent),
              ),
              const SizedBox(height: 14),
              Text(
                '正在读取并解码…',
                style: T.ui13.copyWith(color: c.text, fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 5),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 360),
                child: Text(
                  tab.title,
                  textAlign: TextAlign.center,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: T.ui11.copyWith(color: c.textSecondary),
                ),
              ),
            ],
          ),
        ),
      );
    }
    return Stack(
      children: [
        Positioned.fill(
          child: ColoredBox(
            color: viewerCanvasBackdrop(c),
            child: ImageCanvas(
              key: ValueKey<ViewerTab>(tab),
              tab: tab,
              canvas: canvas,
              c: c,
              dark: _dark,
              cropActive: _cropActive,
              cropRect: _cropRect,
              onCropChanged: (rect) => setState(() => _cropRect = rect),
              panOverride: _spaceDown || _handTool,
              onRequestFocus: _focusRoot,
            ),
          ),
        ),
        if (tab.showingOriginal)
          Positioned(
            top: 12,
            left: 12,
            child: _canvasBadge(
              c,
              icon: Icons.compare,
              label: '正在查看原图',
            ),
          ),
        if (tab.busy)
          Positioned(
            top: 12,
            right: 12,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: c.surface,
                borderRadius: BorderRadius.circular(6),
                border: Border.all(color: c.chromeLine),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.12),
                    blurRadius: 8,
                    offset: const Offset(0, 2),
                  ),
                ],
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  SizedBox(
                    width: 12,
                    height: 12,
                    child: CircularProgressIndicator(
                      strokeWidth: 1.8,
                      color: c.accent,
                    ),
                  ),
                  const SizedBox(width: 7),
                  Text(
                    tab.showingOriginal ? '正在读取原图…' : '正在应用，请稍候…',
                    style: T.ui11.copyWith(color: c.textSecondary),
                  ),
                ],
              ),
            ),
          ),
        if (_cropActive && _cropRect != null && cropPixels != null)
          Positioned(
            left: 16,
            right: 16,
            bottom: 16,
            child: Center(child: _cropActionBar(c, tab, cropPixels)),
          ),
      ],
    );
  }

  Widget _canvasBadge(InkColors c, {required IconData icon, required String label}) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: c.chromeLine),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.12),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: c.accent),
          const SizedBox(width: 6),
          Text(
            label,
            style: T.ui11.copyWith(color: c.text, fontWeight: FontWeight.w600),
          ),
        ],
      ),
    );
  }

  Widget _cropActionBar(InkColors c, ViewerTab tab, CropPixels pixels) {
    return Container(
      height: 44,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: c.chromeLine),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.22),
            blurRadius: 16,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.crop, size: 15, color: c.accent),
          const SizedBox(width: 7),
          Text(
            '裁剪 ${pixels.width} × ${pixels.height} px',
            style: T.numSm.copyWith(color: c.text, fontWeight: FontWeight.w600),
          ),
          const SizedBox(width: 12),
          ViewerTextButton(
            c: c,
            label: '取消',
            enabled: !tab.busy,
            onTap: _cancelCrop,
          ),
          const SizedBox(width: 3),
          ViewerFilledButton(
            c: c,
            label: '应用裁剪',
            height: 28,
            padding: const EdgeInsets.symmetric(horizontal: 11),
            onTap: tab.busy ? null : () => unawaited(_applyCrop(tab)),
          ),
        ],
      ),
    );
  }

  Widget _buildFocus(InkColors c, ViewerTab tab) {
    final canvas = _canvasFor(tab);
    if (tab.opened == null || tab.image == null) {
      return const ColoredBox(color: Color(0xFF17191C));
    }
    final snapshot = tab.opened!.frame.snapshot;
    return ColoredBox(
      color: const Color(0xFF17191C),
      child: Stack(
        children: [
          Positioned.fill(
            child: ImageCanvas(
              key: ValueKey<ViewerTab>(tab),
              tab: tab,
              canvas: canvas,
              c: c,
              dark: true,
              panOverride: _spaceDown || _handTool,
              onRequestFocus: _focusRoot,
              focusMode: true,
            ),
          ),
          if (tab.showingOriginal)
            Positioned(
              top: 18,
              left: 20,
              child: _canvasBadge(c, icon: Icons.compare, label: '正在查看原图'),
            ),
          if (tab.busy)
            Positioned(
              top: 18,
              right: 20,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(
                  color: const Color(0xF226282D),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const SizedBox(
                      width: 12,
                      height: 12,
                      child: CircularProgressIndicator(
                        strokeWidth: 1.8,
                        color: Color(0xFF40DCB0),
                      ),
                    ),
                    const SizedBox(width: 7),
                    Text(
                      tab.showingOriginal ? '正在读取原图…' : '正在应用，请稍候…',
                      style: T.ui11.copyWith(color: Colors.white70),
                    ),
                  ],
                ),
              ),
            ),
          Positioned(
            left: 16,
            right: 16,
            bottom: 18,
            child: Center(
              child: Container(
                height: 36,
                padding: const EdgeInsets.symmetric(horizontal: 14),
                decoration: BoxDecoration(
                  color: const Color(0xF226282D),
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: Colors.white.withValues(alpha: 0.10)),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.35),
                      blurRadius: 16,
                      offset: const Offset(0, 4),
                    ),
                  ],
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 230),
                      child: Text(
                        tab.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: T.ui12.copyWith(
                          color: Colors.white.withValues(alpha: 0.88),
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    _focusDivider(),
                    Text(
                      '${snapshot.width} × ${snapshot.height}',
                      style: T.numSm.copyWith(
                        color: Colors.white.withValues(alpha: 0.70),
                      ),
                    ),
                    _focusDivider(),
                    Text(
                      formatZoomPercent(canvas.zoom),
                      style: T.numSm.copyWith(
                        color: Colors.white.withValues(alpha: 0.88),
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    _focusDivider(),
                    Text(
                      'Esc 退出',
                      style: T.ui11.copyWith(
                        color: Colors.white.withValues(alpha: 0.56),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _focusDivider() => Container(
    width: 1,
    height: 13,
    margin: const EdgeInsets.symmetric(horizontal: 10),
    color: Colors.white.withValues(alpha: 0.16),
  );

  Widget _dragOverlay(InkColors c) {
    return IgnorePointer(
      child: ColoredBox(
        color: c.accentSoft.withValues(alpha: _dark ? 0.94 : 0.95),
        child: Center(
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 34, vertical: 28),
            decoration: BoxDecoration(
              color: c.surface,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: c.accent, width: 1.5),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.16),
                  blurRadius: 22,
                  offset: const Offset(0, 8),
                ),
              ],
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.file_download_outlined, size: 34, color: c.accent),
                const SizedBox(height: 10),
                Text(
                  '松手打开图片',
                  style: T.ui16.copyWith(
                    color: c.text,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 5),
                Text(
                  '每个文件会在独立标签中打开，原件不会改动。',
                  style: T.ui12.copyWith(color: c.textSecondary),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
