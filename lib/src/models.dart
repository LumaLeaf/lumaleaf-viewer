import 'dart:typed_data';

enum PngMetadata { pixels, compatible, privateCopy }

/// Output formats exposed by Quirewise Image SDK ABI 1.
enum ViewerExportFormat {
  png(label: 'PNG', extension: 'png'),
  jpeg(label: 'JPG', extension: 'jpg'),
  qwir(label: 'QWIR', extension: 'qwir'),
  qwb(label: 'QWB', extension: 'qwb');

  const ViewerExportFormat({required this.label, required this.extension});

  final String label;
  final String extension;

  String get description => switch (this) {
    png => '无损保存当前画布，保留透明度。',
    jpeg => '有损压缩，仅在不含透明像素时可用。',
    qwir => '自包含的文本工程，保留实例与资源共享关系。',
    qwb => '自包含的二进制工程，保留实例与资源共享关系。',
  };

  bool get requiresOpaque => this == jpeg;
}

enum ViewerSourceFormat {
  png('PNG'),
  jpeg('JPEG'),
  apng('APNG'),
  gif('GIF'),
  webp('WebP'),
  tiff('TIFF'),
  bmp('BMP'),
  qwir('QWIR 工程'),
  qwb('QWB 工程'),
  rgba('RGBA 缓冲'),
  unknown('未知来源');

  const ViewerSourceFormat(this.label);

  final String label;

  static ViewerSourceFormat parse(String? name) => switch (name) {
    'png' => png,
    'jpeg' || 'jpg' => jpeg,
    'apng' => apng,
    'gif' => gif,
    'webp' => webp,
    'tiff' || 'bigtiff' => tiff,
    'bmp' => bmp,
    'irText' || 'qwir' => qwir,
    'irBinary' || 'qwb' => qwb,
    'rgba8' || 'rgba' => rgba,
    _ => unknown,
  };

  String get badge => switch (this) {
    png => 'PNG',
    jpeg => 'JPG',
    apng || gif || webp || tiff || bmp => label,
    qwir => 'QIR',
    qwb => 'QWB',
    rgba => 'RGBA',
    unknown => 'IMG',
  };
}

class ViewerEngineInfo {
  const ViewerEngineInfo({
    required this.libraryPath,
    required this.version,
    required this.abi,
    required this.sha256,
    required this.capabilities,
    this.browseStats,
  });

  final String libraryPath;
  final String version;
  final int abi;
  final String sha256;
  final List<String> capabilities;
  final Map<String, int>? browseStats;

  Map<String, Object?> toMap() => <String, Object?>{
    'libraryPath': libraryPath,
    'version': version,
    'abi': abi,
    'sha256': sha256,
    'capabilities': capabilities,
    'browseStats': browseStats,
  };

  factory ViewerEngineInfo.fromMap(Map<Object?, Object?> map) =>
      ViewerEngineInfo(
        libraryPath: map['libraryPath'] as String? ?? '',
        version: map['version'] as String? ?? '',
        abi: (map['abi'] as num?)?.toInt() ?? 0,
        sha256: map['sha256'] as String? ?? '',
        browseStats: (map['browseStats'] as Map?)?.cast<String, int>(),
        capabilities: (map['capabilities'] as List?)
                ?.whereType<String>()
                .toList(growable: false) ??
            const <String>[],
      );
}

class ViewerDiagnostics {
  const ViewerDiagnostics({
    required this.source,
    required this.lossySource,
    required this.metadataDiscarded,
    required this.exifOrientationPresent,
    required this.exifOrientation,
    required this.opaque,
    this.readOnly = false,
    this.frameIndex = 0,
    this.frameCount = 1,
    this.delayMs,
    this.iterations = 1,
    this.alphaLost = false,
    this.bitDepthReduced = false,
  });

