import 'dart:async';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:quirewise_image/quirewise_image.dart';

import '../models.dart';
import '../viewer_exception.dart';

const List<int> _pngSignature = <int>[
  0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A,
];

/// Shared browsing worker.
///
/// It owns one SDK runtime for many files, but closes each project and
/// snapshot immediately after rendering. The message pump deliberately keeps
/// only the newest queued decode and yields to the event queue after each job,
/// so fast navigation drops stale requests before they reach the engine.
Future<void> browserWorkerMain(Map<Object?, Object?> init) async {
  final commands = ReceivePort();
  final handshake = init['handshake'] as SendPort?;
  if (handshake != null) handshake.send(commands.sendPort);
  final send = init['sendPort'] as SendPort;
  final worker = _BrowsingWorker(libraryPath: init['libraryPath'] as String);
  await worker.run(commands, send);
}

class _BrowsingWorker {
  _BrowsingWorker({required this.libraryPath});

  final String libraryPath;
  QuirewiseImageRuntime? _runtime;
  Object? _runtimeError;
  final _prefetch = <String>{};
  Map<Object?, Object?>? _latestDecode;
  int _highestDecodeId = -1;
  int? _closeId;
  bool _draining = false;
  bool _closed = false;

  Future<QuirewiseImageRuntime> _ensureRuntime() async {
    final existing = _runtime;
    if (existing != null) return existing;
    final failure = _runtimeError;
    if (failure != null) throw failure;
    try {
      final runtime = QuirewiseImageRuntime.load(libraryPath: libraryPath);
      _runtime = runtime;
      return runtime;
    } catch (error) {
      _runtimeError = error;
      rethrow;
    }
  }

  Future<void> run(ReceivePort commands, SendPort send) async {
    commands.listen((raw) {
      if (raw is! Map) return;
      final command = raw['command'];
      if (command == 'decode') {
        final id = raw['id'] as int? ?? -1;
        if (id > _highestDecodeId) _highestDecodeId = id;
        _latestDecode = raw;
      } else if (command == 'prefetchSet') {
        _prefetch
          ..clear()
          ..addAll(
            (raw['paths'] as List?)?.whereType<String>().toList() ??
                const <String>[],
          );
      } else if (command == 'close') {
        _closeId = raw['id'] as int? ?? -1;
      }
      _schedule(send, commands);
    });
  }

  void _schedule(SendPort send, ReceivePort commands) {
    if (_draining || _closed) return;
    _draining = true;
    unawaited(_drain(send, commands));
  }

  Future<void> _yieldToMessages() => Future<void>.delayed(Duration.zero);

  Future<void> _drain(SendPort send, ReceivePort commands) async {
    try {
      while (true) {
        if (_closeId != null) {
          final id = _closeId!;
          _closed = true;
          try {
            await _runtime?.close();
          } catch (_) {}
          _runtime = null;
          send.send(<String, Object?>{'kind': 'closed', 'id': id, 'ok': true});
          commands.close();
          return;
        }
        final decode = _latestDecode;
        if (decode != null) {
          _latestDecode = null;
          await _decode(decode, send);
          // Let the port deliver every navigation pressed while this decode
          // was running; the loop will start only the newest pending request.
          await _yieldToMessages();
          continue;
        }
        if (_prefetch.isNotEmpty) {
          // Always give an incoming decode a chance before a thumbnail-size
          // neighbour decode starts. The in-flight native call itself cannot
          // be cancelled; this yield affects everything still queued.
          await _yieldToMessages();
          if (_latestDecode != null || _closeId != null || _prefetch.isEmpty) {
            continue;
          }
          final path = _prefetch.first;
          _prefetch.remove(path);
          await _prefetchOne(path, send);
          continue;
        }
        break;
      }
    } catch (error, stackTrace) {
      final id = _latestDecode?['id'];
      if (id is int) send.send(<Object?, Object?>{'kind': 'error', 'id': id, 'error': _wireException(error, stackTrace).toMap()});
    } finally {
      _draining = false;
      if (!_closed && (_latestDecode != null || _prefetch.isNotEmpty || _closeId != null)) {
        // A message may have arrived after the last check in the microtask
        // before _draining was cleared; scheduling again avoids lost work.
        Future<void>.microtask(() {
          if (!_closed && (_latestDecode != null || _prefetch.isNotEmpty || _closeId != null)) {
            _schedule(send, commands);
          }
        });
      }
    }
  }

