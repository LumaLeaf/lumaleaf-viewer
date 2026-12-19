import 'dart:io';

import 'package:flutter/material.dart';
import 'package:window_manager/window_manager.dart';

import 'src/app.dart';
import 'src/engine/real_engine.dart';
import 'src/persistence.dart';

Future<void> main(List<String> args) async {
  WidgetsFlutterBinding.ensureInitialized();
  final nativeWindow = Platform.isWindows;
  if (nativeWindow) {
    await windowManager.ensureInitialized();
    const options = WindowOptions(
      size: Size(1280, 820),
      minimumSize: Size(900, 600),
      center: true,
      title: 'LumaLeaf Viewer',
      titleBarStyle: TitleBarStyle.hidden,
    );
    await windowManager.waitUntilReadyToShow(options, () async {
      try {
        await windowManager.show();
        await windowManager.focus();
      } catch (_) {
        // Running under a headless harness: the Flutter view can still build.
      }
    });
  }

  final paths = <String>[
    for (final arg in args)
      if (arg.trim().isNotEmpty && !arg.startsWith('--')) arg,
  ];
  final backend = IsolateViewerBackend();
  final store = FileViewerStore.forCurrentProfile();
  runApp(
    ViewerApp(
      backend: backend,
      store: store,
      initialPaths: paths,
      nativeWindow: nativeWindow,
    ),
  );
}
