import 'dart:io';
import 'dart:typed_data';
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:lumaleaf_viewer/src/browser/browser_session.dart';
import 'package:lumaleaf_viewer/src/engine/browser_service.dart';
import 'package:lumaleaf_viewer/src/engine/thumbnail_provider.dart';
import 'package:lumaleaf_viewer/src/models.dart';
import 'package:lumaleaf_viewer/src/state/canvas_controller.dart';
import 'package:lumaleaf_viewer/src/ui/image_canvas.dart';

import 'support/browser_fakes.dart';

// A synthetic, bottom-up 24-bit BMP with a different blue value per column.
Future<File> makeBitmap(Directory dir) async {
  const width = 10000;
  const height = 32;
  final data = ByteData(54 + width * height * 3);
  data.setUint16(0, 0x424d);
  data.setUint32(2, data.lengthInBytes, Endian.little);
  data.setUint32(10, 54, Endian.little);
  data.setUint32(14, 40, Endian.little);
  data.setUint32(18, width, Endian.little);
  data.setUint32(22, height, Endian.little);
  data.setUint16(26, 1, Endian.little);
  data.setUint16(28, 24, Endian.little);
  for (var y = 0; y < height; y++) {
    for (var x = 0; x < width; x++) {
      final offset = 54 + ((height - y - 1) * width + x) * 3;
      data.setUint8(offset, x & 255);
      data.setUint8(offset + 1, y);
    }
  }
  return File('${dir.path}/宽图.bmp').writeAsBytes(data.buffer.asUint8List());
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final library =
      Platform.environment['LUMALEAF_VIEWER_QWI_LIBRARY'] ??
      File('third_party/quirewise/quirewise_image_sdk.dll').absolute.path;
  late File file;
  setUp(() async {
    final dir = await Directory.systemTemp.createTemp('viewer-stream-');
    addTearDown(() => dir.delete(recursive: true));
    file = await makeBitmap(dir);
  });

  test(
    'native overview retains original size, then reads exact viewport pixels',
    () async {
      final engine = await IsolateBrowserEngine.start(libraryPath: library);
      addTearDown(engine.close);
      final overview = (await engine.decodeLatest(file.path))!;
      expect(overview.snapshot.width, 10000);
      expect(overview.snapshot.diagnostics.source, ViewerSourceFormat.bmp);
      expect(overview.snapshot.diagnostics.readOnly, isTrue);
      expect(overview.rasterWidth, 2048);
      expect(overview.rgba.length, 2048 * 7 * 4);
      final stats = overview.engine.browseStats!;
      expect(stats['path'], 2);
      expect(stats['peak'], lessThanOrEqualTo(stats['budget']!));
      expect(stats['calls'], greaterThan(0));
      const region = (x: 9567, y: 12, width: 3, height: 2, num: 1, den: 1);
      final tile = (await engine.decodeLatest(
        file.path,
        frame: 0,
        region: region,
      ))!;
      expect(tile.rgba.length, 24);
      expect(tile.rgba.take(4), [0, 12, 9567 & 255, 255]);
      expect(tile.rgba.skip(20), [0, 13, 9569 & 255, 255]);
      final stale = engine.decodeLatest(file.path, frame: 0, region: region);
      final latest = engine.decodeLatest(file.path, frame: 0, region: region);
      expect(await stale, isNull);
      expect((await latest)!.rgba, tile.rgba);
      engine.releaseSource();
    },
  );

  test(
    'session decodes reduced RGBA, preserves original coordinates and closes cleanly',
    () async {
      final session = BrowserSession(
        engine: await IsolateBrowserEngine.start(libraryPath: library),
        neighbors: FakeNeighborSource(),
      );
      addTearDown(session.dispose);
      await session.openPaths([file.path]);
      final image = session.current!;
      expect(image.isPreview, isTrue);
      expect(image.estimatedBytes, 2048 * 7 * 4);
      final detail = await session.renderRegion(image, (
        x: 0,
        y: 0,
        width: 16,
        height: 16,
        num: 1,
        den: 1,
      ));
      expect(detail!.width, 16);
      detail.dispose();
      session.closeGroup();
      expect(
        await session.renderRegion(image, (
          x: 0,
          y: 0,
          width: 16,
          height: 16,
          num: 1,
          den: 1,
        )),
        isNull,
      );
      final provider = await IsolateThumbnailProvider.start(
        libraryPath: library,
      );
      addTearDown(provider.close);
      final thumb = await provider.load(file.path, maxEdge: 160);
      expect(thumb.width, 160);
      expect(thumb.height, 1);
    },
  );

  test(
    '20 MP PNG streams at source resolution and navigation supersedes a scan',
    () async {
      final engine = await IsolateBrowserEngine.start(libraryPath: library);
      addTearDown(engine.close);
      final path = File('test/fixtures/stream-10000x2000.png').absolute.path;
      final base = (await engine.decodeLatest(path))!;
      expect(base.engine.browseStats!['path'], 3);
      expect(base.snapshot.diagnostics.readOnly, isTrue);
      expect(base.rasterWidth, 2048);
      const region = (x: 4999, y: 999, width: 2, height: 2, num: 1, den: 1);
      final tile = (await engine.decodeLatest(path, frame: 0, region: region))!;
      expect(tile.rgba, [
        97,
        97,
        97,
        255,
        97,
        97,
        97,
        255,
        97,
        97,
        97,
        255,
        204,
        204,
        204,
        255,
      ]);
      final again = (await engine.decodeLatest(
        path,
        frame: 0,
        region: region,
      ))!;
      expect(again.engine.browseStats!['cached'], 1);
      expect(
        again.engine.browseStats!['bytes'],
        tile.engine.browseStats!['bytes'],
      );
      final scan = engine.decodeLatest(
        path,
        frame: 0,
        region: (x: 0, y: 0, width: 4096, height: 2000, num: 1, den: 1),
      );
      await Future<void>.delayed(const Duration(milliseconds: 3));
      engine.cancelRegion();
      final replacement = engine.decodeLatest(file.path);
      engine.cancelRegion(); // Must never cancel an ordinary file open.
      await scan; // Very fast machines may finish before cancellation arrives.
      expect(
        (await replacement)!.snapshot.diagnostics.source,
        ViewerSourceFormat.bmp,
      );
      final provider = await IsolateThumbnailProvider.start(
        libraryPath: library,
      );
      addTearDown(provider.close);
      final thumb = await provider.load(path, maxEdge: 160);
      expect((thumb.width, thumb.height), (160, 32));
    },
  );

  test(
    'viewport reverses rotations, honors DPI, and bounds large displays',
    () {
      final canvas = ViewerCanvasController();
      addTearDown(canvas.dispose);
      canvas.setViewport(const Size(800, 600));
      canvas.setContent(const Size(100000, 2000));
      expect(canvas.imageRect.width, closeTo(800, 0.001));
      canvas.setDevicePixelRatio(2);
      for (var turn = 0; turn < 4; turn++) {
        canvas.setContent(const Size(10000, 6000), quarterTurns: turn);
        expect(visibleRegion(canvas, 2048), isNull);
        canvas.actualSize();
        final r = visibleRegion(canvas, 2048)!;
        expect((r.width, r.height), turn.isOdd ? (1200, 1600) : (1600, 1200));
        expect(r.x + r.width ~/ 2, 5000);
        expect(r.y + r.height ~/ 2, 3000);
        canvas.panBy(const Offset(100, 0));
        final moved = visibleRegion(canvas, 2048)!;
        expect((
          moved.x - r.x,
          moved.y - r.y,
        ), [(-200, 0), (0, 200), (200, 0), (0, -200)][turn]);
      }
      canvas.setViewport(const Size(5000, 4000));
      final r = visibleRegion(canvas, 2048)!;
      expect(r.width * r.height, lessThanOrEqualTo(viewerMaxPixels));
    },
  );
}