  Future<void> _decode(Map<Object?, Object?> request, SendPort send) async {
    final id = request['id'] as int? ?? -1;
    final path = request['path'] as String? ?? '';
    ImageProject? project;
    ImageSnapshot? snapshot;
    try {
      final runtime = await _ensureRuntime();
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
      final Uint8List bytes = await file.readAsBytes();
      if (id != _highestDecodeId) return;
      project = await _openContent(runtime, bytes);
      snapshot = await project.snapshot();
      if (id != _highestDecodeId) return;
      final raster = await snapshot.render();
      if (id != _highestDecodeId) return;
      final diagnostics = await snapshot.diagnostics();
      final frame = _frameWire(
        snapshot: snapshot,
        raster: raster,
        diagnostics: diagnostics,
        fileSize: bytes.length,
        runtime: runtime,
      );
      send.send(<Object?, Object?>{'kind': 'frame', 'id': id, 'ok': true, 'result': frame});
    } catch (error, stackTrace) {
      if (id == _highestDecodeId) {
        _sendError(send, id, _wireException(error, stackTrace));
      }
    } finally {
      try {
        await snapshot?.close();
      } finally {
        await project?.close();
      }
    }
  }

  Future<void> _prefetchOne(String path, SendPort send) async {
    try {
      final runtime = await _ensureRuntime();
      final file = File(path);
      final length = await file.length();
      if (length > viewerMaxEncodedBytes) return;
      final bytes = await file.readAsBytes();
      final project = await _openContent(runtime, bytes);
      ImageSnapshot? snapshot;
      try {
        snapshot = await project.snapshot();
        final raster = await snapshot.render();
        final diagnostics = await snapshot.diagnostics();
        send.send(<Object?, Object?>{
          'kind': 'prefetched',
          'path': path,
          'ok': true,
          'result': _frameWire(
            snapshot: snapshot,
            raster: raster,
            diagnostics: diagnostics,
            fileSize: bytes.length,
            runtime: runtime,
          ),
        });
      } finally {
        try {
          await snapshot?.close();
        } finally {
          await project.close();
        }
      }
    } catch (error) {
      send.send(<Object?, Object?>{
        'kind': 'prefetched',
        'path': path,
        'ok': false,
        'error': _wireException(error, StackTrace.current).toMap(),
      });
    }
  }

  void _sendError(SendPort send, int id, ViewerException error) {
    send.send(<Object?, Object?>{'kind': 'frame', 'id': id, 'ok': false, 'error': error.toMap()});
  }

  Map<String, Object?> _frameWire({
    required ImageSnapshot snapshot,
    required Raster raster,
    required SnapshotDiagnostics diagnostics,
    required int fileSize,
    required QuirewiseImageRuntime runtime,
  }) {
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
    final view = ViewerSnapshotView(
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
    );
    return <String, Object?>{
      'snapshot': view.toMap(),
      'rgba': TransferableTypedData.fromList(<TypedData>[raster.rgba]),
      'fileSize': fileSize,
      'engine': ViewerEngineInfo(
        libraryPath: runtime.libraryPath,
        version: runtime.versionString,
        abi: runtime.abiVersion,
        sha256: runtime.librarySha256,
        capabilities: runtime.capabilities.toList(growable: false),
      ).toMap(),
    };
  }

  ViewerSourceFormat _sourceOf(ImageSource source) => switch (source) {
    ImageSource.rgba8 => ViewerSourceFormat.rgba,
    ImageSource.png => ViewerSourceFormat.png,
    ImageSource.jpeg => ViewerSourceFormat.jpeg,
    ImageSource.irText => ViewerSourceFormat.qwir,
    ImageSource.irBinary => ViewerSourceFormat.qwb,
  };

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
        bytes.length >= 4 && bytes[0] == 0x71 && bytes[1] == 0x77 && bytes[2] == 0x69 && bytes[3] == 0x72;
    return runtime.openIr(bytes, isText ? IrEncoding.text : IrEncoding.binary);
  }
}

ViewerException _wireException(Object error, StackTrace stackTrace) {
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
    detail: 'browser.unexpected',
    message: error.toString(),
    technical: '$error\n$stackTrace',
  );
}
