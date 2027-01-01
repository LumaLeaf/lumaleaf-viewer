import 'dart:async';
import 'dart:io';
import 'dart:isolate';
import '../engine/image_exports.dart';
import 'precision_dialogs.dart';
import 'dart:ui' as ui;

import 'package:desktop_drop/desktop_drop.dart';
import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lumaleaf_design/lumaleaf_design.dart';
import 'package:path/path.dart' as p;
import 'package:window_manager/window_manager.dart';

import '../browser/browser_session.dart';
import '../browser/directory_scope.dart';
import '../browser/image_cache.dart';
import '../browser/thumbnail_controller.dart';
import '../engine/browser_engine.dart';
import '../engine/thumbnail_provider.dart';
import '../engine/viewer_engine.dart';
import '../models.dart';
import '../persistence.dart';
import '../perf_trace.dart';
import '../state/canvas_controller.dart';
import '../state/crop_geometry.dart';
import '../state/edit_session.dart';
import '../viewer_exception.dart';
import 'dialogs.dart';
import 'image_canvas.dart';
import 'thumbnail_strip.dart';
import 'viewer_chrome.dart';
import 'viewer_theme.dart';
import 'viewer_widgets.dart';

typedef PickImageFiles = Future<List<String>> Function();
typedef PickSavePath =
    Future<String?> Function(String suggestedName, List<String> extensions);

