import 'dart:io';
import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:quirewise_image/quirewise_image.dart';
import 'package:lumaleaf_viewer/src/engine/real_engine.dart';
import 'package:lumaleaf_viewer/src/engine/image_exports.dart';
import 'package:lumaleaf_viewer/src/engine/browse_source.dart';
import 'package:lumaleaf_viewer/src/models.dart';

void main() {
  final dll =
      Platform.environment['LUMALEAF_VIEWER_QWI_LIBRARY'] ??
      File('third_party/quirewise/quirewise_image_sdk.dll').absolute.path;
  String fixture(String name) => File('test/fixtures/$name').absolute.path;
  late Directory dir;
  late QuirewiseImageRuntime runtime;
  setUp(() async {
    dir = await Directory.systemTemp.createTemp('viewer-precision-');
    runtime = QuirewiseImageRuntime.load(libraryPath: dll);
  });
  tearDown(() async {
    await runtime.close();
    await dir.delete(recursive: true);
  });
  test(
    '16-bit crop and undo retain low sample bits and reject lossy exports',
    () async {
      final samples = Uint16List.fromList([1, 258, 511, 65535, 32769, 11003]);
      final bytes = QuirewisePrecision.encodePixels16(
        runtime,
        ImagePixels16(
          width: 3,
          height: 2,
          format: ImagePixels16Format.gray16,
          samples: samples,
        ),
      );
      final path = '${dir.path}/16.png';
      await File(path).writeAsBytes(bytes);
      final doc = await IsolateViewerDocument.open(
        path: path,
        libraryPath: dll,
      );
      addTearDown(doc.close);
      expect(doc.opened.frame.snapshot.diagnostics.bitDepthReduced, isTrue);
      expect(await doc.originalRgba(), orderedEquals(doc.opened.frame.rgba));
      await doc.rotate(quarterTurns: 1);
      await doc.crop(x: 0, y: 0, width: 1, height: 2);
      expect(
        QuirewisePrecision.decodePixels16(
          runtime,
          await doc.encode(ViewerExportFormat.png),
        ).samples,
        orderedEquals([65535, 32769]),
      );
      await doc.undo();
      await doc.undo();
      expect(
        QuirewisePrecision.decodePixels16(
          runtime,
          await doc.encode(ViewerExportFormat.png),
        ).samples,
        orderedEquals(samples),
      );
      await expectLater(doc.encode(ViewerExportFormat.jpeg), throwsA(anything));
      expect(File(path).readAsBytesSync(), orderedEquals(bytes));
    },
  );
  test('fine rotation expands the canvas and undo restores pixels', () async {
    final doc = await IsolateViewerDocument.open(
      path: fixture('sample-3x2.png'),
      libraryPath: dll,
    );
    addTearDown(doc.close);
    final rotated = await doc.rotateAngle(32.5);
    expect(rotated.snapshot.height, greaterThan(2));
    expect((await doc.undo()).rgba, orderedEquals(doc.opened.frame.rgba));
  });
  test(
    'APNG conversion preserves composed GIF frames and timing controls',
    () async {
      final gif = fixture('anim-12x8-optimized.gif');
      final result = await renderSequence(dll, [gif], delayMs: 120, loops: 3);
      expect(result.preview, hasLength(4));
      final path = '${dir.path}/out.apng';
      await writeNewCopy(path, result.bytes);
      final src = await BrowseSource.open(runtime, path);
      try {
        final image = await src.render(2);
        expect(
          image.rgba,
          orderedEquals(File(fixture('gif-opt-frame2.rgba')).readAsBytesSync()),
        );
        expect(image.snapshot.diagnostics.delayMs, 120);
        expect(image.snapshot.diagnostics.iterations, 3);
      } finally {
        await src.close();
      }
      await expectLater(
        writeNewCopy(path, Uint8List(1)),
        throwsA(isA<FileSystemException>()),
      );
      expect(File(path).readAsBytesSync(), orderedEquals(result.bytes));
      final frame = await renderSequence(dll, [gif], singleFrame: 2);
      expect(
        QuirewisePrecision.decodeLoss(runtime, frame.bytes).rgba,
        orderedEquals(File(fixture('gif-opt-frame2.rgba')).readAsBytesSync()),
      );
    },
  );
  test('compose only matching still images', () async {
    final a = fixture('sample-3x2.png');
    final result = await renderSequence(dll, [a, a], delayMs: 200, loops: 0);
    expect(result.preview, hasLength(2));
    await expectLater(
      renderSequence(dll, [a, fixture('transparent-2x2.png')]),
      throwsFormatException,
    );
  });
  test('metadata removal keeps compressed pixels and transparency', () async {
    final input = await inspectPng(dll, fixture('transparent-2x2.png'));
    final original = QuirewisePrecision.decodeLoss(runtime, input.bytes).rgba;
    final tagged = Uint8List.fromList([
      ...input.bytes.take(33),
      0,
      0,
      0,
      3,
      116,
      69,
      88,
      116,
      65,
      0,
      66,
      223,
      106,
      196,
      19,
      ...input.bytes.skip(33),
    ]);
    final file = File('${dir.path}/tagged.png');
    await file.writeAsBytes(tagged);
    expect((await inspectPng(dll, file.path)).summary, contains('tEXt'));
    final doc = await IsolateViewerDocument.open(
      path: file.path,
      libraryPath: dll,
    );
    addTearDown(doc.close);
    for (final mode in PngMetadata.values) {
      final result = await doc.encode(ViewerExportFormat.png, metadata: mode);
      expect(
        String.fromCharCodes(result).contains('tEXt'),
        mode == PngMetadata.compatible,
      );
      expect(
        QuirewisePrecision.decodeLoss(runtime, result).rgba,
        orderedEquals(original),
      );
    }
    for (final strip in [false, true]) {
      final output = filterPng(tagged, stripAll: strip);
      expect(
        QuirewisePrecision.decodeLoss(runtime, output).rgba,
        orderedEquals(original),
      );
      expect(String.fromCharCodes(output), isNot(contains('tEXt')));
    }
  });
}
