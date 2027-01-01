import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;
import 'dart:ui' show Size;

import 'package:flutter/foundation.dart';

import '../browser/image_cache.dart' show decodeRgbaToImage;
import '../engine/viewer_engine.dart';
import '../models.dart';
import '../viewer_exception.dart';

Future<ui.Image> decodeRgbaImage(int width, int height, Uint8List rgba) =>
    decodeRgbaToImage(width, height, rgba);

ViewerException asViewerException(Object error) {
  if (error is ViewerException) return error;
  if (error is FileSystemException) {
    return ViewerException(
      kind: ViewerFailureKind.file,
      code: 'io',
      detail: 'file.io',
      message: error.message,
      technical: error.toString(),
    );
  }
  return ViewerException(
    kind: ViewerFailureKind.engine,
    code: 'internal',
    detail: 'unexpected',
    message: error.toString(),
    technical: error.toString(),
  );
}

/// A native editing session, opened only after the user explicitly enters
/// editing. It is sidecar state: edits never touch the opened original and
/// never survive as a silently dirty tab. A successful export writes a new copy
/// and the caller returns to the original browsing group.
class EditSession extends ChangeNotifier {
  EditSession.pending({required this.path, required this.backend})
    : title = fileNameOf(path) {
    _ready = _open();
  }

  final String path;
  final ViewerBackend backend;
  final String title;
  late final Future<void> _ready;

  ViewerDocument? _document;
  ViewerOpened? _opened;
  ui.Image? _image;
  ui.Image? _originalImage;
  Size _originalSize = Size.zero;
  ViewerException? _error;
  bool _loading = true;
  bool _busy = false;
  bool _disposed = false;
  bool _notifierDisposed = false;
  Future<void>? _closing;
  bool _showingOriginal = false;
  String? _selectedInstanceId;
  int _editDepth = 0;
  int _savedDepth = 0;
  String? _lastExportPath;

  Future<void> get ready => _ready;
  ViewerDocument? get document => _document;
  ViewerOpened? get opened => _opened;
  ViewerSnapshotView? get snapshot => _opened?.frame.snapshot;
  ui.Image? get image => _image;
  ViewerException? get error => _error;
  bool get loading => _loading;
  bool get busy => _busy;
  bool get disposed => _disposed;
  bool get showingOriginal => _showingOriginal;
  bool get failed => _error != null && _opened == null;
  bool get isDirty => _editDepth != _savedDepth;
  bool get canUndo => _editDepth > 0 && !_busy && !_loading;
  bool get canCompare => _editDepth > 0 && !_busy && !_loading;
  bool get canEdit =>
      !_busy && !_loading && _document != null && !_showingOriginal;
  bool get isProjectSource =>
      snapshot?.diagnostics.source == ViewerSourceFormat.qwir ||
      snapshot?.diagnostics.source == ViewerSourceFormat.qwb;
  String? get selectedInstanceId => _selectedInstanceId;
  String? get lastExportPath => _lastExportPath;
  int get editDepth => _editDepth;
  bool get savedOnDisk => _savedDepth == _editDepth && _editDepth > 0;

  /// Size of the pixels currently shown (the original when comparing).
  Size get displayPixelSize {
    final opened = _opened;
    if (opened == null) return Size.zero;
    if (_showingOriginal) return _originalSize;
    return Size(
      opened.frame.snapshot.width.toDouble(),
      opened.frame.snapshot.height.toDouble(),
    );
  }

  ui.Image? get displayedImage => _showingOriginal ? _originalImage : _image;

  ViewerInstanceInfo? get selectedInstance {
    final snapshot = this.snapshot;
    if (snapshot == null) return null;
    final id = _selectedInstanceId;
    if (id != null) {
      for (final instance in snapshot.instances) {
        if (instance.id == id) return instance;
      }
    }
    return snapshot.instances.isEmpty ? null : snapshot.instances.last;
  }

