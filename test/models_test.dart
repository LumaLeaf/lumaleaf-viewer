import 'package:flutter_test/flutter_test.dart';
import 'package:lumaleaf_viewer/src/models.dart';
import 'package:lumaleaf_viewer/src/viewer_exception.dart';

void main() {
  group('formatting and paths', () {
    test('formats byte sizes', () {
      expect(formatBytes(0), '0 B');
      expect(formatBytes(1023), '1023 B');
      expect(formatBytes(1024), '1.0 KB');
      expect(formatBytes(5 * 1024 * 1024), '5.0 MB');
      expect(formatBytes(1536 * 1024 * 1024), '1.50 GB');
    });

    test('formats zoom without noisy decimals', () {
      expect(formatZoomPercent(0.42), '42%');
      expect(formatZoomPercent(1.0), '100%');
      expect(formatZoomPercent(0.125), '12.5%');
    });

    test('extracts names and protects path comparisons', () {
      expect(fileNameOf(r'C:\Pictures\garden.png'), 'garden.png');
      expect(fileNameOf('/home/me/late.ql'), 'late.ql');
      expect(fileNameOf('C:/a/b/'), 'b');
      expect(fileStemOf(r'C:\Pictures\garden.png'), 'garden');
      expect(pathKey(r'C:\Pictures\Garden.PNG'), pathKey('c:/pictures/garden.png'));
      expect(isSameFilePath('A:/one.png', 'a:/ONE.png'), isTrue);
      expect(isSameFilePath('', ''), isFalse);
    });

    test('suggests non-original export names and extensions', () {
      expect(
        suggestedExportName(r'C:\Pictures\garden.png', ViewerExportFormat.png),
        'garden-viewer.png',
      );
      expect(withExtension('C:/out/hero', 'png'), 'C:/out/hero.png');
      expect(withExtension('C:/out/hero.PNG', 'png'), 'C:/out/hero.PNG');
      expect(withExtension('C:/out/hero.jpeg', 'jpg'), 'C:/out/hero.jpeg');
      expect(withExtension('C:/out/hero.qwb', 'jpg'), 'C:/out/hero.qwb.jpg');
    });

    test('uses round-half-up rational extents', () {
      expect(scaledExtent(3, 3, 2), 5);
      expect(scaledExtent(4, 1, 2), 2);
      expect(scaledExtent(1, 1, 1000), 1);
      expect(scaledExtent(0, 2, 1), 0);
      expect(scaledExtent(10, 0, 1), 0);
    });

    test('formats relative ages', () {
      final now = DateTime(2026, 12, 19, 12);
      expect(humanAge(now.subtract(const Duration(seconds: 20)), now: now), '刚刚');
      expect(humanAge(now.subtract(const Duration(minutes: 7)), now: now), '7 分钟前');
      expect(humanAge(now.subtract(const Duration(hours: 3)), now: now), '3 小时前');
      expect(humanAge(now.subtract(const Duration(days: 1)), now: now), '昨天');
      expect(humanAge(now.subtract(const Duration(days: 6)), now: now), '6 天前');
      expect(humanAge(now.subtract(const Duration(days: 65)), now: now), '2 个月前');
    });
  });

  group('snapshot wire model', () {
    test('round-trips diagnostics and instances', () {
      const original = ViewerSnapshotView(
        width: 800,
        height: 600,
        instances: <ViewerInstanceInfo>[
          ViewerInstanceInfo(
            id: 'first',
            resource: 'source',
            x: 0,
            y: 0,
            order: 0,
          ),
          ViewerInstanceInfo(
            id: 'first-copy',
            resource: 'source',
            x: 800,
            y: 0,
            order: 1,
          ),
        ],
        diagnostics: ViewerDiagnostics(
          source: ViewerSourceFormat.jpeg,
          lossySource: true,
          metadataDiscarded: true,
          exifOrientationPresent: true,
          exifOrientation: 6,
          opaque: true,
        ),
      );
      final restored = ViewerSnapshotView.fromMap(original.toMap());
      expect(restored.width, 800);
      expect(restored.height, 600);
      expect(restored.instances, hasLength(2));
      expect(restored.instances[1].resource, 'source');
      expect(restored.instanceById('first-copy')?.x, 800);
      expect(restored.instanceById('missing'), isNull);
      expect(restored.diagnostics.source, ViewerSourceFormat.jpeg);
      expect(restored.diagnostics.lossySource, isTrue);
      expect(restored.diagnostics.exifOrientation, 6);
      expect(restored.diagnostics.opaque, isTrue);
    });

    test('parses source aliases defensively', () {
      expect(ViewerSourceFormat.parse('irText'), ViewerSourceFormat.qwir);
      expect(ViewerSourceFormat.parse('irBinary'), ViewerSourceFormat.qwb);
      expect(ViewerSourceFormat.parse('rgba8'), ViewerSourceFormat.rgba);
      expect(ViewerSourceFormat.parse('jpeg'), ViewerSourceFormat.jpeg);
      expect(ViewerSourceFormat.parse('something'), ViewerSourceFormat.unknown);
      expect(ViewerSourceFormat.parse(null), ViewerSourceFormat.unknown);
    });
  });

  group('errors', () {
    test('serializes across the isolate boundary', () {
      const error = ViewerException(
        kind: ViewerFailureKind.engine,
        code: 'fidelityLoss',
        detail: 'encode.jpeg.alpha_not_opaque',
        operation: 'qwi_encode',
        message: 'not opaque',
        technical: 'stack',
      );
      final restored = ViewerException.fromMap(error.toMap());
      expect(restored.kind, ViewerFailureKind.engine);
      expect(restored.code, 'fidelityLoss');
      expect(restored.detail, 'encode.jpeg.alpha_not_opaque');
      expect(restored.operation, 'qwi_encode');
      expect(restored.friendlyMessage, contains('透明'));
      expect(restored.technicalLabel, contains('encode.jpeg.alpha_not_opaque'));
    });

    test('maps common SDK tokens to actionable Chinese messages', () {
      const fidelity = ViewerException(
        kind: ViewerFailureKind.engine,
        code: 'fidelityLoss',
        detail: 'encode.jpeg.alpha_not_opaque',
      );
      expect(fidelity.friendlyMessage, contains('请改用 PNG'));
      const apng = ViewerException(
        kind: ViewerFailureKind.engine,
        code: 'unsupported',
        detail: 'png.animated',
      );
      expect(apng.friendlyMessage, contains('动画 PNG'));
      const limit = ViewerException(
        kind: ViewerFailureKind.engine,
        code: 'tooLarge',
        detail: 'limit.dimension',
      );
      expect(limit.friendlyMessage, contains('8192'));
      const crop = ViewerException(
        kind: ViewerFailureKind.engine,
        code: 'outOfRange',
        detail: 'crop.out_of_bounds',
      );
      expect(crop.friendlyMessage, contains('裁剪区域'));
      const library = ViewerException(
        kind: ViewerFailureKind.library,
        code: 'incompatibleLibrary',
        detail: 'abi.mismatch',
      );
      expect(library.friendlyMessage, contains('quirewise_image_sdk.dll'));
    });
  });
}
