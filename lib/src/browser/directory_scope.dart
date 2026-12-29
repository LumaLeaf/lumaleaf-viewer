import 'dart:ffi' as ffi;
import 'dart:io';

import 'package:ffi/ffi.dart';
import 'package:path/path.dart' as p;

import '../models.dart';

/// Natural, case-insensitive comparison for names or full paths. Digit runs
/// sort by numeric value, so `2.png` precedes `10.png`; ties are deterministic.
int naturalComparePaths(String a, String b) =>
    naturalCompareNames(fileNameOf(a), fileNameOf(b));

int naturalCompareNames(String a, String b) {
  final x = a.toLowerCase();
  final y = b.toLowerCase();
  var i = 0;
  var j = 0;
  while (i < x.length && j < y.length) {
    final xi = x.codeUnitAt(i);
    final yj = y.codeUnitAt(j);
    final xd = _digit(xi);
    final yd = _digit(yj);
    if (xd && yd) {
      final xLeadingStart = i;
      while (i < x.length && x.codeUnitAt(i) == 0x30) {
        i++;
      }
      final xDigitsStart = i;
      while (i < x.length && _digit(x.codeUnitAt(i))) {
        i++;
      }
      final yLeadingStart = j;
      while (j < y.length && y.codeUnitAt(j) == 0x30) {
        j++;
      }
      final yDigitsStart = j;
      while (j < y.length && _digit(y.codeUnitAt(j))) {
        j++;
      }
      final xLength = i - xDigitsStart;
      final yLength = j - yDigitsStart;
      if (xLength != yLength) return xLength.compareTo(yLength);
      for (var k = 0; k < xLength; k++) {
        final cmp = x.codeUnitAt(xDigitsStart + k).compareTo(
          y.codeUnitAt(yDigitsStart + k),
        );
        if (cmp != 0) return cmp;
      }
      final xZeros = xDigitsStart - xLeadingStart;
      final yZeros = yDigitsStart - yLeadingStart;
      if (xZeros != yZeros) return xZeros.compareTo(yZeros);
      continue;
    }
    if (xi != yj) return xi.compareTo(yj);
    i++;
    j++;
  }
  if (i != x.length) return 1;
  if (j != y.length) return -1;
  // Case-insensitive equal: use original code units for a stable total order.
  return a.compareTo(b);
}

bool _digit(int codeUnit) => codeUnit >= 0x30 && codeUnit <= 0x39;

bool isRasterCandidateExtension(String path) {
  final extension = p.extension(fileNameOf(path)).toLowerCase();
  return _rasterExtensions.contains(extension);
}

bool isProjectExtension(String path) {
  final extension = p.extension(fileNameOf(path)).toLowerCase();
  return extension == '.qwir' || extension == '.qwb';
}

const Set<String> _rasterExtensions = <String>{
  '.png', '.jpg', '.jpeg', '.apng', '.gif', '.webp', '.tif', '.tiff', '.bmp',
};
const Set<String> _projectExtensions = <String>{'.qwir', '.qwb'};

bool isSupportedOpenExtension(String path) {
  final extension = p.extension(fileNameOf(path)).toLowerCase();
  return _rasterExtensions.contains(extension) ||
      _projectExtensions.contains(extension);
}

/// Directory access decisions are deliberately conservative. Only local fixed
/// drives are enumerated. UNC/network locations, likely cloud-synced folders,
/// reparse points, offline files, and cloud-recall placeholders are skipped so
/// a single image open never starts a background transfer.
abstract interface class DirectoryAccessPolicy {
  Future<bool> allowDirectory(String directoryPath);

  Future<bool> allowPrefetchFile(String filePath);
}

class LocalOnlyDirectoryPolicy implements DirectoryAccessPolicy {
  const LocalOnlyDirectoryPolicy();

  static bool isLikelyCloudPath(String path) {
    final segments = path
        .replaceAll('/', '\\')
        .split('\\')
        .map((segment) => segment.trim().toLowerCase())
        .where((segment) => segment.isNotEmpty);
    const cloudMarkers = <String>[
      'onedrive',
      'dropbox',
      'google drive',
      'googledrive',
      'icloud drive',
      'iclouddrive',
      'box sync',
      'pcloud',
      'mega sync',
      'creative cloud files',
      'sharepoint',
    ];
    for (final segment in segments) {
      for (final marker in cloudMarkers) {
        if (segment == marker || segment.startsWith('$marker ')) return true;
      }
    }
    return false;
  }

  @override
  Future<bool> allowDirectory(String directoryPath) async =>
      _allowLocalPath(directoryPath);

