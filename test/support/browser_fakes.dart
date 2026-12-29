import 'dart:async';
import 'dart:typed_data';

import 'package:lumaleaf_viewer/src/browser/directory_scope.dart';
import 'package:lumaleaf_viewer/src/engine/browser_engine.dart';
import 'package:lumaleaf_viewer/src/engine/thumbnail_provider.dart';
import 'package:lumaleaf_viewer/src/models.dart';
import 'package:lumaleaf_viewer/src/viewer_exception.dart';

import 'fakes.dart';

/// Deterministic browser engine used by widget tests. Real native integration
/// uses IsolateBrowserEngine against the shipped DLL; this fake only shortens
/// layout/state tests. Frame pixels are real RGBA and are decoded by Flutter.
class FakeBrowserEngine implements BrowserEngine {
  FakeBrowserEngine({
    Map<String, BrowserFrameData>? frames,
    this.failures = const <String, ViewerException>{},
    this.delay = Duration.zero,
    this.latestWins = false,
  }) : frames = frames ?? <String, BrowserFrameData>{};

  final Map<String, BrowserFrameData> frames;
  final Map<String, ViewerException> failures;
  final Duration delay;
  final bool latestWins;
  final List<String> decoded = <String>[];
  final List<List<String>> prefetchRequests = <List<String>>[];
  PrefetchListener? _listener;
  bool closed = false;
  int _sequence = 0;
  Completer<BrowserFrameData?>? _pending;
  Timer? _timer;

  @override
  void setPrefetchListener(PrefetchListener? listener) {
    _listener = listener;
  }

  @override
  void cancelRegion() {}

  @override
  void releaseSource() {}

  @override
  void setPrefetchPaths(Iterable<String> paths) {
    prefetchRequests.add(paths.toList(growable: false));
  }

  ViewerException _missing(String path) => ViewerException(
    kind: ViewerFailureKind.file,
    code: 'io',
    detail: 'fake.missing',
    message: '测试样本不存在：${fileNameOf(path)}',
  );

  @override
  Future<BrowserFrameData?> decodeLatest(String path, {int? frame, BrowseRegion? region}) {
    decoded.add(path);
    if (closed) {
      return Future<BrowserFrameData?>.error(
        const ViewerException(
          kind: ViewerFailureKind.protocol,
          code: 'closed',
          detail: 'browser.closed',
        ),
      );
    }
    if (latestWins) {
      final previous = _pending;
      if (previous != null && !previous.isCompleted) previous.complete(null);
      _timer?.cancel();
      final completer = Completer<BrowserFrameData?>();
      _pending = completer;
      final id = ++_sequence;
      _timer = Timer(delay, () {
        if (_sequence != id || _pending != completer || completer.isCompleted) {
          return;
        }
        _pending = null;
        final failure = failures[path];
        if (failure != null) {
          completer.completeError(failure);
        } else if (frames[path] != null) {
          completer.complete(frames[path]);
        } else {
          completer.completeError(_missing(path));
        }
      });
      return completer.future;
    }
    return Future<BrowserFrameData?>.delayed(delay, () {
      final failure = failures[path];
      if (failure != null) throw failure;
      final frame = frames[path];
      if (frame == null) throw _missing(path);
      return frame;
    });
  }

  void emitPrefetched(String path) {
    final failure = failures[path];
    final frame = frames[path];
    if (failure != null) {
      _listener?.call(path, null, failure);
    } else if (frame != null) {
      _listener?.call(path, frame, null);
    }
  }

  Future<void> emitPrefetchedReliably(String path) async {
    emitPrefetched(path);
    await Future<void>.delayed(Duration.zero);
  }

  @override
  Future<void> close() async {
    closed = true;
    _timer?.cancel();
    _listener = null;
    final pending = _pending;
    _pending = null;
    if (pending != null && !pending.isCompleted) pending.complete(null);
  }
}

