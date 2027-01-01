import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:quirewise_image/quirewise_image.dart';

import '../models.dart';
import 'browse_source.dart';
import 'image_exports.dart';
import '../viewer_exception.dart';

const List<int> _pngSignature = <int>[
  0x89,
  0x50,
  0x4E,
  0x47,
  0x0D,
  0x0A,
  0x1A,
  0x0A,
];

/// One background isolate owns one native project.
///
/// The Dart binding's native calls are synchronous and a native context is
/// single-threaded. Putting a project on its own isolate keeps decoding,
/// transforms and encodes off the interface isolate while preserving the
/// upstream rule that a context is used from exactly one isolate.
Future<void> viewerWorkerMain(Map<Object?, Object?> init) async {
  final commandPort = ReceivePort();
  final handshake = init['handshake'] as SendPort?;
  if (handshake != null) handshake.send(commandPort.sendPort);
  final send = init['sendPort'] as SendPort;
  final worker = _NativeWorker(
    path: init['path'] as String,
    libraryPath: init['libraryPath'] as String,
  );
  var opened = false;
  await for (final raw in commandPort) {
    if (raw is! Map) continue;
    final id = raw['id'];
    final command = raw['command'] as String? ?? '';
    final args = raw['args'] is Map
        ? Map<Object?, Object?>.from(raw['args'] as Map)
        : const <Object?, Object?>{};
    if (command != 'open' && !opened) {
      send.send(<Object?, Object?>{
        'id': id,
        'ok': false,
        'error': const ViewerException(
          kind: ViewerFailureKind.protocol,
          code: 'state',
          detail: 'worker.not_open',
          message: '文档尚未打开。',
        ).toMap(),
      });
      continue;
    }
    try {
      final result = await worker.handle(command, args);
      if (command == 'open') opened = true;
      send.send(<Object?, Object?>{'id': id, 'ok': true, 'result': result});
      if (command == 'close') break;
    } catch (error, stackTrace) {
      send.send(<Object?, Object?>{
        'id': id,
        'ok': false,
        'error': _exceptionFrom(error, command, stackTrace).toMap(),
      });
      if (command == 'open') break;
    }
  }
  commandPort.close();
}

ViewerException _exceptionFrom(Object error, String operation, StackTrace st) {
  if (error is ViewerException) return error;
  if (error is ImageSdkException) {
    return ViewerException(
      kind: ViewerFailureKind.engine,
      code: error.code.name,
      detail: error.detail,
      operation: error.operation,
      message: error.message,
      technical: '$error\n$st',
    );
  }
  if (error is FileSystemException) {
    return ViewerException(
      kind: ViewerFailureKind.file,
      code: 'io',
      detail: 'file.io',
      operation: operation,
      message: error.message,
      technical: '$error\n$st',
    );
  }
  return ViewerException(
    kind: ViewerFailureKind.engine,
    code: 'internal',
    detail: 'worker.unexpected',
    operation: operation,
    message: error.toString(),
    technical: '$error\n$st',
  );
}

class _NativeWorker {
  _NativeWorker({required this.path, required this.libraryPath});

  final String path;
  final String libraryPath;

  QuirewiseImageRuntime? _runtime;
  ImageProject? _project;
  ImageSnapshot? _initial;
  ImagePixels16Edit? _precision;
  Uint8List? _pngSource;

  Uint8List _pngCopy(Uint8List png, Object? policy) {
    final source = _pngSource;
    if (source == null || policy == PngMetadata.pixels.name) return png;
    return copyCompatibleChunks(
      source,
      png,
      privateCopy: policy == PngMetadata.privateCopy.name,
    );
  }

  ViewerFrame _preview16(Uint8List png) {
    final decoded = QuirewisePrecision.decodeLoss(_runtime!, png);
    return ViewerFrame(
      snapshot: ViewerSnapshotView(
        width: decoded.loss.sourceWidth,
        height: decoded.loss.sourceHeight,
        instances: const [],
        diagnostics: ViewerDiagnostics(
          source: ViewerSourceFormat.png,
          lossySource: false,
          metadataDiscarded: false,
          exifOrientationPresent: false,
          exifOrientation: 0,
          opaque: pixelsOpaque(decoded.rgba),
          bitDepthReduced: true,
        ),
      ),
      rgba: decoded.rgba,
    );
  }

