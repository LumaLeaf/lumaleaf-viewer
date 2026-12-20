import 'dart:async';

import 'package:flutter/material.dart';

import 'browser/directory_scope.dart';
import 'engine/browser_engine.dart';
import 'engine/thumbnail_provider.dart';
import 'engine/viewer_engine.dart';
import 'persistence.dart';
import 'ui/viewer_screen.dart';
import 'ui/viewer_theme.dart';

class ViewerApp extends StatefulWidget {
  const ViewerApp({
    super.key,
    required this.editBackend,
    required this.preferencesStore,
    required this.browserEngine,
    required this.neighborSource,
    this.initialPaths = const <String>[],
    this.nativeWindow = false,
    this.enableDrop = true,
    this.pickFiles,
    this.pickSavePath,
    this.now,
    this.thumbnailProviderFactory,
    this.prefetchEngineFactory,
  });

  final ViewerBackend editBackend;
  final ViewerPreferencesStore preferencesStore;
  final BrowserEngine browserEngine;
  final NeighborSource neighborSource;
  final List<String> initialPaths;
  final bool nativeWindow;
  final bool enableDrop;
  final PickImageFiles? pickFiles;
  final PickSavePath? pickSavePath;
  final DateTime Function()? now;
  final Future<ThumbnailProvider> Function()? thumbnailProviderFactory;
  final Future<BrowserEngine> Function()? prefetchEngineFactory;

  @override
  State<ViewerApp> createState() => _ViewerAppState();
}

class _ViewerAppState extends State<ViewerApp> {
  late ViewerPreferences _preferences;

  @override
  void initState() {
    super.initState();
    // Tiny synchronous preference read only; the initial image request starts
    // immediately and never waits for this state or for persistence writes.
    _preferences = widget.preferencesStore.loadSync();
  }

  void _onPreferencesChanged(ViewerPreferences next) {
    setState(() => _preferences = next);
    unawaited(widget.preferencesStore.save(next).catchError((_) {}));
  }

  String get _preferencesPath {
    final store = widget.preferencesStore;
    return store is FilePreferencesStore
        ? store.file.path
        : '内存偏好（测试/临时运行，不写入磁盘）';
  }

  @override
  Widget build(BuildContext context) {
    final c = viewerColors(_preferences.dark);
    return MaterialApp(
      title: 'LumaLeaf Viewer',
      debugShowCheckedModeBanner: false,
      theme: viewerTheme(_preferences.dark, c),
      themeAnimationDuration: Duration.zero,
      home: ViewerScreen(
        editBackend: widget.editBackend,
        preferences: _preferences,
        onPreferencesChanged: _onPreferencesChanged,
        browserEngine: widget.browserEngine,
        neighborSource: widget.neighborSource,
        preferencesPath: _preferencesPath,
        thumbnailProviderFactory: widget.thumbnailProviderFactory,
        prefetchEngineFactory: widget.prefetchEngineFactory,
        initialPaths: widget.initialPaths,
        nativeWindow: widget.nativeWindow,
        enableDrop: widget.enableDrop,
        pickFiles: widget.pickFiles,
        pickSavePath: widget.pickSavePath,
        now: widget.now,
      ),
    );
  }
}
