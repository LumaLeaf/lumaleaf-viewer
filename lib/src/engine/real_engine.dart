import 'dart:async';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:path/path.dart' as p;

import '../models.dart';
import '../viewer_exception.dart';
import 'viewer_engine.dart';
import 'viewer_worker.dart';

/// By default the native engine sits in `data/` next to the executable.
/// `LUMALEAF_VIEWER_QWI_LIBRARY` may point at an explicit development build.
/// There is no fallback search: the binding validates exactly this path.
String resolveNativeLibraryPath({
  String? executablePath,
  Map<String, String>? environment,
  bool? windows,
}) {
  final env = environment ?? Platform.environment;
  final override = env['LUMALEAF_VIEWER_QWI_LIBRARY'];
  if (override != null && override.trim().isNotEmpty) return override;
  final isWindows = windows ?? Platform.isWindows;
  final exe = executablePath ?? Platform.resolvedExecutable;
  final name = isWindows
      ? 'quirewise_image_sdk.dll'
      : 'libquirewise_image_sdk.so';
  return p.join(p.dirname(exe), 'data', name);
}

class IsolateViewerBackend implements ViewerBackend {
  IsolateViewerBackend({String? libraryPath})
    : libraryPath = libraryPath ?? resolveNativeLibraryPath();

  final String libraryPath;
  bool _disposed = false;

  @override
  Future<ViewerDocument> open(String path) async {
    if (_disposed) {
      throw const ViewerException(
        kind: ViewerFailureKind.protocol,
        code: 'closed',
        detail: 'backend.closed',
        message: '图片引擎已经关闭。',
      );
    }
    return IsolateViewerDocument.open(path: path, libraryPath: libraryPath);
  }

  @override
  Future<void> dispose() async {
    _disposed = true;
  }
}

class IsolateViewerDocument implements ViewerDocument {
  IsolateViewerDocument._(this._client, this._opened);

  final _WorkerClient _client;
  final ViewerOpened _opened;
  bool _closed = false;

  static Future<IsolateViewerDocument> open({
    required String path,
    required String libraryPath,
  }) async {
    final client = await _WorkerClient.start(
      path: path,
      libraryPath: libraryPath,
    );
    try {
      final raw = await client.command('open');
      final map = (raw as Map).cast<Object?, Object?>();
      final frame = _decodeFrame(
        (map['frame']! as Map).cast<Object?, Object?>(),
      );
      final opened = ViewerOpened(
        path: map['path'] as String? ?? path,
        fileSize: (map['fileSize'] as num?)?.toInt() ?? 0,
        frame: frame,
        engine: ViewerEngineInfo.fromMap(
          (map['engine']! as Map).cast<Object?, Object?>(),
        ),
      );
      return IsolateViewerDocument._(client, opened);
    } catch (_) {
      await client.close(alreadyOpened: false);
      rethrow;
    }
  }

  @override
  ViewerOpened get opened => _opened;

  void _ensureOpen() {
    if (_closed) {
      throw const ViewerException(
        kind: ViewerFailureKind.protocol,
        code: 'closed',
        detail: 'document.closed',
        message: '当前文档已经关闭。',
      );
    }
  }

  Future<ViewerFrame> _edit(
    String command, [
    Map<String, Object?> args = const <String, Object?>{},
  ]) async {
    _ensureOpen();
    final raw = await _client.command(command, args: args);
    return _decodeFrame((raw as Map).cast<Object?, Object?>());
  }

  @override
  Future<ViewerFrame> duplicate(String instanceId) =>
      _edit('duplicate', <String, Object?>{'id': instanceId});

  @override
  Future<ViewerFrame> grayscale(String instanceId) =>
      _edit('grayscale', <String, Object?>{'id': instanceId});

  @override
  Future<ViewerFrame> crop({
    required int x,
    required int y,
    required int width,
    required int height,
  }) => _edit('crop', <String, Object?>{
    'x': x,
    'y': y,
    'width': width,
    'height': height,
  });

  @override
  Future<ViewerFrame> rotate({required int quarterTurns}) =>
      _edit('rotate', <String, Object?>{'quarterTurns': quarterTurns});

  @override
  Future<ViewerFrame> rotateAngle(double degrees) =>
      _edit('angle', {'degrees': degrees});

  @override
  Future<ViewerFrame> scale({
    required int numerator,
    required int denominator,
  }) => _edit('scale', <String, Object?>{
    'numerator': numerator,
    'denominator': denominator,
  });

  @override
  Future<ViewerFrame> undo() => _edit('undo');

  @override
  Future<Uint8List> originalRgba() async {
    _ensureOpen();
    final raw = await _client.command('original');
    return _materialize(raw as TransferableTypedData);
  }

  @override
  Future<Uint8List> encode(
    ViewerExportFormat format, {
    PngMetadata metadata = PngMetadata.pixels,
  }) async {
    _ensureOpen();
    final raw = await _client.command(
      'encode',
      args: <String, Object?>{'format': format.name, 'metadata': metadata.name},
    );
    return _materialize(raw as TransferableTypedData);
  }

  @override
  Future<void> close() async {
    if (_closed) return;
    _closed = true;
    await _client.close();
  }
}