  Object _edit16(
    ImagePixels16Edit edit,
    String command,
    Map<Object?, Object?> args,
  ) {
    switch (command) {
      case 'rotate':
        edit.rotate(args['quarterTurns'] as int);
      case 'crop':
        edit.crop(
          args['x'] as int,
          args['y'] as int,
          args['width'] as int,
          args['height'] as int,
        );
      case 'undo':
        edit.undo();
      case 'original':
        return TransferableTypedData.fromList([
          _preview16(edit.originalPng()).rgba,
        ]);
      case 'encode' when args['format'] == 'png':
        return TransferableTypedData.fromList([
          _pngCopy(edit.encodePng(), args['metadata']),
        ]);
      default:
        throw UnsupportedError('16 位 PNG 仅支持直角旋转、裁剪和 PNG 导出。');
    }
    try {
      return _encodeFrame(_preview16(edit.encodePng()));
    } catch (_) {
      if (command != 'undo') edit.undo();
      rethrow;
    }
  }

  Future<Object?> handle(String command, Map<Object?, Object?> args) async {
    final edit = _precision;
    if (edit != null && command != 'close') return _edit16(edit, command, args);
    switch (command) {
      case 'open':
        return _open();
      case 'duplicate':
        return _duplicate(args['id'] as String);
      case 'grayscale':
        return _edit(
          () => _project!.apply(args['id'] as String, ImageOperation.grayscale),
        );
      case 'crop':
        return _edit(
          () => _project!.crop(
            x: args['x'] as int,
            y: args['y'] as int,
            width: args['width'] as int,
            height: args['height'] as int,
          ),
        );
      case 'rotate':
        return _edit(
          () => _project!.rotate(quarterTurns: args['quarterTurns'] as int),
        );
      case 'angle':
        return _edit(
          () => _project!.rotateAngle(angleDegrees: args['degrees'] as double),
        );
      case 'scale':
        return _edit(
          () => _project!.scale(
            numerator: args['numerator'] as int,
            denominator: args['denominator'] as int,
          ),
        );
      case 'undo':
        return _edit(_project!.undo);
      case 'original':
        return _original();
      case 'encode':
        return _encode(args['format'] as String, args['metadata']);
      case 'close':
        await _close();
        return true;
      default:
        throw ViewerException(
          kind: ViewerFailureKind.protocol,
          code: 'invalidArgument',
          detail: 'worker.unknown_command',
          operation: command,
          message: '未知操作：$command',
        );
    }
  }

  Future<Map<String, Object?>> _open() async {
    final file = File(path);
    final length = await file.length();
    if (length > viewerMaxEncodedBytes) {
      throw const ViewerException(
        kind: ViewerFailureKind.engine,
        code: 'tooLarge',
        detail: 'input.too_large',
        operation: 'qwi_open_bytes',
        message: '输入文件超过 128 MB。',
      );
    }
    final bytes = await file.readAsBytes();
    final runtime = QuirewiseImageRuntime.load(libraryPath: libraryPath);
    _runtime = runtime;
    try {
      final ViewerFrame frame;
      if (bytes.length > 25 &&
          _pngSignature.asMap().entries.every((e) => bytes[e.key] == e.value)) {
        _pngSource = bytes;
      }
      if (_pngSource != null && bytes[24] == 16) {
        final header = ByteData.sublistView(bytes);
        final w = header.getUint32(16), h = header.getUint32(20);
        if (w > viewerMaxDimension ||
            h > viewerMaxDimension ||
            w * h > viewerMaxPixels) {
          throw const ViewerException(
            kind: ViewerFailureKind.engine,
            code: 'tooLarge',
            detail: 'png16.size',
          );
        }
        _precision = QuirewisePrecision.createPixels16Edit(runtime, bytes);
        frame = _preview16(bytes);
      } else {
        final project = await _openContent(runtime, bytes);
        _project = project;
        final initial = await project.snapshot();
        _initial = initial;
        frame = await _frameOf(initial);
      }
      final opened = ViewerOpened(
        path: path,
        fileSize: bytes.length,
        frame: frame,
        engine: ViewerEngineInfo(
          libraryPath: runtime.libraryPath,
          version: runtime.versionString,
          abi: runtime.abiVersion,
          sha256: runtime.librarySha256,
          capabilities: runtime.capabilities.toList(growable: false),
        ),
      );
      return <String, Object?>{
        'path': opened.path,
        'fileSize': opened.fileSize,
        'frame': _encodeFrame(frame),
        'engine': opened.engine.toMap(),
      };
    } catch (_) {
      await _close();
      rethrow;
    }
  }