Future<List<String>> defaultPickImageFiles() async {
  const group = XTypeGroup(label: '图片与工程', extensions: viewerOpenExtensions);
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
    required this.editBackend,
    required this.preferences,
    required this.onPreferencesChanged,
    required this.browserEngine,
    required this.neighborSource,
    required this.preferencesPath,
    this.thumbnailProviderFactory,
    this.prefetchEngineFactory,
    this.initialPaths = const <String>[],
    this.nativeWindow = false,
    this.enableDrop = true,
    this.pickFiles,
    this.pickSavePath,
    this.now,
  });

  final ViewerBackend editBackend;
  final ViewerPreferences preferences;
  final ValueChanged<ViewerPreferences> onPreferencesChanged;
  final BrowserEngine browserEngine;
  final NeighborSource neighborSource;
  final String preferencesPath;
  final Future<ThumbnailProvider> Function()? thumbnailProviderFactory;
  final Future<BrowserEngine> Function()? prefetchEngineFactory;
  final List<String> initialPaths;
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
  late final BrowserSession _browser;
  late final ViewerCanvasController _canvas;
  final FocusNode _rootFocus = FocusNode(debugLabel: 'Viewer shortcuts');
  final FocusNode _sliderFocus = FocusNode(debugLabel: 'Zoom slider');
  final Map<String, StoredView> _viewMemory = <String, StoredView>{};
  final Map<String, int> _tempRotations = <String, int>{};

  String? _attachedKey;
  int _lastGroupSerial = -1;
  int _lastFrameSerial = -1;
  int _lastNoticeSerial = 0;
  ViewerException? _lastSeenError;
  bool _syncingCanvas = false;

  bool _focusMode = false;
  bool _spaceHeld = false;
  bool _sliderDragActive = false;
  bool _pointerPressed = false;
  bool _sliderFocused = false;
  bool _pointerAtTop = false;
  bool _pointerNearBottom = false;
  bool _focusTabReveal = false;
  bool _headerHasFocus = false;
  bool _footerHasFocus = false;
  bool _footerMenuOpen = false;
  bool _stripOpen = false;
  bool _dragging = false;
  bool _windowMaximized = false;
  bool _resumeAnimation = false;
  bool _closingWindow = false;
  bool _firstFrameReadyMarked = false;

  EdgeSide? _edgeHover;
  Timer? _edgeHideTimer;
  Timer? _toastTimer;
  String? _toast;

  ThumbnailController? _thumbnail;

  // On-demand editing session. Ordinary viewing never allocates one.
  EditSession? _editSession;
  bool _editImageAttached = false;
  ui.Image? _editDisplayImage;
  ui.Image? _lastEditImage;
  Size? _lastEditSize;
  Rect? _cropPixels;
  bool _cropActive = false;

  InkColors get _colors => viewerColors(widget.preferences.dark);
  bool get _dark => widget.preferences.dark;
  ViewerPreferences get _prefs => widget.preferences;
  bool get _isEditing => _editSession != null;
  bool get _stripVisible =>
      _stripOpen &&
      !_isEditing &&
      _browser.current != null &&
      _browser.length > 1 &&
      _thumbnail != null;

  bool get _headerShown {
    if (_isEditing) return true;
    if (!_focusMode) return true;
    return _pointerAtTop || _focusTabReveal || _headerHasFocus;
  }

  bool get _footerShown {
    if (_isEditing) return false;
    if (!_focusMode && _prefs.bottomBarMode == BottomBarMode.pinned) {
      return true;
    }
    return _pointerNearBottom ||
        _focusTabReveal ||
        _footerHasFocus ||
        _footerMenuOpen ||
        _stripOpen;
  }

  @override
  void initState() {
    super.initState();
    PerfTrace.mark('screen.init', <String, Object?>{
      'initialPaths': widget.initialPaths.length,
    });
    _canvas = ViewerCanvasController()..addListener(_onCanvasChanged);
    _rootFocus.addListener(_onRootFocusChanged);
    _sliderFocus.addListener(_onSliderFocusChanged);
    _browser = BrowserSession(
      engine: widget.browserEngine,
      neighbors: widget.neighborSource,
      spawnPrefetchEngine: widget.prefetchEngineFactory,
      prefetchEnabled: widget.prefetchEngineFactory != null,
    );
    _lastGroupSerial = _browser.groupSerial;
    _lastFrameSerial = _browser.frameSerial;
    _lastNoticeSerial = _browser.noticeSerial;
    _lastSeenError = _browser.error;
    if (widget.nativeWindow) {
      windowManager.addListener(this);
      unawaited(windowManager.setPreventClose(true).catchError((_) {}));
      unawaited(_syncMaximizedState());
    }
    if (widget.initialPaths.isNotEmpty) {
      // Start the initial target immediately, before the first frame. Do not
      // wait for preferences, directory enumeration or recents (there are none).
      unawaited(_browser.openPaths(widget.initialPaths));
    }
    _browser.addListener(_onBrowserChanged);
  }

  @override
  void dispose() {
    _edgeHideTimer?.cancel();
    _toastTimer?.cancel();
    if (widget.nativeWindow) windowManager.removeListener(this);
    _rootFocus.removeListener(_onRootFocusChanged);
    _rootFocus.dispose();
    _sliderFocus.removeListener(_onSliderFocusChanged);
    _sliderFocus.dispose();
    _canvas.removeListener(_onCanvasChanged);
    _canvas.dispose();
    _browser.removeListener(_onBrowserChanged);
    _browser.dispose();
    final session = _editSession;
    _editSession = null;
    if (session != null) {
      session.removeListener(_onEditChanged);
      unawaited(session.close().catchError((_) {}));
    }
    final thumbnails = _thumbnail;
    _thumbnail = null;
    thumbnails?.dispose();
    super.dispose();
  }

  // ---------------------------------------------------------------------------
  // Browser → canvas/view memory

  void _onBrowserChanged() {
    if (!mounted) return;
    final groupChanged = _browser.groupSerial != _lastGroupSerial;
    if (groupChanged) {
      _lastGroupSerial = _browser.groupSerial;
      _viewMemory.clear();
      _tempRotations.clear();
      _edgeHover = null;
      _edgeHideTimer?.cancel();
      _stripOpen = false;
      _focusMode = false;
      _focusTabReveal = false;
      _pointerAtTop = false;
      _pointerNearBottom = false;
      final thumbs = _thumbnail;
      if (thumbs != null) unawaited(thumbs.reset());
    }
    if (_browser.noticeSerial != _lastNoticeSerial) {
      _lastNoticeSerial = _browser.noticeSerial;
      final notice = _browser.notice;
      if (notice != null) {
        _showToast(notice, duration: const Duration(milliseconds: 3600));
      }
    }
    final error = _browser.error;
    if (error != null && !identical(error, _lastSeenError)) {
      _lastSeenError = error;
      if (_browser.current != null) {
        final name = _browser.failedPath == null
            ? '图片'
            : fileNameOf(_browser.failedPath!);
        _showToast(
          '无法打开 $name：${error.friendlyMessage}',
          duration: const Duration(milliseconds: 4600),
        );
      }
    } else if (error == null) {
      _lastSeenError = null;
    }
    final displayed = _browser.current;
    if (!_isEditing &&
        displayed != null &&
        _browser.frameSerial == _lastFrameSerial &&
        displayed.snapshot.diagnostics.frameCount > 1 &&
        _canvas.sourceSize !=
            Size(displayed.width.toDouble(), displayed.height.toDouble())) {
      _attachViewerImage(displayed);
    }
    if (_browser.frameSerial != _lastFrameSerial) {
      _lastFrameSerial = _browser.frameSerial;
      final current = _browser.current;
      if (current != null && !_isEditing) {
        _attachViewerImage(current);
        PerfTrace.mark('frame.commit', <String, Object?>{
          'name': fileNameOf(current.path),
          'width': current.width,
          'height': current.height,
          'bytes': current.fileSize,
          'first': !_firstFrameReadyMarked,
        });
        if (!_firstFrameReadyMarked) {
          _firstFrameReadyMarked = true;
          WidgetsBinding.instance.addPostFrameCallback((_) {
            PerfTrace.mark('frame.firstPainted');
          });
        }
      }
    }
    setState(() {});
  }

  void _attachViewerImage(BrowserImageRecord current) {
    final key = pathKey(current.path);
    final rotation = _tempRotations[key] ?? 0;
    final memory = _viewMemory[key];
    _syncingCanvas = true;
    _canvas.setContent(
      Size(current.width.toDouble(), current.height.toDouble()),
      quarterTurns: rotation,
      restore: memory,
    );
    _syncingCanvas = false;
    _attachedKey = key;
    _editImageAttached = false;
    _editDisplayImage = null;
    _edgeHover = null;
    _edgeHideTimer?.cancel();
  }

  void _saveCurrentViewerMemory() {
    final key = _attachedKey;
    if (key == null || _browser.current == null || _syncingCanvas) return;
    _viewMemory[key] = _canvas.exportMemory();
    _tempRotations[key] = _canvas.quarterTurns;
  }

  void _onCanvasChanged() {
    if (!mounted || _syncingCanvas) return;
    if (!_isEditing) {
      _saveCurrentViewerMemory();
    }
    setState(() {});
  }

  // ---------------------------------------------------------------------------
  // Toasts, edges, hover

  void _showToast(
    String message, {
    Duration duration = const Duration(milliseconds: 3000),
  }) {
    _toastTimer?.cancel();
    if (!mounted) return;
    setState(() => _toast = message);
    _toastTimer = Timer(duration, () {
      if (mounted && _toast == message) setState(() => _toast = null);
    });
  }

  void _hideEdgeArrows() {
    _edgeHideTimer?.cancel();
    if (_edgeHover != null && mounted) setState(() => _edgeHover = null);
  }

  void _onEdgeHover(EdgeSide? side) {
    if (!mounted || _isEditing || _browser.current == null) return;
    if (side == null) {
      _hideEdgeArrows();
      return;
    }
    if ((side == EdgeSide.previous && !_browser.canGoPrevious) ||
        (side == EdgeSide.next && !_browser.canGoNext)) {
      _hideEdgeArrows();
      return;
    }
    _edgeHideTimer?.cancel();
    if (_edgeHover != side) setState(() => _edgeHover = side);
    _edgeHideTimer = Timer(const Duration(milliseconds: 1800), () {
      if (mounted && _edgeHover == side) setState(() => _edgeHover = null);
    });
  }

  void _onPanStarted() {
    _hideEdgeArrows();
  }

  void _onDoubleClick(Offset point) {
    if (_isEditing && _cropActive) return;
    _hideEdgeArrows();
    _canvas.toggleActualAt(point);
  }

  void _onPointerHover(PointerHoverEvent event) {
    if (!mounted || _isEditing) return;
    final height = context.size?.height ?? MediaQuery.sizeOf(context).height;
    final y = event.localPosition.dy;
    final top = _focusMode && y < 48;
    final bottomMode = _focusMode || _prefs.bottomBarMode == BottomBarMode.auto;
    final bottom = bottomMode && y >= height - 42;
    var changed = false;
    if (_pointerAtTop != top) {
      _pointerAtTop = top;
      changed = true;
    }
    if (bottomMode) {
      if (_pointerNearBottom != bottom) {
        _pointerNearBottom = bottom;
        changed = true;
      }
    } else if (_pointerNearBottom) {
      _pointerNearBottom = false;
      changed = true;
    }
    if (_focusTabReveal &&
        !top &&
        !bottom &&
        !_headerHasFocus &&
        !_footerHasFocus &&
        y > 64 &&
        y < height - 64) {
      _focusTabReveal = false;
      changed = true;
    }
    if (changed && mounted) setState(() {});
  }

  void _onPointerExit(PointerExitEvent event) {
    if (!mounted) return;
    if (_pointerAtTop || _pointerNearBottom || _focusTabReveal) {
      _pointerAtTop = false;
      _pointerNearBottom = false;
      _focusTabReveal = false;
      setState(() {});
    }
  }

  void _onHeaderFocus(bool value) {
    if (_headerHasFocus != value && mounted) {
      setState(() => _headerHasFocus = value);
    }
  }

  void _onFooterFocus(bool value) {
    if (_footerHasFocus != value && mounted) {
      setState(() => _footerHasFocus = value);
    }
  }

  void _onRootFocusChanged() {
    if (!_rootFocus.hasFocus && _spaceHeld && mounted) {
      setState(() => _spaceHeld = false);
    }
  }

  void _onSliderFocusChanged() {
    final focused = _sliderFocus.hasFocus;
    if (focused != _sliderFocused && mounted) {
      setState(() => _sliderFocused = focused);
    }
  }

  // ---------------------------------------------------------------------------
  // Shortcuts and hierarchy

  bool _isEditableTextFocused(FocusNode? node) {
    final context = node?.context;
    if (context == null) return false;
    return context.findAncestorWidgetOfExactType<EditableText>() != null ||
        context.findAncestorWidgetOfExactType<TextField>() != null;
  }

  bool _isControlActivatedBySpace(FocusNode? node) {
    final context = node?.context;
    if (context == null) return false;
    return context.findAncestorWidgetOfExactType<InkWell>() != null ||
        context.findAncestorWidgetOfExactType<ButtonStyleButton>() != null ||
        context.findAncestorWidgetOfExactType<Slider>() != null ||
        context.findAncestorWidgetOfExactType<Switch>() != null ||
        context.findAncestorWidgetOfExactType<Checkbox>() != null;
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    final key = event.logicalKey;
    if (event is KeyUpEvent) {
      if (key == LogicalKeyboardKey.space && _spaceHeld) {
        if (mounted) setState(() => _spaceHeld = false);
        return KeyEventResult.handled;
      }
      return KeyEventResult.ignored;
    }
    final repeat = event is KeyRepeatEvent;
    if (event is! KeyDownEvent && !repeat) return KeyEventResult.ignored;
    final primary = FocusManager.instance.primaryFocus;
    if (_isEditableTextFocused(primary)) return KeyEventResult.ignored;
    final keyboard = HardwareKeyboard.instance;
    final ctrl = keyboard.isControlPressed;
    final alt = keyboard.isAltPressed;
    final meta = keyboard.isMetaPressed;
    if (ctrl && !alt && !meta) return _onControlShortcut(key, repeat);
    if (alt || meta) return KeyEventResult.ignored;

    if (_sliderFocused && identical(primary, _sliderFocus)) {
      if (key == LogicalKeyboardKey.escape) {
        _sliderFocus.unfocus();
        _rootFocus.requestFocus();
        return KeyEventResult.handled;
      }
      if (key == LogicalKeyboardKey.home) {
        _canvas.setZoomPhysical(ViewerCanvasController.minZoom);
        return KeyEventResult.handled;
      }
      if (key == LogicalKeyboardKey.end) {
        _canvas.setZoomPhysical(ViewerCanvasController.maxZoom);
        return KeyEventResult.handled;
      }
      // The focused Slider owns arrow keys. Home/End are handled above by the
      // zoom controller; neither may flip images while refining the ratio.
      // must never flip images while the user is refining the zoom ratio.
      return KeyEventResult.ignored;
    }

    if (key == LogicalKeyboardKey.tab) {
      if (!_isEditing &&
          (_focusMode || _prefs.bottomBarMode == BottomBarMode.auto) &&
          !_focusTabReveal) {
        setState(() => _focusTabReveal = true);
      }
      return KeyEventResult.ignored;
    }
    if (key == LogicalKeyboardKey.space) {
      if (_isEditing) return KeyEventResult.ignored;
      if (_isControlActivatedBySpace(primary)) return KeyEventResult.ignored;
      if (!_spaceHeld) setState(() => _spaceHeld = true);
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.f1) {
      if (!repeat) unawaited(_openShortcuts());
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.f11) {
      if (!repeat) _toggleFocusMode();
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.escape) {
      if (!repeat) unawaited(_handleEscape());
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.keyE) {
      if (!repeat) _handleEToggle();
      return KeyEventResult.handled;
    }
    if (_isEditing && !repeat && key == LogicalKeyboardKey.keyC) {
      if (!_cropActive) _beginCrop();
      return KeyEventResult.handled;
    }
    if (_isEditing &&
        !repeat &&
        key == LogicalKeyboardKey.enter &&
        _cropActive) {
      unawaited(_applyCrop());
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.keyR) {
      if (!repeat && !_isEditing) _quickRotate();
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.keyT) {
      if (!repeat && !_isEditing) _toggleStrip();
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.keyA) {
      if (!repeat && !_isEditing) _toggleBottomBar();
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.keyL) {
      if (!repeat) _toggleTheme();
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.keyB) {
      if (!repeat && !_isEditing) _cycleBackdrop();
      return KeyEventResult.handled;
    }
    if (_isEditing) return KeyEventResult.ignored;
    if (key == LogicalKeyboardKey.arrowLeft) {
      unawaited(_step(-1));
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.arrowRight) {
      unawaited(_step(1));
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.home) {
      if (!repeat && _browser.current != null) unawaited(_goTo(0));
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.end) {
      if (!repeat && _browser.current != null) {
        unawaited(_goTo(_browser.length - 1));
      }
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  KeyEventResult _onControlShortcut(LogicalKeyboardKey key, bool repeat) {
    if (key == LogicalKeyboardKey.keyO) {
      if (!repeat) unawaited(_openDialog());
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.digit0) {
      if (!repeat) _fit();
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.digit1) {
      if (!repeat) _actualSize();
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.equal ||
        key == LogicalKeyboardKey.numpadAdd ||
        key == LogicalKeyboardKey.add) {
      _zoomBy(ViewerCanvasController.zoomStep);
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.minus ||
        key == LogicalKeyboardKey.numpadSubtract) {
      _zoomBy(1 / ViewerCanvasController.zoomStep);
      return KeyEventResult.handled;
    }
    if (_isEditing) {
      if (key == LogicalKeyboardKey.keyZ) {
        if (!repeat) unawaited(_undoEdit());
        return KeyEventResult.handled;
      }
      if (key == LogicalKeyboardKey.keyS) {
        if (!repeat) unawaited(_saveCopy());
        return KeyEventResult.handled;
      }
    }
    if (key == LogicalKeyboardKey.keyW) {
      if (!repeat) {
        if (_isEditing) {
          _showToast('请先保留或放弃当前编辑，再关闭当前图片组。');
        } else {
          _closeCurrentGroup();
        }
      }
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  void _handleEToggle() {
    if (_isEditing) {
      if (_cropActive) {
        _cancelCrop();
      } else {
        unawaited(_requestExitEdit());
      }
    } else {
      unawaited(_enterEdit());
    }
  }

  Future<void> _handleEscape() async {
    final session = _editSession;
    if (session != null) {
      if (_cropActive) {
        _cancelCrop();
        return;
      }
      if (session.showingOriginal && !session.busy && !session.loading) {
        await _runEditAction(session.toggleOriginal);
        return;
      }
      await _requestExitEdit(fromEscape: true);
      return;
    }
    if (_stripOpen) {
      _closeStrip();
      return;
    }
    if (_focusMode) {
      _exitFocusMode();
      return;
    }
    if (_edgeHover != null) {
      _hideEdgeArrows();
      return;
    }
    if (_canvas.hasImage && !_canvas.fitted) {
      _canvas.fit();
    }
  }

  // ---------------------------------------------------------------------------
  // File opening, navigation, preferences

  Future<void> _openDialog() async {
    if (_isEditing) {
      _showToast('请先保留或放弃当前编辑，再打开其他图片。');
      return;
    }
    _hideEdgeArrows();
    List<String> paths;
    try {
      paths = await (widget.pickFiles ?? defaultPickImageFiles)();
    } on PlatformException catch (error) {
      if (mounted) _showToast('无法打开文件选择器：${error.message ?? error.code}');
      return;
    } catch (error) {
      if (mounted) _showToast('无法打开文件选择器：$error');
      return;
    }
    if (!mounted || paths.isEmpty) return;
    await _openPaths(paths);
  }

  Future<void> _openPaths(List<String> paths) async {
    if (paths.isEmpty) return;
    if (_isEditing) {
      _showToast('请先保留或放弃当前编辑，再打开其他图片。');
      return;
    }
    _hideEdgeArrows();
    _rootFocus.requestFocus();
    PerfTrace.mark('open.request', <String, Object?>{'count': paths.length});
    await _browser.openPaths(paths);
  }

  void _closeCurrentGroup() {
    if (_isEditing) {
      _showToast('请先退出编辑，再关闭当前图片组。');
      return;
    }
    _hideEdgeArrows();
    _browser.closeGroup();
    PerfTrace.mark('group.closed');
    _rootFocus.requestFocus();
  }

  Future<void> _step(int delta) async {
    if (_isEditing || _browser.current == null) return;
    if (_browser.length <= 1) return;
    _hideEdgeArrows();
    PerfTrace.mark('nav.request', <String, Object?>{'step': delta});
    await _browser.step(delta);
  }

  Future<void> _goTo(int index) async {
    if (_isEditing || _browser.current == null) return;
    _hideEdgeArrows();
    PerfTrace.mark('nav.goTo', <String, Object?>{'index': index});
    await _browser.goToIndex(index);
  }

  void _selectThumbnail(int index) {
    if (_isEditing) return;
    _hideEdgeArrows();
    unawaited(_browser.goToIndex(index));
  }

  void _toggleStrip() {
    if (_isEditing || _browser.current == null || _browser.length <= 1) return;
    if (_stripOpen) {
      _closeStrip();
      return;
    }
    _thumbnail ??= ThumbnailController(
      providerFactory:
          widget.thumbnailProviderFactory ??
          (() => IsolateThumbnailProvider.start()),
    );
    _hideEdgeArrows();
    setState(() => _stripOpen = true);
  }

  void _closeStrip() {
    if (!_stripOpen) return;
    _hideEdgeArrows();
    final thumbs = _thumbnail;
    setState(() => _stripOpen = false);
    if (thumbs != null) unawaited(thumbs.closeWorker());
  }

  void _updatePrefs(ViewerPreferences preferences) {
    widget.onPreferencesChanged(preferences);
    if (mounted) setState(() {});
  }

  void _toggleTheme() {
    _updatePrefs(_prefs.copyWith(dark: !_prefs.dark));
  }

  void _toggleBottomBar() {
    if (_isEditing) return;
    final next = _prefs.bottomBarMode == BottomBarMode.pinned
        ? BottomBarMode.auto
        : BottomBarMode.pinned;
    _pointerNearBottom = false;
    _focusTabReveal = false;
    _updatePrefs(_prefs.copyWith(bottomBarMode: next));
  }

  void _cycleBackdrop() {
    final current = _browser.current;
    if (_isEditing || current == null || current.opaque) return;
    final next = switch (_prefs.backdrop) {
      TransparentBackdrop.checker => TransparentBackdrop.white,
      TransparentBackdrop.white => TransparentBackdrop.black,
      TransparentBackdrop.black => TransparentBackdrop.checker,
    };
    _updatePrefs(_prefs.copyWith(backdrop: next));
  }

  void _toggleFocusMode() {
    if (_isEditing) {
      _showToast('请先退出编辑，再进入专注模式。');
      return;
    }
    if (_focusMode) {
      _exitFocusMode();
      return;
    }
    _hideEdgeArrows();
    if (_stripOpen) _closeStrip();
    setState(() {
      _focusMode = true;
      _focusTabReveal = false;
      _pointerAtTop = false;
      _pointerNearBottom = false;
      _spaceHeld = false;
    });
    _rootFocus.requestFocus();
  }

  void _exitFocusMode() {
    if (!_focusMode) return;
    setState(() {
      _focusMode = false;
      _focusTabReveal = false;
      _pointerAtTop = false;
      _pointerNearBottom = false;
    });
    _rootFocus.requestFocus();
  }

  void _quickRotate() {
    final current = _browser.current;
    if (_isEditing || current == null) return;
    _saveCurrentViewerMemory();
    final key = pathKey(current.path);
    final next = (_canvas.quarterTurns + 1) % 4;
    _hideEdgeArrows();
    _syncingCanvas = true;
    _canvas.setContent(
      Size(current.width.toDouble(), current.height.toDouble()),
      quarterTurns: next,
    );
    _syncingCanvas = false;
    _tempRotations[key] = next;
    _viewMemory[key] = _canvas.exportMemory();
    setState(() {});
    _showToast(
      '临时旋转 90° · 仅查看，不改动文件',
      duration: const Duration(milliseconds: 1700),
    );
  }

  // ---------------------------------------------------------------------------
  // Zoom, pan, slider

  void _fit() {
    if (!_canvas.hasImage) return;
    _hideEdgeArrows();
    _canvas.fit();
  }

  void _actualSize() {
    if (!_canvas.hasImage) return;
    _hideEdgeArrows();
    _canvas.actualSize();
  }

  void _zoomBy(double factor) {
    if (!_canvas.hasImage) return;
    _hideEdgeArrows();
    _canvas.zoomBy(factor);
  }

  void _setZoomPreset(double value) {
    if (!_canvas.hasImage) return;
    _hideEdgeArrows();
    _canvas.setZoomPhysical(value);
  }

  Future<void> _customZoom() async {
    if (!_canvas.hasImage) return;
    final c = _colors;
    final value = await showCustomZoomDialog(
      context,
      c: c,
      currentZoom: _canvas.zoom,
    );
    if (!mounted || value == null) return;
    _hideEdgeArrows();
    _canvas.setZoomPhysical(value);
  }

  void _onSliderStart() {
    _hideEdgeArrows();
    // Slider.onChangeStart also fires for keyboard arrow/Home/End actions.
    // Only an actual pointer press should engage the slight 100% magnet, or
    // the first keyboard step away from 100% would snap straight back.
    final draggingWithPointer = _pointerPressed;
    if (mounted) setState(() => _sliderDragActive = draggingWithPointer);
  }

  void _onSliderChanged(double value) {
    if (!_canvas.hasImage) return;
    final zoom = ViewerCanvasController.zoomFromSliderValue(
      value,
      snap: _sliderDragActive,
    );
    _canvas.setZoomPhysical(zoom);
  }

  void _onSliderEnd() {
    if (_sliderDragActive && mounted) setState(() => _sliderDragActive = false);
  }

  void _onFooterPopupOpened() {
    if (mounted) setState(() => _footerMenuOpen = true);
  }

  void _onFooterPopupClosed() {
    if (mounted && _footerMenuOpen) setState(() => _footerMenuOpen = false);
  }

  // ---------------------------------------------------------------------------
  // More menu, settings, properties, shortcuts

  Future<void> _showMoreMenu(BuildContext anchorContext) async {
    final c = _colors;
    final anchor = anchorContext.findRenderObject();
    final overlay = Overlay.of(context).context.findRenderObject();
    if (anchor is! RenderBox || overlay is! RenderBox) return;
    final offset = anchor.localToGlobal(
      Offset(0, anchor.size.height + 4),
      ancestor: overlay,
    );
    final current = _browser.current;
    final canBackdrop = current != null && !current.opaque;
    final selected = await showMenu<String>(
      context: context,
      color: c.surface,
      elevation: 10,
      position: RelativeRect.fromLTRB(
        offset.dx,
        offset.dy,
        overlay.size.width - offset.dx,
        overlay.size.height - offset.dy,
      ),
      items: <PopupMenuEntry<String>>[
        PopupMenuItem<String>(
          value: 'open',
          height: 34,
          child: _menuRow(c, Icons.folder_open_outlined, '打开图片…', 'Ctrl+O'),
        ),
        PopupMenuItem<String>(
          value: 'info',
          height: 34,
          enabled: current != null,
          child: _menuRow(c, Icons.info_outline, '图片信息与引擎…', null),
        ),
        if (current?.snapshot.diagnostics.source == ViewerSourceFormat.png)
          PopupMenuItem<String>(
            value: 'metadata',
            height: 34,
            child: _menuRow(c, Icons.privacy_tip_outlined, 'PNG 元数据…', null),
          ),
        if (current != null && current.snapshot.diagnostics.frameCount > 1)
          PopupMenuItem<String>(
            value: 'frame',
            height: 34,
            child: _menuRow(c, Icons.photo_outlined, '导出当前帧或页面…', null),
          ),
        if (current?.snapshot.diagnostics.animated == true)
          PopupMenuItem<String>(
            value: 'animation',
            height: 34,
            child: _menuRow(c, Icons.movie_outlined, '另存为 APNG…', null),
          ),
        if (current != null)
          PopupMenuItem<String>(
            value: 'compose',
            height: 34,
            child: _menuRow(c, Icons.collections_outlined, '多图合成 APNG…', null),
          ),
        const PopupMenuDivider(height: 7),
        PopupMenuItem<String>(
          value: 'toggle-bar',
          height: 34,
          child: _menuRow(
            c,
            Icons.vertical_align_bottom,
            _prefs.bottomBarMode == BottomBarMode.pinned
                ? '切换底栏为自动隐藏'
                : '切换底栏为固定显示',
            'A',
          ),
        ),
        PopupMenuItem<String>(
          value: 'cycle-backdrop',
          height: 34,
          enabled: canBackdrop,
          child: _menuRow(c, Icons.grid_on, '切换透明背景', 'B'),
        ),
        const PopupMenuDivider(height: 7),
        PopupMenuItem<String>(
          value: 'settings',
          height: 34,
          child: _menuRow(c, Icons.tune, '偏好设置…', null),
        ),
        PopupMenuItem<String>(
          value: 'shortcuts',
          height: 34,
          child: _menuRow(c, Icons.keyboard_outlined, '键盘快捷键', 'F1'),
        ),
        PopupMenuItem<String>(
          value: 'close-group',
          height: 34,
          enabled: current != null,
          child: _menuRow(c, Icons.close, '关闭当前图片组', 'Ctrl+W'),
        ),
      ],
    );
    if (!mounted || selected == null) return;
    switch (selected) {
      case 'open':
        await _openDialog();
        break;
      case 'info':
        await _showImageInfo();
        break;
      case 'metadata':
      case 'frame':
      case 'animation':
      case 'compose':
        final image = _browser.current;
        if (image != null && image.path == current?.path) {
          await _exportImage(image, selected);
        }
        break;
      case 'toggle-bar':
        _toggleBottomBar();
        break;
      case 'cycle-backdrop':
        _cycleBackdrop();
        break;
      case 'settings':
        await _openSettings();
        break;
      case 'shortcuts':
        await _openShortcuts();
        break;
      case 'close-group':
        _closeCurrentGroup();
        break;
    }
  }

  Widget _menuRow(InkColors c, IconData icon, String label, String? shortcut) {
    return Row(
      children: [
        Icon(icon, size: 15, color: c.textSecondary),
        const SizedBox(width: 8),
        Expanded(
          child: Text(label, style: T.ui12.copyWith(color: c.text)),
        ),
        if (shortcut != null) ...[
          const SizedBox(width: 18),
          Text(
            shortcut,
            style: T.numSm.copyWith(fontSize: 10.5, color: c.textTertiary),
          ),
        ],
      ],
    );
  }

  Future<void> _openShortcuts() async {
    await showShortcutsDialog(context, c: _colors);
  }

  Future<void> _openSettings() async {
    await showSettingsDialog(
      context,
      preferences: _prefs,
      engine: _browser.current?.engine,
      storePath: widget.preferencesPath,
      onChanged: _updatePrefs,
    );
  }

  bool _exporting = false;
  Future<void> _exportImage(BrowserImageRecord current, String action) async {
    if (_exporting) return;
    _exporting = true;
    if (_browser.playing) _browser.togglePlayback();
    try {
      final library = current.engine.libraryPath;
      final base = p.basenameWithoutExtension(current.path);
      final single = action == 'frame', compose = action == 'compose';
      final index = current.snapshot.diagnostics.frameIndex;
      final png = single || action == 'metadata';
      final ext = png ? 'png' : 'apng';
      final Uint8List bytes;
      if (action == 'metadata') {
        final info = await inspectPng(library, current.path);
        if (!mounted) return;
        final all = await showDialog<bool>(
          context: context,
          builder: (ctx) => ViewerDialogShell(
            c: _colors,
            title: 'PNG 元数据',
            actions: [
              ViewerOutlinedButton(
                c: _colors,
                label: '取消',
                onTap: () => Navigator.pop(ctx),
              ),
              ViewerOutlinedButton(
                c: _colors,
                label: '仅保留像素',
                onTap: () => Navigator.pop(ctx, true),
              ),
              ViewerFilledButton(
                c: _colors,
                label: '移除个人信息',
                onTap: () => Navigator.pop(ctx, false),
              ),
            ],
            child: SingleChildScrollView(
              child: Text(
                '${info.summary}\n\n移除个人信息会删除 EXIF、文本和时间块，保留其他数据。未知扩展块或图像本身仍可能包含个人信息。\n\n仅保留像素会同时移除色彩配置，外观可能变化。两种操作均另存副本。',
                style: TextStyle(color: _colors.text, height: 1.6),
              ),
            ),
          ),
        );
        if (all == null || !mounted) return;
        bytes = await Isolate.run(() => filterPng(info.bytes, stripAll: all));
      } else {
        final paths = compose
            ? await (widget.pickFiles ?? defaultPickImageFiles)()
            : [current.path];
        if (!mounted || paths.isEmpty) return;
        if (compose && paths.length < 2) {
          _showToast('请选择至少两张同尺寸的静态图片。');
          return;
        }
        final settings = single
            ? null
            : await animationOptions(context, _colors, composing: compose);
        if (!mounted || (!single && settings == null)) return;
        _showToast('正在生成 8 位副本…');
        final result = await renderSequence(
          library,
          paths,
          singleFrame: single ? index : null,
          delayMs: settings?.delay,
          loops: settings?.loops,
        );
        bytes = result.bytes;
        if (!mounted) return;
        if (!single &&
            await showDialog<bool>(
                  context: context,
                  builder: (ctx) => AnimationPreview(_colors, result.preview),
                ) !=
                true) {
          return;
        }
      }
      if (!mounted) return;
      final suffix = single
          ? 'frame-${index + 1}'
          : png
          ? 'clean'
          : 'animation';
      final target = await (widget.pickSavePath ?? defaultPickSavePath)(
        '$base-$suffix.$ext',
        [ext],
      );
      if (target == null || target.isEmpty || !mounted) return;
      await writeNewCopy(withExtension(target, ext), bytes);
      if (mounted) _showToast('副本已保存，原件未改动。');
    } on FileSystemException {
      if (mounted) _showToast('无法读写文件，请确认权限并使用尚不存在的新文件名。');
    } on FormatException catch (error) {
      if (mounted) _showToast(error.message);
    } catch (_) {
      if (mounted) _showToast('此文件无法按所选方式导出。请检查格式和尺寸。');
    } finally {
      _exporting = false;
    }
  }

  Future<void> _showImageInfo() async {
    final current = _browser.current;
    if (current == null) return;
    await showImagePropertiesDialog(
      context,
      c: _colors,
      path: current.path,
      image: current,
      engine: current.engine,
    );
  }

  // ---------------------------------------------------------------------------
  // On-demand edit session

  void _onEditChanged() {
    if (!mounted) return;
    final session = _editSession;
    if (session == null) return;
    _syncEditCanvas(session);
    setState(() {});
  }

  void _syncEditCanvas(EditSession session) {
    if (_editSession != session || session.disposed) return;
    final image = session.displayedImage;
    final size = session.displayPixelSize;
    if (image == null || size.isEmpty) return;
    if (!_editImageAttached) {
      _syncingCanvas = true;
      _canvas.setContent(size, quarterTurns: 0, fit: true);
      _syncingCanvas = false;
    } else if (!identical(image, _lastEditImage) || size != _lastEditSize) {
      final memory = _canvas.exportMemory();
      _syncingCanvas = true;
      _canvas.setContent(size, quarterTurns: 0, restore: memory);
      _syncingCanvas = false;
    } else {
      return;
    }
    _editImageAttached = true;
    _editDisplayImage = image;
    _lastEditImage = image;
    _lastEditSize = size;
  }

  Future<void> _enterEdit() async {
    if (_editSession != null) return;
    final current = _browser.current;
    if (current == null) {
      _showToast('当前没有可编辑的图片。');
      return;
    }
    if (current.snapshot.diagnostics.readOnly) {
      _showToast('这张图片仅支持浏览，不能进入编辑。');
      return;
    }
    _saveCurrentViewerMemory();
    _hideEdgeArrows();
    final session = EditSession.pending(
      path: current.path,
      backend: widget.editBackend,
    );
    session.addListener(_onEditChanged);
    final thumbs = _thumbnail;
    if (_stripOpen) {
      _stripOpen = false;
      if (thumbs != null) unawaited(thumbs.closeWorker());
    }
    setState(() {
      _editSession = session;
      _cropActive = false;
      _cropPixels = null;
      _editImageAttached = false;
      _editDisplayImage = null;
      _lastEditImage = null;
      _lastEditSize = null;
      _focusMode = false;
      _spaceHeld = false;
      _sliderDragActive = false;
      _rootFocus.requestFocus();
    });
    PerfTrace.mark('edit.openRequested');
    await session.ready;
    if (!mounted || _editSession != session) return;
    _syncEditCanvas(session);
    if (session.failed) {
      PerfTrace.mark('edit.failed');
      final message = session.error?.friendlyMessage ?? '未知错误';
      session.removeListener(_onEditChanged);
      setState(() {
        _editSession = null;
        _editImageAttached = false;
        _editDisplayImage = null;
      });
      await session.close();
      if (!mounted) return;
      final latest = _browser.current;
      if (latest != null) _attachViewerImage(latest);
      setState(() {});
      _showToast('无法进入编辑：$message');
      return;
    }
    if (mounted) setState(() {});
    PerfTrace.mark('edit.ready');
  }

  Future<void> _runEditAction(Future<void> Function() action) async {
    try {
      await action();
    } catch (error) {
      if (mounted) {
        _showToast(
          '编辑未完成：${asViewerException(error).friendlyMessage}',
          duration: const Duration(milliseconds: 4200),
        );
      }
    }
  }

  Future<void> _requestExitEdit({bool fromEscape = false}) async {
    final session = _editSession;
    if (session == null) return;
    if (session.busy || session.loading) {
      if (!fromEscape) _showToast('正在处理编辑操作，请稍候再退出。');
      return;
    }
    if (fromEscape && session.showingOriginal) {
      await _runEditAction(session.toggleOriginal);
      return;
    }
    if (session.isDirty) {
      final discard = await showDiscardEditDialog(
        context,
        c: _colors,
        fileName: fileNameOf(session.path),
      );
      if (!mounted || _editSession != session || !discard) return;
    }
    await _exitEdit();
  }

  Future<void> _exitEdit() async {
    final session = _editSession;
    if (session == null) return;
    session.removeListener(_onEditChanged);
    _edgeHover = null;
    _cropActive = false;
    _cropPixels = null;
    _editImageAttached = false;
    _editDisplayImage = null;
    _lastEditImage = null;
    _lastEditSize = null;
    _spaceHeld = false;
    _sliderDragActive = false;
    setState(() => _editSession = null);
    final current = _browser.current;
    if (current != null) {
      _attachViewerImage(current);
      setState(() {});
    }
    await session.close();
    PerfTrace.mark('edit.exit');
    if (mounted) _rootFocus.requestFocus();
  }

  Future<void> _rotateActual(bool clockwise) async {
    final session = _editSession;
    if (session == null || !session.canEdit || _cropActive) return;
    await _runEditAction(() => session.rotate(clockwise: clockwise));
  }

  Future<void> _undoEdit() async {
    final session = _editSession;
    if (session == null ||
        !session.canUndo ||
        _cropActive ||
        session.showingOriginal) {
      return;
    }
    await _runEditAction(session.undo);
  }

  Future<void> _beginResize() async {
    final session = _editSession;
    if (session == null || !session.canEdit || _cropActive) return;
    final snapshot = session.snapshot;
    if (snapshot == null) return;
    final ratio = await showScaleDialog(
      context,
      c: _colors,
      snapshot: snapshot,
    );
    if (!mounted || ratio == null || _editSession != session) return;
    await _runEditAction(
      () => session.scale(
        numerator: ratio.numerator,
        denominator: ratio.denominator,
      ),
    );
  }

  Future<void> _beginGrayscale() async {
    final session = _editSession;
    if (session == null || !session.canEdit || _cropActive) return;
    await _runEditAction(session.grayscaleSelected);
  }

  Future<void> _toggleCompare() async {
    final session = _editSession;
    if (session == null || session.busy || session.loading || _cropActive) {
      return;
    }
    if (!session.canCompare && !session.showingOriginal) return;
    await _runEditAction(session.toggleOriginal);
  }

  void _beginCrop() {
    final session = _editSession;
    if (session == null ||
        session.busy ||
        session.loading ||
        !session.canEdit) {
      return;
    }
    final snapshot = session.snapshot;
    if (snapshot == null) return;
    _hideEdgeArrows();
    _canvas.fit();
    setState(() {
      _cropPixels = initialCropRect(snapshot.width, snapshot.height);
      _cropActive = true;
    });
  }

  void _toggleCropButton() {
    if (_cropActive) return;
    _beginCrop();
  }

  void _cancelCrop() {
    if (!_cropActive) return;
    setState(() {
      _cropActive = false;
      _cropPixels = null;
    });
    _rootFocus.requestFocus();
  }

  Future<void> _applyCrop() async {
    final session = _editSession;
    final rect = _cropPixels;
    if (session == null || rect == null || !_cropActive || session.busy) return;
    final snapshot = session.snapshot;
    if (snapshot == null) return;
    final pixels = integerCropRect(rect, snapshot.width, snapshot.height);
    if (pixels.x == 0 &&
        pixels.y == 0 &&
        pixels.width == snapshot.width &&
        pixels.height == snapshot.height) {
      _cancelCrop();
      _showToast('裁剪范围覆盖整张图片，无需应用。');
      return;
    }
    try {
      await session.crop(
        x: pixels.x,
        y: pixels.y,
        width: pixels.width,
        height: pixels.height,
      );
      if (!mounted || _editSession != session) return;
      setState(() {
        _cropActive = false;
        _cropPixels = null;
      });
      _rootFocus.requestFocus();
    } catch (error) {
      if (mounted) {
        _showToast(
          '裁剪未应用：${asViewerException(error).friendlyMessage}',
          duration: const Duration(milliseconds: 4200),
        );
      }
    }
  }

  Future<void> _showLayers(BuildContext anchorContext) async {
    final session = _editSession;
    final snapshot = session?.snapshot;
    if (session == null ||
        snapshot == null ||
        !session.canEdit ||
        _cropActive) {
      return;
    }
    final c = _colors;
    final anchor = anchorContext.findRenderObject();
    final overlay = Overlay.of(context).context.findRenderObject();
    if (anchor is! RenderBox || overlay is! RenderBox) return;
    final offset = anchor.localToGlobal(
      Offset(0, anchor.size.height + 4),
      ancestor: overlay,
    );
    final selectedId = session.selectedInstance?.id;
    final items = <PopupMenuEntry<String>>[
      for (final instance in snapshot.instances.reversed)
        PopupMenuItem<String>(
          value: instance.id,
          height: 34,
          child: Row(
            children: [
              SizedBox(
                width: 20,
                child: instance.id == selectedId
                    ? Icon(Icons.check, size: 14, color: viewerActiveAccent(c))
                    : null,
              ),
              Expanded(
                child: Text(
                  instance.id,
                  style: T.ui12.copyWith(
                    color: c.text,
                    fontWeight: instance.id == selectedId
                        ? FontWeight.w600
                        : FontWeight.w400,
                  ),
                ),
              ),
              Text(
                '${instance.resource} · ${instance.x},${instance.y}',
                style: T.numSm.copyWith(fontSize: 10.5, color: c.textTertiary),
              ),
            ],
          ),
        ),
      const PopupMenuDivider(height: 7),
      PopupMenuItem<String>(
        value: '__duplicate__',
        height: 34,
        child: Row(
          children: [
            Icon(Icons.content_copy, size: 14, color: c.textSecondary),
            const SizedBox(width: 7),
            Text('向右复制所选图层', style: T.ui12.copyWith(color: c.text)),
          ],
        ),
      ),
    ];
    final choice = await showMenu<String>(
      context: context,
      color: c.surface,
      elevation: 10,
      position: RelativeRect.fromLTRB(
        offset.dx,
        offset.dy,
        overlay.size.width - offset.dx,
        overlay.size.height - offset.dy,
      ),
      items: items,
    );
    if (!mounted || choice == null || _editSession != session) return;
    if (choice == '__duplicate__') {
      await _runEditAction(session.duplicateSelected);
    } else {
      session.selectInstance(choice);
    }
  }

  Future<void> _saveCopy() async {
    final session = _editSession;
    if (session == null) return;
    if (_cropActive) {
      _showToast('请先应用或取消裁剪，再另存副本。');
      return;
    }
    if (session.showingOriginal) {
      _showToast('当前显示的是原图对比，请先返回编辑结果再另存副本。');
      return;
    }
    if (session.loading || session.busy || session.opened == null) return;
    final snapshot = session.snapshot;
    if (snapshot == null) return;
    _hideEdgeArrows();
    final choice = await showExportDialog(
      context,
      c: _colors,
      snapshot: snapshot,
    );
    if (!mounted || choice == null || _editSession != session) return;
    final format = choice.format;
    final base = p.basenameWithoutExtension(session.path);
    final suggested = '$base-edited.${format.extension}';
    final String? requested;
    try {
      requested = await (widget.pickSavePath ?? defaultPickSavePath)(
        suggested,
        <String>[format.extension],
      );
    } catch (error) {
      if (mounted) _showToast('无法选择保存位置：$error');
      return;
    }
    if (!mounted || _editSession != session) return;
    if (requested == null || requested.trim().isEmpty) {
      _showToast('已取消另存，当前编辑仍保留。');
      return;
    }
    try {
      final saved = await session.exportTo(
        format,
        requested,
        metadata: choice.metadata,
      );
      if (!mounted || _editSession != session) return;
      _showToast('已另存为 ${fileNameOf(saved)} · 原件未改动');
      await _exitEdit();
    } catch (error) {
      if (mounted) {
        _showToast(
          '另存失败：${asViewerException(error).friendlyMessage} 当前编辑仍保留，可更换位置重试。',
          duration: const Duration(milliseconds: 5000),
        );
      }
    }
  }

  // ---------------------------------------------------------------------------
  // Native window

  Future<void> _syncMaximizedState() async {
    if (!widget.nativeWindow) return;
    try {
      final value = await windowManager.isMaximized();
      if (mounted && value != _windowMaximized) {
        setState(() => _windowMaximized = value);
      }
    } catch (_) {}
  }

  void _minimizeWindow() {
    if (!widget.nativeWindow) return;
    unawaited(windowManager.minimize().catchError((_) {}));
  }

  Future<void> _toggleMaximizeWindow() async {
    if (!widget.nativeWindow) return;
    try {
      if (await windowManager.isMaximized()) {
        await windowManager.unmaximize();
      } else {
        await windowManager.maximize();
      }
      await _syncMaximizedState();
    } catch (_) {}
  }

  void _startWindowDrag() {
    if (!widget.nativeWindow) return;
    unawaited(windowManager.startDragging().catchError((_) {}));
  }

  void _showSystemMenu() {
    if (!widget.nativeWindow) return;
    unawaited(windowManager.popUpWindowMenu().catchError((_) {}));
  }

  Future<void> _handleWindowClose() async {
    if (_closingWindow) return;
    final session = _editSession;
    if (session != null) {
      if (session.busy || session.loading) {
        _showToast('正在处理编辑操作，请稍候再关闭窗口。');
        return;
      }
      if (session.isDirty) {
        final discard = await showDiscardEditDialog(
          context,
          c: _colors,
          fileName: fileNameOf(session.path),
        );
        if (!mounted || !discard) return;
      }
      await _exitEdit();
    }
    if (!widget.nativeWindow) return;
    _closingWindow = true;
    try {
      await windowManager.setPreventClose(false);
      await windowManager.close();
    } catch (_) {
      _closingWindow = false;
    }
  }

  @override
  void onWindowClose() {
    if (widget.nativeWindow) unawaited(_handleWindowClose());
  }

  @override
  void onWindowMaximize() {
    if (mounted) setState(() => _windowMaximized = true);
  }

  @override
  void onWindowUnmaximize() {
    if (mounted) setState(() => _windowMaximized = false);
  }

  @override
  void onWindowMinimize() {
    _resumeAnimation = _browser.playing;
    if (_resumeAnimation) _browser.togglePlayback();
  }

  @override
  void onWindowRestore() {
    if (_resumeAnimation && !_browser.playing) _browser.togglePlayback();
    _resumeAnimation = false;
    if (mounted) setState(() => _windowMaximized = false);
  }

  // ---------------------------------------------------------------------------
  // Build

  Widget _topBarWidget(InkColors c, {bool overlay = false}) {
    final mode = _isEditing
        ? ViewerChromeMode.editing
        : (_browser.hasSession
              ? ViewerChromeMode.viewing
              : ViewerChromeMode.empty);
    final title = _isEditing
        ? (_editSession?.title ?? _browser.displayTitle)
        : (_browser.hasSession ? _browser.displayTitle : null);
    final canEdit = _browser.current != null && !_isEditing;
    return Focus(
      canRequestFocus: false,
      onFocusChange: _onHeaderFocus,
      child: ViewerTopBar(
        c: c,
        mode: mode,
        title: title,
        bottomBarMode: _prefs.bottomBarMode,
        canRotate: canEdit,
        readOnly: _browser.current?.snapshot.diagnostics.readOnly ?? false,
        canOpen: !_isEditing,
        overlay: overlay,
        maximized: _windowMaximized,
        onOpen: () => unawaited(_openDialog()),
        onRotate: _quickRotate,
        onEdit: () => unawaited(_enterEdit()),
        onMore: (context) => unawaited(_showMoreMenu(context)),
        onToggleBottomBar: _toggleBottomBar,
        onToggleTheme: _toggleTheme,
        onMinimize: _minimizeWindow,
        onToggleMaximize: () => unawaited(_toggleMaximizeWindow()),
        onClose: () => unawaited(_handleWindowClose()),
        onTitlePanStart: _startWindowDrag,
        onTitleDoubleTap: () => unawaited(_toggleMaximizeWindow()),
        onTitleSecondaryTap: _showSystemMenu,
      ),
    );
  }

  Widget _canvasWidget(InkColors c) {
    final editing = _isEditing;
    final current = _browser.current;
    ui.Image? image;
    bool opaque;
    if (editing) {
      image = _editImageAttached ? _editDisplayImage : current?.image;
      opaque = _editImageAttached
          ? (_editSession?.snapshot?.diagnostics.opaque ?? true)
          : (current?.opaque ?? true);
    } else {
      image = current?.image;
      opaque = current?.opaque ?? true;
    }
    final canEdge = !editing && current != null && _browser.length > 1;
    final canPrev = canEdge && _browser.canGoPrevious;
    final canNext = canEdge && _browser.canGoNext;
    final showPrev =
        canPrev && !_browser.loading && _edgeHover == EdgeSide.previous;
    final showNext =
        canNext && !_browser.loading && _edgeHover == EdgeSide.next;
    return ImageCanvas(
      key: const ValueKey<String>('viewer-image-canvas'),
      canvas: _canvas,
      c: c,
      image: image,
      cancelRegion: _browser.engine.cancelRegion,
      loadRegion:
          !editing && !_browser.loading && current != null && current.isPreview
          ? (region) => _browser.renderRegion(current, region)
          : null,
      dark: _dark,
      transparentImage: !opaque,
      backdrop: _prefs.backdrop,
      spaceHeld: _spaceHeld && !editing,
      cropActive: editing && _cropActive && _editImageAttached,
      cropRect: _cropPixels,
      onCropChanged: (rect) => setState(() => _cropPixels = rect),
      canPrevious: canPrev,
      canNext: canNext,
      showPreviousArrow: showPrev,
      showNextArrow: showNext,
      enableEdgeNavigation: canEdge,
      onEdgeHover: _onEdgeHover,
      onPrevious: () => unawaited(_step(-1)),
      onNext: () => unawaited(_step(1)),
      onPanStarted: _onPanStarted,
      onDoubleClick: _onDoubleClick,
      onFocusRequested: () {
        if (!_rootFocus.hasFocus) _rootFocus.requestFocus();
      },
    );
  }

  Widget _buildStage(InkColors c) {
    final current = _browser.current;
    final canvas = _canvasWidget(c);
    if (current != null) return canvas;
    if (_browser.error != null || !_browser.loading) {
      return Stack(
        fit: StackFit.expand,
        children: [
          canvas,
          Positioned.fill(
            child: _InitialErrorView(
              c: c,
              browser: _browser,
              onOpen: () => unawaited(_openDialog()),
            ),
          ),
        ],
      );
    }
    return Stack(
      fit: StackFit.expand,
      children: [
        canvas,
        Center(
          child: SizedBox(
            width: 24,
            height: 24,
            child: CircularProgressIndicator(
              strokeWidth: 2,
              color: c.textSecondary.withValues(alpha: 0.85),
            ),
          ),
        ),
      ],
    );
  }

  Widget _footerWidget(InkColors c, {required bool overlay}) {
    final current = _browser.current!;
    return Focus(
      canRequestFocus: false,
      onFocusChange: _onFooterFocus,
      child: ViewerBottomBar(
        c: c,
        dark: _dark,
        image: current,
        index: _browser.currentIndex,
        total: _browser.length,
        loading: _browser.loading,
        playing: _browser.playing,
        onTogglePlayback: _browser.togglePlayback,
        onStepFrame: (delta) => unawaited(_browser.stepFrame(delta)),
        stripOpen: _stripOpen,
        canvas: _canvas,
        backdrop: _prefs.backdrop,
        sliderDragActive: _sliderDragActive,
        sliderFocused: _sliderFocused,
        sliderFocusNode: _sliderFocus,
        overlay: overlay,
        onToggleStrip: _toggleStrip,
        onFit: _fit,
        onActual: _actualSize,
        onZoomOut: () => _zoomBy(1 / ViewerCanvasController.zoomStep),
        onZoomIn: () => _zoomBy(ViewerCanvasController.zoomStep),
        onZoomPreset: _setZoomPreset,
        onCustomZoom: () => unawaited(_customZoom()),
        onSliderChanged: _onSliderChanged,
        onSliderStart: _onSliderStart,
        onSliderEnd: _onSliderEnd,
        onCycleBackdrop: _cycleBackdrop,
        onToggleFocus: _toggleFocusMode,
        onPopupOpened: _onFooterPopupOpened,
        onPopupClosed: _onFooterPopupClosed,
      ),
    );
  }

  Widget _stripWidget(InkColors c) {
    final controller = _thumbnail;
    if (controller == null) return const SizedBox.shrink();
    return ThumbnailStrip(
      c: c,
      controller: controller,
      paths: _browser.paths,
      currentIndex: _browser.currentIndex,
      onSelect: _selectThumbnail,
    );
  }

  Widget _buildEmpty(InkColors c) {
    return Column(
      children: [
        _topBarWidget(c),
        Expanded(
          child: EmptyCanvas(c: c, onOpen: () => unawaited(_openDialog())),
        ),
      ],
    );
  }

  Widget _buildPinnedViewer(InkColors c) {
    final hasCurrent = _browser.current != null;
    return Column(
      children: [
        _topBarWidget(c),
        Expanded(child: _buildStage(c)),
        if (_stripVisible) _stripWidget(c),
        if (hasCurrent)
          SizedBox(height: 36, child: _footerWidget(c, overlay: false)),
      ],
    );
  }

  Widget _buildAutoOrFocusViewer(InkColors c) {
    final current = _browser.current;
    final Widget content;
    if (_focusMode) {
      content = _buildStage(c);
    } else {
      content = Column(
        children: [
          _topBarWidget(c),
          Expanded(child: _buildStage(c)),
        ],
      );
    }
    final footerShown = _footerShown;
    final headerShown = _headerShown;
    return Stack(
      fit: StackFit.expand,
      children: [
        content,
        if (_stripVisible)
          Positioned(
            left: 0,
            right: 0,
            bottom: 36,
            child: IgnorePointer(
              ignoring: !footerShown,
              child: Opacity(
                opacity: footerShown ? 1 : 0,
                child: _stripWidget(c),
              ),
            ),
          ),
        if (current != null)
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: IgnorePointer(
              ignoring: !footerShown,
              child: Opacity(
                opacity: footerShown ? 1 : 0,
                child: _footerWidget(c, overlay: true),
              ),
            ),
          ),
        if (_focusMode)
          Positioned(
            left: 0,
            right: 0,
            top: 0,
            child: IgnorePointer(
              ignoring: !headerShown,
              child: Opacity(
                opacity: headerShown ? 1 : 0,
                child: _topBarWidget(c, overlay: true),
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildEditLayout(InkColors c) {
    final session = _editSession!;
    final snapshot = session.snapshot;
    final layersAvailable =
        snapshot != null &&
        (session.isProjectSource || snapshot.instances.length > 1);
    return Column(
      children: [
        _topBarWidget(c),
        EditToolbar(
          c: c,
          sessionBusy: session.busy || session.loading,
          canUndo: session.canUndo && !_cropActive,
          canEditCurrent: session.canEdit,
          cropActive: _cropActive,
          showingOriginal: session.showingOriginal,
          canCompare: session.canCompare && !_cropActive,
          isDirty: session.isDirty,
          layersAvailable: layersAvailable,
          layerCount: snapshot?.instances.length ?? 0,
          selectedLayerLabel: session.selectedInstance?.id ?? '—',
          dimensionsLabel: session.opened == null
              ? '—'
              : '${session.displayPixelSize.width.round()} × ${session.displayPixelSize.height.round()}',
          canSave:
              !session.loading &&
              !session.busy &&
              session.opened != null &&
              !_cropActive &&
              !session.showingOriginal,
          onExit: () => unawaited(_requestExitEdit()),
          onUndo: () => unawaited(_undoEdit()),
          precision: snapshot?.diagnostics.bitDepthReduced ?? false,
          onAngle: () async {
            final image = session.image;
            if (image == null || !session.canEdit) return;
            final angle = await showDialog<double>(
              context: context,
              builder: (_) => AngleDialog(c, image),
            );
            if (mounted &&
                angle != null &&
                session == _editSession &&
                session.canEdit) {
              await _runEditAction(() => session.rotateAngle(angle));
            }
          },
          onRotateLeft: () => unawaited(_rotateActual(false)),
          onRotateRight: () => unawaited(_rotateActual(true)),
          onCrop: _toggleCropButton,
          onResize: () => unawaited(_beginResize()),
          onGrayscale: () => unawaited(_beginGrayscale()),
          onCompare: () => unawaited(_toggleCompare()),
          onLayers: (context) => unawaited(_showLayers(context)),
          onSaveCopy: () => unawaited(_saveCopy()),
          onCancelCrop: _cancelCrop,
          onApplyCrop: () => unawaited(_applyCrop()),
        ),
        Expanded(
          child: Stack(
            fit: StackFit.expand,
            children: [
              _buildStage(c),
              if (!_editImageAttached && !session.failed)
                Positioned(
                  top: 12,
                  left: 0,
                  right: 0,
                  child: Center(
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 11,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: viewerToastSurface(c),
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(color: c.chromeLine),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          SizedBox(
                            width: 12,
                            height: 12,
                            child: CircularProgressIndicator(
                              strokeWidth: 1.5,
                              color: c.textSecondary,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            '正在打开编辑会话…',
                            style: T.ui11.copyWith(color: c.textSecondary),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }

  double _toastBottomOffset() {
    if (_isEditing) return 14;
    if (_browser.current == null) return 16;
    if (!_focusMode && _prefs.bottomBarMode == BottomBarMode.pinned) {
      return 36 + (_stripVisible ? 81 : 0) + 12;
    }
    final footerHeight = _footerShown ? 36 + (_stripVisible ? 81 : 0) : 0;
    return footerHeight + 12;
  }

  Widget _withNativeResizeHandles(Widget child) {
    if (!widget.nativeWindow) return child;
    return Stack(
      fit: StackFit.expand,
      children: [
        child,
        Positioned(
          left: 0,
          top: 10,
          bottom: 10,
          width: 5,
          child: _ResizeHandle(
            edge: ResizeEdge.left,
            cursor: SystemMouseCursors.resizeLeftRight,
          ),
        ),
        Positioned(
          right: 0,
          top: 10,
          bottom: 10,
          width: 5,
          child: _ResizeHandle(
            edge: ResizeEdge.right,
            cursor: SystemMouseCursors.resizeLeftRight,
          ),
        ),
        Positioned(
          top: 0,
          left: 10,
          right: 10,
          height: 4,
          child: _ResizeHandle(
            edge: ResizeEdge.top,
            cursor: SystemMouseCursors.resizeUpDown,
          ),
        ),
        Positioned(
          bottom: 0,
          left: 10,
          right: 10,
          height: 5,
          child: _ResizeHandle(
            edge: ResizeEdge.bottom,
            cursor: SystemMouseCursors.resizeUpDown,
          ),
        ),
        Positioned(
          left: 0,
          top: 0,
          width: 10,
          height: 10,
          child: _ResizeHandle(
            edge: ResizeEdge.topLeft,
            cursor: SystemMouseCursors.resizeUpLeftDownRight,
          ),
        ),
        Positioned(
          right: 0,
          top: 0,
          width: 10,
          height: 10,
          child: _ResizeHandle(
            edge: ResizeEdge.topRight,
            cursor: SystemMouseCursors.resizeUpRightDownLeft,
          ),
        ),
        Positioned(
          left: 0,
          bottom: 0,
          width: 10,
          height: 10,
          child: _ResizeHandle(
            edge: ResizeEdge.bottomLeft,
            cursor: SystemMouseCursors.resizeUpRightDownLeft,
          ),
        ),
        Positioned(
          right: 0,
          bottom: 0,
          width: 10,
          height: 10,
          child: _ResizeHandle(
            edge: ResizeEdge.bottomRight,
            cursor: SystemMouseCursors.resizeUpLeftDownRight,
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = _colors;
    final Widget body;
    if (_isEditing) {
      body = _buildEditLayout(c);
    } else if (!_focusMode && _prefs.bottomBarMode == BottomBarMode.pinned) {
      body = _browser.hasSession ? _buildPinnedViewer(c) : _buildEmpty(c);
    } else if (_browser.hasSession) {
      body = _buildAutoOrFocusViewer(c);
    } else {
      // No group while auto/focus is not a normal state (focus exits when the
      // group closes), but keep launch quiet in every preference combination.
      body = _focusMode ? _buildEmpty(c) : _buildEmpty(c);
    }

    Widget layered = Stack(
      fit: StackFit.expand,
      children: [
        body,
        if (_dragging)
          DropOverlay(message: _isEditing ? '请先保留或放弃当前编辑，再拖入其他图片' : '松手打开图片'),
        if (_toast != null)
          Positioned(
            left: 24,
            right: 24,
            bottom: _toastBottomOffset(),
            child: Center(
              child: ViewerToast(c: c, message: _toast!),
            ),
          ),
      ],
    );

    if (widget.enableDrop) {
      layered = DropTarget(
        onDragEntered: (_) {
          if (mounted) setState(() => _dragging = true);
        },
        onDragUpdated: (_) {},
        onDragExited: (_) {
          if (mounted) setState(() => _dragging = false);
        },
        onDragDone: (details) {
          final rejected = _isEditing;
          setState(() => _dragging = false);
          if (rejected) {
            _showToast('请先保留或放弃当前编辑，再拖入其他图片。');
            return;
          }
          final paths = <String>[for (final file in details.files) file.path];
          if (paths.isNotEmpty) unawaited(_openPaths(paths));
        },
        child: layered,
      );
    }

    layered = _withNativeResizeHandles(layered);

    return Focus(
      focusNode: _rootFocus,
      autofocus: true,
      onKeyEvent: _onKey,
      child: MouseRegion(
        onExit: _onPointerExit,
        child: Listener(
          behavior: HitTestBehavior.translucent,
          onPointerHover: _onPointerHover,
          onPointerDown: (_) => _pointerPressed = true,
          onPointerUp: (_) => _pointerPressed = false,
          onPointerCancel: (_) => _pointerPressed = false,
          child: Material(
            key: const ValueKey<String>('viewer-root'),
            color: c.chrome,
            child: layered,
          ),
        ),
      ),
    );
  }
}

class _ResizeHandle extends StatelessWidget {
  const _ResizeHandle({required this.edge, required this.cursor});

  final ResizeEdge edge;
  final MouseCursor cursor;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      cursor: cursor,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onPanStart: (_) =>
            unawaited(windowManager.startResizing(edge).catchError((_) {})),
        child: const SizedBox.expand(),
      ),
    );
  }
}

class _InitialErrorView extends StatelessWidget {
  const _InitialErrorView({
    required this.c,
    required this.browser,
    required this.onOpen,
  });

  final InkColors c;
  final BrowserSession browser;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final fileName = browser.displayTitle ?? '图片';
    final message = browser.error?.friendlyMessage ?? '当前没有可显示的图片。';
    return ColoredBox(
      color: viewerCanvasBackdrop(c),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 440),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.broken_image_outlined,
                  size: 40,
                  color: c.textSecondary.withValues(alpha: 0.8),
                ),
                const SizedBox(height: 14),
                Text(
                  '无法打开 $fileName',
                  textAlign: TextAlign.center,
                  style: T.ui13.copyWith(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: c.text,
                  ),
                ),
                const SizedBox(height: 7),
                Text(
                  message,
                  textAlign: TextAlign.center,
                  style: T.ui12.copyWith(color: c.textSecondary, height: 1.45),
                ),
                if (browser.length > 1) ...[
                  const SizedBox(height: 8),
                  Text(
                    '按 ← 或 → 可继续查看同一组中的其他图片。',
                    textAlign: TextAlign.center,
                    style: T.ui11.copyWith(color: c.textTertiary, height: 1.4),
                  ),
                ],
                const SizedBox(height: 16),
                ViewerOutlinedButton(
                  key: const ValueKey<String>('initial-error-open'),
                  c: c,
                  icon: Icons.folder_open_outlined,
                  label: '打开其他图片',
                  onTap: onOpen,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