ViewerFrame _decodeFrame(Map<Object?, Object?> raw) {
  final chunk = raw['rgba'];
  if (chunk is! TransferableTypedData) {
    throw const ViewerException(
      kind: ViewerFailureKind.protocol,
      code: 'internal',
      detail: 'worker.bad_frame',
      message: '图片线程返回了无法识别的画面数据。',
    );
  }
  return ViewerFrame(
    snapshot: ViewerSnapshotView.fromMap(
      (raw['snapshot']! as Map).cast<Object?, Object?>(),
    ),
    rgba: _materialize(chunk),
  );
}

Uint8List _materialize(TransferableTypedData chunk) =>
    chunk.materialize().asUint8List();

class _WorkerClient {
  _WorkerClient._(this._commands, this._receive, this._exit, this._isolate);

  final SendPort _commands;
  final ReceivePort _receive;
  final Completer<void> _exit;
  final Isolate _isolate;
  final Map<int, Completer<Object?>> _pending = <int, Completer<Object?>>{};
  var _nextId = 1;
  var _closed = false;
  Object? _terminalError;

  static Future<_WorkerClient> start({
    required String path,
    required String libraryPath,
  }) async {
    final handshake = ReceivePort();
    final receive = ReceivePort();
    final exit = Completer<void>();
    final completer = Completer<SendPort>();
    handshake.listen((message) {
      if (message is SendPort && !completer.isCompleted) {
        completer.complete(message);
      }
    });
    late final _WorkerClient client;
    final isolate = await Isolate.spawn(
      viewerWorkerMain,
      <Object?, Object?>{
        'handshake': handshake.sendPort,
        'sendPort': receive.sendPort,
        'path': path,
        'libraryPath': libraryPath,
      },
      debugName: 'LumaLeaf Viewer · ${fileNameOf(path)}',
      onError: receive.sendPort,
      onExit: receive.sendPort,
    );
    final commands = await completer.future.timeout(
      const Duration(seconds: 10),
      onTimeout: () {
        isolate.kill(priority: Isolate.immediate);
        throw const ViewerException(
          kind: ViewerFailureKind.engine,
          code: 'internal',
          detail: 'worker.start_timeout',
          message: '图片线程未能启动。',
        );
      },
    );
    handshake.close();
    client = _WorkerClient._(commands, receive, exit, isolate);
    receive.listen(client._onMessage);
    return client;
  }

  void _onMessage(Object? raw) {
    if (raw == null) {
      _finishTerminal(
        const ViewerException(
          kind: ViewerFailureKind.engine,
          code: 'internal',
          detail: 'worker.exited',
          message: '图片线程意外退出。',
        ),
      );
      if (!_exit.isCompleted) _exit.complete();
      return;
    }
    if (raw is List) {
      final detail = raw.length > 1 ? '${raw[0]}' : '图片线程发生错误。';
      _finishTerminal(
        ViewerException(
          kind: ViewerFailureKind.engine,
          code: 'internal',
          detail: 'worker.error',
          message: '图片线程发生错误。',
          technical: detail,
        ),
      );
      return;
    }
    if (raw is! Map) return;
    final id = raw['id'] as int?;
    if (id == null) return;
    final pending = _pending.remove(id);
    if (pending == null || pending.isCompleted) return;
    if (raw['ok'] == true) {
      pending.complete(raw['result']);
    } else {
      final error = raw['error'];
      pending.completeError(
        error is Map
            ? ViewerException.fromMap(error)
            : const ViewerException(
                kind: ViewerFailureKind.engine,
                code: 'internal',
                detail: 'worker.bad_error',
                message: '图片线程返回了未知错误。',
              ),
      );
    }
  }

  void _finishTerminal(ViewerException error) {
    _terminalError = error;
    for (final pending in _pending.values) {
      if (!pending.isCompleted) pending.completeError(error);
    }
    _pending.clear();
  }

  Future<Object?> command(
    String command, {
    Map<String, Object?> args = const <String, Object?>{},
  }) {
    if (_closed) {
      return Future<Object?>.error(
        const ViewerException(
          kind: ViewerFailureKind.protocol,
          code: 'closed',
          detail: 'worker.closed',
          message: '图片线程已经关闭。',
        ),
      );
    }
    final terminal = _terminalError;
    if (terminal != null) return Future<Object?>.error(terminal);
    final id = _nextId++;
    final completer = Completer<Object?>();
    _pending[id] = completer;
    _commands.send(<String, Object?>{
      'id': id,
      'command': command,
      'args': args,
    });
    return completer.future;
  }

  Future<void> close({bool alreadyOpened = true}) async {
    if (_closed) return;
    try {
      if (alreadyOpened) {
        await command('close').timeout(const Duration(seconds: 5));
      }
    } catch (_) {
      // Releasing the isolate below is the final fallback during teardown.
    }
    _closed = true;
    if (!_exit.isCompleted) {
      await _exit.future.timeout(
        const Duration(seconds: 3),
        onTimeout: () {
          _isolate.kill(priority: Isolate.beforeNextEvent);
        },
      );
    }
    _finishTerminal(
      const ViewerException(
        kind: ViewerFailureKind.protocol,
        code: 'closed',
        detail: 'worker.closed',
        message: '图片线程已经关闭。',
      ),
    );
    _receive.close();
  }
}
