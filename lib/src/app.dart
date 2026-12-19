import 'package:flutter/material.dart';

import 'engine/viewer_engine.dart';
import 'persistence.dart';
import 'ui/viewer_screen.dart';
import 'ui/viewer_theme.dart';

class ViewerApp extends StatelessWidget {
  const ViewerApp({
    super.key,
    required this.backend,
    required this.store,
    this.initialPaths = const <String>[],
    this.initialDark = false,
    this.nativeWindow = false,
    this.enableDrop = true,
    this.pickFiles,
    this.pickSavePath,
    this.now,
  });

  final ViewerBackend backend;
  final ViewerStore store;
  final List<String> initialPaths;
  final bool initialDark;
  final bool nativeWindow;
  final bool enableDrop;
  final PickImageFiles? pickFiles;
  final PickSavePath? pickSavePath;
  final DateTime Function()? now;

  @override
  Widget build(BuildContext context) {
    final c = viewerColors(initialDark);
    return MaterialApp(
      title: 'LumaLeaf Viewer',
      debugShowCheckedModeBanner: false,
      theme: viewerTheme(initialDark, c),
      themeAnimationDuration: Duration.zero,
      home: ViewerScreen(
        backend: backend,
        store: store,
        initialPaths: initialPaths,
        initialDark: initialDark,
        nativeWindow: nativeWindow,
        enableDrop: enableDrop,
        pickFiles: pickFiles,
        pickSavePath: pickSavePath,
        now: now,
      ),
    );
  }
}
