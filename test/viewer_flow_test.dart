import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lumaleaf_viewer/src/models.dart';
import 'package:lumaleaf_viewer/src/persistence.dart';
import 'package:lumaleaf_viewer/src/ui/editor_sidebar.dart';
import 'package:lumaleaf_viewer/src/ui/image_canvas.dart';
import 'package:path/path.dart' as p;

import 'support/fakes.dart';
import 'support/widget_harness.dart';

void main() {
  late Directory temp;

  setUp(() async {
    temp = await Directory.systemTemp.createTemp('lumaleaf-viewer-flow-');
  });

  tearDown(() async {
    if (await temp.exists()) await temp.delete(recursive: true);
  });

  testWidgets('rotate, undo, compare with original and export PNG', (tester) async {
    final backend = FakeViewerBackend(width: 1200, height: 800);
    final store = MemoryViewerStore();
    String? suggested;
    List<String>? requestedExtensions;
    final target = p.join(temp.path, 'hero');
    await pumpViewer(
      tester,
      backend: backend,
      store: store,
      initialPaths: <String>[r'C:\Pictures\garden.png'],
      pickSavePath: (name, extensions) async {
        suggested = name;
        requestedExtensions = extensions;
        return target;
      },
    );
    expect(find.byType(ImageCanvas), findsOneWidget);
    expect(find.text('原件未改动'), findsOneWidget);
    expect(find.text('1200 × 800 px'), findsOneWidget);

    await tapFinder(tester, find.byTooltip('向右旋转 90°'));
    await waitForEngineIdle(tester);
    final document = backend.documents.single;
    expect(document.calls, contains('rotate:1'));
    expect(find.text('800 × 1200 px'), findsOneWidget);
    expect(find.text('有未导出的更改'), findsOneWidget);
    expect(store.value.recents.first.width, 800);
    expect(store.value.recents.first.height, 1200);

    await tapFinder(tester, find.byTooltip('撤销上一步 (Ctrl+Z)'));
    await waitForEngineIdle(tester);
    expect(document.calls, contains('undo'));
    expect(find.text('1200 × 800 px'), findsOneWidget);
    expect(find.text('原件未改动'), findsOneWidget);
    expect(store.value.recents.first.width, 1200);

    await tapFinder(tester, find.byTooltip('向左旋转 90°'));
    await waitForEngineIdle(tester);
    expect(document.calls, contains('rotate:3'));
    expect(find.text('800 × 1200 px'), findsOneWidget);

    await tapFinder(tester, find.text('原图'));
    await waitForEngineIdle(tester);
    expect(document.calls, contains('original'));
    expect(find.text('正在查看原图'), findsNWidgets(2));

    await tapFinder(tester, find.text('原图'));
    await tester.pumpAndSettle();
    expect(find.text('正在查看原图'), findsNothing);
    expect(find.text('有未导出的更改'), findsOneWidget);

    await tapFinder(tester, find.text('导出'));
    await tester.pumpAndSettle();
    expect(find.text('导出图片'), findsOneWidget);
    expect(find.text('PNG · 无损画布'), findsOneWidget);
    expect(find.text('JPEG · 有损压缩'), findsOneWidget);
    expect(find.text('QWIR · 文本工程'), findsOneWidget);
    expect(find.text('QWB · 二进制工程'), findsOneWidget);

    await tapFinder(tester, find.text('选择保存位置…'));
    await waitFor(
      tester,
      () => document.calls.contains('encode:png'),
      reason: 'PNG encode',
    );
    await waitForEngineIdle(tester);
    expect(suggested, 'garden-viewer.png');
    expect(requestedExtensions, <String>['png']);
    final saved = File(p.join(temp.path, 'hero.png'));
    expect(saved.existsSync(), isTrue);
    final savedBytes = await tester.runAsync(saved.readAsBytes);
    expect(savedBytes, utf8.encode('fake-png'));
    expect(find.text('已导出 hero.png'), findsWidgets);
    expect(find.text('有未导出的更改'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('scale dialog rejects exceedances and applies a rational scale', (tester) async {
    final backend = FakeViewerBackend(width: 1000, height: 800);
    await pumpViewer(
      tester,
      backend: backend,
      initialPaths: <String>[r'C:\Pictures\field.png'],
    );
    await tapFinder(tester, find.text('调整像素尺寸'));
    await tester.pumpAndSettle();
    expect(find.text('调整像素尺寸'), findsNWidgets(2));
    expect(find.text('1500 × 1200 px'), findsOneWidget);
    final field = find.byType(TextField);
    expect(field, findsOneWidget);
    await tester.enterText(field, '900');
    await tester.pump();
    expect(find.textContaining('超过单边 8192 px'), findsOneWidget);
    final applyButton = tester.widget<FilledButton>(
      find.widgetWithText(FilledButton, '应用缩放'),
    );
    expect(applyButton.onPressed, isNull);

    await tapFinder(tester, find.text('200%'));
    await tester.pump();
    expect(find.text('2000 × 1600 px'), findsOneWidget);
    final enabledButton = tester.widget<FilledButton>(
      find.widgetWithText(FilledButton, '应用缩放'),
    );
    expect(enabledButton.onPressed, isNotNull);
    await tapFinder(tester, find.text('应用缩放'));
    await waitFor(
      tester,
      () => backend.documents.single.calls.any((call) => call.startsWith('scale:')),
      reason: 'scale call',
    );
    await waitForEngineIdle(tester);
    expect(backend.documents.single.calls, contains('scale:200/100'));
    expect(find.text('2000 × 1600 px'), findsOneWidget);
    expect(find.text('有未导出的更改'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('crop mode cancels with Escape and applies an exact pixel crop', (tester) async {
    final backend = FakeViewerBackend(width: 1000, height: 800);
    await pumpViewer(
      tester,
      backend: backend,
      initialPaths: <String>[r'C:\Pictures\field.png'],
    );
    await tapFinder(tester, find.byTooltip('裁剪画布'));
    await tester.pumpAndSettle();
    expect(find.text('裁剪模式 · 拖动选区或边缘'), findsOneWidget);
    expect(find.text('裁剪输出'), findsOneWidget);
    expect(find.text('872 × 672 px'), findsOneWidget);
    expect(find.textContaining('裁剪 872 × 672 px'), findsOneWidget);

    await pressKey(tester, LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.text('裁剪模式 · 拖动选区或边缘'), findsNothing);
    expect(find.text('调整像素尺寸'), findsOneWidget);

    await tapFinder(tester, find.byTooltip('裁剪画布'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('应用裁剪').last);
    await tester.tap(find.text('应用裁剪').last);
    await tester.pump();
    await waitFor(
      tester,
      () => backend.documents.single.calls.any((call) => call.startsWith('crop:')),
      reason: 'crop call',
    );
    await waitForEngineIdle(tester);
    expect(backend.documents.single.calls, contains('crop:64,64,872,672'));
    expect(find.text('裁剪模式 · 拖动选区或边缘'), findsNothing);
    expect(find.text('872 × 672 px'), findsOneWidget);
    expect(find.text('有未导出的更改'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('duplicate shares a resource and grayscale rebinds only the selected instance', (tester) async {
    final backend = FakeViewerBackend(width: 640, height: 400);
    await pumpViewer(
      tester,
      backend: backend,
      initialPaths: <String>[r'C:\Pictures\layers.png'],
    );
    await tapFinder(tester, find.text('向右复制图层'));
    await waitFor(
      tester,
      () => backend.documents.single.calls.contains('duplicate:first'),
      reason: 'duplicate call',
    );
    await waitForEngineIdle(tester);
    expect(find.text('1280 × 400 px'), findsOneWidget);
    expect(find.text('first-copy1'), findsOneWidget);
    expect(find.textContaining('source · (640, 0)'), findsOneWidget);

    await tapFinder(tester, find.text('first'));
    await tester.pump();
    await tapFinder(tester, find.text('灰度所选图层'));
    await waitFor(
      tester,
      () => backend.documents.single.calls.contains('grayscale:first'),
      reason: 'grayscale call',
    );
    await waitForEngineIdle(tester);
    expect(find.textContaining('first-gray · (0, 0)'), findsOneWidget);
    expect(find.text('有未导出的更改'), findsOneWidget);

    await tapFinder(tester, find.byTooltip('更多'));
    await tester.pumpAndSettle();
    await tapFinder(tester, find.text('图片属性与诊断'));
    await tester.pumpAndSettle();
    expect(find.text('图片属性与诊断'), findsOneWidget);
    expect(find.text('0.2.0 · ABI 1'), findsOneWidget);
    expect(find.text('fake/quirewise_image_sdk.dll'), findsOneWidget);
    expect(find.textContaining('#1  first → first-gray @ (0, 0)'), findsOneWidget);
    await tapFinder(tester, find.text('完成'));
    await tester.pumpAndSettle();
    expect(find.text('图片属性与诊断'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('zoom shortcuts, focus mode, and the shortcuts dialog work', (tester) async {
    final backend = FakeViewerBackend(width: 1200, height: 800);
    await pumpViewer(
      tester,
      backend: backend,
      initialPaths: <String>[r'C:\Pictures\garden.png'],
    );
    expect(find.text('81.3%'), findsOneWidget);

    await pressKey(tester, LogicalKeyboardKey.digit1, ctrl: true);
    await tester.pumpAndSettle();
    expect(find.text('100%'), findsWidgets);

    await pressKey(tester, LogicalKeyboardKey.equal, ctrl: true);
    await tester.pumpAndSettle();
    expect(find.text('125%'), findsOneWidget);

    await pressKey(tester, LogicalKeyboardKey.minus, ctrl: true);
    await tester.pumpAndSettle();
    expect(find.text('100%'), findsWidgets);

    await pressKey(tester, LogicalKeyboardKey.digit0, ctrl: true);
    await tester.pumpAndSettle();
    expect(find.text('81.3%'), findsOneWidget);

    await pressKey(tester, LogicalKeyboardKey.f11);
    await tester.pumpAndSettle();
    expect(find.byType(EditorSidebar), findsNothing);
    expect(find.text('Esc 退出'), findsOneWidget);
    expect(find.byTooltip('更多'), findsNothing);

    await pressKey(tester, LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.byType(EditorSidebar), findsOneWidget);
    expect(find.text('Esc 退出'), findsNothing);

    await pressKey(tester, LogicalKeyboardKey.f1);
    await tester.pumpAndSettle();
    expect(find.text('键盘快捷键'), findsOneWidget);
    expect(find.text('围绕指针缩放'), findsOneWidget);
    expect(find.text('恢复刚关闭的标签'), findsOneWidget);
    await tapFinder(tester, find.text('知道了'));
    await tester.pumpAndSettle();
    expect(find.text('键盘快捷键'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('settings show the loaded engine and persist the dark theme', (tester) async {
    final backend = FakeViewerBackend(width: 640, height: 400);
    final store = MemoryViewerStore();
    await pumpViewer(
      tester,
      backend: backend,
      store: store,
      initialPaths: <String>[r'C:\Pictures\garden.png'],
    );
    await tapFinder(tester, find.byTooltip('主页'));
    await tester.pumpAndSettle();
    expect(find.text('最近查看'), findsOneWidget);

    await tapFinder(tester, find.byTooltip('设置与快捷键'));
    await tester.pumpAndSettle();
    expect(find.text('设置'), findsOneWidget);
    expect(find.text('Quirewise Image SDK'), findsOneWidget);
    expect(find.text('0.2.0 · ABI 1'), findsOneWidget);
    expect(find.textContaining('内存设置'), findsOneWidget);

    await tapFinder(tester, find.text('深色'));
    await tester.pumpAndSettle();
    expect(store.value.dark, isTrue);
    await tapFinder(tester, find.text('完成'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('切换到浅色外观'), findsOneWidget);
    expect(store.value.dark, isTrue);
    expect(tester.takeException(), isNull);
  });

  testWidgets('tabs cycle, dirty close asks first, and Ctrl+Shift+T reopens', (tester) async {
    final sourcePath = p.join(temp.path, 'original.png');
    await tester.runAsync(
      () => File(sourcePath).writeAsString('source-original'),
    );
    final backend = FakeViewerBackend(width: 480, height: 320);
    await pumpViewer(
      tester,
      backend: backend,
      initialPaths: <String>[sourcePath, r'C:\Pictures\second.png'],
    );
    expect(backend.documents, hasLength(2));
    expect(find.byType(ImageCanvas), findsOneWidget);
    expect(find.text('second.png'), findsNWidgets(2));
    expect(find.text('original.png'), findsOneWidget);

    await pressKey(tester, LogicalKeyboardKey.tab, ctrl: true);
    await tester.pumpAndSettle();
    expect(find.text('original.png'), findsNWidgets(2));
    expect(find.text('second.png'), findsOneWidget);

    await tapFinder(tester, find.byTooltip('向右旋转 90°'));
    await waitForEngineIdle(tester);
    expect(find.text('有未导出的更改'), findsOneWidget);

    final originalClose = find.byTooltip('关闭标签').first;
    await tapFinder(tester, originalClose);
    await tester.pumpAndSettle();
    expect(find.text('关闭前要导出吗？'), findsOneWidget);
    await tapFinder(tester, find.text('取消'));
    await tester.pumpAndSettle();
    expect(find.text('关闭前要导出吗？'), findsNothing);
    expect(find.text('有未导出的更改'), findsOneWidget);

    await tapFinder(tester, find.byTooltip('关闭标签').first);
    await tester.pumpAndSettle();
    await tapFinder(tester, find.text('放弃更改'));
    await tester.pumpAndSettle();
    expect(find.text('original.png'), findsNothing);
    expect(find.text('有未导出的更改'), findsNothing);
    expect(backend.documents.first.closed, isTrue);
    expect(
      await tester.runAsync(() => File(sourcePath).readAsString()),
      'source-original',
    );

    await pressKey(tester, LogicalKeyboardKey.keyT, ctrl: true, shift: true);
    await waitFor(
      tester,
      () => backend.documents.length == 3 && backend.documents.last.editDepth == 0,
      reason: 'reopened tab',
    );
    await drainRealAsync(tester, cycles: 20);
    await tester.pumpAndSettle();
    expect(find.text('original.png'), findsNWidgets(2));
    expect(backend.documents, hasLength(3));
    expect(
      await tester.runAsync(() => File(sourcePath).readAsString()),
      'source-original',
    );

    await tapFinder(tester, find.byTooltip('关闭标签').last);
    await tester.pumpAndSettle();
    expect(find.text('关闭前要导出吗？'), findsNothing);
    expect(find.text('original.png'), findsNothing);
    expect(find.text('second.png'), findsNWidgets(2));
    expect(tester.takeException(), isNull);
  });

  testWidgets('home search filters recents and opening one records it', (tester) async {
    final now = DateTime(2026, 12, 19, 12);
    final store = MemoryViewerStore(
      initial: ViewerStoredState(
        recents: <RecentImage>[
          RecentImage(
            path: r'C:\Pictures\meadow.png',
            title: 'meadow.png',
            width: 1600,
            height: 1000,
            source: ViewerSourceFormat.png,
            updatedAt: now.subtract(const Duration(minutes: 4)),
          ),
          RecentImage(
            path: r'C:\Pictures\ocean.jpg',
            title: 'ocean.jpg',
            width: 2048,
            height: 1365,
            source: ViewerSourceFormat.jpeg,
            updatedAt: now.subtract(const Duration(hours: 2)),
          ),
        ],
      ),
    );
    final backend = FakeViewerBackend(width: 640, height: 400);
    await pumpViewer(tester, backend: backend, store: store, now: () => now);
    expect(find.text('meadow.png'), findsOneWidget);
    expect(find.text('ocean.jpg'), findsOneWidget);

    await pressKey(tester, LogicalKeyboardKey.keyK, ctrl: true);
    await tester.pumpAndSettle();
    expect(find.byType(TextField), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'ocean');
    await tester.pump();
    expect(find.text('meadow.png'), findsNothing);
    expect(find.text('ocean.jpg'), findsOneWidget);

    await tapFinder(tester, find.text('ocean.jpg'));
    await waitFor(
      tester,
      () => backend.documents.isNotEmpty && backend.documents.last.calls.isEmpty,
      reason: 'document opened from recents',
    );
    await drainRealAsync(tester, cycles: 30);
    await tester.pumpAndSettle();
    expect(find.byType(ImageCanvas), findsOneWidget);
    expect(backend.events, contains(r'open:C:\Pictures\ocean.jpg'));
    expect(store.value.recents.first.title, 'ocean.jpg');
    expect(store.value.recents.first.updatedAt, now);
    expect(store.value.recents, hasLength(2));
    expect(tester.takeException(), isNull);
  });

  testWidgets('export refuses to overwrite the opened original', (tester) async {
    final sourcePath = p.join(temp.path, 'sample.png');
    await tester.runAsync(
      () => File(sourcePath).writeAsString('opened-original-bytes'),
    );
    final backend = FakeViewerBackend(width: 320, height: 200);
    await pumpViewer(
      tester,
      backend: backend,
      initialPaths: <String>[sourcePath],
      pickSavePath: (_, _) async => sourcePath,
    );
    await tapFinder(tester, find.text('导出'));
    await tester.pumpAndSettle();
    await tapFinder(tester, find.text('选择保存位置…'));
    await waitFor(
      tester,
      () => find.textContaining('为保护原件').evaluate().isNotEmpty,
      reason: 'original path protection message',
    );
    await tester.pumpAndSettle();
    expect(
      await tester.runAsync(() => File(sourcePath).readAsString()),
      'opened-original-bytes',
    );
    expect(
      backend.documents.single.calls.where((call) => call.startsWith('encode:')),
      isEmpty,
    );
    expect(find.text('导出图片'), findsNothing);
  });

  testWidgets('transparent canvases cannot select JPEG export', (tester) async {
    final backend = FakeViewerBackend(width: 320, height: 200, opaque: false);
    final target = p.join(temp.path, 'alpha-out');
    await pumpViewer(
      tester,
      backend: backend,
      initialPaths: <String>[r'C:\Pictures\alpha.png'],
      pickSavePath: (_, _) async => target,
    );
    await tapFinder(tester, find.text('导出'));
    await tester.pumpAndSettle();
    expect(find.textContaining('包含透明或半透明像素'), findsOneWidget);
    expect(find.textContaining('仅在不含透明像素时可用'), findsOneWidget);
    await tapFinder(tester, find.text('JPEG · 有损压缩'));
    await tester.pump();
    await tapFinder(tester, find.text('选择保存位置…'));
    await waitFor(
      tester,
      () => backend.documents.single.calls.contains('encode:png'),
      reason: 'PNG fallback export',
    );
    await waitForEngineIdle(tester);
    expect(backend.documents.single.calls, isNot(contains('encode:jpeg')));
    final output = File(p.join(temp.path, 'alpha-out.png'));
    expect(output.existsSync(), isTrue);
    expect(
      await tester.runAsync(output.readAsBytes),
      utf8.encode('fake-png'),
    );
    expect(find.text('已导出 alpha-out.png'), findsWidgets);
  });

  testWidgets('the shell stays usable at the minimum window size', (tester) async {
    final backend = FakeViewerBackend(width: 480, height: 320);
    await pumpViewer(
      tester,
      backend: backend,
      initialPaths: <String>[r'C:\Pictures\garden.png'],
      size: const Size(900, 600),
    );
    expect(tester.takeException(), isNull);
    expect(find.byType(ImageCanvas), findsOneWidget);
    expect(find.byType(EditorSidebar), findsOneWidget);
    await tapFinder(tester, find.byTooltip('裁剪画布'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await tapFinder(tester, find.text('取消').last);
    await tester.pumpAndSettle();
    expect(find.text('裁剪模式 · 拖动选区或边缘'), findsNothing);

    await tapFinder(tester, find.byTooltip('主页'));
    await tester.pumpAndSettle();
    expect(find.text('把图片拖到这里'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
