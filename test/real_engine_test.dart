import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:lumaleaf_viewer/src/engine/real_engine.dart';
import 'package:lumaleaf_viewer/src/models.dart';
import 'package:lumaleaf_viewer/src/viewer_exception.dart';
import 'package:path/path.dart' as p;

String _fixture(String name) =>
    p.join(Directory.current.path, 'test', 'fixtures', name);

String _libraryPath() {
  final override = Platform.environment['LUMALEAF_VIEWER_QWI_LIBRARY'];
  if (override != null && override.trim().isNotEmpty) return override;
  return p.join(
    Directory.current.path,
    'third_party',
    'quirewise',
    'quirewise_image_sdk.dll',
  );
}

void main() {
  late IsolateViewerBackend backend;
  late Directory temp;

  setUp(() async {
    backend = IsolateViewerBackend(libraryPath: _libraryPath());
    temp = await Directory.systemTemp.createTemp('lumaleaf-viewer-engine-');
  });

  tearDown(() async {
    await backend.dispose();
    if (await temp.exists()) await temp.delete(recursive: true);
  });

  test('loads the real ABI 1 engine explicitly and opens a transparent PNG', () async {
    expect(File(_libraryPath()).existsSync(), isTrue,
        reason: 'The bundled Windows SDK DLL must exist.');
    final document = await backend.open(_fixture('transparent-2x2.png'));
    addTearDown(document.close);
    expect(document.opened.engine.version, '0.2.0');
    expect(document.opened.engine.abi, 1);
    expect(document.opened.engine.sha256, hasLength(64));
    expect(document.opened.engine.capabilities, contains('edit.grayscale'));
    expect(document.opened.engine.capabilities, contains('diagnostics.encode'));
    expect(document.opened.engine.capabilities, hasLength(19));
    final opened = document.opened.frame;
    expect(opened.snapshot.width, 2);
    expect(opened.snapshot.height, 2);
    expect(opened.rgba, hasLength(16));
    expect(opened.rgba.where((byte) => byte != 255), isNotEmpty,
        reason: 'straight-alpha fixture must preserve non-opaque pixels');
    expect(opened.snapshot.diagnostics.source, ViewerSourceFormat.png);
    expect(opened.snapshot.diagnostics.opaque, isFalse);
    expect(opened.snapshot.instances.single.id, 'first');
    expect(opened.snapshot.instances.single.resource, 'source');
  });

  test('grayscale rebinds only the selected instance, original and undo are stable',
      () async {
    final document = await backend.open(_fixture('transparent-2x2.png'));
    addTearDown(document.close);
    final initial = Uint8List.fromList(document.opened.frame.rgba);
    final gray = await document.grayscale('first');
    expect(gray.snapshot.instances.single.resource, 'first-gray');
    expect(gray.rgba, isNot(orderedEquals(initial)));
    expect(gray.snapshot.diagnostics.opaque, isFalse);
    expect(await document.originalRgba(), orderedEquals(initial));

    final undone = await document.undo();
    expect(undone.snapshot.instances.single.resource, 'source');
    expect(undone.rgba, orderedEquals(initial));
    await expectLater(
      document.undo(),
      throwsA(
        isA<ViewerException>()
            .having((error) => error.code, 'code', 'state')
            .having((error) => error.detail, 'detail', 'undo.empty'),
      ),
    );
  });

  test('JPEG transparency rejection is explicit and PNG stays lossless', () async {
    final document = await backend.open(_fixture('transparent-2x2.png'));
    addTearDown(document.close);
    final initial = Uint8List.fromList(document.opened.frame.rgba);
    await expectLater(
      document.encode(ViewerExportFormat.jpeg),
      throwsA(
        isA<ViewerException>()
            .having((error) => error.code, 'code', 'fidelityLoss')
            .having(
              (error) => error.detail,
              'detail',
              'encode.jpeg.alpha_not_opaque',
            )
            .having((error) => error.friendlyMessage, 'message', contains('PNG')),
      ),
    );
    final png = await document.encode(ViewerExportFormat.png);
    expect(png.sublist(0, 8), orderedEquals(<int>[137, 80, 78, 71, 13, 10, 26, 10]));
    final path = p.join(temp.path, 'roundtrip.png');
    await File(path).writeAsBytes(png);
    final reopened = await backend.open(path);
    addTearDown(reopened.close);
    expect(reopened.opened.frame.snapshot.width, 2);
    expect(reopened.opened.frame.snapshot.height, 2);
    expect(reopened.opened.frame.snapshot.diagnostics.source, ViewerSourceFormat.png);
    expect(reopened.opened.frame.snapshot.diagnostics.opaque, isFalse);
    expect(reopened.opened.frame.rgba, orderedEquals(initial));
  });

  test('JPEG diagnostics report EXIF without applying it; transforms and opaque export work',
      () async {
    final document = await backend.open(
      _fixture('jpeg-exif-orient6-4x3.jpg'),
    );
    addTearDown(document.close);
    final original = Uint8List.fromList(document.opened.frame.rgba);
    final initial = document.opened.frame.snapshot;
    expect(initial.width, 4);
    expect(initial.height, 3);
    expect(initial.diagnostics.source, ViewerSourceFormat.jpeg);
    expect(initial.diagnostics.lossySource, isTrue);
    expect(initial.diagnostics.exifOrientationPresent, isTrue);
    expect(initial.diagnostics.exifOrientation, 6);
    expect(initial.diagnostics.metadataDiscarded, isTrue);
    expect(initial.diagnostics.opaque, isTrue);

    final rotated = await document.rotate(quarterTurns: 1);
    expect(rotated.snapshot.width, 3);
    expect(rotated.snapshot.height, 4);
    expect(rotated.snapshot.diagnostics.exifOrientationPresent, isTrue);
    expect(rotated.snapshot.diagnostics.exifOrientation, 6);
    final scaled = await document.scale(numerator: 2, denominator: 1);
    expect(scaled.snapshot.width, 6);
    expect(scaled.snapshot.height, 8);
    final cropped = await document.crop(x: 1, y: 2, width: 4, height: 5);
    expect(cropped.snapshot.width, 4);
    expect(cropped.snapshot.height, 5);
    expect(cropped.rgba, hasLength(4 * 5 * 4));

    final jpeg = await document.encode(ViewerExportFormat.jpeg);
    expect(jpeg.sublist(0, 2), orderedEquals(<int>[0xFF, 0xD8]));
    final jpegPath = p.join(temp.path, 'opaque.jpg');
    await File(jpegPath).writeAsBytes(jpeg);
    final jpegReopened = await backend.open(jpegPath);
    addTearDown(jpegReopened.close);
    expect(jpegReopened.opened.frame.snapshot.width, 4);
    expect(jpegReopened.opened.frame.snapshot.height, 5);
    expect(jpegReopened.opened.frame.snapshot.diagnostics.source, ViewerSourceFormat.jpeg);
    expect(jpegReopened.opened.frame.snapshot.diagnostics.opaque, isTrue);
    expect(jpegReopened.opened.frame.snapshot.diagnostics.exifOrientationPresent, isFalse);

    final png = await document.encode(ViewerExportFormat.png);
    final pngPath = p.join(temp.path, 'opaque.png');
    await File(pngPath).writeAsBytes(png);
    final pngReopened = await backend.open(pngPath);
    addTearDown(pngReopened.close);
    expect(pngReopened.opened.frame.rgba, orderedEquals(cropped.rgba));
    expect(pngReopened.opened.frame.snapshot.diagnostics.metadataDiscarded, isFalse);

    for (var i = 0; i < 3; i++) {
      await document.undo();
    }
    final undone = document.opened.frame;
    expect(undone.snapshot.width, 4);
    expect(undone.snapshot.height, 3);
    expect(undone.snapshot.diagnostics.source, ViewerSourceFormat.jpeg);
    expect(undone.rgba, orderedEquals(original));
    await expectLater(
      document.undo(),
      throwsA(
        isA<ViewerException>().having((error) => error.detail, 'detail', 'undo.empty'),
      ),
    );
  });

  test('QWIR projects keep instance sharing through duplicate, grayscale and save', () async {
    final document = await backend.open(_fixture('host-32x16.qwir'));
    addTearDown(document.close);
    final initial = Uint8List.fromList(document.opened.frame.rgba);
    expect(document.opened.frame.snapshot.width, 32);
    expect(document.opened.frame.snapshot.height, 16);
    expect(document.opened.frame.snapshot.instances, hasLength(2));
    expect(document.opened.frame.snapshot.instances[0].resource, 'source');
    expect(document.opened.frame.snapshot.instances[1].resource, 'source');

    final duplicated = await document.duplicate('first');
    // Clone placed at x=32 with the 16 px source resource: canvas grows to 48.
    expect(duplicated.snapshot.width, 48);
    expect(duplicated.snapshot.height, 16);
    expect(duplicated.snapshot.instances, hasLength(3));
    final created = duplicated.snapshot.instances.last;
    expect(created.x, 32);
    expect(created.y, 0);
    expect(created.resource, 'source');
    expect(created.order, 2);

    final gray = await document.grayscale('first');
    expect(gray.snapshot.instances.first.resource, 'first-gray');
    expect(gray.snapshot.instances[1].resource, 'source');
    expect(gray.snapshot.instances[2].resource, 'source');

    final text = await document.encode(ViewerExportFormat.qwir);
    expect(String.fromCharCodes(text.take(4)), 'qwir');
    final textPath = p.join(temp.path, 'edited.qwir');
    await File(textPath).writeAsBytes(text);
    final textDoc = await backend.open(textPath);
    addTearDown(textDoc.close);
    expect(textDoc.opened.frame.snapshot.width, 48);
    expect(textDoc.opened.frame.snapshot.instances, hasLength(3));
    expect(textDoc.opened.frame.snapshot.instances.first.resource, 'first-gray');
    expect(textDoc.opened.frame.snapshot.instances[1].resource, 'source');
    expect(textDoc.opened.frame.snapshot.instances[2].resource, 'source');

    final binary = await document.encode(ViewerExportFormat.qwb);
    final binaryPath = p.join(temp.path, 'edited.qwb');
    await File(binaryPath).writeAsBytes(binary);
    final binaryDoc = await backend.open(binaryPath);
    addTearDown(binaryDoc.close);
    expect(binaryDoc.opened.frame.rgba, orderedEquals(gray.rgba));
    expect(binaryDoc.opened.frame.snapshot.instances, hasLength(3));

    final png = await document.encode(ViewerExportFormat.png);
    final pngPath = p.join(temp.path, 'flattened.png');
    await File(pngPath).writeAsBytes(png);
    final flat = await backend.open(pngPath);
    addTearDown(flat.close);
    expect(flat.opened.frame.snapshot.instances, hasLength(1));
    expect(flat.opened.frame.snapshot.instances.single.resource, 'source');
    expect(await document.originalRgba(), orderedEquals(initial));
  });

  test('unsupported source variants fail with structured diagnostics', () async {
    for (final name in <String>['animated-2x2.apng', 'depth16-1x1.png']) {
      await expectLater(
        backend.open(_fixture(name)),
        throwsA(
          isA<ViewerException>()
              .having((error) => error.kind, 'kind', ViewerFailureKind.engine)
              .having((error) => error.code, 'code', isNot('internal'))
              .having((error) => error.detail, 'detail', isNotEmpty)
              .having((error) => error.friendlyMessage, 'message', isNotEmpty),
        ),
        reason: name,
      );
    }
  });

  test('closing a document is idempotent and later calls are rejected', () async {
    final document = await backend.open(_fixture('rgb-2x1.png'));
    await document.close();
    await document.close();
    await expectLater(
      document.encode(ViewerExportFormat.png),
      throwsA(
        isA<ViewerException>().having((error) => error.code, 'code', 'closed'),
      ),
    );
  });
}
