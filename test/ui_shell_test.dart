import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lumaleaf_viewer/src/models.dart';
import 'package:lumaleaf_viewer/src/persistence.dart';
import 'package:lumaleaf_viewer/src/ui/image_canvas.dart';
import 'package:lumaleaf_viewer/src/ui/thumbnail_strip.dart';
import 'package:lumaleaf_viewer/src/ui/viewer_chrome.dart';
import 'package:lumaleaf_viewer/src/viewer_exception.dart';

import 'support/browser_fakes.dart';
import 'support/widget_harness.dart';

const _a = r'C:\pics\a.png';
const _b = r'C:\pics\b.png';
const _c = r'C:\pics\c.png';
const _d = r'C:\pics\d.png';
const _bad = ViewerException(
  kind: ViewerFailureKind.engine,
  code: 'invalidData',
  detail: 'test.bad',
  message: '测试坏图',
);

double _directOpacity(WidgetTester tester, Finder target) {
  final ancestor = find.ancestor(of: target, matching: find.byType(Opacity));
  if (ancestor.evaluate().isEmpty) return 1;
  return tester.widget<Opacity>(ancestor.first).opacity;
}

Future<TestGesture> _mouse(
  WidgetTester tester, {
  Offset at = const Offset(600, 300),
}) async {
  final gesture = await tester.createGesture(kind: PointerDeviceKind.mouse);
  await gesture.addPointer(location: at);
  addTearDown(gesture.removePointer);
  await tester.pump();
  return gesture;
}

Future<void> _waitTitle(WidgetTester tester, String title) async {
  await waitFor(
    tester,
    () => find.text(title).evaluate().isNotEmpty,
    reason: 'top-bar title $title',
  );
}

FakeBrowserEngine _abcEngine({bool transparent = false}) => FakeBrowserEngine(
  frames: {
    _a: fakeFrame(width: 320, height: 200, opaque: !transparent),
    _b: fakeFrame(width: 200, height: 320, opaque: !transparent),
    _c: fakeFrame(width: 400, height: 400, opaque: !transparent),
  },
);

