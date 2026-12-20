import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lumaleaf_viewer/src/app.dart';
import 'package:lumaleaf_viewer/src/models.dart';
import 'package:lumaleaf_viewer/src/persistence.dart';
import 'package:lumaleaf_viewer/src/ui/image_canvas.dart';
import 'package:lumaleaf_viewer/src/ui/viewer_chrome.dart';

import 'support/browser_fakes.dart';
import 'support/fakes.dart';
import 'support/widget_harness.dart';

const _a = r'C:\pics\a.png';
const _b = r'C:\pics\b.png';

void main() {
  testWidgets('empty launch is quiet: no home, recents, editor or footer; open button works', (tester) async {
    final frame = fakeFrame(width: 320, height: 200, fileSize: 12345);
    final browser = FakeBrowserEngine(frames: {_a: frame});
    await pumpViewer(
      tester,
      size: const Size(900, 600),
      browser: browser,
      pickFiles: () async => <String>[_a],
    );
    expect(find.byType(ImageCanvas), findsNothing);
    expect(find.text('LumaLeaf Viewer'), findsOneWidget);
    expect(find.text('打开图片'), findsOneWidget);
    expect(find.text('或将图片拖到窗口中'), findsOneWidget);
    expect(find.byType(EmptyCanvas), findsOneWidget);
    expect(find.byType(ViewerTopBar), findsOneWidget);
    expect(find.byType(ViewerBottomBar), findsNothing);
    expect(find.byType(EditToolbar), findsNothing);
    expect(find.byKey(const ValueKey<String>('footer-thumbnails')), findsNothing);
    expect(find.textContaining('最近'), findsNothing);
    expect(find.textContaining('首页'), findsNothing);
    expect(tester.getSize(find.byType(ViewerTopBar)).height, 40);
    expect(find.text('Ctrl+O'), findsOneWidget);

    await tapFinder(tester, find.byKey(const ValueKey<String>('empty-open')));
    await waitFor(tester, () => hasCanvasImage(tester), reason: 'picker-opened image');
    await drainRealAsync(tester, cycles: 3);
    expect(find.byType(EmptyCanvas), findsNothing);
    expect(find.text('a.png'), findsOneWidget);
    expect(find.byType(ViewerBottomBar), findsOneWidget);
    expect(find.text('PNG'), findsWidgets);
    expect(find.text('320 × 200'), findsOneWidget);
    expect(find.text(formatBytes(12345)), findsOneWidget);
    // Filename is centred on the whole window, not on the space left of a
    // sidebar or a tab strip.
    expect(tester.getCenter(find.text('a.png')).dx, closeTo(450, 0.75));
    expect(tester.getSize(find.byType(ViewerBottomBar)).height, 36);
  });

  testWidgets('path launch starts on canvas state immediately: no home flash while first pixels decode', (tester) async {
    final browser = FakeBrowserEngine(
      frames: {_a: fakeFrame(width: 640, height: 360)},
      delay: const Duration(milliseconds: 160),
    );
    tester.view.physicalSize = const Size(1280, 820);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      // Build the same app through the harness helper's public constructor.
      // The helper waits for rendering, so this test pumps one frame itself.
      _buildViewerForTest(browser: browser, initialPaths: const <String>[_a]),
    );
    // First built frame: document chrome is already present, no welcome page.
    expect(find.byType(ViewerTopBar), findsOneWidget);
    expect(find.byType(EmptyCanvas), findsNothing);
    expect(find.text('a.png'), findsOneWidget);
    expect(tester.widget<ImageCanvas>(find.byType(ImageCanvas)).image, isNull);
    await waitFor(tester, () => hasCanvasImage(tester), reason: 'delayed initial bitmap');
    await drainRealAsync(tester, cycles: 2);
    expect(find.byType(EmptyCanvas), findsNothing);
    expect(tester.getCenter(find.text('a.png')).dx, closeTo(640, 0.75));
  });

  testWidgets('broken initial file explains the failure and opening a good file recovers without restart', (tester) async {
    final browser = FakeBrowserEngine(frames: {_b: fakeFrame(width: 320, height: 180)});
    await pumpViewer(
      tester,
      browser: browser,
      initialPaths: const <String>[_a],
      pickFiles: () async => <String>[_b],
    );
    expect(find.textContaining('无法打开 a.png'), findsOneWidget);
    expect(find.byKey(const ValueKey<String>('initial-error-open')), findsOneWidget);
    expect(find.byType(ViewerBottomBar), findsNothing);
    expect(tester.widget<ImageCanvas>(find.byType(ImageCanvas)).image, isNull);
    await tapFinder(tester, find.byKey(const ValueKey<String>('initial-error-open')));
    await waitFor(tester, () => hasCanvasImage(tester), reason: 'recovery image');
    await drainRealAsync(tester, cycles: 3);
    expect(find.textContaining('无法打开'), findsNothing);
    expect(find.text('b.png'), findsOneWidget);
    expect(find.byType(EmptyCanvas), findsNothing);
  });
}

Widget _buildViewerForTest({
  required FakeBrowserEngine browser,
  required List<String> initialPaths,
}) {
  return ViewerApp(
    editBackend: FakeViewerBackend(),
    preferencesStore: MemoryPreferencesStore(),
    browserEngine: browser,
    neighborSource: FakeNeighborSource(),
    initialPaths: initialPaths,
    enableDrop: false,
  );
}
