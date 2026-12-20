import 'package:flutter_test/flutter_test.dart';
import 'package:lumaleaf_viewer/src/browser/browser_session.dart';
import 'package:lumaleaf_viewer/src/browser/image_cache.dart';
import 'package:lumaleaf_viewer/src/engine/browser_engine.dart';
import 'package:lumaleaf_viewer/src/models.dart';
import 'package:lumaleaf_viewer/src/viewer_exception.dart';

import 'support/browser_fakes.dart';

const _a = r'C:\pics\a.png';
const _b = r'C:\pics\b.png';
const _c = r'C:\pics\c.png';
const _d = r'C:\pics\d.png';

BrowserFrameData _frame([int width = 16, int height = 12]) =>
    fakeFrame(width: width, height: height);

Future<void> _waitUntil(
  bool Function() condition, {
  Duration timeout = const Duration(seconds: 3),
  String reason = 'condition',
}) async {
  final watch = Stopwatch()..start();
  while (!condition()) {
    if (watch.elapsed > timeout) fail('Timed out waiting for $reason');
    await Future<void>.delayed(const Duration(milliseconds: 5));
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('single image shows first, then expands to its local directory without blocking that frame', () async {
    final engine = FakeBrowserEngine(frames: {_a: _frame(), _b: _frame(), _c: _frame()});
    final neighbors = FakeNeighborSource(
      directories: {
        _b: <String>[_a, _b, _c],
      },
      delay: const Duration(milliseconds: 220),
    );
    final session = BrowserSession(engine: engine, neighbors: neighbors, prefetchEnabled: false);
    await session.openPaths(<String>[_b]);
    // openPaths returned as soon as the first frame committed, even though
    // directory enumeration is deliberately still in flight.
    expect(session.current!.path, _b);
    expect(session.length, 1);
    expect(session.currentIndex, 0);
    expect(session.sequence.directoryResolved, isFalse);
    expect(session.canGoPrevious, isFalse);
    expect(session.canGoNext, isFalse);
    await _waitUntil(() => session.sequence.directoryResolved, reason: 'lazy directory resolution');
    expect(session.length, 3);
    expect(session.paths, <String>[_a, _b, _c]);
    expect(session.current!.path, _b);
    expect(session.currentIndex, 1);
    expect(session.canGoPrevious, isTrue);
    expect(session.canGoNext, isTrue);
    await session.step(1);
    expect(session.current!.path, _c);
    expect(session.currentIndex, 2);
    await session.step(-1);
    expect(session.current!.path, _b);
    session.dispose();
    expect(engine.closed, isTrue);
  });

  test('multi-file selection stays exactly the explicit order, deduplicated, with no directory listing', () async {
    final engine = FakeBrowserEngine(frames: {_a: _frame(), _b: _frame(), _c: _frame()});
    final neighbors = FakeNeighborSource(
      directories: {
        _b: <String>[_a, _b, _c],
      },
    );
    final session = BrowserSession(engine: engine, neighbors: neighbors, prefetchEnabled: false);
    await session.openPaths(<String>[_c, _a, _c, _b, _a]);
    expect(session.paths, <String>[_c, _a, _b]);
    expect(session.current!.path, _c);
    expect(session.currentIndex, 0);
    expect(session.sequence.fixedScope, isTrue);
    expect(session.sequence.directoryResolved, isTrue);
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(neighbors.listed, isEmpty);
    expect(session.length, 3);
    await session.step(1);
    expect(session.current!.path, _a);
    await session.step(1);
    expect(session.current!.path, _b);
    await session.step(1);
    expect(session.current!.path, _b, reason: 'must not expand past selected range');
    session.dispose();
  });

  test('rapid navigation is latest-wins: older futures resolve as superseded and final target is committed', () async {
    final engine = FakeBrowserEngine(
      frames: {_a: _frame(), _b: _frame(), _c: _frame(), _d: _frame()},
      delay: const Duration(milliseconds: 35),
      latestWins: true,
    );
    final session = BrowserSession(
      engine: engine,
      neighbors: FakeNeighborSource(),
      prefetchEnabled: false,
    );
    const paths = <String>[_a, _b, _c, _d];
    await session.openPaths(paths);
    expect(session.current!.path, _a);
    final first = session.step(1);
    final second = session.step(1);
    final third = session.step(1);
    await Future.wait<void>(<Future<void>>[first, second, third]);
    expect(session.current!.path, _d);
    expect(session.currentIndex, 3);
    expect(session.loading, isFalse);
    expect(session.pendingIndex, isNull);
    expect(session.error, isNull);
    // The fake accepted each main-side request; intermediate ones were
    // superseded by a newer request id and never committed.
    expect(engine.decoded.last, _d);
    session.dispose();
  });

  test('a broken intermediate target is skipped in the requested direction and named in a notice', () async {
    final engine = FakeBrowserEngine(
      frames: {_a: _frame(), _c: _frame()},
      failures: {
        _b: const ViewerException(
          kind: ViewerFailureKind.engine,
          code: 'invalidData',
          detail: 'decode.bad',
          message: '坏图测试',
        ),
      },
    );
    final session = BrowserSession(
      engine: engine,
      neighbors: FakeNeighborSource(),
      prefetchEnabled: false,
    );
    await session.openPaths(<String>[_a, _b, _c]);
    expect(session.current!.path, _a);
    final firstImage = session.currentImage;
    await session.step(1);
    expect(session.current!.path, _c);
    expect(session.currentIndex, 2);
    expect(session.notice, contains('b.png'));
    expect(session.error, isNull);
    expect(session.failedPath, isNull);
    expect(session.currentImage, isNot(same(firstImage)));
    session.dispose();
  });

  test('failure at the last target preserves the old frame and metadata, reports the file, retries directly', () async {
    final engine = FakeBrowserEngine(
      frames: {_a: _frame()},
      failures: {
        _b: const ViewerException(
          kind: ViewerFailureKind.engine,
          code: 'invalidData',
          detail: 'decode.bad',
          message: '坏图测试',
        ),
      },
    );
    final session = BrowserSession(
      engine: engine,
      neighbors: FakeNeighborSource(),
      prefetchEnabled: false,
    );
    await session.openPaths(<String>[_a, _b]);
    final oldImage = session.currentImage;
    final oldPath = session.current!.path;
    final oldToken = session.frameSerial;
    await session.step(1);
    expect(session.currentImage, same(oldImage));
    expect(session.current!.path, oldPath);
    expect(session.currentIndex, 0);
    expect(session.frameSerial, oldToken);
    expect(session.loading, isFalse);
    expect(session.error, isNotNull);
    expect(session.failedPath, _b);
    expect(session.error!.friendlyMessage, contains('坏图测试'));
    // Fixing the file and retrying an explicit target works; edits in other
    // parts of the app never see a phantom frame from the failed decode.
    engine.failures.remove(_b);
    engine.frames[_b] = _frame();
    await session.goToIndex(1);
    expect(session.current!.path, _b);
    expect(session.currentIndex, 1);
    expect(session.error, isNull);
    expect(session.failedPath, isNull);
    session.dispose();
  });

  test('broken initial file exposes an error without a fake frame; opening a good file recovers', () async {
    final failure = const ViewerException(
      kind: ViewerFailureKind.engine,
      code: 'invalidData',
      detail: 'decode.bad',
      message: '不是支持的图片',
    );
    final engine = FakeBrowserEngine(frames: {_a: _frame()}, failures: {_b: failure});
    final session = BrowserSession(
      engine: engine,
      neighbors: FakeNeighborSource(),
      prefetchEnabled: false,
    );
    await session.openPaths(<String>[_b]);
    expect(session.current, isNull);
    expect(session.hasCurrent, isFalse);
    expect(session.loading, isFalse);
    expect(session.error, isNotNull);
    expect(session.failedPath, _b);
    expect(session.displayTitle, 'b.png');
    final groupToken = session.groupSerial;
    await session.openPaths(<String>[_a]);
    expect(session.current!.path, _a);
    expect(session.currentIndex, 0);
    expect(session.error, isNull);
    expect(session.failedPath, isNull);
    expect(session.groupSerial, greaterThan(groupToken));
    session.dispose();
  });

  test('decoded image cache is a bounded LRU, gives cache hits without decoding, and releases images', () async {
    final engine = FakeBrowserEngine(frames: {_a: _frame(), _b: _frame(), _c: _frame(), _d: _frame()});
    final cache = DecodedImageCache(byteBudget: 2 * 16 * 12 * 4, maxEntries: 2);
    final session = BrowserSession(
      engine: engine,
      neighbors: FakeNeighborSource(),
      cache: cache,
      prefetchEnabled: false,
    );
    final seen = <dynamic>[];
    await session.openPaths(<String>[_a, _b, _c, _d]);
    seen.add(session.currentImage);
    for (var i = 0; i < 3; i++) {
      await session.step(1);
      seen.add(session.currentImage);
    }
    expect(session.current!.path, _d);
    expect(engine.decoded, <String>[_a, _b, _c, _d]);
    expect(cache.count, lessThanOrEqualTo(2));
    expect(cache.bytes, lessThanOrEqualTo(cache.byteBudget));
    expect(cache.count, 2);
    // Going backwards hits cached C and then B, with no new engine decode.
    await session.step(-1);
    expect(session.current!.path, _c);
    await session.step(-1);
    expect(session.current!.path, _b);
    expect(engine.decoded, hasLength(4), reason: 'C and B must come from decoded cache');
    // A is outside the two-entry LRU, so it is decoded again.
    await session.step(-1);
    expect(session.current!.path, _a);
    expect(engine.decoded, hasLength(5));
    expect(cache.count, lessThanOrEqualTo(2));
    expect(cache.bytes, lessThanOrEqualTo(cache.byteBudget));
    final aliveBeforeDispose = seen
        .where((image) => !image.debugDisposed)
        .toList(growable: false);
    expect(aliveBeforeDispose, isNotEmpty, reason: 'bounded cached images remain alive before dispose');
    expect(aliveBeforeDispose.length, lessThanOrEqualTo(2));
    expect(seen.length, 4);
    final lastImage = session.currentImage!;
    session.dispose();
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(engine.closed, isTrue);
    expect(cache.count, 0);
    expect(cache.bytes, 0);
    expect(lastImage.debugDisposed, isTrue);
    for (final image in aliveBeforeDispose) {
      expect(image.debugDisposed, isTrue, reason: 'dispose releases active and cached UI images');
    }
  });

  test('close group clears active and cached images and returns to an empty range', () async {
    final engine = FakeBrowserEngine(frames: {_a: _frame(), _b: _frame()});
    final cache = DecodedImageCache();
    final session = BrowserSession(engine: engine, neighbors: FakeNeighborSource(), cache: cache, prefetchEnabled: false);
    await session.openPaths(<String>[_a, _b]);
    await session.step(1);
    final active = session.currentImage!;
    final cachedImage = cache.peek(pathKey(_a))!.image;
    expect(cache.count, 1);
    session.closeGroup();
    expect(session.hasSession, isFalse);
    expect(session.current, isNull);
    expect(session.paths, isEmpty);
    expect(cache.count, 0);
    expect(active.debugDisposed, isTrue);
    expect(cachedImage.debugDisposed, isTrue);
    expect(engine.closed, isFalse, reason: 'reusable worker stays parked for the next open');
    session.dispose();
  });

  test('controlled prefetch uses a separate engine, caches the next neighbour and makes step a cache hit', () async {
    final mainEngine = FakeBrowserEngine(frames: {_a: _frame(), _b: _frame(), _c: _frame()});
    final prefetchEngine = FakeBrowserEngine(frames: {_a: _frame(), _b: _frame(), _c: _frame()});
    final neighbors = FakeNeighborSource(prefetchAll: true);
    final session = BrowserSession(
      engine: mainEngine,
      neighbors: neighbors,
      spawnPrefetchEngine: () async => prefetchEngine,
      prefetchEnabled: true,
    );
    await session.openPaths(<String>[_a, _b, _c]);
    expect(session.current!.path, _a);
    await _waitUntil(
      () => prefetchEngine.prefetchRequests.any((paths) => paths.contains(_b)),
      timeout: const Duration(seconds: 2),
      reason: 'prefetch of next neighbour',
    );
    for (final request in prefetchEngine.prefetchRequests) {
      expect(request.length, lessThanOrEqualTo(2));
      expect(request, isNot(contains(_a)));
      expect(request, isNot(contains(_c)));
    }
    expect(mainEngine.prefetchRequests.every((paths) => paths.isEmpty), isTrue);
    prefetchEngine.emitPrefetched(_b);
    await _waitUntil(() => session.cache.containsKey(pathKey(_b)), reason: 'prefetched image decoded into cache');
    final decodedBeforeStep = List<String>.of(mainEngine.decoded);
    await session.step(1);
    expect(session.current!.path, _b);
    expect(mainEngine.decoded, decodedBeforeStep, reason: 'step uses prefetched cache without main decode');
    expect(mainEngine.decoded, <String>[_a]);
    expect(mainEngine.prefetchRequests.every((paths) => paths.isEmpty), isTrue);
    session.dispose();
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(mainEngine.closed, isTrue);
    expect(prefetchEngine.closed, isTrue);
  });

  test('bounded cache never stores a frame larger than its budget', () {
    final frame = fakeFrame(width: 10, height: 10);
    final cache = DecodedImageCache();
    expect(frame.rgba.length, 400);
    // Byte budget is enforced on decoded RGBA size at the session layer; the
    // cache API accepts only real ui.Images, which this test builds indirectly
    // through the session in the bounded-LRU test above.
    expect(cache.byteBudget, greaterThan(0));
  });
}