void main() {
  testWidgets('animation controls fit a narrow window and read-only files block E', (tester) async {
    final browser = FakeBrowserEngine(frames: {
      _a: fakeFrame(width: 12, height: 8, source: ViewerSourceFormat.gif,
          opaque: false, frameCount: 4, delayMs: 1000),
      _b: fakeFrame(width: 4, height: 3),
    });
    await pumpViewer(tester, size: const Size(900, 600), browser: browser,
        initialPaths: const [_a, _b]);
    expect(find.text('只读'), findsOneWidget);
    expect(find.text('1 / 4 帧'), findsOneWidget);
    await tapFinder(tester, find.byTooltip('暂停动画'));
    expect(find.byTooltip('播放动画'), findsOneWidget);
    await pressKey(tester, LogicalKeyboardKey.keyE);
    expect(find.text('这张图片仅支持浏览，不能进入编辑。'), findsOneWidget);
    await pressKey(tester, LogicalKeyboardKey.arrowRight);
    await _waitTitle(tester, 'b.png');
    expect(find.text('编辑'), findsOneWidget);
    expect(find.byTooltip('播放动画'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('single open shows its frame before neighbours resolve; footer count follows the sorted range', (tester) async {
    final browser = FakeBrowserEngine(
      frames: {
        _a: fakeFrame(width: 160, height: 100),
        _b: fakeFrame(width: 200, height: 120),
        _c: fakeFrame(width: 120, height: 160),
      },
    );
    await pumpViewer(
      tester,
      size: const Size(900, 600),
      browser: browser,
      initialPaths: const <String>[_b],
      directories: {
        _b: <String>[_a, _b, _c],
      },
      neighborDelay: const Duration(milliseconds: 280),
    );
    expect(hasCanvasImage(tester), isTrue);
    expect(find.text('b.png'), findsOneWidget);
    expect(find.byKey(const ValueKey<String>('footer-thumbnails')), findsNothing);
    await waitFor(
      tester,
      () => find.byKey(const ValueKey<String>('footer-thumbnails')).evaluate().isNotEmpty,
      reason: 'directory count resolved',
    );
    expect(find.text('2 / 3'), findsOneWidget);
    expect(find.text('b.png'), findsOneWidget);
    expect(find.byKey(const ValueKey<String>('footer-thumbnails')), findsOneWidget);
    await clickCanvas(tester);
    await pressKey(tester, LogicalKeyboardKey.arrowRight);
    await _waitTitle(tester, 'c.png');
    expect(find.text('3 / 3'), findsOneWidget);
    await pressKey(tester, LogicalKeyboardKey.arrowLeft);
    await _waitTitle(tester, 'b.png');
    expect(find.text('2 / 3'), findsOneWidget);
  });

  testWidgets('explicit multi-selection starts at first target; arrows/Home/End update title, bitmap and counter together', (tester) async {
    final browser = _abcEngine();
    await pumpViewer(
      tester,
      size: const Size(1280, 820),
      browser: browser,
      initialPaths: const <String>[_a, _b, _c, _b, _a],
      directories: const <String, List<String>>{},
    );
    expect(find.text('a.png'), findsOneWidget);
    expect(find.text('1 / 3'), findsOneWidget);
    expect(tester.widget<ImageCanvas>(find.byType(ImageCanvas)).image!.width, 320);
    await clickCanvas(tester);
    await pressKey(tester, LogicalKeyboardKey.end);
    await _waitTitle(tester, 'c.png');
    expect(find.text('3 / 3'), findsOneWidget);
    expect(tester.widget<ImageCanvas>(find.byType(ImageCanvas)).image!.width, 400);
    expect(tester.widget<ImageCanvas>(find.byType(ImageCanvas)).image!.height, 400);
    // The last item does not move further right.
    await pressKey(tester, LogicalKeyboardKey.arrowRight);
    await tester.pump(const Duration(milliseconds: 40));
    expect(find.text('c.png'), findsOneWidget);
    expect(find.text('3 / 3'), findsOneWidget);
    await pressKey(tester, LogicalKeyboardKey.home);
    await _waitTitle(tester, 'a.png');
    expect(find.text('1 / 3'), findsOneWidget);
    await pressKey(tester, LogicalKeyboardKey.arrowLeft);
    await tester.pump(const Duration(milliseconds: 40));
    expect(find.text('a.png'), findsOneWidget);
    expect(find.text('1 / 3'), findsOneWidget);

    // R is a temporary view-only rotation. It survives leaving and returning
    // to this image through the per-item view memory.
    await pressKey(tester, LogicalKeyboardKey.keyR);
    await tester.pump(const Duration(milliseconds: 40));
    final rotated = tester.widget<ImageCanvas>(find.byType(ImageCanvas));
    expect(rotated.canvas.quarterTurns, 1);
    expect(find.text('a.png'), findsOneWidget);
    expect(find.text('1 / 3'), findsOneWidget);
    expect(find.text('编辑模式'), findsNothing);
    await pressKey(tester, LogicalKeyboardKey.arrowRight);
    await _waitTitle(tester, 'b.png');
    expect(find.text('2 / 3'), findsOneWidget);
    await pressKey(tester, LogicalKeyboardKey.arrowLeft);
    await _waitTitle(tester, 'a.png');
    expect(tester.widget<ImageCanvas>(find.byType(ImageCanvas)).canvas.quarterTurns, 1);
    expect(find.text('1 / 3'), findsOneWidget);
  });

  testWidgets('rapid arrow requests settle on the last valid target with matching metadata', (tester) async {
    final browser = FakeBrowserEngine(
      frames: {
        _a: fakeFrame(width: 160, height: 100),
        _b: fakeFrame(width: 200, height: 100),
        _c: fakeFrame(width: 240, height: 100),
        _d: fakeFrame(width: 280, height: 100),
      },
      delay: const Duration(milliseconds: 40),
      latestWins: true,
    );
    await pumpViewer(
      tester,
      browser: browser,
      initialPaths: const <String>[_a, _b, _c, _d],
    );
    expect(find.text('a.png'), findsOneWidget);
    await clickCanvas(tester);
    for (var i = 0; i < 3; i++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    }
    await tester.pump(const Duration(milliseconds: 10));
    await _waitTitle(tester, 'd.png');
    expect(find.text('4 / 4'), findsOneWidget);
    expect(tester.widget<ImageCanvas>(find.byType(ImageCanvas)).image!.width, 280);
    expect(find.byType(CircularProgressIndicator), findsNothing);
  });

  testWidgets('a broken intermediate target is named and skipped while the last broken target keeps the old frame', (tester) async {
    final browser = FakeBrowserEngine(
      frames: {
        _a: fakeFrame(width: 320, height: 200),
        _c: fakeFrame(width: 400, height: 320),
      },
      failures: {
        _b: _bad,
      },
    );
    await pumpViewer(
      tester,
      browser: browser,
      initialPaths: const <String>[_a, _b, _c],
    );
    await clickCanvas(tester);
    await pressKey(tester, LogicalKeyboardKey.arrowRight);
    await _waitTitle(tester, 'c.png');
    expect(find.text('3 / 3'), findsOneWidget);
    await waitFor(
      tester,
      () => find.textContaining('无法打开 b.png').evaluate().isNotEmpty,
      reason: 'skip notice naming the broken file',
    );
    expect(tester.widget<ImageCanvas>(find.byType(ImageCanvas)).image!.width, 400);
  });

  testWidgets('failure at last target keeps the old bitmap, name and counter visible', (tester) async {
    final browser = FakeBrowserEngine(
      frames: {_a: fakeFrame(width: 320, height: 200)},
      failures: {_b: _bad},
    );
    await pumpViewer(
      tester,
      browser: browser,
      initialPaths: const <String>[_a, _b],
    );
    await clickCanvas(tester);
    await pressKey(tester, LogicalKeyboardKey.arrowRight);
    await waitFor(
      tester,
      () => find.textContaining('无法打开 b.png').evaluate().isNotEmpty,
      reason: 'failure notice',
    );
    expect(find.text('a.png'), findsOneWidget);
    expect(find.text('1 / 2'), findsOneWidget);
    expect(tester.widget<ImageCanvas>(find.byType(ImageCanvas)).image!.width, 320);
    expect(find.byType(ViewerBottomBar), findsOneWidget);
  });

  testWidgets('virtualized thumbnails load lazily, keep the footer, allow jump, auto-scroll far current, and return canvas space on close', (tester) async {
    final paths = List<String>.generate(40, (i) => 'C:\\pics\\p$i.png');
    final browser = FakeBrowserEngine(
      frames: {
        for (final path in paths) path: fakeFrame(width: 32, height: 24),
      },
    );
    final factory = RecordingThumbnailFactory();
    await pumpViewer(
      tester,
      size: const Size(900, 600),
      browser: browser,
      initialPaths: paths,
      thumbnailFactory: factory.create,
    );
    expect(find.text('1 / 40'), findsOneWidget);
    expect(find.byType(ThumbnailStrip), findsNothing);
    expect(factory.providers, isEmpty, reason: 'no thumbnail worker is started until the strip opens');
    final canvasBefore = tester.getSize(find.byType(ImageCanvas)).height;
    expect(canvasBefore, 524);

    await clickCanvas(tester);
    await pressKey(tester, LogicalKeyboardKey.keyT);
    await tester.pump();
    await waitFor(tester, () => find.byType(ThumbnailStrip).evaluate().isNotEmpty, reason: 'strip open');
    await waitFor(tester, () => factory.providers.length == 1, reason: 'thumbnail worker lazy start');
    final provider = factory.providers.single;
    await waitFor(tester, () => provider.requests.isNotEmpty, reason: 'first thumbnail request');
    await drainRealAsync(tester, cycles: 6);
    expect(provider.requests.first, paths.first, reason: 'current thumbnail is loaded first');
    expect(provider.requests.length, lessThan(30), reason: 'only mounted/cache-extent tiles request thumbnails lazily');
    expect(provider.requests.toSet().every(paths.contains), isTrue);
    expect(find.text('1 / 40'), findsOneWidget, reason: 'footer stays visible while strip is open');
    expect(tester.getSize(find.byType(ImageCanvas)).height, canvasBefore - 81);

    // Clicking a visible neighbouring tile jumps the viewer without closing.
    await tester.tap(find.byKey(ValueKey<String>(paths[1])));
    await drainRealAsync(tester, cycles: 4);
    await _waitTitle(tester, 'p1.png');
    expect(find.text('2 / 40'), findsOneWidget);
    expect(find.byType(ThumbnailStrip), findsOneWidget);
    final strip1 = tester.widget<ThumbnailStrip>(find.byType(ThumbnailStrip));
    expect(strip1.currentIndex, 1);

    // Jump to the far end; the rail scrolls to and mounts the last tile.
    await clickCanvas(tester);
    await pressKey(tester, LogicalKeyboardKey.end);
    await _waitTitle(tester, 'p39.png');
    expect(find.text('40 / 40'), findsOneWidget);
    await waitFor(
      tester,
      () => find.byKey(ValueKey<String>(paths[39])).evaluate().isNotEmpty,
      reason: 'last thumbnail virtualized into view',
    );
    expect(tester.widget<ThumbnailStrip>(find.byType(ThumbnailStrip)).currentIndex, 39);
    await waitFor(tester, () => provider.requests.contains(paths[39]), reason: 'far current thumbnail requested');

    await clickCanvas(tester);
    await pressKey(tester, LogicalKeyboardKey.keyT);
    await tester.pump();
    expect(find.byType(ThumbnailStrip), findsNothing);
    expect(provider.closed, isTrue, reason: 'collapsing the strip stops the thumbnail worker');
    expect(tester.getSize(find.byType(ImageCanvas)).height, canvasBefore);
    expect(find.text('40 / 40'), findsOneWidget);
  });

  testWidgets('auto-hide footer is an overlay: hover reveals, leaving hides, no canvas resize, strip keeps footer visible', (tester) async {
    final store = MemoryPreferencesStore();
    await pumpViewer(
      tester,
      size: const Size(1280, 820),
      browser: _abcEngine(),
      store: store,
      initialPaths: const <String>[_a, _b, _c],
    );
    expect(_directOpacity(tester, find.byType(ViewerBottomBar)), 1);
    expect(tester.getSize(find.byType(ImageCanvas)).height, 744);
    await clickCanvas(tester);
    await pressKey(tester, LogicalKeyboardKey.keyA);
    await tester.pump();
    expect(store.value.bottomBarMode, BottomBarMode.auto);
    expect(_directOpacity(tester, find.byType(ViewerBottomBar)), 0, reason: 'auto mode starts with footer hidden');
    expect(tester.getSize(find.byType(ImageCanvas)).height, 780, reason: 'auto-hide gives the canvas the footer height');

    final gesture = await _mouse(tester, at: const Offset(640, 300));
    await gesture.moveTo(const Offset(640, 805));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 20));
    expect(_directOpacity(tester, find.byType(ViewerBottomBar)), 1, reason: 'pointer near bottom reveals overlay');
    expect(tester.getSize(find.byType(ImageCanvas)).height, 780, reason: 'revealing overlay does not resize or refit canvas');
    await gesture.moveTo(const Offset(640, 300));
    await tester.pump();
    expect(_directOpacity(tester, find.byType(ViewerBottomBar)), 0);
    expect(tester.getSize(find.byType(ImageCanvas)).height, 780);

    await pressKey(tester, LogicalKeyboardKey.keyT);
    await tester.pump();
    await waitFor(tester, () => find.byType(ThumbnailStrip).evaluate().isNotEmpty, reason: 'auto overlay strip');
    expect(_directOpacity(tester, find.byType(ViewerBottomBar)), 1, reason: 'footer stays visible with strip open');
    expect(tester.getSize(find.byType(ImageCanvas)).height, 780, reason: 'auto/focus strip overlays without changing canvas size');
    await pressKey(tester, LogicalKeyboardKey.keyT);
    await tester.pump();
    expect(find.byType(ThumbnailStrip), findsNothing);
    expect(_directOpacity(tester, find.byType(ViewerBottomBar)), 0);
    expect(tester.getSize(find.byType(ImageCanvas)).height, 780);

    await pressKey(tester, LogicalKeyboardKey.keyA);
    await tester.pump();
    expect(store.value.bottomBarMode, BottomBarMode.pinned);
    expect(_directOpacity(tester, find.byType(ViewerBottomBar)), 1);
    expect(tester.getSize(find.byType(ImageCanvas)).height, 744);
  });

  testWidgets('focus mode removes all overlays, edge hover and Tab reveal bars without resizing, Esc exits hierarchically', (tester) async {
    await pumpViewer(
      tester,
      size: const Size(1280, 820),
      browser: _abcEngine(),
      initialPaths: const <String>[_a, _b, _c],
    );
    await clickCanvas(tester);
    await pressKey(tester, LogicalKeyboardKey.f11);
    await tester.pump();
    expect(tester.getSize(find.byType(ImageCanvas)).height, 820, reason: 'focus canvas fills the window');
    expect(_directOpacity(tester, find.byType(ViewerTopBar)), 0);
    expect(_directOpacity(tester, find.byType(ViewerBottomBar)), 0);
    expect(find.byType(ViewerTopBar), findsOneWidget);
    expect(find.byType(ViewerBottomBar), findsOneWidget);

    final gesture = await _mouse(tester, at: const Offset(640, 300));
    await gesture.moveTo(const Offset(640, 12));
    await tester.pump();
    expect(_directOpacity(tester, find.byType(ViewerTopBar)), 1, reason: 'near top reveals top bar');
    expect(_directOpacity(tester, find.byType(ViewerBottomBar)), 0);
    expect(tester.getSize(find.byType(ImageCanvas)).height, 820);
    await gesture.moveTo(const Offset(640, 300));
    await tester.pump();
    expect(_directOpacity(tester, find.byType(ViewerTopBar)), 0, reason: 'no persistent overlay in quiet focus');
    await gesture.moveTo(const Offset(640, 808));
    await tester.pump();
    expect(_directOpacity(tester, find.byType(ViewerBottomBar)), 1);
    expect(_directOpacity(tester, find.byType(ViewerTopBar)), 0);
    expect(tester.getSize(find.byType(ImageCanvas)).height, 820);
    await pressKey(tester, LogicalKeyboardKey.escape);
    await tester.pump();
    expect(tester.getSize(find.byType(ImageCanvas)).height, 744, reason: 'Esc exits focus even while an overlay was revealed');
    expect(_directOpacity(tester, find.byType(ViewerTopBar)), 1);
    expect(_directOpacity(tester, find.byType(ViewerBottomBar)), 1);

    // Tab brings both bars back while staying maximized.
    await clickCanvas(tester);
    await pressKey(tester, LogicalKeyboardKey.f11);
    await tester.pump();
    expect(_directOpacity(tester, find.byType(ViewerTopBar)), 0);
    expect(_directOpacity(tester, find.byType(ViewerBottomBar)), 0);
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump(const Duration(milliseconds: 30));
    expect(_directOpacity(tester, find.byType(ViewerTopBar)), 1, reason: 'Tab reveals focus chrome');
    expect(_directOpacity(tester, find.byType(ViewerBottomBar)), 1);
    expect(tester.getSize(find.byType(ImageCanvas)).height, 820);
  });

  testWidgets('theme, bottom-bar and transparent-backdrop shortcuts update prefs, canvas backdrop and Material theme', (tester) async {
    final store = MemoryPreferencesStore();
    final browser = FakeBrowserEngine(
      frames: {
        _a: fakeFrame(width: 320, height: 200, opaque: false),
      },
    );
    await pumpViewer(
      tester,
      browser: browser,
      store: store,
      initialPaths: const <String>[_a],
      dark: false,
    );
    MaterialApp app() => tester.widget<MaterialApp>(find.byType(MaterialApp));
    expect(app().theme!.brightness, Brightness.light);
    expect(tester.widget<ImageCanvas>(find.byType(ImageCanvas)).transparentImage, isTrue);
    await clickCanvas(tester);
    await pressKey(tester, LogicalKeyboardKey.keyL);
    await tester.pump();
    expect(store.value.dark, isTrue);
    expect(app().theme!.brightness, Brightness.dark);
    expect(tester.widget<ImageCanvas>(find.byType(ImageCanvas)).dark, isTrue);
    await pressKey(tester, LogicalKeyboardKey.keyB);
    await tester.pump();
    expect(store.value.backdrop, TransparentBackdrop.white);
    expect(tester.widget<ImageCanvas>(find.byType(ImageCanvas)).backdrop, TransparentBackdrop.white);
    await pressKey(tester, LogicalKeyboardKey.keyB);
    await tester.pump();
    expect(store.value.backdrop, TransparentBackdrop.black);
    await pressKey(tester, LogicalKeyboardKey.keyB);
    await tester.pump();
    expect(store.value.backdrop, TransparentBackdrop.checker);
    await pressKey(tester, LogicalKeyboardKey.keyA);
    await tester.pump();
    expect(store.value.bottomBarMode, BottomBarMode.auto);
    await pressKey(tester, LogicalKeyboardKey.keyL);
    await tester.pump();
    expect(store.value.dark, isFalse);
  });

  testWidgets('settings dialog edits live preferences and retains them in the store', (tester) async {
    final store = MemoryPreferencesStore();
    await pumpViewer(
      tester,
      store: store,
      browser: _abcEngine(),
      initialPaths: const <String>[_a, _b, _c],
    );
    await tester.tap(find.byTooltip('更多'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    expect(find.text('偏好设置…'), findsOneWidget);
    await tester.tap(find.text('偏好设置…'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    expect(find.text('偏好设置'), findsOneWidget);
    expect(find.text('固定显示'), findsOneWidget);
    await tester.tap(find.text('深色'));
    await tester.pump();
    expect(store.value.dark, isTrue);
    expect(tester.widget<MaterialApp>(find.byType(MaterialApp)).theme!.brightness, Brightness.dark);
    await tester.tap(find.text('自动隐藏'));
    await tester.pump();
    expect(store.value.bottomBarMode, BottomBarMode.auto);
    await tester.tap(find.text('黑色'));
    await tester.pump();
    expect(store.value.backdrop, TransparentBackdrop.black);
    expect(find.textContaining('旧版 state.json 若存在会原样保留'), findsOneWidget);
    await tester.tap(find.text('完成'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    expect(find.text('偏好设置'), findsNothing);
    expect(store.value.dark, isTrue);
    expect(store.value.bottomBarMode, BottomBarMode.auto);
    expect(store.value.backdrop, TransparentBackdrop.black);
  });

  testWidgets('viewer chrome fits 900x600 with count, metadata, transparency control and non-integer zoom percentage', (tester) async {
    final browser = FakeBrowserEngine(
      frames: {
        _a: fakeFrame(width: 1600, height: 1000, opaque: false),
        _b: fakeFrame(width: 16, height: 12),
        _c: fakeFrame(width: 16, height: 12),
      },
    );
    await pumpViewer(
      tester,
      size: const Size(900, 600),
      browser: browser,
      initialPaths: const <String>[_a, _b, _c],
    );
    expect(tester.takeException(), isNull, reason: 'footer fits compact width without overflow');
    expect(tester.getSize(find.byType(ViewerBottomBar)).height, 36);
    expect(tester.getSize(find.byType(ImageCanvas)).height, 524);
    expect(find.text('1 / 3'), findsOneWidget);
    expect(find.text('1600 × 1000'), findsOneWidget);
    expect(find.text('52.4%'), findsOneWidget);
    expect(tester.getCenter(find.text('a.png')).dx, closeTo(450, 0.75));
    // Fit is physical 52.4%; Ctrl+1 is true 100% and the text must still fit.
    await clickCanvas(tester);
    await pressKey(tester, LogicalKeyboardKey.digit1, ctrl: true);
    await tester.pump();
    expect(find.text('100%'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await pressKey(tester, LogicalKeyboardKey.digit0, ctrl: true);
    await tester.pump();
    expect(find.text('52.4%'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('F1 shortcut help documents the new interactions and closes with Esc without touching the image', (tester) async {
    await pumpViewer(
      tester,
      browser: _abcEngine(),
      initialPaths: const <String>[_a, _b, _c],
    );
    await clickCanvas(tester);
    await pressKey(tester, LogicalKeyboardKey.f1);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    expect(find.text('键盘快捷键'), findsOneWidget);
    expect(find.text('文件 · 浏览 · 外观'), findsOneWidget);
    expect(find.text('缩放 · 平移 · 指针'), findsOneWidget);
    expect(find.text('仅编辑模式内'), findsOneWidget);
    expect(find.text('临时顺时针旋转 90°（仅查看）'), findsOneWidget);
    expect(find.text('左键直接拖动平移（放大后）'), findsOneWidget);
    expect(find.text('实际像素 100%（一源像素 = 一物理像素）'), findsOneWidget);
    expect(find.text('关闭当前浏览组'), findsOneWidget);
    expect(find.text('围绕指针缩放'), findsOneWidget);
    expect(find.textContaining('单键快捷键在文本输入、菜单、对话框和滑块正在操作时不会触发'), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    expect(find.text('键盘快捷键'), findsNothing);
    expect(find.byType(ViewerTopBar), findsOneWidget);
    expect(find.text('a.png'), findsOneWidget);
  });
}
