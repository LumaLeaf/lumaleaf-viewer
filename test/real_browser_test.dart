import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:lumaleaf_viewer/src/browser/browser_session.dart';
import 'package:lumaleaf_viewer/src/browser/directory_scope.dart';
import 'package:lumaleaf_viewer/src/browser/image_cache.dart';
import 'package:lumaleaf_viewer/src/engine/browser_service.dart';
import 'package:lumaleaf_viewer/src/engine/thumbnail_provider.dart';
import 'package:lumaleaf_viewer/src/models.dart';
import 'package:lumaleaf_viewer/src/state/edit_session.dart';
import 'package:lumaleaf_viewer/src/engine/real_engine.dart';
import 'package:path/path.dart' as p;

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
    expect(current.snapshot.instances.single.id, 'first');
    expect(current.engine.version, '0.2.0');
    expect(current.engine.abi, 1);
    expect(current.engine.sha256, hasLength(64));
    expect(current.engine.capabilities, hasLength(19));
    expect(current.engine.capabilities, containsAll(<String>['edit.grayscale', 'edit.crop', 'encode.png', 'diagnostics.encode']));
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
    final bad = _project('test/fixtures/animated-2x2.apng');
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
    expect(session.failedPath, contains('animated-2x2.apng'));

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
    expect(session.current!.snapshot.instances.single.id, 'first');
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