  Future<void> _open() async {
    ViewerDocument? document;
    try {
      document = await backend.open(path);
      final opened = document.opened;
      final decoded = await decodeRgbaToImage(
        opened.frame.snapshot.width,
        opened.frame.snapshot.height,
        opened.frame.rgba,
      );
      if (_disposed) {
        decoded.dispose();
        await document.close();
        return;
      }
      _document = document;
      _opened = opened;
      _originalSize = Size(
        opened.frame.snapshot.width.toDouble(),
        opened.frame.snapshot.height.toDouble(),
      );
      _image = decoded;
      _selectedInstanceId = opened.frame.snapshot.instances.isEmpty
          ? null
          : opened.frame.snapshot.instances.last.id;
      _error = null;
    } catch (error) {
      _error = asViewerException(error);
      try {
        await document?.close();
      } catch (_) {
        // The open failure is the primary diagnostic.
      }
    } finally {
      _loading = false;
      if (!_disposed) notifyListeners();
    }
  }

  void selectInstance(String id) {
    if (_selectedInstanceId == id || _disposed) return;
    _selectedInstanceId = id;
    notifyListeners();
  }

  Future<void> _apply(
    Future<ViewerFrame> Function(ViewerDocument document) action, {
    required int editDelta,
    bool selectNewest = false,
  }) async {
    final document = _document;
    if (document == null || _busy || _loading || _disposed) return;
    _busy = true;
    _error = null;
    final previousSelection = _selectedInstanceId;
    final previousIds = {
      for (final instance
          in snapshot?.instances ?? const <ViewerInstanceInfo>[])
        instance.id,
    };
    if (!_disposed) notifyListeners();
    try {
      final frame = await action(document);
      final decoded = await decodeRgbaToImage(
        frame.snapshot.width,
        frame.snapshot.height,
        frame.rgba,
      );
      if (_disposed) {
        decoded.dispose();
        return;
      }
      final old = _image;
      _image = decoded;
      old?.dispose();
      _opened = ViewerOpened(
        path: opened!.path,
        fileSize: opened!.fileSize,
        frame: frame,
        engine: opened!.engine,
      );
      _editDepth = math.max(0, _editDepth + editDelta);
      _showingOriginal = false;
      _lastExportPath = null;
      final instances = frame.snapshot.instances;
      if (instances.isNotEmpty) {
        String? preferred;
        if (selectNewest) {
          for (final instance in instances.reversed) {
            if (!previousIds.contains(instance.id)) {
              preferred = instance.id;
              break;
            }
          }
        }
        final selectionExists = instances.any(
          (instance) => instance.id == previousSelection,
        );
        _selectedInstanceId = selectNewest
            ? preferred ?? previousSelection ?? instances.last.id
            : selectionExists
            ? previousSelection
            : instances.last.id;
      } else {
        _selectedInstanceId = null;
      }
    } catch (error) {
      _error = asViewerException(error);
      rethrow;
    } finally {
      _busy = false;
      if (!_disposed) notifyListeners();
    }
  }

  Future<void> rotate({required bool clockwise}) => _apply(
    (document) => document.rotate(quarterTurns: clockwise ? 1 : 3),
    editDelta: 1,
  );

  Future<void> rotateAngle(double degrees) async {
    if (degrees % 360 == 0) return;
    await _apply((document) => document.rotateAngle(degrees), editDelta: 1);
  }

  Future<void> duplicateSelected() async {
    final selected = selectedInstance;
    if (selected == null) return;
    await _apply(
      (document) => document.duplicate(selected.id),
      editDelta: 1,
      selectNewest: true,
    );
  }

  Future<void> grayscaleSelected() async {
    final selected = selectedInstance;
    if (selected == null) return;
    await _apply((document) => document.grayscale(selected.id), editDelta: 1);
  }