  final ViewerSourceFormat source;
  final bool lossySource;
  final bool metadataDiscarded;
  final bool exifOrientationPresent;
  final int exifOrientation;
  final bool opaque;
  final bool readOnly;
  final int frameIndex;
  final int frameCount;
  final int? delayMs;
  final int? iterations;
  final bool alphaLost;
  final bool bitDepthReduced;

  bool get animated => delayMs != null;

  Map<String, Object?> toMap() => <String, Object?>{
    'source': source.name,
    'lossySource': lossySource,
    'metadataDiscarded': metadataDiscarded,
    'exifOrientationPresent': exifOrientationPresent,
    'exifOrientation': exifOrientation,
    'opaque': opaque,
    'readOnly': readOnly,
    'frameIndex': frameIndex,
    'frameCount': frameCount,
    'delayMs': delayMs,
    'iterations': iterations,
    'alphaLost': alphaLost,
    'bitDepthReduced': bitDepthReduced,
  };

  factory ViewerDiagnostics.fromMap(Map<Object?, Object?> map) =>
      ViewerDiagnostics(
        source: ViewerSourceFormat.parse(map['source'] as String?),
        lossySource: map['lossySource'] == true,
        metadataDiscarded: map['metadataDiscarded'] == true,
        exifOrientationPresent: map['exifOrientationPresent'] == true,
        exifOrientation: (map['exifOrientation'] as num?)?.toInt() ?? 0,
        opaque: map['opaque'] == true,
        readOnly: map['readOnly'] == true,
        frameIndex: map['frameIndex'] as int? ?? 0,
        frameCount: map['frameCount'] as int? ?? 1,
        delayMs: map['delayMs'] as int?,
        iterations: map.containsKey('iterations') ? map['iterations'] as int? : 1,
        alphaLost: map['alphaLost'] == true,
        bitDepthReduced: map['bitDepthReduced'] == true,
      );
}

class ViewerInstanceInfo {
  const ViewerInstanceInfo({
    required this.id,
    required this.resource,
    required this.x,
    required this.y,
    required this.order,
  });

  final String id;
  final String resource;
  final int x;
  final int y;
  final int order;

  Map<String, Object?> toMap() => <String, Object?>{
    'id': id,
    'resource': resource,
    'x': x,
    'y': y,
    'order': order,
  };

  factory ViewerInstanceInfo.fromMap(Map<Object?, Object?> map) =>
      ViewerInstanceInfo(
        id: map['id'] as String? ?? '',
        resource: map['resource'] as String? ?? '',
        x: (map['x'] as num?)?.toInt() ?? 0,
        y: (map['y'] as num?)?.toInt() ?? 0,
        order: (map['order'] as num?)?.toInt() ?? 0,
      );
}

class ViewerSnapshotView {
  const ViewerSnapshotView({
    required this.width,
    required this.height,
    required this.instances,
    required this.diagnostics,
  });

  final int width;
  final int height;
  final List<ViewerInstanceInfo> instances;
  final ViewerDiagnostics diagnostics;

  ViewerInstanceInfo? instanceById(String? id) {
    for (final instance in instances) {
      if (instance.id == id) return instance;
    }
    return null;
  }

  Map<String, Object?> toMap() => <String, Object?>{
    'width': width,
    'height': height,
    'instances': [for (final instance in instances) instance.toMap()],
    'diagnostics': diagnostics.toMap(),
  };

  factory ViewerSnapshotView.fromMap(Map<Object?, Object?> map) {
    final rawInstances = map['instances'] as List? ?? const <Object?>[];
    final rawDiagnostics = map['diagnostics'];
    return ViewerSnapshotView(
      width: (map['width'] as num?)?.toInt() ?? 0,
      height: (map['height'] as num?)?.toInt() ?? 0,
      instances: [
        for (final raw in rawInstances)
          if (raw is Map) ViewerInstanceInfo.fromMap(raw),
      ],
      diagnostics: rawDiagnostics is Map
          ? ViewerDiagnostics.fromMap(rawDiagnostics)
          : const ViewerDiagnostics(
              source: ViewerSourceFormat.unknown,
              lossySource: false,
              metadataDiscarded: false,
              exifOrientationPresent: false,
              exifOrientation: 0,
              opaque: false,
            ),
    );
  }
}

