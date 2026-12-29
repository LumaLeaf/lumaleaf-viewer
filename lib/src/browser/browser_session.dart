import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';

import '../engine/browser_engine.dart';
import '../models.dart';
import '../viewer_exception.dart';
import 'directory_scope.dart';
import 'image_cache.dart';
import 'viewer_sequence.dart';

typedef ImageDecoder =
    Future<ui.Image> Function(int width, int height, Uint8List rgba);

class _DecodeOutcome {
  const _DecodeOutcome.success(BrowserImageRecord this.record)
    : error = null,
      superseded = false;
  const _DecodeOutcome.failure(this.error)
    : record = null,
      superseded = false;
  const _DecodeOutcome.superseded()
    : record = null,
      error = null,
      superseded = true;

  final BrowserImageRecord? record;
  final ViewerException? error;
  final bool superseded;
}

/// Owns one browsing range, its active pixels, bounded LRU and view-target
/// transitions. It never creates an edit project or retains one per visited
/// image. Native projects for editing are opened separately on demand.
class BrowserSession extends ChangeNotifier {
  BrowserSession({
    required this.engine,
    required this.neighbors,
    DecodedImageCache? cache,
    ImageDecoder? imageDecoder,
    this.spawnPrefetchEngine,
    this.prefetchEnabled = true,
  }) : cache = cache ?? DecodedImageCache(),
       _imageDecoder = imageDecoder ?? decodeRgbaToImage {
    engine.setPrefetchListener(_onPrefetched);
  }

  final BrowserEngine engine;
  final NeighborSource neighbors;
  final DecodedImageCache cache;
  final ImageDecoder _imageDecoder;
  final Future<BrowserEngine> Function()? spawnPrefetchEngine;
  final bool prefetchEnabled;

  ViewerSequence _sequence = const ViewerSequence.empty();
  BrowserImageRecord? _current;
  int _displayedIndex = -1;
  int _logicalIndex = 0;
  bool _loading = false;
  ViewerException? _error;
  String? _failedPath;
  String? _notice;
  int _noticeSerial = 0;
  int? _pendingIndex;
  _PendingOpen? _pendingOpen;
  String? _pendingTitle;
  final Set<String> _failedPaths = <String>{};
  int _requestSerial = 0;
  int _decodeSerial = 0;
  int _groupSerial = 0;
  int _frameSerial = 0;
  bool _disposed = false;

  Timer? _frameTimer;
  int _iteration = 0;
  bool _playing = false;
  bool get playing => _playing;

  Timer? _prefetchTimer;
  int _prefetchGeneration = 0;
  Set<String> _prefetchTargets = <String>{};
  BrowserEngine? _prefetchEngine;
  Future<BrowserEngine>? _prefetchSpawn;

  BrowserEngine get browserEngine => engine;
  ViewerSequence get sequence => _sequence;
  List<String> get paths => _sequence.items;
  BrowserImageRecord? get current => _current;
  ui.Image? get currentImage => _current?.image;
  bool get hasCurrent => _current != null;
  bool get hasSession =>
      _sequence.isNotEmpty || _pendingOpen != null || _pendingTitle != null;
  bool get loading => _loading;
  ViewerException? get error => _error;
  String? get failedPath => _failedPath;
  String? get notice => _notice;
  int get noticeSerial => _noticeSerial;
  int get groupSerial => _groupSerial;
  int get frameSerial => _frameSerial;
  int? get pendingIndex => _pendingIndex;
  int get logicalIndex => _logicalIndex;
  int get currentIndex => _current == null ? _logicalIndex : _displayedIndex;
  int get length => _sequence.length;
  bool get isDirectoryResolved => _sequence.directoryResolved;
  int get cacheByteBudget => cache.byteBudget;
  Set<String> get prefetchTargets => Set<String>.unmodifiable(_prefetchTargets);

  String? get displayTitle {
    if (_current != null) return fileNameOf(_current!.path);
    if (_pendingOpen != null) {
      return fileNameOf(_pendingOpen!.sequence.items.first);
    }
    if (_sequence.isNotEmpty) {
      final index = _logicalIndex.clamp(0, _sequence.length - 1);
      return fileNameOf(_sequence.items[index]);
    }
    return _pendingTitle == null ? null : fileNameOf(_pendingTitle!);
  }

