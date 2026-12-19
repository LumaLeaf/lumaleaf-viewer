import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lumaleaf_viewer/src/app.dart';
import 'package:lumaleaf_viewer/src/persistence.dart';
import 'package:lumaleaf_viewer/src/ui/image_canvas.dart';
import 'package:lumaleaf_viewer/src/ui/viewer_screen.dart';

import 'fakes.dart';

Future<void> drainRealAsync(WidgetTester tester, {int cycles = 12}) async {
  for (var i = 0; i < cycles; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 4)),
    );
    await tester.pump(const Duration(milliseconds: 8));
  }
}

Future<void> pumpViewer(
  WidgetTester tester, {
  required FakeViewerBackend backend,
  ViewerStore? store,
  List<String> initialPaths = const <String>[],
  bool dark = false,
  PickImageFiles? pickFiles,
  PickSavePath? pickSavePath,
  Size size = const Size(1280, 820),
  DateTime Function()? now,
  bool settle = true,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ViewerApp(
      backend: backend,
      store: store ?? MemoryViewerStore(),
      initialPaths: initialPaths,
      initialDark: dark,
      enableDrop: false,
      pickFiles: pickFiles,
      pickSavePath: pickSavePath,
      now: now,
    ),
  );
  await drainRealAsync(tester, cycles: 4);
  await waitFor(
    tester,
    () =>
        find.byType(CircularProgressIndicator).evaluate().isEmpty &&
        (initialPaths.isEmpty ||
            find.byType(ImageCanvas).evaluate().isNotEmpty),
    timeout: const Duration(seconds: 12),
    reason: 'initial Viewer render',
  );
  if (settle) await tester.pumpAndSettle();
}

Future<void> waitFor(
  WidgetTester tester,
  bool Function() condition, {
  Duration timeout = const Duration(seconds: 5),
  String reason = 'condition',
}) async {
  final stopwatch = Stopwatch()..start();
  while (!condition()) {
    if (stopwatch.elapsed > timeout) {
      throw TestFailure('Timed out waiting for $reason');
    }
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 8)),
    );
    await tester.pump(const Duration(milliseconds: 16));
  }
  await tester.pump();
}

Future<void> waitForEngineIdle(WidgetTester tester) async {
  await waitFor(
    tester,
    () => find.byType(CircularProgressIndicator).evaluate().isEmpty,
    reason: 'engine work to finish',
  );
  await tester.pumpAndSettle();
}

Future<void> tapFinder(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pump();
  await tester.tap(finder);
  await tester.pump();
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
