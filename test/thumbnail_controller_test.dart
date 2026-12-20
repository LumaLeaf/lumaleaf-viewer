import 'package:flutter_test/flutter_test.dart';
import 'package:lumaleaf_viewer/src/browser/thumbnail_controller.dart';

import 'support/browser_fakes.dart';

Future<void> _until(bool Function() condition, {String reason = 'condition'}) async {
  final watch = Stopwatch()..start();
  while (!condition()) {
    if (watch.elapsed > const Duration(seconds: 4)) fail('Timed out waiting for $reason');
    await Future<void>.delayed(const Duration(milliseconds: 5));
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('loads only registered/current entries, prioritises current, and respects entry + byte bounds', () async {
    final provider = FakeThumbnailProvider(delay: const Duration(milliseconds: 4));
    final controller = ThumbnailController(
      providerFactory: () async => provider,
      byteBudget: 2 * 48 * 48 * 4,
      maxEntries: 2,
    );
    controller.register('a.png');
    controller.register('b.png');
    controller.register('c.png');
    controller.setCurrent('b.png');
    await _until(() => controller.count == 2 && provider.requests.length >= 3, reason: 'first bounded loads');
    expect(provider.requests.first, 'b.png', reason: 'current thumbnail is prioritised');
    // Give a would-be unbounded eviction reload loop time to show itself.
    await Future<void>.delayed(const Duration(milliseconds: 120));
    expect(provider.requests.length, 3, reason: 'an evicted wanted tile must not re-enqueue forever');
    expect(controller.count, 2);
    expect(controller.bytes, lessThanOrEqualTo(controller.byteBudget));
    expect(controller.imageFor('a.png'), isNotNull);
    expect(controller.imageFor('c.png'), isNotNull);
    expect(controller.imageFor('b.png'), isNull, reason: 'oldest entry is evicted; current is loaded first but not pinned');
    controller.unregister('a.png');
    controller.unregister('b.png');
    controller.unregister('c.png');
    final cached = controller.imageFor('a.png')!;
    await controller.closeWorker();
    expect(provider.closed, isTrue);
    expect(controller.hasProvider, isFalse);
    expect(controller.count, 2, reason: 'collapsing the strip keeps bounded thumbnails for quick reopen');
    expect(cached.debugDisposed, isFalse);
    await controller.reset();
    expect(controller.count, 0);
    expect(controller.bytes, 0);
    expect(cached.debugDisposed, isTrue);
    controller.dispose();
  });

  test('missing/failed thumbnail marks a failed entry without crashing the viewer', () async {
    final provider = FakeThumbnailProvider(failing: const <String>{'bad.png'});
    final controller = ThumbnailController(providerFactory: () async => provider);
    controller.register('bad.png');
    await _until(() => controller.isFailed('bad.png'), reason: 'thumbnail failure state');
    expect(controller.imageFor('bad.png'), isNull);
    controller.dispose();
  });
}
