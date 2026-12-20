import 'dart:async';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:quirewise_image/quirewise_image.dart';

import '../models.dart';
import '../viewer_exception.dart';
import 'real_engine.dart' show resolveNativeLibraryPath;

class ThumbnailData {
  const ThumbnailData({
    required this.width,
    required this.height,
    required this.rgba,
    required this.opaque,
  });

  final int width;
  final int height;
  final Uint8List rgba;
  final bool opaque;
}

/// Small, lazily created thumbnail service. It is separate from the main
/// browsing worker so an expensive thumbnail can never delay the picture on
/// screen. Thumbnail files are not written to disk.
abstract interface class ThumbnailProvider {
  Future<ThumbnailData> load(String path, {int maxEdge = 224});

  Future<void> close();
}

class IsolateThumbnailProvider implements ThumbnailProvider {
  IsolateThumbnailProvider._(this._commands, this._receive, this._exit, this._isolate);

  final SendPort _commands;
  final ReceivePort _receive;
  final Completer<void> _exit;
  final Isolate _isolate;
  final _pending = <int, Completer<ThumbnailData>>{};
  final _closed = Completer<void>();
  int _nextId = 1;
  bool _closing = false;

  static Future<IsolateThumbnailProvider> start({String? libraryPath}) async {
    final path = libraryPath ?? resolveNativeLibraryPath();
    final handshake = ReceivePort();
    final receive = ReceivePort();
    final exit = Completer<void>();
    final ready = Completer<SendPort>();
    handshake.listen((message) {
      if (message is SendPort && !ready.isCompleted) ready.complete(message);
    });
    final isolate = await Isolate.spawn(
      thumbnailWorkerMain,
      <Object?, Object?>{
        'handshake': handshake.sendPort,
        'sendPort': receive.sendPort,
        'libraryPath': path,
      },
      debugName: 'LumaLeaf Viewer · thumbnails',
      onError: receive.sendPort,
      onExit: receive.sendPort,
    );
    final commands = await ready.future.timeout(
      const Duration(seconds: 8),
      onTimeout: () {
        isolate.kill(priority: Isolate.immediate);
        throw const ViewerException(
          kind: ViewerFailureKind.engine,
          code: 'internal',
          detail: 'thumbnail.start_timeout',
          message: '缩略图线程未能启动。',
        );
      },
    );
    handshake.close();
    final provider = IsolateThumbnailProvider._(commands, receive, exit, isolate);
    receive.listen(provider._onMessage);
    return provider;
  }

  @override
  Future<ThumbnailData> load(String path, {int maxEdge = 224}) {
    if (_closing) {
      return Future<ThumbnailData>.error(
        const ViewerException(
          kind: ViewerFailureKind.protocol,
          code: 'closed',
          detail: 'thumbnail.closed',
          message: '缩略图线程已经关闭。',
        ),
      );
    }
    final id = _nextId++;
    final completer = Completer<ThumbnailData>();
    _pending[id] = completer;
    _commands.send(<String, Object?>{
      'id': id,
      'path': path,
      'maxEdge': maxEdge,
    });
    return completer.future;
  }

  void _onMessage(Object? raw) {
    if (raw == null) {
      _failAll(
        const ViewerException(
          kind: ViewerFailureKind.engine,
          code: 'internal',
          detail: 'thumbnail.worker_exited',
          message: '缩略图线程意外退出。',
        ),
      );
      if (!_exit.isCompleted) _exit.complete();
      if (!_closed.isCompleted) _closed.complete();
      return;
    }
    if (raw is List) {
      _failAll(
        ViewerException(
          kind: ViewerFailureKind.engine,
          code: 'internal',
          detail: 'thumbnail.worker_error',
          message: '缩略图线程发生错误。',
          technical: raw.isNotEmpty ? '${raw.first}' : '',
        ),
      );
      return;
    }
    if (raw is! Map) return;
    final map = raw.cast<Object?, Object?>();
    final kind = map['kind'];
    if (kind == 'closed') {
      if (!_closed.isCompleted) _closed.complete();
      return;
    }
    final id = map['id'] as int?;
    final pending = id == null ? null : _pending.remove(id);
    if (pending == null || pending.isCompleted) return;
    if (map['ok'] == true) {
      final result = map['result'];
      if (result is! Map) {
        pending.completeError(
          const ViewerException(
            kind: ViewerFailureKind.protocol,
            code: 'internal',
            detail: 'thumbnail.bad_result',
          ),
        );
        return;
      }
      final resultMap = result.cast<Object?, Object?>();
      final chunk = resultMap['rgba'];
      if (chunk is! TransferableTypedData) {
        pending.completeError(
          const ViewerException(
            kind: ViewerFailureKind.protocol,
            code: 'internal',
            detail: 'thumbnail.bad_pixels',
          ),
        );
        return;
      }
      pending.complete(
        ThumbnailData(
          width: (resultMap['width'] as num?)?.toInt() ?? 0,
          height: (resultMap['height'] as num?)?.toInt() ?? 0,
          rgba: chunk.materialize().asUint8List(),
          opaque: resultMap['opaque'] == true,
        ),
      );
    } else {
      final error = map['error'];
      pending.completeError(
        error is Map
            ? ViewerException.fromMap(error.cast<Object?, Object?>())
            : const ViewerException(
                kind: ViewerFailureKind.engine,
                code: 'internal',
                detail: 'thumbnail.bad_error',
              ),
      );
    }
  }

