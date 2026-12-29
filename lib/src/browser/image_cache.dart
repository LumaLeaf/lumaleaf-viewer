import 'dart:collection';
import 'dart:typed_data';
import 'dart:ui' as ui;

import '../models.dart';

/// Creates a GPU-decoded image from little-endian straight-alpha RGBA bytes.
/// The Flutter engine performs this asynchronously, so widget tests that use
/// real codecs should drive it inside `tester.runAsync`.
Future<ui.Image> decodeRgbaToImage(int width, int height, Uint8List rgba) async {
  final buffer = await ui.ImmutableBuffer.fromUint8List(rgba);
  final descriptor = ui.ImageDescriptor.raw(
    buffer,
    width: width,
    height: height,
    pixelFormat: ui.PixelFormat.rgba8888,
    rowBytes: width * 4,
  );
  try {
    final codec = await descriptor.instantiateCodec();
    try {
      final frame = await codec.getNextFrame();
      return frame.image;
    } finally {
      codec.dispose();
    }
  } finally {
    descriptor.dispose();
    buffer.dispose();
  }
}

class BrowserImageRecord {
  const BrowserImageRecord({
    required this.path,
    required this.image,
    required this.snapshot,
    required this.fileSize,
    required this.engine,
  });

  final String path;
  final ui.Image image;
  final ViewerSnapshotView snapshot;
  final int fileSize;
  final ViewerEngineInfo engine;

  int get width => snapshot.width;
  int get height => snapshot.height;
  bool get opaque => snapshot.diagnostics.opaque;
  bool get isPreview => image.width != width || image.height != height;
  int get estimatedBytes => image.width * image.height * 4;
}

/// Main-isolate LRU for decoded browsing images only. The active image is
/// owned by BrowserSession and is never evicted here; records that leave the
/// active slot may be parked in this cache within the explicit byte budget.
class DecodedImageCache {
  DecodedImageCache({
    this.byteBudget = 96 * 1024 * 1024,
    this.maxEntries = 12,
  }) : assert(byteBudget > 0),
       assert(maxEntries > 0);

  final int byteBudget;
  final int maxEntries;
  final LinkedHashMap<String, BrowserImageRecord> _entries =
      LinkedHashMap<String, BrowserImageRecord>();
  int _clock = 0;

  int get count => _entries.length;
  int get bytes => _entries.values.fold<int>(
    0,
    (total, record) => total + record.estimatedBytes,
  );

  bool containsKey(String key) => _entries.containsKey(key);

  BrowserImageRecord? peek(String key) => _entries[key];

  BrowserImageRecord? take(String key) {
    final record = _entries.remove(key);
    if (record != null) _clock++;
    return record;
  }

  bool put(String key, BrowserImageRecord record) {
    final existing = _entries.remove(key);
    if (existing != null) existing.image.dispose();
    if (record.estimatedBytes > byteBudget) {
      record.image.dispose();
      return false;
    }
    _entries[key] = record;
    _clock++;
    while (_entries.length > maxEntries || bytes > byteBudget) {
      final oldest = _entries.keys.first;
      final evicted = _entries.remove(oldest);
      evicted?.image.dispose();
    }
    return _entries[key] == record;
  }

  void remove(String key) {
    _entries.remove(key)?.image.dispose();
  }

  void clear() {
    for (final record in _entries.values) {
      record.image.dispose();
    }
    _entries.clear();
  }

  // Keeps the analyzer from treating _clock as unused while giving eviction a
  // readable insertion order in debug tooling.
  int get lastMutation => _clock;
}