  @override
  Future<bool> allowPrefetchFile(String filePath) async =>
      _allowLocalPath(filePath);

  bool _allowLocalPath(String path) {
    final normalized = path.replaceAll('/', '\\');
    final absolute = p.windows.isAbsolute(normalized)
        ? p.windows.normalize(normalized)
        : p.windows.normalize(p.windows.absolute(normalized));
    if (absolute.startsWith(r'\\')) return false;
    if (!RegExp(r'^[A-Za-z]:\\').hasMatch(absolute)) return false;
    if (isLikelyCloudPath(absolute)) return false;
    if (!Platform.isWindows) return false;
    try {
      final root = '${absolute.substring(0, 2)}\\';
      final driveType = _WindowsFileSystem.driveType(root);
      if (driveType != 3) return false; // DRIVE_FIXED only
      final attributes = _WindowsFileSystem.attributes(absolute);
      if (attributes == 0xFFFFFFFF) return false;
      const blocked = 0x400 | // reparse point
          0x1000 | // offline
          0x40000 | // recall on open
          0x400000; // recall on data access
      return (attributes & blocked) == 0;
    } catch (_) {
      return false;
    }
  }
}

class _WindowsFileSystem {
  static final ffi.DynamicLibrary _kernel32 = ffi.DynamicLibrary.open(
    'kernel32.dll',
  );
  static final _GetDriveTypeW _driveType = _kernel32.lookupFunction<
    ffi.Uint32 Function(ffi.Pointer<ffi.Uint16>),
    int Function(ffi.Pointer<ffi.Uint16>)
  >('GetDriveTypeW');
  static final _GetFileAttributesW _attributes = _kernel32.lookupFunction<
    ffi.Uint32 Function(ffi.Pointer<ffi.Uint16>),
    int Function(ffi.Pointer<ffi.Uint16>)
  >('GetFileAttributesW');

  static int driveType(String root) {
    final pointer = root.toNativeUtf16();
    try {
      return _driveType(pointer.cast<ffi.Uint16>());
    } finally {
      calloc.free(pointer);
    }
  }

  static int attributes(String path) {
    final pointer = path.toNativeUtf16();
    try {
      return _attributes(pointer.cast<ffi.Uint16>());
    } finally {
      calloc.free(pointer);
    }
  }
}

typedef _GetDriveTypeW = int Function(ffi.Pointer<ffi.Uint16>);
typedef _GetFileAttributesW = int Function(ffi.Pointer<ffi.Uint16>);

/// Source of the ordered paths in a browsing sequence.
abstract interface class NeighborSource {
  /// Whether a single explicitly opened file can be expanded to its siblings.
  bool canExpandSingle(String path);

  /// Returns naturally sorted raster candidates including [path], or null when
  /// the directory is outside the safe local scope, unreadable, or does not
  /// contain the explicitly opened path. Never throws.
  Future<List<String>?> listNeighbors(String path);

  /// Whether background prefetch is allowed for this specific file.
  Future<bool> canPrefetch(String path);
}

class LocalDirectoryNeighborSource implements NeighborSource {
  const LocalDirectoryNeighborSource({
    this.policy = const LocalOnlyDirectoryPolicy(),
  });

  final DirectoryAccessPolicy policy;

  @override
  bool canExpandSingle(String path) => isRasterCandidateExtension(path);

  @override
  Future<List<String>?> listNeighbors(String path) async {
    try {
      final absoluteFile = File(path).absolute;
      if (!isRasterCandidateExtension(absoluteFile.path)) return null;
      final directory = absoluteFile.parent;
      if (!await policy.allowDirectory(directory.path)) return null;
      final candidates = <String>[];
      await for (final entity in Directory(
        directory.path,
      ).list(followLinks: false)) {
        if (entity is! File) continue;
        if (isRasterCandidateExtension(entity.path)) {
          candidates.add(entity.absolute.path);
        }
      }
      final key = pathKey(absoluteFile.path);
      if (!candidates.any((candidate) => pathKey(candidate) == key)) {
        return null;
      }
      candidates.sort(naturalComparePaths);
      return List<String>.unmodifiable(candidates);
    } catch (_) {
      // Access denied, vanished directory and malformed paths affect only the
      // optional neighbour range, never the picture already on screen.
      return null;
    }
  }

  @override
  Future<bool> canPrefetch(String path) async {
    try {
      final file = File(path).absolute;
      if (!isRasterCandidateExtension(file.path)) return false;
      if (!await policy.allowDirectory(file.parent.path)) return false;
      return await policy.allowPrefetchFile(file.path);
    } catch (_) {
      return false;
    }
  }
}
