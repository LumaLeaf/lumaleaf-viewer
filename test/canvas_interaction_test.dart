import 'dart:ui' as ui;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lumaleaf_viewer/src/ui/image_canvas.dart';
import 'package:lumaleaf_viewer/src/ui/viewer_theme.dart';

import 'support/browser_fakes.dart';
import 'support/widget_harness.dart';

const _a = r'C:\pics\a.png';
const _b = r'C:\pics\b.png';
const _c = r'C:\pics\c.png';

double _arrowOpacity(WidgetTester tester, IconData icon) {
  final iconFinder = find.byIcon(icon);
  if (iconFinder.evaluate().isEmpty) return 0;
  final animated = find.ancestor(
    of: iconFinder,
    matching: find.byType(AnimatedOpacity),
  );
  return tester.widget<AnimatedOpacity>(animated.first).opacity;
}

Future<void> _waitText(WidgetTester tester, String text) async {
  await waitFor(
    tester,
    () => find.text(text).evaluate().isNotEmpty,
    reason: 'text "$text"',
  );
  await drainRealAsync(tester, cycles: 2);
}

void main() {
  testWidgets(
    'wheel zoom anchors at pointer; left drag, Space-drag, middle-drag pan; double click toggles fit/100% anchored',
    (tester) async {
      final browser = FakeBrowserEngine(
        frames: {
          _a: fakeFrame(width: 1600, height: 1000),
          _b: fakeFrame(width: 1200, height: 900),
          _c: fakeFrame(width: 900, height: 600),
        },
      );
      await pumpViewer(
        tester,
        size: const Size(1280, 820),
        browser: browser,
        initialPaths: const <String>[_a, _b, _c],
      );
      final canvasFinder = find.byType(ImageCanvas);
      final origin = tester.getTopLeft(canvasFinder);
      final controller = tester.widget<ImageCanvas>(canvasFinder).canvas;
      expect(controller.zoom, closeTo(0.744, 1e-9));
      expect(controller.fitted, isTrue);
      expect(find.text('1 / 3'), findsOneWidget);

      const localFocal = Offset(420, 300);
      final sourceBefore = controller.viewportToImage(localFocal);
      final wheel = TestPointer(11, PointerDeviceKind.mouse);
      await tester.sendEventToBinding(wheel.hover(origin + localFocal));
      await tester.sendEventToBinding(wheel.scroll(const Offset(0, -120)));
      await tester.pump();
      expect(controller.zoom, greaterThan(0.744));
      expect(controller.fitted, isFalse);
      final sourceAfter = controller.viewportToImage(localFocal);
      expect(
        sourceAfter.dx,
        closeTo(sourceBefore.dx, 0.65),
        reason: 'wheel zoom keeps the source point under pointer',
      );
      expect(sourceAfter.dy, closeTo(sourceBefore.dy, 0.65));

      // Reset fit and go to true 100%. At 1600x1000 in 1280x744 this leaves
      // room to pan on both axes.
      await clickCanvas(tester);
      await pressKey(tester, LogicalKeyboardKey.digit0, ctrl: true);
      await pressKey(tester, LogicalKeyboardKey.digit1, ctrl: true);
      await tester.pump();
      expect(controller.zoom, 1.0);
      expect(controller.fitted, isFalse);
      expect(controller.isActual, isTrue);
      expect(controller.canPan, isTrue);

      final centre = origin + const Offset(640, 372);
      final left = TestPointer(12, PointerDeviceKind.mouse);
      await tester.sendEventToBinding(left.hover(centre));
      final beforeLeft = controller.imageRect.topLeft;
      await tester.sendEventToBinding(left.down(centre));
      await tester.sendEventToBinding(
        left.move(centre + const Offset(-60, -40)),
      );
      await tester.pump();
      await tester.sendEventToBinding(left.up());
      await tester.pump();
      final afterLeft = controller.imageRect.topLeft;
      expect(
        afterLeft.dx - beforeLeft.dx,
        closeTo(-60, 0.2),
        reason: 'direct left drag pans after threshold',
      );
      expect(afterLeft.dy - beforeLeft.dy, closeTo(-40, 0.2));
      expect(find.text('a.png'), findsOneWidget);
      expect(find.text('1 / 3'), findsOneWidget);

      // Space + drag uses the same pan path.
      await tester.sendKeyDownEvent(LogicalKeyboardKey.space);
      await tester.pump();
      final beforeSpace = controller.imageRect.topLeft;
      await tester.dragFrom(
        origin + const Offset(640, 372),
        const Offset(30, 20),
      );
      await tester.pump();
      final afterSpace = controller.imageRect.topLeft;
      expect(afterSpace.dx - beforeSpace.dx, closeTo(30, 0.3));
      expect(afterSpace.dy - beforeSpace.dy, closeTo(20, 0.3));
      await tester.sendKeyUpEvent(LogicalKeyboardKey.space);
      await tester.pump();

      // Middle-button drag also pans without clicking an edge or flipping.
      final middle = TestPointer(13, PointerDeviceKind.mouse);
      final middleStart = origin + const Offset(640, 372);
      await tester.sendEventToBinding(middle.hover(middleStart));
      final beforeMiddle = controller.imageRect.topLeft;
      await tester.sendEventToBinding(
        middle.down(middleStart, buttons: kMiddleMouseButton),
      );
      await tester.sendEventToBinding(
        middle.move(middleStart + const Offset(24, -16)),
      );
      await tester.pump();
      await tester.sendEventToBinding(middle.up());
      await tester.pump();
      final afterMiddle = controller.imageRect.topLeft;
      expect(afterMiddle.dx - beforeMiddle.dx, closeTo(24, 0.3));
      expect(afterMiddle.dy - beforeMiddle.dy, closeTo(-16, 0.3));
      expect(find.text('a.png'), findsOneWidget);
      expect(find.text('1 / 3'), findsOneWidget);

      // Back to fit, then double-click at an off-centre pointer: toggles to 100%
      // while that source point stays under the pointer; repeating fits.
      await pressKey(tester, LogicalKeyboardKey.digit0, ctrl: true);
      await tester.pump();
      expect(controller.zoom, closeTo(0.744, 1e-9));
      const localDouble = Offset(860, 270);
      final point = origin + localDouble;
      final sourceAtClick = controller.viewportToImage(localDouble);
      await tester.tapAt(point);
      await tester.pump(const Duration(milliseconds: 60));
      await tester.tapAt(point);
      await tester.pump(const Duration(milliseconds: 60));
      expect(
        controller.zoom,
        1.0,
        reason: 'double click from fit goes to physical 100%',
      );
      expect(controller.fitted, isFalse);
      final anchored = controller.viewportToImage(localDouble);
      expect(anchored.dx, closeTo(sourceAtClick.dx, 1.15));
      expect(anchored.dy, closeTo(sourceAtClick.dy, 1.15));
      await tester.tapAt(point);
      await tester.pump(const Duration(milliseconds: 60));
      await tester.tapAt(point);
      await tester.pump(const Duration(milliseconds: 60));
      expect(controller.fitted, isTrue);
      expect(controller.zoom, closeTo(0.744, 1e-9));
      expect(find.text('a.png'), findsOneWidget);
      expect(find.text('1 / 3'), findsOneWidget);
    },
  );

  testWidgets(
    'edge arrows depend on side hover, hide after 1.8s, click whole strip, and never misfire during drag/zoom',
    (tester) async {
      final browser = FakeBrowserEngine(
        frames: {
          _a: fakeFrame(width: 1600, height: 1000),
          _b: fakeFrame(width: 1600, height: 1000),
          _c: fakeFrame(width: 1600, height: 1000),
        },
      );
      await pumpViewer(
        tester,
        size: const Size(1280, 820),
        browser: browser,
        initialPaths: const <String>[_a, _b, _c],
      );
      final canvasFinder = find.byType(ImageCanvas);
      final origin = tester.getTopLeft(canvasFinder);
      final size = tester.getSize(canvasFinder);
      final controller = tester.widget<ImageCanvas>(canvasFinder).canvas;
      final midY = size.height / 2;
      final rightPoint = origin + Offset(size.width - 20, midY);
      final leftPoint = origin + const Offset(20, 0) + Offset(0, midY);
      expect(
        find.byIcon(Icons.chevron_left_rounded),
        findsNothing,
        reason: 'first image hides prev arrow',
      );
      expect(_arrowOpacity(tester, Icons.chevron_right_rounded), 0);

      final mouse = TestPointer(31, PointerDeviceKind.mouse);
      await tester.sendEventToBinding(mouse.hover(rightPoint));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 160));
      expect(
        _arrowOpacity(tester, Icons.chevron_right_rounded),
        1,
        reason: 'right-side hover reveals next arrow',
      );
      expect(_arrowOpacity(tester, Icons.chevron_left_rounded), 0);
      // Stationary pointer: hide after roughly 1.8s plus the small fade.
      await tester.pump(const Duration(milliseconds: 1700));
      await tester.pump(const Duration(milliseconds: 180));
      expect(
        _arrowOpacity(tester, Icons.chevron_right_rounded),
        0,
        reason: 'edge arrow hides after stationary interval',
      );

      // Re-hover, then leave the edge: arrow hides; the left edge does nothing
      // at first image and no opposite arrow appears.
      await tester.sendEventToBinding(mouse.hover(origin + Offset(640, midY)));
      await tester.sendEventToBinding(mouse.hover(rightPoint));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 160));
      expect(_arrowOpacity(tester, Icons.chevron_right_rounded), 1);
      await tester.sendEventToBinding(mouse.hover(origin + Offset(640, midY)));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 160));
      expect(
        _arrowOpacity(tester, Icons.chevron_right_rounded),
        0,
        reason: 'leaving edge hides arrow',
      );
      await tester.sendEventToBinding(mouse.hover(leftPoint));
      await tester.pump(const Duration(milliseconds: 160));
      expect(find.byIcon(Icons.chevron_left_rounded), findsNothing);
      expect(_arrowOpacity(tester, Icons.chevron_right_rounded), 0);

      // Whole right strip is clickable even after the visual arrow has faded.
      await tester.sendEventToBinding(mouse.hover(rightPoint));
      await tester.pump(const Duration(milliseconds: 2000));
      await tester.pump(const Duration(milliseconds: 180));
      await tester.sendEventToBinding(mouse.down(rightPoint));
      await tester.sendEventToBinding(mouse.up());
      await tester.pump();
      await _waitText(tester, 'b.png');
      expect(find.text('2 / 3'), findsOneWidget);

      // On image B both sides exist; only the hovered side shows.
      await tester.sendEventToBinding(mouse.hover(leftPoint));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 160));
      expect(_arrowOpacity(tester, Icons.chevron_left_rounded), 1);
      expect(_arrowOpacity(tester, Icons.chevron_right_rounded), 0);
      await tester.sendEventToBinding(mouse.hover(origin + Offset(640, midY)));
      await tester.pump(const Duration(milliseconds: 160));
      expect(_arrowOpacity(tester, Icons.chevron_left_rounded), 0);
      expect(_arrowOpacity(tester, Icons.chevron_right_rounded), 0);
      await tester.sendEventToBinding(mouse.down(leftPoint));
      await tester.sendEventToBinding(mouse.up());
      await tester.pump();
      await _waitText(tester, 'a.png');
      expect(find.text('1 / 3'), findsOneWidget);

      // A drag that starts in the right edge strip at fit zoom does not flip.
      final fitDrag = TestPointer(32, PointerDeviceKind.mouse);
      await tester.sendEventToBinding(fitDrag.hover(rightPoint));
      await tester.sendEventToBinding(fitDrag.down(rightPoint));
      await tester.sendEventToBinding(
        fitDrag.move(rightPoint + const Offset(-10, 0)),
      );
      await tester.pump();
      await tester.sendEventToBinding(
        fitDrag.move(rightPoint + const Offset(-80, -20)),
      );
      await tester.pump();
      await tester.sendEventToBinding(fitDrag.up());
      await tester.pump(const Duration(milliseconds: 60));
      expect(find.text('a.png'), findsOneWidget);
      expect(find.text('1 / 3'), findsOneWidget);

      // At 100% the same edge drag pans (drag has priority) and does not flip.
      await clickCanvas(tester);
      await pressKey(tester, LogicalKeyboardKey.digit1, ctrl: true);
      await tester.pump();
      expect(controller.zoom, 1.0);
      final edgePan = TestPointer(33, PointerDeviceKind.mouse);
      await tester.sendEventToBinding(edgePan.hover(rightPoint));
      final before = controller.imageRect.topLeft;
      await tester.sendEventToBinding(edgePan.down(rightPoint));
      await tester.sendEventToBinding(
        edgePan.move(rightPoint + const Offset(-6, -1)),
      );
      await tester.pump();
      await tester.sendEventToBinding(
        edgePan.move(rightPoint + const Offset(-80, -20)),
      );
      await tester.pump();
      await tester.sendEventToBinding(edgePan.up());
      await tester.pump(const Duration(milliseconds: 60));
      final delta = controller.imageRect.topLeft - before;
      expect(
        delta.dx,
        closeTo(-80, 0.25),
        reason:
            'drag beyond 5px panned by the full pointer delta instead of clicking the next region',
      );
      expect(delta.dy, closeTo(-20, 0.25));
      expect(find.text('a.png'), findsOneWidget);
      expect(find.text('1 / 3'), findsOneWidget);

      // A transfer gesture (wheel) also never flips.
      final beforeWheel = controller.zoom;
      await tester.sendEventToBinding(edgePan.scroll(const Offset(0, -60)));
      await tester.pump();
      expect(controller.zoom, greaterThan(beforeWheel));
      expect(find.text('a.png'), findsOneWidget);
      expect(find.text('1 / 3'), findsOneWidget);
    },
  );

  testWidgets(
    'mouse forward/back side buttons navigate only the current sequence and update metadata',
    (tester) async {
      final browser = FakeBrowserEngine(
        frames: {
          _a: fakeFrame(width: 1600, height: 1000),
          _b: fakeFrame(width: 800, height: 600),
          _c: fakeFrame(width: 400, height: 300),
        },
      );
      await pumpViewer(
        tester,
        browser: browser,
        initialPaths: const <String>[_a, _b, _c],
      );
      final canvasCentre = tester.getCenter(find.byType(ImageCanvas));
      await tester.sendEventToBinding(
        PointerDownEvent(
          position: canvasCentre,
          pointer: 91,
          kind: PointerDeviceKind.mouse,
          buttons: kForwardMouseButton,
        ),
      );
      await tester.sendEventToBinding(
        PointerUpEvent(
          position: canvasCentre,
          pointer: 91,
          kind: PointerDeviceKind.mouse,
        ),
      );
      await tester.pump();
      await _waitText(tester, 'b.png');
      expect(find.text('2 / 3'), findsOneWidget);
      await tester.sendEventToBinding(
        PointerDownEvent(
          position: canvasCentre,
          pointer: 92,
          kind: PointerDeviceKind.mouse,
          buttons: kBackMouseButton,
        ),
      );
      await tester.sendEventToBinding(
        PointerUpEvent(
          position: canvasCentre,
          pointer: 92,
          kind: PointerDeviceKind.mouse,
        ),
      );
      await tester.pump();
      await _waitText(tester, 'a.png');
      expect(find.text('1 / 3'), findsOneWidget);
      expect(
        tester.widget<ImageCanvas>(find.byType(ImageCanvas)).image!.width,
        1600,
      );
    },
  );

  testWidgets(
    'a zoomed image is clipped to its canvas and never paints over the top bar or footer',
    (tester) async {
      final browser = FakeBrowserEngine(
        frames: {_a: fakeFrame(width: 1600, height: 1000)},
      );
      await pumpViewer(
        tester,
        size: const Size(900, 600),
        browser: browser,
        initialPaths: const <String>[_a],
      );
      final canvasFinder = find.byType(ImageCanvas);
      final controller = tester.widget<ImageCanvas>(canvasFinder).canvas;
      await clickCanvas(tester);
      await pressKey(tester, LogicalKeyboardKey.digit1, ctrl: true);
      await tester.pump();
      expect(controller.zoom, 1.0);
      expect(controller.fitted, isFalse);
      // The 1600x1000 image is larger than this 900x524 canvas and therefore
      // extends, in source coordinates, well above and below its viewport.
      ui.Image? shot;
      ByteData? data;
      await tester.runAsync(() async {
        final boundary =
            tester.renderObject(
                  find.byKey(const ValueKey<String>('viewer-root-boundary')),
                )
                as RenderRepaintBoundary;
        shot = await boundary.toImage(pixelRatio: 1);
        data = await shot!.toByteData(format: ui.ImageByteFormat.rawRgba);
      });
      addTearDown(() => shot?.dispose());
      final bytes = data!.buffer.asUint8List();
      final chrome = viewerColors(false).chrome;
      int channel(double value) => (value * 255).round();
      void expectChromeAt(int x, int y, String area) {
        final offset = (y * 900 + x) * 4;
        expect(
          bytes[offset],
          closeTo(channel(chrome.r), 1),
          reason: 'red in $area must stay chrome, not image pixels',
        );
        expect(
          bytes[offset + 1],
          closeTo(channel(chrome.g), 1),
          reason: 'green in $area must stay chrome',
        );
        expect(
          bytes[offset + 2],
          closeTo(channel(chrome.b), 1),
          reason: 'blue in $area must stay chrome',
        );
      }

      expectChromeAt(300, 20, 'top bar');
      expectChromeAt(400, 582, 'footer');
      // Control: the centre of the canvas really is painted with image pixels.
      final centre = (300 * 900 + 450) * 4;
      expect(
        <int>[bytes[centre], bytes[centre + 1], bytes[centre + 2]],
        isNot(<int>[channel(chrome.r), channel(chrome.g), channel(chrome.b)]),
        reason:
            'the image must render at 100%, only clipped at its own canvas boundary',
      );
    },
  );
}
