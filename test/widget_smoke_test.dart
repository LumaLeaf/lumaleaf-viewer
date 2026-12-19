import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lumaleaf_viewer/src/app.dart';
import 'package:lumaleaf_viewer/src/models.dart';
import 'package:lumaleaf_viewer/src/persistence.dart';
import 'package:lumaleaf_viewer/src/ui/image_canvas.dart';
import 'package:lumaleaf_viewer/src/ui/viewer_screen.dart';
import 'package:lumaleaf_viewer/src/viewer_exception.dart';

import 'support/fakes.dart';

Future<void> _pumpViewer(
  WidgetTester tester, {
  required FakeViewerBackend backend,
  ViewerStore? store,
  List<String> initialPaths = const <String>[],
  bool dark = false,
  PickImageFiles? pickFiles,
  PickSavePath? pickSavePath,
}) async {
  tester.view.physicalSize = const Size(1280, 820);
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
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('home shows the LumaLeaf shell, calm copy and recents', (tester) async {
    final backend = FakeViewerBackend();
    final store = MemoryViewerStore(
      initial: ViewerStoredState(
        recents: <RecentImage>[
          RecentImage(
            path: r'C:\Pictures\meadow.png',
            title: 'meadow.png',
            width: 1600,
            height: 1000,
            source: ViewerSourceFormat.png,
            updatedAt: DateTime.now().subtract(const Duration(minutes: 5)),
          ),
        ],
      ),
    );
    await _pumpViewer(tester, backend: backend, store: store);
    expect(find.text('LumaLeaf'), findsOneWidget);
    expect(find.text('Viewer'), findsOneWidget);
    expect(find.text('最近查看'), findsOneWidget);
    expect(find.text('把图片拖到这里'), findsOneWidget);
    expect(find.text('选择图片…'), findsOneWidget);
    expect(find.text('meadow.png'), findsOneWidget);
    expect(find.textContaining('1600 × 1000 px'), findsOneWidget);
    expect(find.textContaining('不上传图片'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('picker opens a document tab and shows editor chrome', (tester) async {
    final backend = FakeViewerBackend(width: 480, height: 320);
    var picks = 0;
    await _pumpViewer(
      tester,
      backend: backend,
      pickFiles: () async {
        picks++;
        return <String>[r'C:\Pictures\garden.png'];
      },
    );
    await tester.tap(find.text('选择图片…'));
    await tester.pump();
    for (var i = 0; i < 50 && find.byType(ImageCanvas).evaluate().isEmpty; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await tester.pump(const Duration(milliseconds: 20));
    }
    await tester.pumpAndSettle();
    expect(picks, 1);
    expect(find.byType(ImageCanvas), findsOneWidget);
    expect(find.text('garden.png'), findsWidgets);
    expect(find.text('编辑'), findsOneWidget);
    expect(find.text('图层'), findsOneWidget);
    expect(find.text('原件保持不变'), findsOneWidget);
    expect(find.text('导出'), findsOneWidget);
    expect(find.textContaining('480 × 320 px'), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a failed open leaves the home intact and explains the cause', (tester) async {
    final backend = FakeViewerBackend(
      failures: const <String, ViewerException>{
        'broken': ViewerException(
          kind: ViewerFailureKind.engine,
          code: 'unsupported',
          detail: 'png.animated',
        ),
      },
    );
    await _pumpViewer(
      tester,
      backend: backend,
      initialPaths: <String>[r'C:\Pictures\broken.apng'],
    );
    expect(find.text('最近查看'), findsOneWidget);
    expect(find.textContaining('动画 PNG'), findsWidgets);
    expect(find.byType(ImageCanvas), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
