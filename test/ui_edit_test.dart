import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lumaleaf_viewer/src/models.dart';
import 'package:lumaleaf_viewer/src/state/crop_geometry.dart';
import 'package:lumaleaf_viewer/src/ui/image_canvas.dart';
import 'package:lumaleaf_viewer/src/ui/viewer_chrome.dart';
import 'package:lumaleaf_viewer/src/viewer_exception.dart';
import 'package:path/path.dart' as p;

import 'support/browser_fakes.dart';
import 'support/fakes.dart';
import 'support/widget_harness.dart';

const _a = r'C:\pics\a.png';

Future<void> _waitToolbarDims(WidgetTester tester, String dims) async {
  await waitFor(
    tester,
    () {
      final finder = find.byType(EditToolbar);
      if (finder.evaluate().isEmpty) return false;
      return tester.widget<EditToolbar>(finder).dimensionsLabel == dims &&
          find.text('正在打开编辑会话…').evaluate().isEmpty;
    },
    reason: 'edit toolbar dimensions $dims',
  );
  await drainRealAsync(tester, cycles: 3);
}

Future<void> _enterEdit(WidgetTester tester) async {
  await clickCanvas(tester);
  await pressKey(tester, LogicalKeyboardKey.keyE);
  await _waitToolbarDims(tester, '480 × 320');
}

Future<FakeBrowserEngine> _openForEdit(
  WidgetTester tester, {
  FakeViewerBackend? backend,
  Size size = const Size(1280, 820),
}) async {
  final browser = FakeBrowserEngine(frames: {_a: fakeFrame(width: 480, height: 320)});
  await pumpViewer(
    tester,
    size: size,
    browser: browser,
    editBackend: backend ?? FakeViewerBackend(width: 480, height: 320),
    initialPaths: const <String>[_a],
  );
  return browser;
}