  Future<void> crop({
    required int x,
    required int y,
    required int width,
    required int height,
  }) => _apply(
    (document) => document.crop(x: x, y: y, width: width, height: height),
    editDelta: 1,
  );

  Future<void> scale({required int numerator, required int denominator}) =>
      _apply(
        (document) =>
            document.scale(numerator: numerator, denominator: denominator),
        editDelta: 1,
      );

  Future<void> undo() async {
    if (!canUndo) return;
    await _apply((document) => document.undo(), editDelta: -1);
  }

  Future<void> toggleOriginal() async {
    final document = _document;
    final opened = _opened;
    if (document == null || opened == null || _busy || _loading || _disposed) {
      return;
    }
    if (_showingOriginal) {
      _showingOriginal = false;
      notifyListeners();
      return;
    }
    if (_editDepth == 0) return;
    if (_originalImage != null) {
      _showingOriginal = true;
      notifyListeners();
      return;
    }
    _busy = true;
    _error = null;
    notifyListeners();
    try {
      final bytes = await document.originalRgba();
      final decoded = await decodeRgbaToImage(
        opened.frame.snapshot.width,
        opened.frame.snapshot.height,
        bytes,
      );
      if (_disposed) {
        decoded.dispose();
        return;
      }
      _originalImage = decoded;
      _showingOriginal = true;
    } catch (error) {
      _error = asViewerException(error);
      rethrow;
    } finally {
      _busy = false;
      if (!_disposed) notifyListeners();
    }
  }

  /// Encodes the current project and writes it to a new file atomically. The
  /// opened file is never an allowed destination. Failures leave the session
  /// and all edits intact.
  Future<String> exportTo(
    ViewerExportFormat format,
    String requestedPath, {
    PngMetadata metadata = PngMetadata.pixels,
  }) async {
    final document = _document;
    if (document == null) {
      throw const ViewerException(
        kind: ViewerFailureKind.protocol,
        code: 'closed',
        detail: 'document.closed',
      );
    }
    final target = File(withExtension(requestedPath, format.extension));
    if (isSameFilePath(target.path, path)) {
      throw const ViewerException(
        kind: ViewerFailureKind.write,
        code: 'invalidArgument',
        detail: 'export.original_path',
        message: '为保护原件，请选择新的文件名或位置。',
      );
    }
    _busy = true;
    _error = null;
    notifyListeners();
    File? temp;
    try {
      final bytes = await document.encode(format, metadata: metadata);
      await target.parent.create(recursive: true);
      temp = File('${target.path}.$pid.lumaleaf.tmp');
      await temp.writeAsBytes(bytes, flush: true);
      await temp.rename(target.path);
      temp = null;
      _savedDepth = _editDepth;
      _lastExportPath = target.path;
      return target.path;
    } catch (error) {
      final converted = error is FileSystemException
          ? ViewerException(
              kind: ViewerFailureKind.write,
              code: 'io',
              detail: 'export.io',
              operation: 'export',
              message: error.message,
              technical: error.toString(),
            )
          : asViewerException(error);
      _error = converted;
      rethrow;
    } finally {
      if (temp != null) {
        try {
          if (await temp.exists()) await temp.delete();
        } catch (_) {}
      }
      _busy = false;
      if (!_disposed) notifyListeners();
    }
  }

  @override
  void dispose() {
    if (_notifierDisposed) return;
    _notifierDisposed = true;
    _releaseResources();
    super.dispose();
  }

  /// Releases the native project, worker isolate and both decoded images.
  Future<void> close() async {
    if (_notifierDisposed) {
      await _closing;
      return;
    }
    dispose();
    await _closing;
  }

  void _releaseResources() {
    if (_disposed) return;
    _disposed = true;
    _image?.dispose();
    _originalImage?.dispose();
    _image = null;
    _originalImage = null;
    final document = _document;
    _document = null;
    _closing = document == null
        ? Future<void>.value()
        : document.close().catchError((_) {});
  }
}