  bool get canGoPrevious =>
      _current != null && _displayedIndex > 0 && _pendingOpen == null;
  bool get canGoNext =>
      _current != null &&
      _displayedIndex >= 0 &&
      _displayedIndex < _sequence.length - 1 &&
      _pendingOpen == null;

  List<String> _normalize(List<String> raw) {
    final deduped = <String>[];
    final seen = <String>{};
    for (final entry in raw) {
      final path = entry.trim();
      if (path.isEmpty) continue;
      if (seen.add(pathKey(path))) deduped.add(path);
    }
    return deduped;
  }

  /// Opens an explicit selection. One file may later expand to its local
  /// directory after the first frame is visible; two or more files remain
  /// exactly the selected range in incoming order, deduplicated.
  Future<void> openPaths(List<String> rawPaths) {
    if (_disposed) return Future<void>.value();
    final paths = _normalize(rawPaths);
    if (paths.isEmpty) return Future<void>.value();
    final ViewerSequence seq;
    if (paths.length == 1) {
      seq = ViewerSequence.single(
        paths.single,
        allowDirectory: neighbors.canExpandSingle(paths.single),
      );
    } else {
      seq = ViewerSequence.selected(paths);
    }
    return _openGroup(seq);
  }

  void _cancelPrefetch() {
    _prefetchGeneration++;
    _prefetchTimer?.cancel();
    _prefetchTimer = null;
    _prefetchTargets = <String>{};
    final prefetch = _prefetchEngine;
    if (prefetch != null) prefetch.setPrefetchPaths(const <String>[]);
  }

  Future<void> _openGroup(ViewerSequence seq) async {
    _leaveSource();
    final token = ++_requestSerial;
    final pending = _PendingOpen(seq);
    _pendingOpen = pending;
    _pendingTitle = fileNameOf(seq.items.first);
    _pendingIndex = null;
    _failedPaths.clear();
    _error = null;
    _failedPath = null;
    _loading = true;
    _cancelPrefetch();
    notifyListeners();

    final skipped = <String>[];
    final skippedKeys = <String>[];
    ViewerException? lastError;
    String? lastFailed;
    var candidate = seq.index;
    while (candidate >= 0 && candidate < seq.length) {
      final path = seq.items[candidate];
      final key = pathKey(path);
      final cached = cache.containsKey(key) ? cache.take(key) : null;
      BrowserImageRecord? record = cached;
      if (record == null) {
        final outcome = await _decodePath(path);
        if (token != _requestSerial) {
          if (outcome.record != null) outcome.record!.image.dispose();
          return;
        }
        if (outcome.superseded) return;
        if (outcome.error != null) {
          _failedPaths.add(key);
          skipped.add(fileNameOf(path));
          skippedKeys.add(key);
          lastError = outcome.error;
          lastFailed = path;
          candidate++;
          continue;
        }
        record = outcome.record!;
      }
      if (token != _requestSerial) {
        record.image.dispose();
        return;
      }
      _sequence = seq;
      _failedPaths.addAll(skippedKeys);
      _applySkippedNotice(skipped);
      _commitRecord(record, candidate, newGroup: true);
      _afterNewGroupCommit();
      return;
    }
    if (token != _requestSerial) return;
    _loading = false;
    _pendingOpen = null;
    _pendingTitle = seq.items.first;
    if (_current == null) {
      // Keep the attempted range so the user can move on from a broken first
      // image. No fake pixel frame or invented count is committed.
      _sequence = seq;
      _displayedIndex = -1;
      _logicalIndex = seq.index;
      _groupSerial++;
    }
    _error =
        lastError ??
        const ViewerException(
          kind: ViewerFailureKind.engine,
          code: 'internal',
          detail: 'browser.no_frame',
          message: '没有可显示的画面。',
        );
    _failedPath = lastFailed ?? seq.items.first;
    notifyListeners();
  }

  void _applySkippedNotice(List<String> skipped) {
    if (skipped.isEmpty) return;
    _notice = '无法打开 ${skipped.join('、')}，已跳过';
    _noticeSerial++;
  }

