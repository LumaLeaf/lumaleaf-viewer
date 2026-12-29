import 'dart:async';
import 'dart:isolate';

import '../viewer_exception.dart';
import 'browser_engine.dart';
import 'browser_worker.dart';
import 'real_engine.dart' show resolveNativeLibraryPath;

/// Main-isolate client for the shared browsing worker.
///
/// Only one decode future is live at a time. Calling [decodeLatest] again
/// immediately resolves the previous future with null (superseded) and records
/// the newer request id; replies for older ids are ignored.
class IsolateBrowserEngine implements BrowserEngine {
  IsolateBrowserEngine._(this._commands, this._receive, this._exit, this._isolate);

  final SendPort _commands;
  final ReceivePort _receive;
  final Completer<void> _exit;
  final Isolate _isolate;
  final Completer<void> _closed = Completer<void>();
  int _nextId = 1;
  Completer<BrowserFrameData?>? _pending;
  int? _pendingId;
  bool _regionPending = false;
  PrefetchListener? _prefetchListener;
  bool _closing = false;
  ViewerException? _fatal;
  bool get isClosed => _closing;

  static Future<IsolateBrowserEngine> start({String? libraryPath}) async {
    final path = libraryPath ?? resolveNativeLibraryPath();
    final handshake = ReceivePort();
    final receive = ReceivePort();
    final exit = Completer<void>();
    final ready = Completer<SendPort>();
    handshake.listen((message) {
      if (message is SendPort && !ready.isCompleted) ready.complete(message);
    });
    final isolate = await Isolate.spawn(
      browserWorkerMain,
      <Object?, Object?>{
        'handshake': handshake.sendPort,
        'sendPort': receive.sendPort,
        'libraryPath': path,
      },
      debugName: 'LumaLeaf Viewer · browse',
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
          detail: 'browser.start_timeout',
          message: '图片浏览线程未能启动。',
        );
      },
    );
    handshake.close();
    final client = IsolateBrowserEngine._(commands, receive, exit, isolate);
    receive.listen(client._onMessage);
    return client;
  }

  @override
  void setPrefetchListener(PrefetchListener? listener) {
    _prefetchListener = listener;
  }

  @override
  Future<BrowserFrameData?> decodeLatest(String path, {int? frame, BrowseRegion? region}) {
    final fatal = _fatal;
    if (_closing || fatal != null) {
      return Future<BrowserFrameData?>.error(
        fatal ??
            const ViewerException(
              kind: ViewerFailureKind.protocol,
              code: 'closed',
              detail: 'browser.closed',
              message: '图片浏览线程已经关闭。',
            ),
      );
    }
    final previous = _pending;
    if (previous != null && !previous.isCompleted) previous.complete(null);
    final id = _nextId++;
    final completer = Completer<BrowserFrameData?>();
    _regionPending = region != null;
    _pending = completer;
    _pendingId = id;
    _commands.send(<String, Object?>{
      'id': id,
      'command': 'decode',
      'frame': frame,
      'region': region,
      'path': path,
    });
    return completer.future;
  }

  @override
  void cancelRegion() {
    if (_closing || !_regionPending || _pending == null) return;
    _pending!.complete(null);
    _pending = null;
    _pendingId = null;
    _commands.send({'command':'cancelRegion'});
  }

  @override
  void releaseSource() {
    if (_closing) return;
    final pending = _pending;
    _pending = null;
    _pendingId = null;
    if (pending != null && !pending.isCompleted) pending.complete(null);
    _commands.send({'command': 'release'});
  }

  @override
  void setPrefetchPaths(Iterable<String> paths) {
    if (_closing || _fatal != null) return;
    _commands.send(<String, Object?>{
      'command': 'prefetchSet',
      'paths': paths.toList(growable: false),
    });
  }

  void _onMessage(Object? raw) {
    if (raw == null) {
      final error = const ViewerException(
        kind: ViewerFailureKind.engine,
        code: 'internal',
        detail: 'browser.worker_exited',
        message: '图片浏览线程意外退出。',
      );
      _fatal ??= error;
      _failPending(error);
      if (!_exit.isCompleted) _exit.complete();
      if (!_closed.isCompleted) _closed.complete();
      return;
    }
    if (raw is List) {
      final detail = raw.isNotEmpty ? '${raw.first}' : '未知错误';
      final error = ViewerException(
        kind: ViewerFailureKind.engine,
        code: 'internal',
        detail: 'browser.worker_error',
        message: '图片浏览线程发生错误。',
        technical: detail,
      );
      _fatal ??= error;
      _failPending(error);
      return;
    }
    if (raw is! Map) return;
    final map = raw.cast<Object?, Object?>();
    final kind = map['kind'];
    if (kind == 'frame') {
      final id = map['id'] as int?;
      if (id == null || id != _pendingId) return;
      final pending = _pending;
      if (pending == null || pending.isCompleted) return;
      _pending = null;
      _pendingId = null;
      if (map['ok'] == true) {
        try {
          pending.complete(
            decodeBrowserFrameWire((map['result'] as Map?)?.cast<Object?, Object?>()),
          );
        } catch (error) {
          pending.completeError(error);
        }
      } else {
        final rawError = map['error'];
        pending.completeError(
          rawError is Map
              ? ViewerException.fromMap(rawError.cast<Object?, Object?>())
              : const ViewerException(
                  kind: ViewerFailureKind.engine,
                  code: 'internal',
                  detail: 'browser.bad_error',
                  message: '图片浏览线程返回了未知错误。',
                ),
        );
      }
    } else if (kind == 'prefetched') {
      final listener = _prefetchListener;
      if (listener == null) return;
      final path = map['path'] as String? ?? '';
      if (map['ok'] == true) {
        try {
          listener(
            path,
            decodeBrowserFrameWire((map['result'] as Map?)?.cast<Object?, Object?>()),
            null,
          );
        } catch (error) {
          listener(
            path,
            null,
            error is ViewerException
                ? error
                : ViewerException(
                    kind: ViewerFailureKind.protocol,
                    code: 'internal',
                    detail: 'browser.prefetch_bad_frame',
                    technical: '$error',
                  ),
          );
        }
      } else {
        final rawError = map['error'];
        listener(
          path,
          null,
          rawError is Map
              ? ViewerException.fromMap(rawError.cast<Object?, Object?>())
              : null,
        );
      }
    } else if (kind == 'closed') {
      if (!_closed.isCompleted) _closed.complete();
    }
  }

  void _failPending(ViewerException error) {
    final pending = _pending;
    _pending = null;
    _pendingId = null;
    if (pending != null && !pending.isCompleted) pending.completeError(error);
  }

  @override
  Future<void> close() async {
    if (_closing) return;
    _closing = true;
    final pending = _pending;
    _pending = null;
    _pendingId = null;
    if (pending != null && !pending.isCompleted) pending.complete(null);
    _commands.send(<String, Object?>{'id': 0, 'command': 'close'});
    try {
      await _closed.future.timeout(const Duration(milliseconds: 1800));
      await _exit.future.timeout(const Duration(milliseconds: 1000));
    } catch (_) {
      _isolate.kill(priority: Isolate.beforeNextEvent);
    }
    _receive.close();
  }
}
