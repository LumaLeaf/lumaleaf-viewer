import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lumaleaf_viewer/src/ui/image_canvas.dart';
import 'package:lumaleaf_viewer/src/ui/viewer_widgets.dart';

import 'support/browser_fakes.dart';
import 'support/widget_harness.dart';

const _a = r'C:\pics\a.png';
const _b = r'C:\pics\b.png';
const _c = r'C:\pics\c.png';

Future<void> _waitText(WidgetTester tester, String text) async {
  await waitFor(
    tester,
    () => find.text(text).evaluate().isNotEmpty,
    reason: 'text "$text"',
  );
}

void main() {
  testWidgets('fit, 1:1 and Ctrl shortcuts update physical zoom, readout and active states without changing the file', (tester) async {
    final browser = FakeBrowserEngine(frames: {_a: fakeFrame(width: 1600, height: 1000)});
    await pumpViewer(
      tester,
      size: const Size(1280, 820),
      browser: browser,
      initialPaths: const <String>[_a],
    );
    final finder = find.byType(ImageCanvas);
    final controller = tester.widget<ImageCanvas>(finder).canvas;
    expect(controller.zoom, closeTo(0.744, 1e-9));
    expect(controller.fitted, isTrue);
    expect(find.text('74.4%'), findsOneWidget);
    expect(tester.widget<ViewerIconButton>(find.byKey(const ValueKey<String>('footer-fit'))).active, isTrue);
    expect(tester.widget<ViewerTextButton>(find.byKey(const ValueKey<String>('footer-actual'))).active, isFalse);

    await clickCanvas(tester);
    await pressKey(tester, LogicalKeyboardKey.digit1, ctrl: true);
    await tester.pump();
    expect(controller.zoom, 1.0);
    expect(controller.isActual, isTrue);
    expect(find.text('100%'), findsOneWidget);
    expect(tester.widget<ViewerTextButton>(find.byKey(const ValueKey<String>('footer-actual'))).active, isTrue);
    expect(tester.widget<ViewerIconButton>(find.byKey(const ValueKey<String>('footer-fit'))).active, isFalse);
    expect(find.text(_a.contains('a.png') ? 'a.png' : ''), findsOneWidget);
    expect(browser.decoded, <String>[_a], reason: 'zoom changes never decode or mutate the original again');

    await pressKey(tester, LogicalKeyboardKey.digit0, ctrl: true);
    await tester.pump();
    expect(controller.fitted, isTrue);
    expect(controller.zoom, closeTo(0.744, 1e-9));
    expect(find.text('74.4%'), findsOneWidget);
    await pressKey(tester, LogicalKeyboardKey.equal, ctrl: true);
    await tester.pump();
    expect(controller.zoom, closeTo(0.93, 1e-9));
    expect(controller.fitted, isFalse);
    expect(find.text('93%'), findsOneWidget);
    await pressKey(tester, LogicalKeyboardKey.minus, ctrl: true);
    await tester.pump();
    expect(controller.zoom, closeTo(0.744, 1e-9));
    expect(find.text('74.4%'), findsOneWidget);
  });

  testWidgets('zoom preset menu and custom percentage apply exact ratios and reject out-of-range input', (tester) async {
    final browser = FakeBrowserEngine(frames: {_a: fakeFrame(width: 1600, height: 1000)});
    await pumpViewer(
      tester,
      size: const Size(1280, 820),
      browser: browser,
      initialPaths: const <String>[_a],
    );
    final controller = tester.widget<ImageCanvas>(find.byType(ImageCanvas)).canvas;
    Future<void> openMenu() async {
      await tester.tap(find.byKey(const ValueKey<String>('footer-zoom-menu')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
    }

    await openMenu();
    expect(find.text('200%'), findsOneWidget);
    expect(find.text('自定义比例…'), findsOneWidget);
    await tester.tap(find.text('200%'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    expect(controller.zoom, closeTo(2.0, 1e-9));
    expect(find.text('200%'), findsOneWidget);

    await openMenu();
    await tester.tap(find.text('自定义比例…'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    expect(find.text('自定义缩放比例'), findsOneWidget);
    final input = find.byKey(const ValueKey<String>('custom-zoom-input'));
    await tester.enterText(input, '9999');
    await tester.pump();
    expect(find.textContaining('缩放范围是 2%–3200%'), findsOneWidget);
    // Applying is disabled for invalid input; the dialog stays open.
    await tester.tap(find.text('应用比例'));
    await tester.pump();
    expect(find.text('自定义缩放比例'), findsOneWidget);
    await tester.enterText(input, '150');
    await tester.pump();
    await tester.tap(find.text('应用比例'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    expect(find.text('自定义缩放比例'), findsNothing);
    expect(controller.zoom, closeTo(1.5, 1e-9));
    expect(find.text('150%'), findsOneWidget);

    await openMenu();
    await tester.tap(find.text('自定义比例…'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    await tester.enterText(find.byKey(const ValueKey<String>('custom-zoom-input')), '62.5');
    await tester.pump();
    await tester.tap(find.text('应用比例'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    expect(controller.zoom, closeTo(0.625, 1e-9));
    expect(find.text('62.5%'), findsOneWidget);
  });

  testWidgets('focused slider owns arrow/Home/End keys instead of flipping images; Esc returns focus to the viewer', (tester) async {
    final browser = FakeBrowserEngine(
      frames: {
        _a: fakeFrame(width: 1600, height: 1000),
        _b: fakeFrame(width: 800, height: 600),
        _c: fakeFrame(width: 400, height: 300),
      },
    );
    await pumpViewer(
      tester,
      size: const Size(1280, 820),
      browser: browser,
      initialPaths: const <String>[_a, _b, _c],
    );
    await clickCanvas(tester);
    await pressKey(tester, LogicalKeyboardKey.arrowRight);
    await _waitText(tester, 'b.png');
    expect(find.text('2 / 3'), findsOneWidget);
    final controller = tester.widget<ImageCanvas>(find.byType(ImageCanvas)).canvas;
    expect(controller.zoom, 1.0, reason: '800x600 image fits at 100% physical');
    final slider = tester.widget<Slider>(find.byKey(const ValueKey<String>('zoom-slider')));
    final sliderFocus = slider.focusNode!;
    sliderFocus.requestFocus();
    await tester.pump();
    expect(tester.binding.focusManager.primaryFocus, same(sliderFocus));

    final beforeSliderValue = tester.widget<Slider>(find.byKey(const ValueKey<String>('zoom-slider'))).value;
    await pressKey(tester, LogicalKeyboardKey.arrowLeft);
    await tester.pump();
    final afterSliderValue = tester.widget<Slider>(find.byKey(const ValueKey<String>('zoom-slider'))).value;
    expect(afterSliderValue, lessThan(beforeSliderValue), reason: 'slider value must react to focused left arrow: $beforeSliderValue -> $afterSliderValue');
    expect(find.text('b.png'), findsOneWidget);
    expect(find.text('2 / 3'), findsOneWidget);
    expect(controller.zoom, lessThan(1.0), reason: 'left arrow made a fine zoom step, not a page flip');
    expect(controller.zoom, greaterThan(0.98));
    await pressKey(tester, LogicalKeyboardKey.home);
    await tester.pump();
    expect(find.text('b.png'), findsOneWidget, reason: 'Home on the slider must not jump to the first image');
    expect(find.text('2 / 3'), findsOneWidget);
    expect(controller.zoom, closeTo(0.02, 1e-9));
    expect(find.text('2%'), findsOneWidget);
    await pressKey(tester, LogicalKeyboardKey.end);
    await tester.pump();
    expect(find.text('b.png'), findsOneWidget, reason: 'End on the slider must not jump to the last image');
    expect(find.text('2 / 3'), findsOneWidget);
    expect(controller.zoom, closeTo(32.0, 1e-6));
    expect(find.text('3200%'), findsOneWidget);

    // Esc first releases slider focus; the next arrow resumes image navigation.
    await pressKey(tester, LogicalKeyboardKey.escape);
    await tester.pump();
    expect(find.text('b.png'), findsOneWidget);
    await pressKey(tester, LogicalKeyboardKey.arrowRight);
    await _waitText(tester, 'c.png');
    expect(find.text('3 / 3'), findsOneWidget);
  });
}