  Future<void> _resolveDirectory(int groupSerial) async {
    if (_disposed) return;
    final seq = _sequence;
    if (!seq.canResolveDirectory) return;
    final path = seq.items.single;
    if (!neighbors.canExpandSingle(path)) {
      _sequence = seq.resolvedWithoutExpansion();
      return;
    }
    List<String>? listed;
    try {
      listed = await neighbors.listNeighbors(path);
    } catch (_) {
      listed = null;
    }
    if (_disposed ||
        _groupSerial != groupSerial ||
        !_sequence.canResolveDirectory ||
        _sequence.items.single != path) {
      return;
    }
    if (listed == null || listed.length <= 1) {
      _sequence = _sequence.resolvedWithoutExpansion();
      return;
    }
    final resolved = _sequence.resolveDirectory(listed);
    _sequence = resolved;
    final current = _current;
    if (current != null) {
      final found = resolved.items.indexWhere(
        (candidate) => pathKey(candidate) == pathKey(current.path),
      );
      if (found >= 0) {
        _displayedIndex = found;
        _logicalIndex = found;
      }
    }
    notifyListeners();
    _schedulePrefetch();
  }

  bool _changingFrame = false;

  Future<ui.Image?> renderRegion(BrowserImageRecord record, BrowseRegion region) async {
    if (_disposed || _loading || _changingFrame || !identical(record, _current)) return null;
    try {
      final data = await engine.decodeLatest(record.path,
          frame: record.snapshot.diagnostics.frameIndex, region: region);
      if (_disposed || !identical(record, _current) || data == null ||
          data.rasterWidth != region.width || data.rasterHeight != region.height ||
          data.snapshot.width != record.width || data.snapshot.height != record.height) { return null; }
      return await _imageDecoder(region.width, region.height, data.rgba);
    } catch (_) {
      if (!_disposed && !_loading && identical(record, _current)) {
        _notice = '无法加载此区域的高清画面，已保留预览。';
        _noticeSerial++;
        notifyListeners();
      }
      return null;
    }
  }

  Future<_DecodeOutcome> _decodePath(String path, {int? frame}) async {
    final serial = ++_decodeSerial;
    try {
      final data = await engine.decodeLatest(path, frame: frame);
      if (serial != _decodeSerial) return const _DecodeOutcome.superseded();
      if (data == null) return const _DecodeOutcome.superseded();
      final image = await _imageDecoder(
        data.rasterWidth ?? data.snapshot.width,
        data.rasterHeight ?? data.snapshot.height,
        data.rgba,
      );
      if (serial != _decodeSerial) {
        image.dispose();
        return const _DecodeOutcome.superseded();
      }
      return _DecodeOutcome.success(
        BrowserImageRecord(
          path: path,
          image: image,
          snapshot: data.snapshot,
          fileSize: data.fileSize,
          engine: data.engine,
        ),
      );
    } on ViewerException catch (error) {
      if (serial != _decodeSerial) return const _DecodeOutcome.superseded();
      return _DecodeOutcome.failure(error);
    } catch (error) {
      if (serial != _decodeSerial) return const _DecodeOutcome.superseded();
      return _DecodeOutcome.failure(
        ViewerException(
          kind: ViewerFailureKind.engine,
          code: 'internal',
          detail: 'browser.decode_failed',
          message: '无法解码 $path',
          technical: '$error',
        ),
      );
    }
  }

  void _commitRecord(
    BrowserImageRecord record,
    int index, {
    bool newGroup = false,
  }) {
    final old = _current;
    _current = record;
    _displayedIndex = index;
    _logicalIndex = index;
    _loading = false;
    _pendingIndex = null;
    _pendingOpen = null;
    _pendingTitle = null;
    _error = null;
    _failedPath = null;
    if (old != null) {
      if (!old.isPreview && pathKey(old.path) != pathKey(record.path)) {
        cache.put(pathKey(old.path), old);
      } else {
        old.image.dispose();
      }
    }
    _frameSerial++;
    if (newGroup) _groupSerial++;
    _iteration = 0;
    final facts = record.snapshot.diagnostics;
    _playing = facts.animated && facts.frameCount > 1;
    _scheduleFrame();
    notifyListeners();
    _cancelPrefetch();
    _schedulePrefetch();
  }

  void _leaveSource() {
    _changingFrame = false;
    _frameTimer?.cancel();
    _playing = false;
    engine.releaseSource();
  }

  void togglePlayback() {
    final facts = _current?.snapshot.diagnostics;
    if (_disposed || _loading || facts == null || !facts.animated ||
        facts.frameCount < 2) {
      return;
    }
    _playing = !_playing;
    if (_playing) {
      if (facts.frameIndex == facts.frameCount - 1) {
        _iteration = 0;
        unawaited(_showFrame(0));
      } else {
        _scheduleFrame();
      }
    } else {
      _frameTimer?.cancel();
      _requestSerial++;
    }
    notifyListeners();
  }

