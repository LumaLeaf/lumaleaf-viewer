import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:lumaleaf_viewer/src/browser/browser_session.dart';
import 'package:lumaleaf_viewer/src/browser/directory_scope.dart';
import 'package:lumaleaf_viewer/src/browser/image_cache.dart';
import 'package:lumaleaf_viewer/src/engine/browse_source.dart';
import 'package:lumaleaf_viewer/src/engine/browser_service.dart';
import 'package:lumaleaf_viewer/src/engine/thumbnail_provider.dart';
import 'package:lumaleaf_viewer/src/models.dart';
import 'package:lumaleaf_viewer/src/state/edit_session.dart';
import 'package:lumaleaf_viewer/src/engine/real_engine.dart';
import 'package:path/path.dart' as p;
import 'package:quirewise_image/quirewise_image.dart' show QuirewiseImageRuntime;

import 'support/browser_fakes.dart';

String _project(String relative) =>
    p.joinAll(<String>[Directory.current.path, ...relative.split('/')]);

String _libraryPath() {
  final override = Platform.environment['LUMALEAF_VIEWER_QWI_LIBRARY'];
  if (override != null && override.trim().isNotEmpty) return override;
  return _project('third_party/quirewise/quirewise_image_sdk.dll');
}

Future<void> _until(bool Function() condition, {Duration timeout = const Duration(seconds: 6), String reason = 'condition'}) async {
  final watch = Stopwatch()..start();
  while (!condition()) {
    if (watch.elapsed > timeout) fail('Timed out waiting for $reason');
    await Future<void>.delayed(const Duration(milliseconds: 10));
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('native reader opens Unicode paths and detects PNG by content', () async {
    final dir = await Directory.systemTemp.createTemp('viewer-path-');
    addTearDown(() => dir.delete(recursive: true));
    final file = await File(_project('docs/samples/strelitzia.png'))
        .copy(p.join(dir.path, '鹤望兰 01.qwb'));
    expect(await projectEncoding(file), isNull);
    final runtime = QuirewiseImageRuntime.load(libraryPath: _libraryPath());
    addTearDown(runtime.close);
    final source = await BrowseSource.open(runtime, file.path);
    addTearDown(source.close);
    final frame = await source.render(0);
    expect(frame.snapshot.diagnostics.source, ViewerSourceFormat.png);
    expect(source.info.totalBytes, await file.length());
    final stats = await source.input.readerStats();
    expect(stats.calls, greaterThan(0));
    expect(stats.bytes, greaterThan(0));
  });

  test('real browsing worker decodes the shipped sample with ABI 1 diagnostics and closes on disposal', () async {
    final library = _libraryPath();
    expect(File(library).existsSync(), isTrue);
    final engine = await IsolateBrowserEngine.start(libraryPath: library);
    final session = BrowserSession(
      engine: engine,
      neighbors: FakeNeighborSource(),
      prefetchEnabled: false,
    );
    final sample = _project('docs/samples/strelitzia.png');
    await session.openPaths(<String>[sample]);
    final current = session.current!;
    expect(current.width, 1600);
    expect(current.height, 1000);
    expect(current.snapshot.diagnostics.source, ViewerSourceFormat.png);
    expect(current.snapshot.diagnostics.opaque, isTrue);
    expect(current.snapshot.instances, isEmpty);
    expect(current.engine.version, '0.5.0');
    expect(current.engine.abi, 1);
    expect(current.engine.sha256, hasLength(64));
    if (Platform.environment['LUMALEAF_VIEWER_QWI_LIBRARY']?.trim().isNotEmpty != true) {
      expect(current.engine.sha256, 'd0e732b98aeaa557d2af00ade0fb60607b1d45fe0309954553cea6c31f552c47');
    }
    expect(current.engine.capabilities, hasLength(52));
    expect(current.engine.capabilities, containsAll(<String>[
      'view', 'thumbnail', 'timeline', 'view.estimate', 'edit.grayscale',
      'edit.crop', 'encode.png', 'diagnostics.encode', 'probe.locatable.file',
      'reader.stats', 'view.path', 'view.cache.default', 'memory.budget', 'job.cancel',
      'png16.decode', 'png16.encode', 'png16.edit', 'loss.decode_report',
      'metadata.read', 'metadata.edit', 'apng.write',
    ]));
    expect(current.image.width, 1600);
    expect(current.image.height, 1000);
    expect(session.error, isNull);
    session.dispose();
    await Future<void>.delayed(const Duration(milliseconds: 160));
    expect(engine.isClosed, isTrue);
    await expectLater(
      engine.decodeLatest(sample),
      throwsA(anything),
      reason: 'a closed browsing worker rejects any new decode request',
    );
  });

  test('real single open expands a temp directory naturally, preserves current target, and decodes next/prev on demand', () async {
    final engine = await IsolateBrowserEngine.start(libraryPath: _libraryPath());
    final temp = await Directory.systemTemp.createTemp('lumaleaf-viewer-real-dir-');
    addTearDown(() async {
      if (await temp.exists()) await temp.delete(recursive: true);
    });
    final sample = _project('docs/samples/strelitzia.png');
    await File(sample).copy(p.join(temp.path, 'img10.png'));
    await File(sample).copy(p.join(temp.path, 'img2.png'));
    await File(sample).copy(p.join(temp.path, 'img1.png'));
    await File(_project('docs/samples/alpha-bloom.png')).copy(p.join(temp.path, 'alpha.png'));
    await File(p.join(temp.path, 'notes.txt')).writeAsString('not an image');
    final source = const LocalDirectoryNeighborSource(policy: _AllowPolicy());
    final session = BrowserSession(engine: engine, neighbors: source, prefetchEnabled: false);
    final opened = p.join(temp.path, 'img2.png');
    await session.openPaths(<String>[opened]);
    expect(session.current!.path, opened);
    await _until(() => session.sequence.directoryResolved, reason: 'real local directory listing');
    expect(
      session.paths.map(p.basename).toList(),
      <String>['img10.png', 'img2.png', 'img1.png', 'alpha.png']..sort(naturalComparePaths),
    );
    expect(session.currentIndex, session.paths.indexWhere((path) => p.basename(path) == 'img2.png'));
    expect(session.current!.width, 1600);
    expect(session.canGoPrevious, isTrue);
    expect(session.canGoNext, isTrue);
    await session.step(-1);
    expect(p.basename(session.current!.path), 'img1.png');
    expect(session.current!.width, 1600);
    await session.step(-1);
    expect(p.basename(session.current!.path), 'alpha.png');
    expect(session.current!.opaque, isFalse);
    expect(session.current!.width, 1200);
    expect(session.current!.height, 900);
    session.dispose();
  });

  test('real browser reports unsupported fixture without replacing old frame; projects open only explicitly; EXIF orientation is reported not applied', () async {
    final engine = await IsolateBrowserEngine.start(libraryPath: _libraryPath());
    final session = BrowserSession(engine: engine, neighbors: FakeNeighborSource(), prefetchEnabled: false);
    final good = _project('test/fixtures/sample-3x2.png');
    final bad = _project('test/fixtures/truncated.png');
    await session.openPaths(<String>[good, bad]);
    final old = session.currentImage;
    expect(session.current!.width, 3);
    expect(session.current!.height, 2);
    await session.step(1);
    expect(session.current!.path, good);
    expect(session.currentImage, same(old));
    expect(session.error, isNotNull);
    expect(session.failedPath, bad);
    expect(session.loading, isFalse);
    expect(session.failedPath, contains('truncated.png'));

    final jpeg = _project('test/fixtures/jpeg-exif-orient6-4x3.jpg');
    final project = _project('test/fixtures/host-32x16.qwir');
    await session.openPaths(<String>[jpeg, project]);
    expect(session.current!.path, jpeg);
    final diag = session.current!.snapshot.diagnostics;
    expect(session.current!.width, 4);
    expect(session.current!.height, 3, reason: 'stored pixel orientation, EXIF orientation 6 not silently applied');
    expect(diag.exifOrientationPresent, isTrue);
    expect(diag.exifOrientation, 6);
    expect(diag.source, ViewerSourceFormat.jpeg);
    await session.step(1);
    expect(session.current!.path, project);
    expect(session.current!.snapshot.diagnostics.source, ViewerSourceFormat.qwir);
    expect(session.current!.snapshot.instances.length, greaterThan(1));
    expect(session.current!.width, 32);
    expect(session.current!.height, 16);
    session.dispose();
  });

  test('read-only SDK renders composed frames, skips APNG covers and sizes TIFF pages independently', () async {
    final engine = await IsolateBrowserEngine.start(libraryPath: _libraryPath());
    final thumbs = await IsolateThumbnailProvider.start(libraryPath: _libraryPath());
    addTearDown(engine.close);
    addTearDown(thumbs.close);
    for (final (name, format, count, index, reference) in [
      ('anim-12x8-optimized.gif', ViewerSourceFormat.gif, 4, 2, 'gif-opt-frame2.rgba'),
      ('anim-12x8-lossless.webp', ViewerSourceFormat.webp, 4, 2, 'webp-frame2.rgba'),
      ('cover-plus-anim-8x6.png', ViewerSourceFormat.apng, 2, 0, 'apng-cover-frame0.rgba'),
      ('pages-3.tif', ViewerSourceFormat.tiff, 3, 1, 'tiff-page1.rgba'),
    ]) {
      final path = _project('test/fixtures/$name');
      final first = (await engine.decodeLatest(path))!;
      final facts = first.snapshot.diagnostics;
      expect(facts.source, format);
      expect(facts.readOnly, isTrue);
      expect(facts.frameCount, count);
      expect(facts.animated, format != ViewerSourceFormat.tiff);
      final frame = (await engine.decodeLatest(path, frame: index))!;
      expect(frame.snapshot.diagnostics.frameIndex, index);
      expect(frame.fileSize, File(path).lengthSync());
      expect(frame.rgba, orderedEquals(File(_project('test/fixtures/$reference')).readAsBytesSync()));
      final thumb = await thumbs.load(path, maxEdge: 32);
      expect(thumb.rgba, orderedEquals(first.rgba), reason: name);
    }
    final depth = (await engine.decodeLatest(_project('test/fixtures/depth16-1x1.png')))!;
    expect(depth.snapshot.diagnostics.bitDepthReduced, isTrue);
    expect(depth.snapshot.diagnostics.readOnly, isFalse);
    final jpeg = _project('test/fixtures/jpeg-exif-orient6-4x3.jpg');
    final thumb = await thumbs.load(jpeg, maxEdge: 32);
    expect((thumb.width, thumb.height), (4, 3));
    final project = await thumbs.load(_project('test/fixtures/host-32x16.qwb'), maxEdge: 16);
    expect((project.width, project.height), (16, 8));
  });

  test('animation playback, pausing and paging preserve the directory cursor', () async {
    final engine = await IsolateBrowserEngine.start(libraryPath: _libraryPath());
    final session = BrowserSession(engine: engine, neighbors: FakeNeighborSource());
    addTearDown(session.dispose);
    final animation = _project('test/fixtures/animated-2x2.apng');
    final pages = _project('test/fixtures/pages-3.tif');
    await session.openPaths([animation, pages]);
    expect(session.playing, isTrue);
    await _until(() => session.current!.snapshot.diagnostics.frameIndex == 1);
    session.togglePlayback();
    expect(session.playing, isFalse);
    await session.stepFrame(-1);
    expect(session.current!.snapshot.diagnostics.frameIndex, 0);
    expect(session.currentIndex, 0);
    session.togglePlayback();
    await session.step(1);
    expect(session.playing, isFalse);
    await session.stepFrame(1);
    expect((session.current!.width, session.current!.height), (3, 5));
    await session.stepFrame(1);
    expect((session.current!.width, session.current!.height), (8, 2));
    expect(session.currentIndex, 1);
    final late = session.stepFrame(-1);
    session.closeGroup();
    await late;
    expect(session.current, isNull);
    expect(session.error, isNull);
  });

  test('finite animation stops on its last frame and restarts on demand', () async {
    final session = BrowserSession(
      engine: await IsolateBrowserEngine.start(libraryPath: _libraryPath()),
      neighbors: FakeNeighborSource(),
    );
    addTearDown(session.dispose);
    await session.openPaths([_project('test/fixtures/cover-plus-anim-8x6.png')]);
    expect(session.current!.snapshot.diagnostics.iterations, 1);
    expect(session.playing, isTrue);
    await _until(() => !session.playing);
    expect(session.current!.snapshot.diagnostics.frameIndex, 1);
    session.togglePlayback();
    await _until(() => session.current!.snapshot.diagnostics.frameIndex == 0);
    expect(session.playing, isTrue);
    session.closeGroup();
    expect(session.playing, isFalse);
  });

  test('real thumbnail provider produces a bounded size RGBA image and decodes into a UI image with cleanup', () async {
    final provider = await IsolateThumbnailProvider.start(libraryPath: _libraryPath());
    final sample = _project('docs/samples/strelitzia.png');
    final thumb = await provider.load(sample, maxEdge: 160);
    expect(thumb.width, 160);
    expect(thumb.height, 100);
    expect(thumb.rgba, hasLength(160 * 100 * 4));
    expect(thumb.opaque, isTrue);
    final image = await decodeRgbaToImage(thumb.width, thumb.height, thumb.rgba);
    expect(image.width, 160);
    expect(image.height, 100);
    image.dispose();
    await provider.close();
    await expectLater(provider.load(sample), throwsA(anything));
  });

  test('real browser + real edit backend: viewing opens no native edit project until E; cancel releases it and original fixture stays byte-for-byte identical', () async {
    final engine = await IsolateBrowserEngine.start(libraryPath: _libraryPath());
    final backend = IsolateViewerBackend(libraryPath: _libraryPath());
    final target = _project('test/fixtures/transparent-2x2.png');
    final originalBytes = File(target).readAsBytesSync();
    final session = BrowserSession(engine: engine, neighbors: FakeNeighborSource(), prefetchEnabled: false);
    await session.openPaths(<String>[target]);
    expect(session.current!.opaque, isFalse);
    expect(session.current!.width, 2);
    expect(session.current!.snapshot.instances, isEmpty);
    // Browsing did not create an EditSession. Entering explicitly creates a
    // separate native project; closing it releases the worker and images.
    final edit = EditSession.pending(path: target, backend: backend);
    await edit.ready;
    expect(edit.failed, isFalse);
    expect(edit.snapshot!.instances.single.resource, 'source');
    await edit.rotate(clockwise: true);
    expect(edit.snapshot!.width, 2);
    expect(edit.snapshot!.height, 2);
    expect(edit.isDirty, isTrue);
    expect(File(target).readAsBytesSync(), orderedEquals(originalBytes));
    final editedImage = edit.displayedImage;
    await edit.close();
    expect(edit.disposed, isTrue);
    expect(editedImage!.debugDisposed, isTrue);
    expect(File(target).readAsBytesSync(), orderedEquals(originalBytes), reason: 'real SDK edit never writes the source');
    session.dispose();
    await backend.dispose();
  });
}

class _AllowPolicy implements DirectoryAccessPolicy {
  const _AllowPolicy();
  @override
  Future<bool> allowDirectory(String directoryPath) async => true;
  @override
  Future<bool> allowPrefetchFile(String filePath) async => true;
}
