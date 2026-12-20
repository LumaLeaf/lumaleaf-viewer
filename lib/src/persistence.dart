import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;

enum BottomBarMode { pinned, auto }

enum TransparentBackdrop { checker, white, black }

class ViewerPreferences {
  const ViewerPreferences({
    this.dark = false,
    this.bottomBarMode = BottomBarMode.pinned,
    this.backdrop = TransparentBackdrop.checker,
  });

  final bool dark;
  final BottomBarMode bottomBarMode;
  final TransparentBackdrop backdrop;

  ViewerPreferences copyWith({
    bool? dark,
    BottomBarMode? bottomBarMode,
    TransparentBackdrop? backdrop,
  }) => ViewerPreferences(
    dark: dark ?? this.dark,
    bottomBarMode: bottomBarMode ?? this.bottomBarMode,
    backdrop: backdrop ?? this.backdrop,
  );

  Map<String, Object?> toJson() => <String, Object?>{
    'version': 1,
    'dark': dark,
    'bottomBar': bottomBarMode.name,
    'backdrop': backdrop.name,
  };

  static T _choice<T extends Enum>(Object? value, List<T> options, T fallback) {
    for (final option in options) {
      if (option.name == value) return option;
    }
    return fallback;
  }

  factory ViewerPreferences.fromJson(Map<Object?, Object?> json) =>
      ViewerPreferences(
        dark: json['dark'] == true,
        bottomBarMode: _choice(
          json['bottomBar'],
          BottomBarMode.values,
          BottomBarMode.pinned,
        ),
        backdrop: _choice(
          json['backdrop'],
          TransparentBackdrop.values,
          TransparentBackdrop.checker,
        ),
      );
}

abstract interface class ViewerPreferencesStore {
  ViewerPreferences loadSync();

  Future<void> save(ViewerPreferences preferences);
}

class MemoryPreferencesStore implements ViewerPreferencesStore {
  MemoryPreferencesStore({ViewerPreferences initial = const ViewerPreferences()})
    : value = initial;

  ViewerPreferences value;

  @override
  ViewerPreferences loadSync() => value;

  @override
  Future<void> save(ViewerPreferences preferences) async {
    value = preferences;
  }
}

/// Preferences live in `%APPDATA%\LumaLeaf\Viewer\preferences.json`.
///
/// Viewer 0.1 stored appearance and recent paths together in `state.json`.
/// The redesign reads only the old `dark` value as a first-run fallback and
/// deliberately never writes, truncates or deletes that legacy file. Old
/// recent paths therefore remain untouched on the user's disk but are never
/// read into the new browsing model.
class FilePreferencesStore implements ViewerPreferencesStore {
  FilePreferencesStore(this.file, {File? legacyFile})
    : legacyFile = legacyFile ?? File(p.join(file.parent.path, 'state.json'));

  factory FilePreferencesStore.forCurrentProfile() {
    final env = Platform.environment;
    final base = Platform.isWindows
        ? (env['APPDATA'] ?? env['LOCALAPPDATA'] ?? Directory.current.path)
        : (env['HOME'] ?? Directory.current.path);
    final directory = p.joinAll(<String>[
      base,
      if (Platform.isWindows) 'LumaLeaf',
      if (Platform.isWindows) 'Viewer',
    ]);
    return FilePreferencesStore(File(p.join(directory, 'preferences.json')));
  }

  final File file;
  final File legacyFile;
  Future<void> _pending = Future<void>.value();
  int _revision = 0;

  bool get hasLegacyFile => legacyFile.existsSync();

  @override
  ViewerPreferences loadSync() {
    try {
      if (file.existsSync()) {
        final decoded = jsonDecode(file.readAsStringSync());
        if (decoded is Map) {
          return ViewerPreferences.fromJson(decoded.cast<Object?, Object?>());
        }
      }
    } catch (_) {
      // A corrupt or unreadable preferences file falls through to defaults.
    }
    try {
      // Compatibility only: preserve the old file byte-for-byte; read its
      // theme if the new preferences file does not exist yet.
      if (!file.existsSync() && legacyFile.existsSync()) {
        final decoded = jsonDecode(legacyFile.readAsStringSync());
        if (decoded is Map && decoded['dark'] == true) {
          return const ViewerPreferences(dark: true);
        }
      }
    } catch (_) {
      // Legacy recent history is not required to start the viewer.
    }
    return const ViewerPreferences();
  }

  @override
  Future<void> save(ViewerPreferences preferences) {
    final revision = ++_revision;
    final snapshot = jsonEncode(preferences.toJson());
    _pending = _pending.then((_) async {
      if (revision != _revision) return;
      try {
        await file.parent.create(recursive: true);
        final temp = File('${file.path}.$pid.tmp');
        await temp.writeAsString(snapshot, flush: true);
        await temp.rename(file.path);
      } on FileSystemException {
        // A read-only profile must still allow local viewing.
      }
    });
    return _pending;
  }
}