  void _scheduleFrame() {
    _frameTimer?.cancel();
    if (!_playing) return;
    final facts = _current!.snapshot.diagnostics;
    final last = facts.frameIndex == facts.frameCount - 1;
    final iterations = facts.iterations;
    if (last && iterations != null && _iteration + 1 >= iterations) {
      _playing = false;
      return;
    }
    _frameTimer = Timer(Duration(milliseconds: facts.delayMs!.clamp(16, 0x7fffffff)), () {
      if (last) _iteration++;
      unawaited(_showFrame(last ? 0 : facts.frameIndex + 1));
    });
  }

  Future<void> stepFrame(int delta) async {
    final facts = _current?.snapshot.diagnostics;
    if (_disposed || _loading || facts == null || facts.frameCount < 2) return;
    final index = facts.frameIndex + delta;
    if (index < 0 || index >= facts.frameCount) return;
    _frameTimer?.cancel();
    _playing = false;
    _iteration = 0;
    notifyListeners();
    await _showFrame(index);
  }

  // A page/frame changes only the displayed pixels. It must not move the
  // directory cursor, evict neighbours, restart prefetch or reset zoom.
  Future<void> _showFrame(int index) async {
    final previous = _current!;
    final token = ++_requestSerial;
    _changingFrame = true;
    final outcome = await _decodePath(previous.path, frame: index);
    if (token == _requestSerial) _changingFrame = false;
    if (_disposed || token != _requestSerial || outcome.superseded) {
      outcome.record?.image.dispose();
      return;
    }
    if (outcome.error != null) {
      _playing = false;
      _error = outcome.error;
      _failedPath = previous.path;
    } else {
      _current = outcome.record!;
      previous.image.dispose();
      _error = null;
      _failedPath = null;
      _scheduleFrame();
    }
    notifyListeners();
  }

  void _afterNewGroupCommit() {
    if (_sequence.canResolveDirectory) {
      unawaited(_resolveDirectory(_groupSerial));
    }
    _schedulePrefetch();
  }

  /// Continues in the requested direction. If the next item cannot be opened,
  /// the old frame stays visible while later valid items are tried; a notice
  /// names the skipped file. At the boundary the failure is reported as an
  /// error and remains retryable on a later move.
  Future<void> step(int delta) async {
    if (_disposed || delta == 0 || _sequence.isEmpty || _pendingOpen != null) {
      return;
    }
    final base = _pendingIndex ?? (_current != null ? _displayedIndex : _logicalIndex);
    var target = base + delta;
    if (target < 0 || target >= _sequence.length) {
      return;
    }
    _leaveSource();
    final token = ++_requestSerial;
    _pendingIndex = target;
    _loading = true;
    _error = null;
    _failedPath = null;
    _cancelPrefetch();
    notifyListeners();
    await _runNavigation(
      token,
      target,
      direction: delta.sign,
      skipAlreadyFailed: true,
    );
  }

  Future<void> goToIndex(int index) async {
    if (_disposed || _sequence.isEmpty || _pendingOpen != null) {
      return;
    }
    if (index < 0 || index >= _sequence.length) return;
    _leaveSource();
    final token = ++_requestSerial;
    _pendingIndex = index;
    _loading = true;
    _error = null;
    _failedPath = null;
    _cancelPrefetch();
    notifyListeners();
    await _runNavigation(
      token,
      index,
      direction: 0,
      skipAlreadyFailed: false,
    );
  }

