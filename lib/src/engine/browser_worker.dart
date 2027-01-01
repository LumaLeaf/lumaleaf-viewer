import 'dart:async';
import 'dart:ffi';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:quirewise_image/quirewise_image.dart';

import '../models.dart';
import '../viewer_exception.dart';
import 'browse_source.dart';
import 'browser_engine.dart';

/// The worker reuses one runtime and at most one active sequence source.
/// The message pump deliberately keeps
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
  BrowseSource? _active;
  ImageExecutor? _executor;
  ImageJob? _job;
  // The serialized read owns the raster until _wire copies it into the
  // isolate message. Never send a view of native memory across isolates.
  int _raster = 0;
  String? _prefetching;

  Future<ImageViewResult> _submit(
    ImageView view,
    ImageViewRequest request,
  ) async {
    final job = _executor!.submit(
      view,
      request,
      prefetch: _prefetching != null,
    );
    _job = job;
    try {
      while (!job.poll().isTerminal) {
        await Future<void>.delayed(const Duration(milliseconds: 2));
      }
      final r = job.resultOwnedAddress();
      _raster = r.rasterAddress;
      if (r.size != r.width * r.height * 4 || r.dataAddress == 0) {
        throw StateError('Invalid native raster');
      }
      return ImageViewResult(
        raster: (
          width: r.width,
          height: r.height,
          rgba: Pointer<Uint8>.fromAddress(r.dataAddress).asTypedList(r.size),
        ),
        frame: r.frame,
        flags: r.flags,
        generation: r.generation,
        decodedBytes: r.decodedBytes,
        workingBytes: r.workingBytes,
        outputBytes: r.outputBytes,
        cacheBytes: r.cacheBytes,
      );
    } finally {
      _job = null;
      await job.close();
    }
  }

  bool _releaseRequested = false;

  Future<void> _releaseSource() async {
    final active = _active;
    _active = null;
    await active?.close();
  }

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
      await runtime.setMemoryBudget(256 * 1024 * 1024);
      await runtime.setBudget(
        const ImageBudget(
          maxSourceBytes: viewerMaxEncodedBytes,
          maxDecodedBytes: viewerMaxPixels * 4,
          maxWorkingBytes: viewerMaxPixels * 4,
          maxOutputBytes: viewerMaxPixels * 4,
        ),
      );
      _executor = runtime.createExecutor(queueDepth: 1, prefetch: true);
      return runtime;
    } catch (error) {
      await _runtime?.close();
      _runtime = null;
      _runtimeError = error;
      rethrow;
    }
  }

  Future<void> run(ReceivePort commands, SendPort send) async {
    commands.listen((raw) {
      if (raw is! Map) return;
      final command = raw['command'];
      if (command == 'cancelRegion') {
        _job?.cancel();
        _latestDecode = null;
        return;
      }
      if (command == 'decode' || command == 'release' || command == 'close') {
        _job?.cancel();
      }
      if (command == 'decode') {
        final id = raw['id'] as int? ?? -1;
        if (id > _highestDecodeId) _highestDecodeId = id;
        _latestDecode = raw;
      } else if (command == 'release') {
        _latestDecode = null;
        _releaseRequested = true;
      } else if (command == 'prefetchSet') {
        _prefetch
          ..clear()
          ..addAll(
            (raw['paths'] as List?)?.whereType<String>().toList() ??
                const <String>[],
          );
        if (_prefetching != null && !_prefetch.contains(_prefetching)) {
          _job?.cancel();
        }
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
        if (_releaseRequested || _closeId != null) {
          _releaseRequested = false;
          await _releaseSource();
        }
        if (_closeId != null) {
          final id = _closeId!;
          _closed = true;
          try {
            await _executor?.close();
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
          // neighbour decode starts. New requests also cancel the active job.
          await _yieldToMessages();
          if (_latestDecode != null || _closeId != null || _prefetch.isEmpty) {
            continue;
          }
          final path = _prefetch.first;
          _prefetch.remove(path);
          _prefetching = path;
          try {
            await _prefetchOne(path, send);
          } finally {
            _prefetching = null;
          }
          continue;
        }
        break;
      }
    } catch (error, stackTrace) {
      final id = _latestDecode?['id'];
      if (id is int) {
        _latestDecode = null;
        _sendError(send, id, _wireException(error, stackTrace));
      }
    } finally {
      _draining = false;
      if (!_closed &&
          (_latestDecode != null ||
              _prefetch.isNotEmpty ||
              _releaseRequested ||
              _closeId != null)) {
        // A message may have arrived after the last check in the microtask
        // before _draining was cleared; scheduling again avoids lost work.
        Future<void>.microtask(() {
          if (!_closed &&
              (_latestDecode != null ||
                  _prefetch.isNotEmpty ||
                  _releaseRequested ||
                  _closeId != null)) {
            _schedule(send, commands);
          }
        });
      }
    }
  }

  Future<void> _decode(Map<Object?, Object?> request, SendPort send) async {
    final id = request['id'] as int? ?? -1;
    final path = request['path'] as String? ?? '';
    try {
      final frame = await _read(
        path,
        index: request['frame'] as int?,
        region: request['region'] as BrowseRegion?,
        id: id,
      );
      if (frame == null || id != _highestDecodeId) return;
      send.send({'kind': 'frame', 'id': id, 'ok': true, 'result': frame});
    } catch (error, stackTrace) {
      if (id == _highestDecodeId) {
        _sendError(send, id, _wireException(error, stackTrace));
      }
    }
  }

  Future<Map<String, Object?>?> _read(
    String path, {
    int? index,
    BrowseRegion? region,
    int? id,
  }) async {
    final release = OwnedRasterReleaser.of(libraryPath);
    try {
      return await _readFrame(path, index, region, id);
    } finally {
      release.releaseAddress(_raster);
      _raster = 0;
    }
  }

  Future<Map<String, Object?>?> _readFrame(
    String path,
    int? index,
    BrowseRegion? region,
    int? id,
  ) async {
    final runtime = await _ensureRuntime();
    final active = _active;
    if (index != null && active != null && active.path == path) {
      return _wire(
        await active.render(index, region: region, submit: _submit),
        active.info.totalBytes,
        runtime,
        active.stats,
      );
    }
    if (id != null) await _releaseSource();
    final file = File(path);
    if (await file.length() > viewerMaxEncodedBytes) {
      throw const ViewerException(
        kind: ViewerFailureKind.engine,
        code: 'tooLarge',
        detail: 'input.too_large',
      );
    }
    final encoding = await projectEncoding(file);
    if (id == null && _latestDecode != null) return null;
    if (_closeId != null || (id != null && id != _highestDecodeId)) return null;
    if (encoding != null) {
      final bytes = await file.readAsBytes();
      if (_closeId != null || (id != null && id != _highestDecodeId)) {
        return null;
      }
      final project = await runtime.openIr(bytes, encoding);
      ImageSnapshot? snapshot;
      try {
        snapshot = await project.snapshot();
        final raster = await snapshot.render();
        final diagnostics = await snapshot.diagnostics();
        return _wire(
          ViewerFrame(
            snapshot: _projectSnapshot(snapshot, raster, diagnostics),
            rgba: raster.rgba,
          ),
          bytes.length,
          runtime,
        );
      } finally {
        try {
          await snapshot?.close();
        } finally {
          await project.close();
        }
      }
    }
    final source = await BrowseSource.open(runtime, path);
    try {
      if (id == null &&
          needsOverview(source.info.storedWidth, source.info.storedHeight)) {
        return null;
      }
      final frame = await source.render(
        index ?? 0,
        region: region,
        submit: _submit,
      );
      if (id != null &&
          id == _highestDecodeId &&
          (frame.snapshot.diagnostics.frameCount > 1 ||
              frame.rasterWidth != frame.snapshot.width ||
              frame.rasterHeight != frame.snapshot.height)) {
        _active = source;
      }
      return _wire(frame, source.info.totalBytes, runtime, source.stats);
    } finally {
      if (!identical(_active, source)) await source.close();
    }
  }

  Future<void> _prefetchOne(String path, SendPort send) async {
    try {
      final result = await _read(path);
      if (result != null) {
        send.send({
          'kind': 'prefetched',
          'path': path,
          'ok': true,
          'result': result,
        });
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
    send.send(<Object?, Object?>{
      'kind': 'frame',
      'id': id,
      'ok': false,
      'error': error.toMap(),
    });
  }

  ViewerSnapshotView _projectSnapshot(
    ImageSnapshot snapshot,
    Raster raster,
    SnapshotDiagnostics diagnostics,
  ) {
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
    return ViewerSnapshotView(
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
  }

  Map<String, Object?> _wire(
    ViewerFrame frame,
    int fileSize,
    QuirewiseImageRuntime runtime, [
    Map<String, int>? stats,
  ]) {
    final usage = runtime.memoryUsage();
    return <String, Object?>{
      'snapshot': frame.snapshot.toMap(),
      'rasterWidth': frame.rasterWidth,
      'rasterHeight': frame.rasterHeight,
      'rgba': TransferableTypedData.fromList(<TypedData>[frame.rgba]),
      'fileSize': fileSize,
      'engine': ViewerEngineInfo(
        browseStats: stats == null
            ? null
            : {...stats, 'peak': usage.totalPeak, 'budget': usage.budgetBytes},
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
