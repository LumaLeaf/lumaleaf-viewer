import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lumaleaf_viewer/src/app.dart';
import 'package:lumaleaf_viewer/src/engine/real_engine.dart';
import 'package:lumaleaf_viewer/src/models.dart';
import 'package:lumaleaf_viewer/src/persistence.dart';
import 'package:lumaleaf_viewer/src/ui/image_canvas.dart';
import 'package:path/path.dart' as p;

import 'support/fakes.dart';
import 'support/widget_harness.dart';

const _fontDir = r'C:\Windows\Fonts';
const _design = Size(1440, 900);
final _clock = DateTime(2026, 12, 19, 10);

String _libraryPath() {
  final override = Platform.environment['LUMALEAF_VIEWER_QWI_LIBRARY'];
  if (override != null && override.trim().isNotEmpty) return override;
  return p.join(
    Directory.current.path,
    'third_party',
    'quirewise',
    'quirewise_image_sdk.dll',
  );
}

Future<void> _loadFont(String family, List<String> files) async {
  final loader = FontLoader(family);
  var loaded = false;
  for (final name in files) {
    final file = File(p.join(_fontDir, name));
    if (!file.existsSync()) continue;
    try {
      final bytes = file.readAsBytesSync();
      loader.addFont(Future.value(ByteData.view(bytes.buffer)));
      loaded = true;
    } catch (_) {
      // A missing optional family is handled by the text fallback chain.
    }
  }
  if (!loaded) return;
  try {
    await loader.load();
  } catch (_) {
    // Font collections that Flutter cannot load fall through to Deng.
  }
}

Future<void> _loadFonts() async {
  await _loadFont('Segoe UI', <String>[
    'segoeui.ttf',
    'segoeuib.ttf',
    'seguisb.ttf',
    'segoeuisl.ttf',
  ]);
  await _loadFont('Microsoft YaHei UI', <String>['msyh.ttc', 'msyhbd.ttc']);
  await _loadFont('Microsoft YaHei', <String>['msyh.ttc', 'msyhbd.ttc']);
  await _loadFont('Deng', <String>['Deng.ttf', 'Dengb.ttf', 'Dengl.ttf']);
  await _loadFont('Consolas', <String>['consola.ttf', 'consolab.ttf']);
  final candidates = <String>[
    if (Platform.environment['FLUTTER_ROOT'] != null)
      p.join(
        Platform.environment['FLUTTER_ROOT']!,
        'bin',
        'cache',
        'artifacts',
        'material_fonts',
        'materialicons-regular.otf',
      ),
  ];
  var directory = File(Platform.resolvedExecutable).parent;
  for (var i = 0; i < 8; i++) {
    candidates.add(
      p.join(
        directory.path,
        'cache',
        'artifacts',
        'material_fonts',
        'materialicons-regular.otf',
      ),
    );
    if (directory.parent.path == directory.path) break;
    directory = directory.parent;
  }
  for (final path in candidates) {
    final file = File(path);
    if (!file.existsSync()) continue;
    final bytes = file.readAsBytesSync();
    final loader = FontLoader('MaterialIcons')
      ..addFont(Future.value(ByteData.view(bytes.buffer)));
    await loader.load();
    break;
  }
}

Future<void> _setView(WidgetTester tester) async {
  tester.view.physicalSize = _design;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
}

Future<void> _capture(WidgetTester tester, GlobalKey key, String name) async {
  final boundary =
      key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
  await tester.runAsync(() async {
    final image = await boundary.toImage(pixelRatio: 2.0);
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();
    final file = File(p.join(Directory.current.path, 'docs', 'images', '$name.png'));
    await file.parent.create(recursive: true);
    await file.writeAsBytes(data!.buffer.asUint8List(), flush: true);
  });
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(_loadFonts);

  testWidgets('capture home, editor, crop and dark stills', (tester) async {
    await _setView(tester);
    final key = GlobalKey();
    final store = MemoryViewerStore(
      initial: ViewerStoredState(
        recents: <RecentImage>[
          RecentImage(
            path: r'Pictures\strelitzia.png',
            title: 'strelitzia.png',
            width: 1600,
            height: 1000,
            source: ViewerSourceFormat.png,
            updatedAt: _clock.subtract(const Duration(minutes: 4)),
          ),
          RecentImage(
            path: r'Pictures\alpha-bloom.png',
            title: 'alpha-bloom.png',
            width: 1200,
            height: 900,
            source: ViewerSourceFormat.png,
            updatedAt: _clock.subtract(const Duration(hours: 2)),
          ),
          RecentImage(
            path: r'Pictures\coast-study.jpg',
            title: 'coast-study.jpg',
            width: 2400,
            height: 1600,
            source: ViewerSourceFormat.jpeg,
            updatedAt: _clock.subtract(const Duration(days: 1)),
          ),
        ],
      ),
    );
    await tester.pumpWidget(
      RepaintBoundary(
        key: key,
        child: ViewerApp(
          backend: FakeViewerBackend(),
          store: store,
          enableDrop: false,
          now: () => _clock,
        ),
      ),
    );
    await drainRealAsync(tester, cycles: 12);
    await tester.pumpAndSettle();
    expect(find.text('strelitzia.png'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await _capture(tester, key, 'viewer-home');

    final previewKey = GlobalKey();
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
    final backend = IsolateViewerBackend(libraryPath: _libraryPath());
    final sample = p.join(
      Directory.current.path,
      'docs',
      'samples',
      'strelitzia.png',
    );
    await tester.pumpWidget(
      RepaintBoundary(
        key: previewKey,
        child: ViewerApp(
          backend: backend,
          store: MemoryViewerStore(),
          initialPaths: <String>[sample],
          enableDrop: false,
          now: () => _clock,
        ),
      ),
    );
    await drainRealAsync(tester, cycles: 4);
    await waitFor(
      tester,
      () =>
          find.byType(ImageCanvas).evaluate().isNotEmpty &&
          find.byType(CircularProgressIndicator).evaluate().isEmpty,
      timeout: const Duration(seconds: 20),
      reason: 'real sample image to open',
    );
    await drainRealAsync(tester, cycles: 8);
    await tester.pumpAndSettle();
    expect(find.text('1600 × 1000 px'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await _capture(tester, previewKey, 'viewer-editor');

    await tapFinder(tester, find.byTooltip('裁剪画布'));
    await tester.pumpAndSettle();
    expect(find.text('裁剪模式 · 拖动选区或边缘'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await _capture(tester, previewKey, 'viewer-crop');

    await pressKey(tester, LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.text('裁剪模式 · 拖动选区或边缘'), findsNothing);

    await tapFinder(tester, find.byTooltip('切换到深色外观'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('切换到浅色外观'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await _capture(tester, previewKey, 'viewer-dark');

    await tester.pumpWidget(const SizedBox.shrink());
    await drainRealAsync(tester, cycles: 25);
    await backend.dispose();
  });
}
