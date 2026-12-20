import 'dart:io';

import 'package:flutter/material.dart';
import 'package:window_manager/window_manager.dart';

import 'src/app.dart';
import 'src/browser/directory_scope.dart';
import 'src/engine/browser_service.dart';
import 'src/engine/real_engine.dart';
import 'src/persistence.dart';
import 'src/perf_trace.dart';
import 'src/ui/viewer_theme.dart';

Future<void> main(List<String> args) async {
  PerfTrace.mark('main.enter', <String, Object?>{'paths': args.length});
  WidgetsFlutterBinding.ensureInitialized();
  final nativeWindow = Platform.isWindows;
  final preferencesStore = FilePreferencesStore.forCurrentProfile();
  final initialPreferences = preferencesStore.loadSync();
  final paths = <String>[
    for (final arg in args)
      if (arg.trim().isNotEmpty && !arg.startsWith('--')) arg,
  ];

  // The browsing worker starts while the native window is becoming ready.
  // It does not enumerate directories or read any picture until asked.
  final browserEngineFuture = IsolateBrowserEngine.start();
  if (nativeWindow) {
    await windowManager.ensureInitialized();
    final options = WindowOptions(
      size: const Size(1280, 820),
      minimumSize: const Size(900, 600),
      center: true,
      title: 'LumaLeaf Viewer',
      titleBarStyle: TitleBarStyle.hidden,
      backgroundColor: viewerColors(initialPreferences.dark).chrome,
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
  final browserEngine = await browserEngineFuture;
  PerfTrace.mark('browser.engineReady');
  final editBackend = IsolateViewerBackend();
  runApp(
    ViewerApp(
      editBackend: editBackend,
      preferencesStore: preferencesStore,
      browserEngine: browserEngine,
      neighborSource: const LocalDirectoryNeighborSource(),
      // A second, lazy worker handles optional neighbour prefetch. It is
      // spawned only on the first safe prefetch request and never shares the
      // queue of the picture currently being decoded.
      prefetchEngineFactory: () => IsolateBrowserEngine.start(),
      initialPaths: paths,
      nativeWindow: nativeWindow,
    ),
  );
}
