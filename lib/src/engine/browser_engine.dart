import 'dart:isolate';
import 'dart:typed_data';

import '../models.dart';
import '../viewer_exception.dart';

/// One decoded browsing frame. Browsing only keeps pixels and read-only
/// diagnostics; it never retains a native project or edit history.
class BrowserFrameData {
  const BrowserFrameData({
    required this.snapshot,
    required this.rgba,
    required this.fileSize,
    required this.engine,
  });

  final ViewerSnapshotView snapshot;
  final Uint8List rgba;
  final int fileSize;
  final ViewerEngineInfo engine;
}

typedef PrefetchListener =
    void Function(String path, BrowserFrameData? data, ViewerException? error);

/// Engine boundary for the browsing worker. [decodeLatest] supersedes an
/// earlier unfinished request: the old future completes with null and only the
/// newest request can produce a frame.
abstract interface class BrowserEngine {
  Future<BrowserFrameData?> decodeLatest(String path);

  /// Replaces the small set of neighbours the worker may decode while idle.
  void setPrefetchPaths(Iterable<String> paths);

  void setPrefetchListener(PrefetchListener? listener);

  Future<void> close();
}

BrowserFrameData? decodeBrowserFrameWire(Map<Object?, Object?>? wire) {
  if (wire == null) return null;
  final rawSnapshot = wire['snapshot'];
  final rawChunk = wire['rgba'];
  final rawEngine = wire['engine'];
  if (rawSnapshot is! Map || rawChunk is! TransferableTypedData || rawEngine is! Map) {
    throw const ViewerException(
      kind: ViewerFailureKind.protocol,
      code: 'internal',
      detail: 'browser.bad_frame',
      message: '浏览线程返回了无法识别的画面数据。',
    );
  }
  return BrowserFrameData(
    snapshot: ViewerSnapshotView.fromMap(rawSnapshot.cast<Object?, Object?>()),
    rgba: rawChunk.materialize().asUint8List(),
    fileSize: (wire['fileSize'] as num?)?.toInt() ?? 0,
    engine: ViewerEngineInfo.fromMap(rawEngine.cast<Object?, Object?>()),
  );
}