class ViewerFrame {
  const ViewerFrame({required this.snapshot, required this.rgba, this.rasterWidth, this.rasterHeight});
  final int? rasterWidth;
  final int? rasterHeight;

  final ViewerSnapshotView snapshot;
  final Uint8List rgba;
}

class ViewerOpened {
  const ViewerOpened({
    required this.path,
    required this.fileSize,
    required this.frame,
    required this.engine,
  });

  final String path;
  final int fileSize;
  final ViewerFrame frame;
  final ViewerEngineInfo engine;
}

/// Formats offered by the open dialog. Detection is always by file content.
const List<String> viewerOpenExtensions = <String>[
  'png',
  'jpg',
  'jpeg',
  'apng',
  'gif',
  'webp',
  'tif',
  'tiff',
  'bmp',
  'qwir',
  'qwb',
];

const int viewerMaxEncodedBytes = 134217728;
const int viewerMaxDimension = 8192;
const int viewerMaxPixels = 16777216;

String fileNameOf(String path) {
  final normalized = path.replaceAll('\\', '/');
  final trimmed = normalized.endsWith('/')
      ? normalized.substring(0, normalized.length - 1)
      : normalized;
  final index = trimmed.lastIndexOf('/');
  return index < 0 ? trimmed : trimmed.substring(index + 1);
}

String fileStemOf(String path) {
  final name = fileNameOf(path);
  final dot = name.lastIndexOf('.');
  return dot <= 0 ? name : name.substring(0, dot);
}

String pathKey(String path) {
  final normalized = path.replaceAll('\\', '/');
  return normalized.toLowerCase();
}

bool isSameFilePath(String a, String b) {
  if (a.isEmpty || b.isEmpty) return false;
  return pathKey(a) == pathKey(b);
}

String formatBytes(int bytes) {
  if (bytes < 1024) return '$bytes B';
  if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
  if (bytes < 1024 * 1024 * 1024) {
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }
  return '${(bytes / (1024 * 1024 * 1024)).toStringAsFixed(2)} GB';
}

String humanAge(DateTime time, {DateTime? now}) {
  final delta = (now ?? DateTime.now()).difference(time);
  if (delta.isNegative || delta.inMinutes < 1) return '刚刚';
  if (delta.inMinutes < 60) return '${delta.inMinutes} 分钟前';
  if (delta.inHours < 24) return '${delta.inHours} 小时前';
  if (delta.inDays == 1) return '昨天';
  if (delta.inDays < 30) return '${delta.inDays} 天前';
  if (delta.inDays < 365) return '${(delta.inDays / 30).floor()} 个月前';
  return '${(delta.inDays / 365).floor()} 年前';
}

String formatZoomPercent(double zoom) {
  final percent = zoom * 100;
  if ((percent - percent.round()).abs() < 0.05) return '${percent.round()}%';
  return '${percent.toStringAsFixed(1)}%';
}

/// Matches the SDK's round-half-up scaled extent rule for rational ratios.
int scaledExtent(int value, int numerator, int denominator) {
  if (value <= 0 || numerator <= 0 || denominator <= 0) return 0;
  final scaled = (value * numerator + denominator ~/ 2) ~/ denominator;
  return scaled < 1 ? 1 : scaled;
}

String suggestedExportName(String originalPath, ViewerExportFormat format) {
  final base = fileStemOf(originalPath);
  return '$base-viewer.${format.extension}';
}

String withExtension(String path, String extension) {
  final name = fileNameOf(path);
  final lower = name.toLowerCase();
  if (extension == 'jpg' &&
      (lower.endsWith('.jpg') || lower.endsWith('.jpeg'))) {
    return path;
  }
  if (lower.endsWith('.$extension')) return path;
  return '$path.$extension';
}