  Future<void> _runNavigation(
    int token,
    int firstTarget, {
    required int direction,
    required bool skipAlreadyFailed,
  }) async {
    var candidate = firstTarget;
    final newlyFailed = <String>[];
    ViewerException? lastError;
    String? lastFailed;
    while (candidate >= 0 && candidate < _sequence.length) {
      final path = _sequence.items[candidate];
      final key = pathKey(path);
      if (skipAlreadyFailed && direction != 0 && _failedPaths.contains(key)) {
        candidate += direction;
        continue;
      }
      final cached = cache.containsKey(key) ? cache.take(key) : null;
      BrowserImageRecord? record = cached;
      if (record == null) {
        final outcome = await _decodePath(path);
        if (token != _requestSerial) {
          if (outcome.record != null) outcome.record!.image.dispose();
          return;
        }
        if (outcome.superseded) return;
        if (outcome.error != null) {
          final wasKnown = _failedPaths.contains(key);
          _failedPaths.add(key);
          if (!wasKnown) newlyFailed.add(fileNameOf(path));
          lastError = outcome.error;
          lastFailed = path;
          if (direction != 0 && skipAlreadyFailed) {
            candidate += direction;
            continue;
          }
          break;
        }
        record = outcome.record!;
      }
      if (token != _requestSerial) {
        record.image.dispose();
        return;
      }
      _applySkippedNotice(newlyFailed);
      _commitRecord(record, candidate);
      return;
    }
    if (token != _requestSerial) return;
    _loading = false;
    _pendingIndex = null;
    if (lastError != null) {
      _error = lastError;
      _failedPath = lastFailed ?? (newlyFailed.isNotEmpty ? newlyFailed.first : null);
    } else if (newlyFailed.isNotEmpty) {
      _notice = '无法打开 ${newlyFailed.join('、')}';
      _noticeSerial++;
    }
    notifyListeners();
  }

  Future<void> reloadCurrent() async {
    final path = _current?.path;
    if (path == null || _sequence.isEmpty) return;
    final index = _displayedIndex;
    final oldKey = pathKey(path);
    if (cache.containsKey(oldKey)) cache.remove(oldKey);
    _leaveSource();
    final token = ++_requestSerial;
    _pendingIndex = index;
    _loading = true;
    _error = null;
    _failedPath = null;
    _cancelPrefetch();
    notifyListeners();
    final outcome = await _decodePath(path);
    if (token != _requestSerial) {
      if (outcome.record != null) outcome.record!.image.dispose();
      return;
    }
    if (outcome.superseded) return;
    if (outcome.error != null) {
      _loading = false;
      _pendingIndex = null;
      _error = outcome.error;
      _failedPath = path;
      notifyListeners();
      return;
    }
    _commitRecord(outcome.record!, index);
  }

  /// Closes the current browsing group and returns to the quiet empty launch
  /// state. Active pixels, cached neighbours and pending prefetch results are
  /// released; the reusable worker remains parked until another group opens.
  void closeGroup() {
    if (_disposed || !hasSession) return;
    _leaveSource();
    _requestSerial++;
    _decodeSerial++;
    _pendingIndex = null;
    _pendingOpen = null;
    _pendingTitle = null;
    _sequence = const ViewerSequence.empty();
    final previous = _current;
    _current = null;
    _displayedIndex = -1;
    _logicalIndex = 0;
    _loading = false;
    _error = null;
    _failedPath = null;
    _failedPaths.clear();
    _notice = null;
    _groupSerial++;
    _frameSerial++;
    _cancelPrefetch();
    engine.setPrefetchPaths(const <String>[]);
    previous?.image.dispose();
    cache.clear();
    notifyListeners();
  }

  void dismissError() {
    if (_error == null && _failedPath == null) return;
    _error = null;
    _failedPath = null;
    notifyListeners();
  }

  // ---------------------------------------------------------------------
  // Controlled neighbour prefetch. It is deliberately a separate worker:
  // an in-flight prefetch can never queue in front of the current decode.

  void _schedulePrefetch() {
    _prefetchGeneration++;
    _prefetchTimer?.cancel();
    _prefetchTimer = null;
    final targetsBefore = _prefetchTargets;
    if (targetsBefore.isNotEmpty) {
      _prefetchTargets = <String>{};
      _prefetchEngine?.setPrefetchPaths(const <String>[]);
    }
    if (!prefetchEnabled ||
        spawnPrefetchEngine == null ||
        _disposed ||
        _current == null) {
      return;
    }
    final generation = _prefetchGeneration;
    _prefetchTimer = Timer(const Duration(milliseconds: 180), () {
      unawaited(_computePrefetch(generation));
    });
  }

