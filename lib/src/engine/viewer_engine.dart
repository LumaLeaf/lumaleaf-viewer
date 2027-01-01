import 'dart:typed_data';

import '../models.dart';

/// A document opened by the image backend. Implementations own their native
/// handles and must release them when [close] is called.
abstract interface class ViewerDocument {
  ViewerOpened get opened;

  Future<ViewerFrame> duplicate(String instanceId);
  Future<ViewerFrame> grayscale(String instanceId);
  Future<ViewerFrame> crop({
    required int x,
    required int y,
    required int width,
    required int height,
  });
  Future<ViewerFrame> rotate({required int quarterTurns});
  Future<ViewerFrame> rotateAngle(double degrees);
  Future<ViewerFrame> scale({required int numerator, required int denominator});
  Future<ViewerFrame> undo();

  /// Rendered RGBA of the immutable snapshot captured when the file opened.
  Future<Uint8List> originalRgba();

  Future<Uint8List> encode(
    ViewerExportFormat format, {
    PngMetadata metadata = PngMetadata.pixels,
  });
  Future<void> close();
}

abstract interface class ViewerBackend {
  Future<ViewerDocument> open(String path);
  Future<void> dispose();
}
