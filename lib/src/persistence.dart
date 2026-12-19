import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;

import 'models.dart';

class RecentImage {
  const RecentImage({
    required this.path,
    required this.title,
    required this.width,
    required this.height,
    required this.source,
    required this.updatedAt,
  });

  final String path;
  final String title;
  final int width;
  final int height;
  final ViewerSourceFormat source;
  final DateTime updatedAt;

  Map<String, Object?> toJson() => <String, Object?>{
    'path': path,
    'title': title,
    'width': width,
    'height': height,
    'source': source.name,
    'updatedAt': updatedAt.toIso8601String(),
  };

  factory RecentImage.fromJson(Map<Object?, Object?> json) => RecentImage(
    path: json['path'] as String? ?? '',
    title: json['title'] as String? ?? '',
    width: (json['width'] as num?)?.toInt() ?? 0,
    height: (json['height'] as num?)?.toInt() ?? 0,
    source: ViewerSourceFormat.parse(json['source'] as String?),
    updatedAt:
        DateTime.tryParse(json['updatedAt'] as String? ?? '') ??
        DateTime.fromMillisecondsSinceEpoch(0),
  );
}

class ViewerStoredState {
  const ViewerStoredState({
    this.dark = false,
    this.recents = const <RecentImage>[],
  });

  final bool dark;
  final List<RecentImage> recents;
}

abstract interface class ViewerStore {
  Future<ViewerStoredState> load();

  Future<void> save(ViewerStoredState state);
}

class MemoryViewerStore implements ViewerStore {
  MemoryViewerStore({ViewerStoredState initial = const ViewerStoredState()})
    : value = initial;

  ViewerStoredState value;

  @override
  Future<ViewerStoredState> load() async => value;

  @override
  Future<void> save(ViewerStoredState state) async {
    value = state;
  }
}

/// `%APPDATA%\LumaLeaf\Viewer\state.json` on Windows. Keeping the Viewer in
/// its own folder avoids sharing recents with LumaLeaf Reader.
class FileViewerStore implements ViewerStore {
  FileViewerStore(this.file);

  factory FileViewerStore.forCurrentProfile() {
    final env = Platform.environment;
    final base = Platform.isWindows
        ? (env['APPDATA'] ?? env['LOCALAPPDATA'] ?? Directory.current.path)
        : (env['HOME'] ?? Directory.current.path);
    return FileViewerStore(
      File(
        p.joinAll(<String>[
          base,
          if (Platform.isWindows) 'LumaLeaf',
          if (Platform.isWindows) 'Viewer',
          'state.json',
        ]),
      ),
    );
  }

  final File file;
  Future<void> _pending = Future<void>.value();
  int _revision = 0;

  @override
  Future<ViewerStoredState> load() async {
    try {
      if (!await file.exists()) return const ViewerStoredState();
      final decoded = jsonDecode(await file.readAsString());
      if (decoded is! Map) return const ViewerStoredState();
      final rawRecents = decoded['recents'];
      final recents = <RecentImage>[
        if (rawRecents is List)
          for (final raw in rawRecents)
            if (raw is Map)
              RecentImage.fromJson(raw.cast<Object?, Object?>()),
      ].where((entry) => entry.path.trim().isNotEmpty).toList(growable: false);
      return ViewerStoredState(
        dark: decoded['dark'] == true,
        recents: recents,
      );
    } on FileSystemException {
      return const ViewerStoredState();
    } on FormatException {
      return const ViewerStoredState();
    }
  }

  @override
  Future<void> save(ViewerStoredState state) {
    final revision = ++_revision;
    final snapshot = jsonEncode(<String, Object?>{
      'version': 1,
      'dark': state.dark,
      'recents': [for (final entry in state.recents) entry.toJson()],
    });
    _pending = _pending.then((_) async {
      if (revision != _revision) return;
      try {
        await file.parent.create(recursive: true);
        final temp = File('${file.path}.$pid.tmp');
        await temp.writeAsString(snapshot, flush: true);
        await temp.rename(file.path);
      } on FileSystemException {
        // A read-only profile must still allow local viewing and exporting.
      }
    });
    return _pending;
  }
}