  Future<void> _computePrefetch(int generation) async {
    if (_disposed || generation != _prefetchGeneration || _current == null) {
      return;
    }
    final index = _displayedIndex;
    final targets = <String>[];
    for (final offset in const <int>[-1, 1]) {
      final neighbor = index + offset;
      if (neighbor < 0 || neighbor >= _sequence.length) continue;
      final path = _sequence.items[neighbor];
      final key = pathKey(path);
      if (cache.containsKey(key) || _failedPaths.contains(key)) continue;
      bool allowed = false;
      try {
        allowed = await neighbors.canPrefetch(path);
      } catch (_) {
        allowed = false;
      }
      if (_disposed || generation != _prefetchGeneration || _current == null) {
        return;
      }
      if (allowed && !cache.containsKey(key)) targets.add(path);
    }
    if (_disposed || generation != _prefetchGeneration) return;
    _prefetchTargets = targets.map(pathKey).toSet();
    if (targets.isEmpty) {
      _prefetchEngine?.setPrefetchPaths(const <String>[]);
      return;
    }
    try {
      var prefetch = _prefetchEngine;
      if (prefetch == null) {
        prefetch = await (_prefetchSpawn ??= _spawnPrefetchEngine());
        if (_disposed) {
          final spawned = prefetch;
          _prefetchSpawn = null;
          if (_prefetchEngine == null) {
            spawned.setPrefetchListener(null);
            await spawned.close();
          }
          return;
        }
        if (_prefetchEngine == null) {
          _prefetchEngine = prefetch;
          prefetch.setPrefetchListener(_onPrefetched);
        }
        if (generation != _prefetchGeneration) return;
      }
      prefetch.setPrefetchPaths(targets);
    } catch (_) {
      // Prefetch is an optimization; failure never affects viewing.
    }
  }

  Future<BrowserEngine> _spawnPrefetchEngine() async {
    try {
      return await spawnPrefetchEngine!();
    } catch (_) {
      _prefetchSpawn = null;
      rethrow;
    }
  }

  bool _isPrefetchStillWanted(String path) {
    final current = _current;
    if (current == null) return false;
    if (pathKey(current.path) == pathKey(path)) return false;
    if (!_prefetchTargets.contains(pathKey(path))) return false;
    final index = _displayedIndex;
    for (final offset in const <int>[-1, 1]) {
      final neighbor = index + offset;
      if (neighbor < 0 || neighbor >= _sequence.length) continue;
      if (pathKey(_sequence.items[neighbor]) == pathKey(path)) return true;
    }
    return false;
  }

  void _onPrefetched(
    String path,
    BrowserFrameData? data,
    ViewerException? error,
  ) {
    if (_disposed || data == null || !_isPrefetchStillWanted(path)) return;
    if (data.rasterWidth != null && data.rasterWidth != data.snapshot.width) return;
    final key = pathKey(path);
    if (cache.containsKey(key)) return;
    unawaited(_decodePrefetched(path, data));
  }

  Future<void> _decodePrefetched(String path, BrowserFrameData data) async {
    ui.Image? image;
    try {
      image = await _imageDecoder(
        data.rasterWidth ?? data.snapshot.width,
        data.rasterHeight ?? data.snapshot.height,
        data.rgba,
      );
    } catch (_) {
      return;
    }
    if (_disposed || !_isPrefetchStillWanted(path)) {
      image.dispose();
      return;
    }
    final key = pathKey(path);
    if (cache.containsKey(key) || _current == null || pathKey(_current!.path) == key) {
      image.dispose();
      return;
    }
    cache.put(
      key,
      BrowserImageRecord(
        path: path,
        image: image,
        snapshot: data.snapshot,
        fileSize: data.fileSize,
        engine: data.engine,
      ),
    );
  }

  @override
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    _frameTimer?.cancel();
    _requestSerial++;
    _decodeSerial++;
    _prefetchGeneration++;
    _prefetchTimer?.cancel();
    engine.setPrefetchListener(null);
    final current = _current;
    _current = null;
    current?.image.dispose();
    cache.clear();
    final prefetch = _prefetchEngine;
    _prefetchEngine = null;
    if (prefetch != null) {
      prefetch.setPrefetchListener(null);
      unawaited(prefetch.close());
    }
    if (_prefetchSpawn != null && prefetch == null) {
      final spawning = _prefetchSpawn!;
      _prefetchSpawn = null;
      unawaited(spawning.then((engine) async {
        // If computation already adopted this engine, it is handled above.
        if (identical(_prefetchEngine, engine)) return;
        engine.setPrefetchListener(null);
        await engine.close();
      }).catchError((_) {}));
    }
    unawaited(engine.close().catchError((_) {}));
    super.dispose();
  }
}

class _PendingOpen {
  const _PendingOpen(this.sequence);
  final ViewerSequence sequence;
}