  Future<ImageProject> _openContent(
    QuirewiseImageRuntime runtime,
    Uint8List bytes,
  ) async {
    bool isPng = bytes.length >= _pngSignature.length;
    if (isPng) {
      for (var i = 0; i < _pngSignature.length; i++) {
        if (bytes[i] != _pngSignature[i]) {
          isPng = false;
          break;
        }
      }
    }
    final isJpeg = bytes.length >= 2 && bytes[0] == 0xFF && bytes[1] == 0xD8;
    if (isPng || isJpeg) return runtime.openBytes(bytes);
    final isText =
        bytes.length >= 4 &&
        bytes[0] == 0x71 && // q
        bytes[1] == 0x77 && // w
        bytes[2] == 0x69 && // i
        bytes[3] == 0x72; // r
    return runtime.openIr(bytes, isText ? IrEncoding.text : IrEncoding.binary);
  }

  Future<ViewerFrame> _frameOf(ImageSnapshot snapshot) async {
    final raster = await snapshot.render();
    final diagnostics = await snapshot.diagnostics();
    final instances = <ViewerInstanceInfo>[
      for (final instance in snapshot.instanceDetails)
        ViewerInstanceInfo(
          id: instance.id,
          resource: instance.resource,
          x: instance.x,
          y: instance.y,
          order: instance.order,
        ),
    ];
    return ViewerFrame(
      snapshot: ViewerSnapshotView(
        width: raster.width,
        height: raster.height,
        instances: instances,
        diagnostics: ViewerDiagnostics(
          source: _sourceOf(diagnostics.source),
          lossySource: diagnostics.lossySource,
          metadataDiscarded: diagnostics.metadataDiscarded,
          exifOrientationPresent: diagnostics.exifOrientationPresent,
          exifOrientation: diagnostics.exifOrientation,
          opaque: diagnostics.opaque,
        ),
      ),
      rgba: raster.rgba,
    );
  }

  ViewerSourceFormat _sourceOf(ImageSource source) => switch (source) {
    ImageSource.rgba8 => ViewerSourceFormat.rgba,
    ImageSource.png => ViewerSourceFormat.png,
    ImageSource.jpeg => ViewerSourceFormat.jpeg,
    ImageSource.irText => ViewerSourceFormat.qwir,
    ImageSource.irBinary => ViewerSourceFormat.qwb,
  };

  Map<String, Object?> _encodeFrame(ViewerFrame frame) => <String, Object?>{
    'snapshot': frame.snapshot.toMap(),
    'rgba': TransferableTypedData.fromList(<TypedData>[frame.rgba]),
  };

  Future<Map<String, Object?>> _duplicate(String id) async {
    // Match the upstream examples/dart editor: place the clone immediately to
    // the right of the current canvas. The clone shares the source resource.
    final before = await _project!.snapshot();
    int width;
    try {
      width = (await before.render()).width;
    } finally {
      await before.close();
    }
    return _edit(() => _project!.duplicate(id, x: width, y: 0));
  }

  Future<Map<String, Object?>> _edit(Future<void> Function() action) async {
    await action();
    final snapshot = await _project!.snapshot();
    try {
      final frame = await _frameOf(snapshot);
      return _encodeFrame(frame);
    } finally {
      await snapshot.close();
    }
  }

  Future<TransferableTypedData> _original() async {
    final raster = await _initial!.render();
    return TransferableTypedData.fromList(<TypedData>[raster.rgba]);
  }

  Future<TransferableTypedData> _encode(
    String formatName,
    Object? policy,
  ) async {
    final format = ViewerExportFormat.values.firstWhere(
      (value) => value.name == formatName,
      orElse: () => throw ViewerException(
        kind: ViewerFailureKind.protocol,
        code: 'invalidArgument',
        detail: 'export.format',
        operation: 'encode',
        message: '未知导出格式：$formatName',
      ),
    );
    final snapshot = await _project!.snapshot();
    try {
      final Uint8List bytes = switch (format) {
        ViewerExportFormat.png => _pngCopy(
          await snapshot.encode(ImageOutput.png),
          policy,
        ),
        ViewerExportFormat.jpeg => await snapshot.encode(ImageOutput.jpeg),
        ViewerExportFormat.qwir => await snapshot.saveIr(IrEncoding.text),
        ViewerExportFormat.qwb => await snapshot.saveIr(IrEncoding.binary),
      };
      return TransferableTypedData.fromList(<TypedData>[bytes]);
    } finally {
      await snapshot.close();
    }
  }

  Future<void> _close() async {
    _pngSource = null;
    _precision?.release();
    _precision = null;
    final initial = _initial;
    final project = _project;
    final runtime = _runtime;
    _initial = null;
    _project = null;
    _runtime = null;
    try {
      if (initial != null) await initial.close();
    } finally {
      try {
        if (project != null) await project.close();
      } finally {
        if (runtime != null) await runtime.close();
      }
    }
  }
}