  void _failAll(ViewerException error) {
    for (final pending in _pending.values) {
      if (!pending.isCompleted) pending.completeError(error);
    }
    _pending.clear();
  }

  @override
  Future<void> close() async {
    if (_closing) return;
    _closing = true;
    _failAll(
      const ViewerException(
        kind: ViewerFailureKind.protocol,
        code: 'closed',
        detail: 'thumbnail.closed',
      ),
    );
    _commands.send(<String, Object?>{'command': 'close'});
    try {
      await _closed.future.timeout(const Duration(milliseconds: 1400));
      await _exit.future.timeout(const Duration(milliseconds: 800));
    } catch (_) {
      _isolate.kill(priority: Isolate.beforeNextEvent);
    }
    _receive.close();
  }
}

Future<void> thumbnailWorkerMain(Map<Object?, Object?> init) async {
  final commandPort = ReceivePort();
  final handshake = init['handshake'] as SendPort?;
  if (handshake != null) handshake.send(commandPort.sendPort);
  final send = init['sendPort'] as SendPort;
  final worker = _ThumbnailWorker(libraryPath: init['libraryPath'] as String);
  await for (final raw in commandPort) {
    if (raw is! Map) continue;
    final message = raw.cast<Object?, Object?>();
    if (message['command'] == 'close') {
      try {
        await worker.close();
      } catch (_) {}
      send.send(<String, Object?>{'kind': 'closed', 'ok': true});
      commandPort.close();
      break;
    }
    final id = message['id'] as int? ?? -1;
    final path = message['path'] as String? ?? '';
    final maxEdge = (message['maxEdge'] as int?) ?? 224;
    try {
      final result = await worker.thumbnail(path, maxEdge);
      send.send(<Object?, Object?>{
        'kind': 'thumbnail',
        'id': id,
        'ok': true,
        'result': result,
      });
    } catch (error, stackTrace) {
      send.send(<Object?, Object?>{
        'kind': 'thumbnail',
        'id': id,
        'ok': false,
        'error': _error(error, stackTrace).toMap(),
      });
    }
  }
}

class _ThumbnailWorker {
  _ThumbnailWorker({required this.libraryPath});

  final String libraryPath;
  QuirewiseImageRuntime? _runtime;

  Future<QuirewiseImageRuntime> _ensureRuntime() async {
    final existing = _runtime;
    if (existing != null) return existing;
    final runtime = QuirewiseImageRuntime.load(libraryPath: libraryPath);
    _runtime = runtime;
    return runtime;
  }

  Future<void> close() async {
    final runtime = _runtime;
    _runtime = null;
    await runtime?.close();
  }

  Future<Map<String, Object?>> thumbnail(String path, int maxEdge) async {
    final runtime = await _ensureRuntime();
    final file = File(path);
    final length = await file.length();
    if (length > viewerMaxEncodedBytes) {
      throw const ViewerException(
        kind: ViewerFailureKind.engine,
        code: 'tooLarge',
        detail: 'input.too_large',
      );
    }
    final bytes = await file.readAsBytes();
    final project = await _openContent(runtime, bytes);
    ImageSnapshot? snapshot;
    try {
      snapshot = await project.snapshot();
      final diagnostics = await snapshot.diagnostics();
      Raster raster = await snapshot.render();
      final largest = raster.width > raster.height ? raster.width : raster.height;
      if (largest > maxEdge) {
        await snapshot.close();
        snapshot = null;
        await project.scale(numerator: maxEdge, denominator: largest);
        snapshot = await project.snapshot();
        raster = await snapshot.render();
      }
      return <String, Object?>{
        'width': raster.width,
        'height': raster.height,
        'opaque': diagnostics.opaque,
        'rgba': TransferableTypedData.fromList(<TypedData>[raster.rgba]),
      };
    } finally {
      try {
        await snapshot?.close();
      } finally {
        await project.close();
      }
    }
  }

  Future<ImageProject> _openContent(
    QuirewiseImageRuntime runtime,
    Uint8List bytes,
  ) async {
    const png = <int>[0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A];
    var isPng = bytes.length >= png.length;
    if (isPng) {
      for (var i = 0; i < png.length; i++) {
        if (bytes[i] != png[i]) {
          isPng = false;
          break;
        }
      }
    }
    final isJpeg = bytes.length >= 2 && bytes[0] == 0xFF && bytes[1] == 0xD8;
    if (isPng || isJpeg) return runtime.openBytes(bytes);
    final isText =
        bytes.length >= 4 && bytes[0] == 0x71 && bytes[1] == 0x77 && bytes[2] == 0x69 && bytes[3] == 0x72;
    return runtime.openIr(bytes, isText ? IrEncoding.text : IrEncoding.binary);
  }
}

ViewerException _error(Object error, StackTrace stackTrace) {
  if (error is ViewerException) return error;
  if (error is ImageSdkException) {
    return ViewerException(
      kind: ViewerFailureKind.engine,
      code: error.code.name,
      detail: error.detail,
      operation: error.operation,
      message: error.message,
      technical: '$error\n$stackTrace',
    );
  }
  if (error is FileSystemException) {
    return ViewerException(
      kind: ViewerFailureKind.file,
      code: 'io',
      detail: 'file.io',
      message: error.message,
      technical: '$error\n$stackTrace',
    );
  }
  return ViewerException(
    kind: ViewerFailureKind.engine,
    code: 'internal',
    detail: 'thumbnail.unexpected',
    message: error.toString(),
    technical: '$error\n$stackTrace',
  );
}
