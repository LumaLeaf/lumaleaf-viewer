import 'dart:isolate';
import 'dart:typed_data';

import '../models.dart';
import '../viewer_exception.dart';

/// Coordinates in the scaled, unrotated SDK output grid.
typedef BrowseRegion = ({
  int x,
  int y,
  int width,
  int height,
  int num,
  int den,
});

/// One decoded browsing frame. Browsing only keeps pixels and read-only
/// diagnostics; it never retains a native project or edit history.
class BrowserFrameData {
  const BrowserFrameData({
    required this.snapshot,
    this.rasterWidth,
    this.rasterHeight,
    required this.rgba,
    required this.fileSize,
    required this.engine,
  });

  final ViewerSnapshotView snapshot;
  final int? rasterWidth;
  final int? rasterHeight;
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
  Future<BrowserFrameData?> decodeLatest(
    String path, {
    int? frame,
    BrowseRegion? region,
  });

  /// Stop only a superseded detail request. Never cancel file navigation.
  void cancelRegion();

  /// Release the retained sequence or large image when leaving a file.
  void releaseSource();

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
  if (rawSnapshot is! Map ||
      rawChunk is! TransferableTypedData ||
      rawEngine is! Map) {
    throw const ViewerException(
      kind: ViewerFailureKind.protocol,
      code: 'internal',
      detail: 'browser.bad_frame',
      message: '浏览线程返回了无法识别的画面数据。',
    );
  }
  return BrowserFrameData(
    rasterWidth: wire['rasterWidth'] as int?,
    rasterHeight: wire['rasterHeight'] as int?,
    snapshot: ViewerSnapshotView.fromMap(rawSnapshot.cast<Object?, Object?>()),
    rgba: rawChunk.materialize().asUint8List(),
    fileSize: (wire['fileSize'] as num?)?.toInt() ?? 0,
    engine: ViewerEngineInfo.fromMap(rawEngine.cast<Object?, Object?>()),
  );
}
