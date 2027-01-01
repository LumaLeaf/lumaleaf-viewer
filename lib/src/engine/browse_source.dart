import 'dart:io';
import 'dart:typed_data';

import 'package:quirewise_image/quirewise_image.dart';

import '../models.dart';
import '../viewer_exception.dart';
import 'browser_engine.dart';

/// Projects have their own codec. All other content goes directly to the
/// SDK's read-only parser, regardless of the filename.
Future<IrEncoding?> projectEncoding(File file) async {
  final handle = await file.open();
  final Uint8List bytes;
  try {
    bytes = await handle.read(4);
  } finally {
    await handle.close();
  }
  if (bytes.length < 4) return null;
  return switch (ByteData.sublistView(bytes).getUint32(0)) {
    0x71776972 => IrEncoding.text, // qwir
    0x51574952 => IrEncoding.binary, // QWIRBIN
    _ => null,
  };
}

bool pixelsOpaque(Uint8List rgba) {
  for (var i = 3; i < rgba.length; i += 4) {
    if (rgba[i] != 255) return false;
  }
  return true;
}

bool needsOverview(int width, int height) =>
    width > viewerMaxDimension ||
    height > viewerMaxDimension ||
    width * height > 8000000;

/// Only an active sequence or preview keeps its file open across requests.
/// The view and timeline are owned by this worker, never by the UI cache.
class BrowseSource {
  BrowseSource._(this.path, this.input, this.info, this.view, this.timeline);

  final String path;
  final ImageInput input;
  final ImageSourceInfo info;
  final ImageView view;
  final ImageTimeline? timeline;

  static Future<BrowseSource> open(
    QuirewiseImageRuntime runtime,
    String path,
  ) async {
    final input = await runtime.openInputPath(path);
    ImageView? view;
    try {
      final info = await input.info();
      view = await input.createView(orientation: ImageOrientationPolicy.stored);
      final timeline = info.animationFrameCount > 0
          ? await input.timeline()
          : null;
      return BrowseSource._(path, input, info, view, timeline);
    } catch (_) {
      await view?.close();
      await input.close();
      rethrow;
    }
  }

  Map<String, int>? stats;

  Future<ViewerFrame> render(
    int index, {
    BrowseRegion? region,
    Future<ImageViewResult> Function(ImageView, ImageViewRequest)? submit,
  }) async {
    final timing = await timeline?.frame(index);
    final frame = timing?.viewFrameIndex ?? index;
    // Pages can have different dimensions. A tiny estimate returns the
    // selected page's natural size without decoding or allocating its pixels.
    final cost = await view.estimate(
      ImageViewRequest(viewportWidth: 1, viewportHeight: 1, frame: frame),
    );
    final width = cost.displayWidth;
    final height = cost.displayHeight;
    final outsideEditor =
        width > viewerMaxDimension ||
        height > viewerMaxDimension ||
        width * height > viewerMaxPixels;
    // Keep a bounded overview under the live detail layer. Never enlarge a
    // reduced raster by changing the source dimensions used for zoom or crop.
    final longEdge = width > height ? width : height;
    final preview = timing == null && needsOverview(width, height);
    final den = preview ? longEdge : 1;
    final num = preview ? 2048 : 1;
    int scaled(int side) => ((side * num + den ~/ 2) ~/ den).clamp(1, side);
    final request = ImageViewRequest(
      viewportWidth: region?.width ?? scaled(width),
      viewportHeight: region?.height ?? scaled(height),
      scaleNumerator: region?.num ?? num,
      scaleDenominator: region?.den ?? den,
      originXQ32: (region?.x ?? 0) << 32,
      originYQ32: (region?.y ?? 0) << 32,
      frame: frame,
    );
    final route = await view.path(request);
    if (outsideEditor && route.fullDecode && width * height > viewerMaxPixels) {
      throw const ViewerException(
        kind: ViewerFailureKind.engine,
        code: 'tooLarge',
        detail: 'view.fallback',
      );
    }
    final result = submit == null
        ? await view.render(request)
        : await submit(view, request);
    final reads = await input.readerStats();
    stats = {
      'path': route.path,
      'fallback': route.fallback,
      'cached': result.fromCache ? 1 : 0,
      'calls': reads.calls,
      'bytes': reads.bytes,
    };
    final source = ViewerSourceFormat.parse(info.format);
    final editable =
        !outsideEditor &&
        timing == null &&
        (info.bitDepth == 8 ||
            (info.bitDepth == 16 && source == ViewerSourceFormat.png)) &&
        (source == ViewerSourceFormat.png || source == ViewerSourceFormat.jpeg);
    final plan = await timeline?.info();
    return ViewerFrame(
      snapshot: ViewerSnapshotView(
        width: width,
        height: height,
        instances: const [],
        diagnostics: ViewerDiagnostics(
          source: source,
          lossySource: source == ViewerSourceFormat.jpeg,
          metadataDiscarded: false,
          exifOrientationPresent: info.orientation > 0,
          exifOrientation: info.orientation,
          opaque:
              info.alpha == ImageAlphaKind.none ||
              (!preview && pixelsOpaque(result.rgba)),
          readOnly: !editable,
          frameIndex: index,
          frameCount: plan?.frameCount ?? info.frameCount,
          delayMs: timing?.delayMs,
          iterations: plan == null ? 1 : plan.iterationCount,
          alphaLost: info.alphaNotPreserved,
          bitDepthReduced: info.bitDepthReduced,
        ),
      ),
      rasterWidth: result.width,
      rasterHeight: result.height,
      rgba: result.rgba,
    );
  }

  Future<void> close() async {
    try {
      await timeline?.close();
    } finally {
      try {
        await view.close();
      } finally {
        await input.close();
      }
    }
  }
}