BrowserFrameData fakeFrame({
  String path = '',
  required int width,
  required int height,
  bool opaque = true,
  ViewerSourceFormat source = ViewerSourceFormat.png,
  Uint8List? rgba,
  int? fileSize,
  bool exifOrientationPresent = false,
  int exifOrientation = 0,
  bool lossySource = false,
  int frameCount = 1,
  int? delayMs,
}) {
  final pixels = rgba ?? fakePixels(width, height, opaque: opaque);
  assert(pixels.length == width * height * 4);
  return BrowserFrameData(
    snapshot: ViewerSnapshotView(
      width: width,
      height: height,
      instances: const <ViewerInstanceInfo>[
        ViewerInstanceInfo(id: 'first', resource: 'source', x: 0, y: 0, order: 0),
      ],
      diagnostics: ViewerDiagnostics(
        source: source,
        lossySource: lossySource,
        frameCount: frameCount,
        readOnly: frameCount > 1,
        delayMs: delayMs,
        metadataDiscarded: false,
        exifOrientationPresent: exifOrientationPresent,
        exifOrientation: exifOrientation,
        opaque: opaque,
      ),
    ),
    rgba: pixels,
    fileSize: fileSize ?? pixels.length,
    engine: fakeEngineInfo,
  );
}

/// A path-only neighbour source. Tests pass naturally sorted path lists for
/// each opened path; unavailable directories return null.
class FakeNeighborSource implements NeighborSource {
  FakeNeighborSource({
    Map<String, List<String>>? directories,
    this.delay = Duration.zero,
    this.prefetchAll = false,
    Set<String>? prefetchable,
  }) : directories = directories ?? <String, List<String>>{},
       prefetchable = prefetchable ?? <String>{};

  final Map<String, List<String>> directories;
  final Duration delay;
  final bool prefetchAll;
  final Set<String> prefetchable;
  final List<String> listed = <String>[];
  final List<String> prefetchChecked = <String>[];

  @override
  bool canExpandSingle(String path) => isRasterCandidateExtension(path);

  @override
  Future<List<String>?> listNeighbors(String path) async {
    listed.add(path);
    if (delay > Duration.zero) await Future<void>.delayed(delay);
    final value = directories[path];
    return value == null ? null : List<String>.unmodifiable(value);
  }

  @override
  Future<bool> canPrefetch(String path) async {
    prefetchChecked.add(path);
    return prefetchAll || prefetchable.contains(path);
  }
}

class FakeThumbnailProvider implements ThumbnailProvider {
  FakeThumbnailProvider({this.delay = Duration.zero, this.failing = const <String>{}});

  final Duration delay;
  final Set<String> failing;
  final List<String> requests = <String>[];
  bool closed = false;
  int closeCalls = 0;

  @override
  Future<ThumbnailData> load(String path, {int maxEdge = 224}) async {
    requests.add(path);
    if (delay > Duration.zero) await Future<void>.delayed(delay);
    if (failing.contains(path)) {
      throw ViewerException(
        kind: ViewerFailureKind.engine,
        code: 'invalidData',
        detail: 'fake.thumbnail_bad',
        message: '测试缩略图失败：${fileNameOf(path)}',
      );
    }
    if (closed) {
      throw const ViewerException(
        kind: ViewerFailureKind.protocol,
        code: 'closed',
        detail: 'thumbnail.closed',
      );
    }
    final transparent = path.toLowerCase().contains('alpha');
    final size = 48;
    final pixels = Uint8List(size * size * 4);
    final seed = path.codeUnitAt(0) % 255;
    for (var i = 0; i < size * size; i++) {
      pixels[i * 4] = (seed + i % size * 3) & 0xFF;
      pixels[i * 4 + 1] = (120 + (i ~/ size) * 2) & 0xFF;
      pixels[i * 4 + 2] = (180 + seed ~/ 2) & 0xFF;
      pixels[i * 4 + 3] = transparent ? 140 : 255;
    }
    return ThumbnailData(
      width: size,
      height: size,
      rgba: pixels,
      opaque: !transparent,
    );
  }

  @override
  Future<void> close() async {
    closed = true;
    closeCalls++;
  }
}

/// Factory that records each provider created (including reopen after close).
class RecordingThumbnailFactory {
  RecordingThumbnailFactory({this.delay = Duration.zero});

  final Duration delay;
  final List<FakeThumbnailProvider> providers = <FakeThumbnailProvider>[];

  Future<ThumbnailProvider> create() async {
    final provider = FakeThumbnailProvider(delay: delay);
    providers.add(provider);
    return provider;
  }
}