void main() {
  testWidgets(
    'fine rotation validates angles and cancels without edits at minimum size',
    (tester) async {
      await _openForEdit(tester, size: const Size(900, 600));
      await _enterEdit(tester);
      await tester.tap(find.byKey(const ValueKey('edit-angle')));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), '181');
      await tester.pump();
      expect(find.textContaining('请输入'), findsOneWidget);
      await tester.enterText(find.byType(TextField), '2.5');
      await tester.pump();
      await tester.tap(find.text('取消'));
      await tester.pumpAndSettle();
      expect(find.text('尚未改动'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets('viewing creates no edit project; explicit edit shows tools, real rotate/undo/compare and unsaved guards; exit restores viewer', (tester) async {
    final backend = FakeViewerBackend(width: 480, height: 320);
    final browser = await _openForEdit(tester, backend: backend, size: const Size(900, 600));
    expect(backend.events, isEmpty, reason: 'browsing must not open an edit project');
    expect(find.byType(EditToolbar), findsNothing);
    expect(find.byType(ViewerBottomBar), findsOneWidget);
    await clickCanvas(tester);
    await pressKey(tester, LogicalKeyboardKey.keyE);
    await _waitToolbarDims(tester, '480 × 320');
    expect(find.byType(EditToolbar), findsOneWidget);
    expect(find.text('编辑模式'), findsOneWidget);
    expect(find.byType(ViewerBottomBar), findsNothing);
    expect(backend.events, contains('open:$_a'));
    expect(backend.documents, hasLength(1));
    expect(find.byKey(const ValueKey<String>('edit-layers')), findsNothing, reason: 'a plain raster has no placeholder layer manager');
    expect(find.text('尚未改动'), findsOneWidget);
    expect(find.text('480 × 320'), findsOneWidget);
    expect(tester.takeException(), isNull, reason: 'edit toolbar must fit the minimum width');

    // R is view-only outside edit; inside edit it must not silently mutate.
    await clickCanvas(tester);
    final canvas = tester.widget<ImageCanvas>(find.byType(ImageCanvas)).canvas;
    expect(canvas.quarterTurns, 0);
    await pressKey(tester, LogicalKeyboardKey.keyR);
    await tester.pump();
    expect(canvas.quarterTurns, 0);
    expect(find.text('尚未改动'), findsOneWidget);

    await tapFinder(tester, find.byKey(const ValueKey<String>('edit-rotate-right')));
    await waitFor(tester, () => find.text('320 × 480').evaluate().isNotEmpty, reason: 'actual rotation dimensions');
    await drainRealAsync(tester, cycles: 3);
    expect(find.text('有未导出的编辑'), findsOneWidget);
    expect(backend.documents.single.calls, contains('rotate:1'));
    expect(tester.widget<ImageCanvas>(find.byType(ImageCanvas)).image!.width, 320);

    await tapFinder(tester, find.byKey(const ValueKey<String>('edit-compare')));
    await waitFor(
      tester,
      () => tester.widget<EditToolbar>(find.byType(EditToolbar)).showingOriginal,
      reason: 'original comparison shown',
    );
    await drainRealAsync(tester, cycles: 2);
    expect(find.text('原图对比 · 未应用的编辑仍保留'), findsOneWidget);
    expect(find.text('480 × 320'), findsOneWidget);
    // First Esc returns from original comparison to the edited result; it does
    // not abandon the edit or leave edit mode.
    await pressKey(tester, LogicalKeyboardKey.escape);
    await waitFor(
      tester,
      () =>
          !tester.widget<EditToolbar>(find.byType(EditToolbar)).showingOriginal &&
          find.text('320 × 480').evaluate().isNotEmpty,
      reason: 'return from compare',
    );
    await drainRealAsync(tester, cycles: 2);
    expect(find.byType(EditToolbar), findsOneWidget);
    expect(find.text('有未导出的编辑'), findsOneWidget);

    await tapFinder(tester, find.byKey(const ValueKey<String>('edit-undo')));
    await waitFor(tester, () => find.text('480 × 320').evaluate().isNotEmpty, reason: 'undo rotation');
    await drainRealAsync(tester, cycles: 2);
    expect(find.text('尚未改动'), findsOneWidget);
    expect(backend.documents.single.calls, contains('undo'));

    await tapFinder(tester, find.byKey(const ValueKey<String>('edit-rotate-right')));
    await waitFor(tester, () => find.text('320 × 480').evaluate().isNotEmpty, reason: 'second edit rotation');
    await drainRealAsync(tester, cycles: 2);
    // Ctrl+Z also routes to the edit session, never a browser action.
    await pressKey(tester, LogicalKeyboardKey.keyZ, ctrl: true);
    await waitFor(tester, () => find.text('480 × 320').evaluate().isNotEmpty, reason: 'Ctrl+Z undo');
    await drainRealAsync(tester, cycles: 2);
    expect(find.text('尚未改动'), findsOneWidget);
    await tapFinder(tester, find.byKey(const ValueKey<String>('edit-rotate-right')));
    await waitFor(tester, () => find.text('320 × 480').evaluate().isNotEmpty, reason: 'dirty rotation before exit');
    await drainRealAsync(tester, cycles: 2);

    // E toggles edit; with unsaved edits it asks first. Cancel keeps state.
    await pressKey(tester, LogicalKeyboardKey.keyE);
    await waitFor(tester, () => find.text('放弃未导出的编辑？').evaluate().isNotEmpty, reason: 'discard prompt');
    await tester.tap(find.text('继续编辑'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('放弃未导出的编辑？'), findsNothing);
    expect(find.byType(EditToolbar), findsOneWidget);
    expect(find.text('320 × 480'), findsOneWidget);
    expect(find.text('有未导出的编辑'), findsOneWidget);

    await tapFinder(tester, find.byKey(const ValueKey<String>('edit-exit')));
    await waitFor(tester, () => find.text('放弃未导出的编辑？').evaluate().isNotEmpty, reason: 'second discard prompt');
    await tester.tap(find.text('放弃更改'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await waitFor(
      tester,
      () => find.byType(EditToolbar).evaluate().isEmpty && find.byType(ViewerBottomBar).evaluate().isNotEmpty,
      reason: 'return to viewer after discard',
    );
    await drainRealAsync(tester, cycles: 3);
    expect(backend.documents.single.closed, isTrue);
    expect(find.text('480 × 320'), findsOneWidget, reason: 'original viewer image is shown again, not the discarded rotation');
    expect(tester.widget<ImageCanvas>(find.byType(ImageCanvas)).image!.width, 480);
    expect(find.text('编辑模式'), findsNothing);
    expect(find.text('有未导出的编辑'), findsNothing);
    expect(browser.decoded, <String>[_a], reason: 'leaving edit does not re-decode the original through the browser');
  });

  testWidgets('crop owns Esc first; drag handle updates preview and Enter applies exact integer crop; undo keeps session clean', (tester) async {
    final backend = FakeViewerBackend(width: 480, height: 320);
    await _openForEdit(tester, backend: backend);
    await _enterEdit(tester);
    await clickCanvas(tester);
    await pressKey(tester, LogicalKeyboardKey.keyC);
    await waitFor(
      tester,
      () => find.byKey(const ValueKey<String>('crop-apply')).evaluate().isNotEmpty,
      reason: 'crop preview opened by C',
    );
    expect(tester.widget<EditToolbar>(find.byType(EditToolbar)).cropActive, isTrue);
    expect(find.textContaining('裁剪预览'), findsOneWidget);
    await tester.pump();

    final canvasFinder = find.byType(ImageCanvas);
    final before = tester.widget<ImageCanvas>(canvasFinder);
    final controller = before.canvas;
    final cropBefore = before.cropRect!;
    expect(cropBefore, initialCropRect(480, 320));
    final cropViewport = cropViewportRect(cropBefore, controller.imageRect, controller.imageSize);
    final origin = tester.getTopLeft(canvasFinder);
    await tester.dragFrom(origin + cropViewport.topLeft, const Offset(-20, -10));
    await tester.pump();
    final afterDrag = tester.widget<ImageCanvas>(canvasFinder);
    final expectedCrop = resizeCropRect(cropBefore, CropHandle.topLeft, const Offset(-20, -10), 480, 320);
    expect(afterDrag.cropRect!.left, closeTo(expectedCrop.left, 0.6));
    expect(afterDrag.cropRect!.top, closeTo(expectedCrop.top, 0.6));
    expect(afterDrag.cropRect!.right, closeTo(expectedCrop.right, 0.01));
    expect(afterDrag.cropRect!.bottom, closeTo(expectedCrop.bottom, 0.01));
    final pixels = integerCropRect(afterDrag.cropRect!, 480, 320);
    expect(pixels.width, lessThan(480));
    expect(pixels.height, lessThan(320));

    await clickCanvas(tester);
    // First Esc cancels only the crop preview; the edit session stays open.
    await pressKey(tester, LogicalKeyboardKey.escape);
    await waitFor(
      tester,
      () => !tester.widget<EditToolbar>(find.byType(EditToolbar)).cropActive,
      reason: 'crop cancelled by Esc',
    );
    expect(find.byType(EditToolbar), findsOneWidget);
    expect(find.byKey(const ValueKey<String>('crop-apply')), findsNothing);
    expect(find.text('尚未改动'), findsOneWidget);
    expect(backend.documents.single.calls.where((call) => call.startsWith('crop')), isEmpty);

    // Reopen, drag again and apply with Enter.
    await clickCanvas(tester);
    await pressKey(tester, LogicalKeyboardKey.keyC);
    await waitFor(tester, () => find.byKey(const ValueKey<String>('crop-apply')).evaluate().isNotEmpty, reason: 'crop reopen');
    await tester.pump();
    final before2 = tester.widget<ImageCanvas>(canvasFinder);
    final vp2 = cropViewportRect(before2.cropRect!, controller.imageRect, controller.imageSize);
    await tester.dragFrom(tester.getTopLeft(canvasFinder) + vp2.topLeft, const Offset(-20, -10));
    await tester.pump();
    final pixels2 = integerCropRect(tester.widget<ImageCanvas>(canvasFinder).cropRect!, 480, 320);
    await pressKey(tester, LogicalKeyboardKey.enter);
    final expectedDims = '${pixels2.width} × ${pixels2.height}';
    await waitFor(
      tester,
      () => find.text(expectedDims).evaluate().isNotEmpty && find.byKey(const ValueKey<String>('crop-apply')).evaluate().isEmpty,
      reason: 'crop applied with Enter to $expectedDims',
    );
    await drainRealAsync(tester, cycles: 3);
    expect(find.text('有未导出的编辑'), findsOneWidget);
    expect(backend.documents.single.calls, contains('crop:${pixels2.x},${pixels2.y},${pixels2.width},${pixels2.height}'));
    expect(tester.widget<ImageCanvas>(find.byType(ImageCanvas)).image!.width, pixels2.width);

    await tapFinder(tester, find.byKey(const ValueKey<String>('edit-undo')));
    await waitFor(tester, () => find.text('480 × 320').evaluate().isNotEmpty, reason: 'undo crop');
    await drainRealAsync(tester, cycles: 2);
    expect(find.text('尚未改动'), findsOneWidget);
  });

  testWidgets('save copy: format cancel/path cancel keep edits; original path conflict fails safely; successful copy exits edit and leaves original untouched', (tester) async {
    final temp = Directory.systemTemp.createTempSync('lumaleaf-viewer-save-');
    addTearDown(() {
      if (temp.existsSync()) temp.deleteSync(recursive: true);
    });
    final target = p.join(temp.path, 'saved-copy.png');
    final backend = FakeViewerBackend(width: 480, height: 320);
    final queue = <String?>[null, r'C:\pics\a.png', target];
    final saveCalls = <String>[];
    final browser = FakeBrowserEngine(frames: {_a: fakeFrame(width: 480, height: 320)});
    await pumpViewer(
      tester,
      browser: browser,
      editBackend: backend,
      initialPaths: const <String>[_a],
      pickSavePath: (String suggestedName, List<String> extensions) async {
        saveCalls.add('$suggestedName|${extensions.join(',')}');
        return queue.removeAt(0);
      },
    );
    await _enterEdit(tester);
    await tapFinder(tester, find.byKey(const ValueKey<String>('edit-rotate-right')));
    await waitFor(tester, () => find.text('320 × 480').evaluate().isNotEmpty, reason: 'edited before save');
    await drainRealAsync(tester, cycles: 2);

    // Cancel the format dialog: no file dialog, edit stays dirty.
    await tapFinder(tester, find.byKey(const ValueKey<String>('edit-save-copy')));
    await waitFor(tester, () => find.text('另存副本').evaluate().isNotEmpty, reason: 'save format dialog');
    await tester.tap(find.text('取消'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(saveCalls, isEmpty);
    expect(find.byType(EditToolbar), findsOneWidget);
    expect(find.text('有未导出的编辑'), findsOneWidget);

    // Save path dialog cancelled: still dirty, no file produced.
    await tapFinder(tester, find.byKey(const ValueKey<String>('edit-save-copy')));
    await waitFor(tester, () => find.text('另存副本').evaluate().isNotEmpty, reason: 'save format dialog 2');
    await tester.tap(find.text('选择保存位置…'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    await waitFor(tester, () => find.textContaining('已取消另存').evaluate().isNotEmpty, reason: 'cancelled path notice');
    expect(find.byType(EditToolbar), findsOneWidget);
    expect(find.text('有未导出的编辑'), findsOneWidget);
    expect(saveCalls, hasLength(1));
    expect(saveCalls.single, 'a-edited.png|png');

    // Same path as the opened original: protected and still editing.
    await tapFinder(tester, find.byKey(const ValueKey<String>('edit-save-copy')));
    await waitFor(tester, () => find.text('另存副本').evaluate().isNotEmpty, reason: 'save format dialog 3');
    await tester.tap(find.text('选择保存位置…'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    await waitFor(tester, () => find.textContaining('另存失败').evaluate().isNotEmpty, reason: 'original-path conflict feedback');
    expect(find.byType(EditToolbar), findsOneWidget);
    expect(find.text('有未导出的编辑'), findsOneWidget);
    expect(File(r'C:\pics\a.png').existsSync(), isFalse, reason: 'the test fake original path is never created/written');
    await drainRealAsync(tester, cycles: 3);
    expect(backend.documents.single.closed, isFalse);

    // Ctrl+S opens the same save flow; a fresh destination succeeds.
    await pressKey(tester, LogicalKeyboardKey.keyS, ctrl: true);
    await waitFor(tester, () => find.text('另存副本').evaluate().isNotEmpty, reason: 'save format dialog via Ctrl+S');
    await tester.tap(find.text('选择保存位置…'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    await waitFor(
      tester,
      () => File(target).existsSync() && find.byType(EditToolbar).evaluate().isEmpty,
      timeout: const Duration(seconds: 8),
      reason: 'successful copy exits edit',
    );
    await drainRealAsync(tester, cycles: 4);
    expect(saveCalls, hasLength(3));
    expect(saveCalls[2], 'a-edited.png|png');
    expect(File(target).existsSync(), isTrue);
    expect(File(target).lengthSync(), greaterThan(0));
    expect(find.byType(ViewerBottomBar), findsOneWidget);
    expect(find.text('480 × 320'), findsOneWidget, reason: 'viewer returns to original bytes/dimensions after saving a copy');
    expect(tester.widget<ImageCanvas>(find.byType(ImageCanvas)).image!.width, 480);
    expect(find.textContaining('已另存为 saved-copy.png'), findsOneWidget);
    expect(backend.documents.single.closed, isTrue);
  });

  testWidgets('project edit exposes real layer menu; copy selected layer shares resource; grayscale applies to the chosen instance only', (tester) async {
    final backend = FakeViewerBackend(width: 200, height: 120, source: ViewerSourceFormat.qwir);
    final frame = fakeFrame(width: 200, height: 120, source: ViewerSourceFormat.qwir);
    final browser = FakeBrowserEngine(frames: {_a: frame});
    await pumpViewer(
      tester,
      size: const Size(900, 600),
      browser: browser,
      editBackend: backend,
      initialPaths: const <String>[_a],
    );
    await clickCanvas(tester);
    await pressKey(tester, LogicalKeyboardKey.keyE);
    await waitFor(
      tester,
      () =>
          find.byType(EditToolbar).evaluate().isNotEmpty &&
          tester.widget<EditToolbar>(find.byType(EditToolbar)).dimensionsLabel == '200 × 120',
      reason: 'project edit session',
    );
    await drainRealAsync(tester, cycles: 3);
    expect(find.byKey(const ValueKey<String>('edit-layers')), findsOneWidget);
    expect(find.text('图层 1'), findsOneWidget);
    expect(tester.takeException(), isNull, reason: 'project edit toolbar fits the minimum window width');

    Future<void> openLayers() async {
      await tester.tap(find.byKey(const ValueKey<String>('edit-layers')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
    }

    await openLayers();
    expect(find.text('first'), findsOneWidget);
    expect(find.text('向右复制所选图层'), findsOneWidget);
    await tester.tap(find.text('向右复制所选图层'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await waitFor(tester, () => find.text('400 × 120').evaluate().isNotEmpty, reason: 'duplicated layer widens canvas');
    await drainRealAsync(tester, cycles: 3);
    expect(find.text('图层 2'), findsOneWidget);
    expect(tester.widget<EditToolbar>(find.byType(EditToolbar)).selectedLayerLabel, 'first-copy1');
    expect(backend.documents.single.calls, contains('duplicate:first'));
    expect(find.text('有未导出的编辑'), findsOneWidget);

    await openLayers();
    // Both real instances are listed; the newest was selected automatically.
    expect(find.text('first'), findsOneWidget);
    expect(find.text('first-copy1'), findsOneWidget);
    await tester.tap(find.text('first'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(tester.widget<EditToolbar>(find.byType(EditToolbar)).selectedLayerLabel, 'first');

    await tapFinder(tester, find.byKey(const ValueKey<String>('edit-grayscale')));
    await waitFor(
      tester,
      () => backend.documents.single.calls.contains('grayscale:first'),
      reason: 'grayscale selected original instance',
    );
    await drainRealAsync(tester, cycles: 2);
    expect(find.text('400 × 120'), findsOneWidget, reason: 'grayscale did not replace shared resources or change dimensions');
    await openLayers();
    expect(find.textContaining('first-gray'), findsWidgets);
    expect(find.text('first-copy1'), findsOneWidget);
    expect(backend.documents.single.calls.where((call) => call.startsWith('grayscale:')), <String>['grayscale:first']);
  });

  testWidgets('failed edit-session open returns to viewer with a clear message and keeps the original picture', (tester) async {
    final failure = const ViewerException(
      kind: ViewerFailureKind.engine,
      code: 'invalidData',
      detail: 'test.open_failed',
      message: '模拟编辑会话打开失败',
    );
    final backend = FakeViewerBackend(width: 480, height: 320, failures: <String, ViewerException>{'a.png': failure});
    final browser = FakeBrowserEngine(frames: {_a: fakeFrame(width: 480, height: 320)});
    await pumpViewer(
      tester,
      browser: browser,
      editBackend: backend,
      initialPaths: const <String>[_a],
    );
    await clickCanvas(tester);
    await pressKey(tester, LogicalKeyboardKey.keyE);
    await waitFor(
      tester,
      () => find.textContaining('无法进入编辑').evaluate().isNotEmpty,
      reason: 'edit open failure message',
    );
    await waitFor(tester, () => find.byType(EditToolbar).evaluate().isEmpty, reason: 'returned to viewer');
    expect(find.byType(ViewerBottomBar), findsOneWidget);
    expect(find.text('a.png'), findsOneWidget);
    expect(tester.widget<ImageCanvas>(find.byType(ImageCanvas)).image!.width, 480);
    expect(find.textContaining('模拟编辑会话打开失败'), findsOneWidget);
    expect(find.text('有未导出的编辑'), findsNothing);
  });

  testWidgets('resize dialog validates limits, applies a rational scale, and Ctrl+Z undo restores dimensions', (tester) async {
    final backend = FakeViewerBackend(width: 480, height: 320);
    await _openForEdit(tester, backend: backend);
    await _enterEdit(tester);
    await tapFinder(tester, find.byKey(const ValueKey<String>('edit-resize')));
    await waitFor(tester, () => find.text('调整像素尺寸').evaluate().isNotEmpty, reason: 'resize dialog');
    await tester.pump(const Duration(milliseconds: 300));
    final input = find.byKey(const ValueKey<String>('scale-percent-input'));
    expect(find.text('720 × 480 px'), findsOneWidget);
    await tester.enterText(input, '200');
    await tester.pump();
    expect(find.text('960 × 640 px'), findsOneWidget);
    await tester.tap(find.text('应用缩放'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await waitFor(tester, () => find.text('960 × 640').evaluate().isNotEmpty, reason: 'applied scale dimensions');
    await drainRealAsync(tester, cycles: 3);
    expect(find.text('调整像素尺寸'), findsNothing);
    expect(find.text('有未导出的编辑'), findsOneWidget);
    expect(backend.documents.single.calls, contains('scale:200/100'));
    expect(tester.widget<ImageCanvas>(find.byType(ImageCanvas)).image!.width, 960);

    await clickCanvas(tester);
    await pressKey(tester, LogicalKeyboardKey.keyZ, ctrl: true);
    await waitFor(tester, () => find.text('480 × 320').evaluate().isNotEmpty, reason: 'undo resize');
    await drainRealAsync(tester, cycles: 2);
    expect(find.text('尚未改动'), findsOneWidget);

    await tapFinder(tester, find.byKey(const ValueKey<String>('edit-resize')));
    await waitFor(tester, () => find.text('调整像素尺寸').evaluate().isNotEmpty, reason: 'resize dialog reopen');
    await tester.pump(const Duration(milliseconds: 300));
    await tester.enterText(find.byKey(const ValueKey<String>('scale-percent-input')), '1600');
    await tester.pump();
    expect(find.textContaining('16,777,216 像素上限'), findsOneWidget);
    expect(find.text('7680 × 5120 px'), findsOneWidget);
    // Invalid input cannot apply; the dialog and the edit session stay intact.
    await tester.tap(find.text('应用缩放'));
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.text('调整像素尺寸'), findsOneWidget);
    await tester.tap(find.text('取消'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('调整像素尺寸'), findsNothing);
    expect(find.byType(EditToolbar), findsOneWidget);
    expect(find.text('尚未改动'), findsOneWidget);
  });

  testWidgets('transparent edit result disables JPEG export in the dialog while PNG remains selectable', (tester) async {
    final backend = FakeViewerBackend(width: 480, height: 320, opaque: false);
    final browser = FakeBrowserEngine(
      frames: {_a: fakeFrame(width: 480, height: 320, opaque: false)},
    );
    await pumpViewer(
      tester,
      browser: browser,
      editBackend: backend,
      initialPaths: const <String>[_a],
    );
    await _enterEdit(tester);
    await tapFinder(tester, find.byKey(const ValueKey<String>('edit-save-copy')));
    await waitFor(tester, () => find.text('另存副本').evaluate().isNotEmpty, reason: 'export dialog for transparent edit');
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('含透明度，不可用'), findsOneWidget);
    final jpeg = find.byKey(const ValueKey<String>('export-jpeg'));
    final png = find.byKey(const ValueKey<String>('export-png'));
    expect(tester.widget<InkWell>(jpeg).onTap, isNull, reason: 'JPEG option is disabled for transparent canvas');
    expect(tester.widget<InkWell>(png).onTap, isNotNull);
    await tester.tap(jpeg, warnIfMissed: false);
    await tester.pump();
    expect(find.text('另存副本'), findsOneWidget, reason: 'disabled JPEG does not choose a format or close the dialog');
    await tester.tap(find.text('取消'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byType(EditToolbar), findsOneWidget);
    expect(find.text('尚未改动'), findsOneWidget);
  });
}
