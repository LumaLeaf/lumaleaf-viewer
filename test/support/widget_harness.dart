import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lumaleaf_viewer/src/app.dart';
import 'package:lumaleaf_viewer/src/engine/browser_engine.dart';
import 'package:lumaleaf_viewer/src/engine/thumbnail_provider.dart';
import 'package:lumaleaf_viewer/src/persistence.dart';
import 'package:lumaleaf_viewer/src/ui/image_canvas.dart';
import 'package:lumaleaf_viewer/src/ui/viewer_screen.dart';

import 'browser_fakes.dart';
import 'fakes.dart';

/// Lets real isolate/codec futures complete while also pumping frames for
/// widget state and layout. Widget tests must not await real IO inside their
/// fake-async zone directly.
Future<void> drainRealAsync(WidgetTester tester, {int cycles = 8}) async {
  for (var i = 0; i < cycles; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 4)),
    );
    await tester.pump(const Duration(milliseconds: 8));
  }
}

Future<void> waitFor(
  WidgetTester tester,
  bool Function() condition, {
  Duration timeout = const Duration(seconds: 6),
  String reason = 'condition',
}) async {
  final stopwatch = Stopwatch()..start();
  while (!condition()) {
    if (stopwatch.elapsed > timeout) {
      throw TestFailure('Timed out waiting for $reason');
    }
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 6)),
    );
    await tester.pump(const Duration(milliseconds: 16));
  }
  await tester.pump();
}

bool hasCanvasImage(WidgetTester tester) {
  final finder = find.byType(ImageCanvas);
  if (finder.evaluate().isEmpty) return false;
  return tester.widget<ImageCanvas>(finder).image != null;
}

Future<void> pumpViewer(
  WidgetTester tester, {
  FakeBrowserEngine? browser,
  FakeViewerBackend? editBackend,
  MemoryPreferencesStore? store,
  List<String> initialPaths = const <String>[],
  Map<String, List<String>> directories = const <String, List<String>>{},
  Duration neighborDelay = Duration.zero,
  Size size = const Size(1280, 820),
  double devicePixelRatio = 1.0,
  bool dark = false,
  bool waitForInitial = true,
  PickImageFiles? pickFiles,
  PickSavePath? pickSavePath,
  Future<ThumbnailProvider> Function()? thumbnailFactory,
  Future<BrowserEngine> Function()? prefetchEngineFactory,
}) async {
  tester.view.physicalSize = size * devicePixelRatio;
  tester.view.devicePixelRatio = devicePixelRatio;
  addTearDown(tester.view.reset);
  final effectiveStore =
      store ?? MemoryPreferencesStore(initial: ViewerPreferences(dark: dark));
  final engine = browser ?? FakeBrowserEngine();
  await tester.pumpWidget(
    RepaintBoundary(
      key: const ValueKey<String>('viewer-root-boundary'),
      child: ViewerApp(
        editBackend: editBackend ?? FakeViewerBackend(),
        preferencesStore: effectiveStore,
        browserEngine: engine,
        neighborSource: FakeNeighborSource(
          directories: directories,
          delay: neighborDelay,
        ),
        initialPaths: initialPaths,
        enableDrop: false,
        pickFiles: pickFiles,
        pickSavePath: pickSavePath,
        thumbnailProviderFactory: thumbnailFactory,
        prefetchEngineFactory: prefetchEngineFactory,
      ),
    ),
  );
  await drainRealAsync(tester, cycles: 4);
  if (initialPaths.isNotEmpty && waitForInitial) {
    await waitFor(
      tester,
      () =>
          hasCanvasImage(tester) ||
          find
              .byKey(const ValueKey<String>('initial-error-open'))
              .evaluate()
              .isNotEmpty,
      timeout: const Duration(seconds: 8),
      reason: 'initial Viewer render',
    );
    // Finish the small render/settle delta after the decoded image is attached.
    await drainRealAsync(tester, cycles: 3);
  }
}

Future<void> tapFinder(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pump();
  await tester.tap(finder);
  await drainRealAsync(tester, cycles: 2);
}

Future<void> pressKey(
  WidgetTester tester,
  LogicalKeyboardKey key, {
  bool ctrl = false,
  bool shift = false,
}) async {
  if (ctrl) await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
  if (shift) await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
  await tester.sendKeyEvent(key);
  if (shift) await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
  if (ctrl) await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
  await tester.pump();
}

Future<void> clickCanvas(WidgetTester tester, {Offset? position}) async {
  final finder = find.byType(ImageCanvas);
  final center = position ?? tester.getCenter(finder);
  await tester.tapAt(center);
  await tester.pump(const Duration(milliseconds: 20));
}

Future<void> settleFrames(WidgetTester tester, [int frames = 4]) async {
  for (var i = 0; i < frames; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}
