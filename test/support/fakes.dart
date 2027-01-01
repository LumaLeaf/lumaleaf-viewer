import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:lumaleaf_viewer/src/engine/viewer_engine.dart';
import 'package:lumaleaf_viewer/src/models.dart';
import 'package:lumaleaf_viewer/src/viewer_exception.dart';

const ViewerEngineInfo fakeEngineInfo = ViewerEngineInfo(
  libraryPath: 'fake/quirewise_image_sdk.dll',
  version: '0.5.0',
  abi: 1,
  sha256: '0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef',
  capabilities: <String>[
    'open.rgba8',
    'open.png.static8',
    'open.ir.text',
    'open.ir.binary',
    'encode.png',
    'encode.jpeg',
    'edit.crop',
    'edit.rotate',
    'edit.scale',
  ],
);

Uint8List fakePixels(int width, int height, {bool opaque = true}) {
  final out = Uint8List(width * height * 4);
  final dx = math.max(1, width - 1);
  final dy = math.max(1, height - 1);
  final total = math.max(1, width + height - 2);
  for (var y = 0; y < height; y++) {
    for (var x = 0; x < width; x++) {
      final i = (y * width + x) * 4;
      final wave = ((math.sin((x / dx) * math.pi * 2) + 1) * 14).round();
      out[i] = ((x * 225 / dx) + 20 + wave).clamp(0, 255).toInt();
      out[i + 1] = ((y * 190 / dy) + 30 - wave ~/ 2).clamp(0, 255).toInt();
      out[i + 2] = (((x + y) * 180 / total) + 45).clamp(0, 255).toInt();
      out[i + 3] = opaque ? 255 : (((x ~/ 7 + y ~/ 7).isEven) ? 255 : 88);
    }
  }
  return out;
}

class _FakeState {
  _FakeState(this.width, this.height, this.instances, this.opaque);
  final int width;
  final int height;
  final List<ViewerInstanceInfo> instances;
  final bool opaque;
}

class FakeViewerDocument implements ViewerDocument {
  FakeViewerDocument({
    required String path,
    int width = 480,
    int height = 320,
    bool opaque = true,
    int fileSize = 2400,
    ViewerSourceFormat source = ViewerSourceFormat.png,
  }) : _width = width,
       _height = height,
       _opaque = opaque,
       _source = source {
    final instances = <ViewerInstanceInfo>[
      const ViewerInstanceInfo(
        id: 'first',
        resource: 'source',
        x: 0,
        y: 0,
        order: 0,
      ),
    ];
    final frame = ViewerFrame(
      snapshot: ViewerSnapshotView(
        width: width,
        height: height,
        instances: instances,
        diagnostics: ViewerDiagnostics(
          source: _source,
          lossySource: false,
          metadataDiscarded: false,
          exifOrientationPresent: false,
          exifOrientation: 0,
          opaque: opaque,
        ),
      ),
      rgba: fakePixels(width, height, opaque: opaque),
    );
    _opened = ViewerOpened(
      path: path,
      fileSize: fileSize,
      frame: frame,
      engine: fakeEngineInfo,
    );
    _instances = instances;
    _originalRgba = frame.rgba;
  }

  late ViewerOpened _opened;
  late List<ViewerInstanceInfo> _instances;
  late Uint8List _originalRgba;
  int _width;
  int _height;
  bool _opaque;
  final ViewerSourceFormat _source;
  bool closed = false;
  int _copyCounter = 0;
  final List<_FakeState> _history = <_FakeState>[];
  final List<String> calls = <String>[];

  @override
  ViewerOpened get opened => _opened;

  ViewerSnapshotView get current => _opened.frame.snapshot;

  int get editDepth => _history.length;

  ViewerFrame _frame() {
    final frame = ViewerFrame(
      snapshot: ViewerSnapshotView(
        width: _width,
        height: _height,
        instances: List<ViewerInstanceInfo>.unmodifiable(_instances),
        diagnostics: ViewerDiagnostics(
          source: _source,
          lossySource: false,
          metadataDiscarded: false,
          exifOrientationPresent: false,
          exifOrientation: 0,
          opaque: _opaque,
        ),
      ),
      rgba: fakePixels(_width, _height, opaque: _opaque),
    );
    _opened = ViewerOpened(
      path: _opened.path,
      fileSize: _opened.fileSize,
      frame: frame,
      engine: _opened.engine,
    );
    return frame;
  }

  void _push() {
    if (closed) {
      throw const ViewerException(
        kind: ViewerFailureKind.engine,
        code: 'closed',
        detail: 'closed.handle',
      );
    }
    _history.add(
      _FakeState(
        _width,
        _height,
        List<ViewerInstanceInfo>.of(_instances),
        _opaque,
      ),
    );
  }

  @override
  Future<ViewerFrame> duplicate(String instanceId) async {
    calls.add('duplicate:$instanceId');
    _push();
    final index = _instances.indexWhere(
      (instance) => instance.id == instanceId,
    );
    if (index < 0) {
      throw const ViewerException(
        kind: ViewerFailureKind.engine,
        code: 'notFound',
        detail: 'instance.not_found',
      );
    }
    final source = _instances[index];
    final order = _instances.map((instance) => instance.order).reduce(math.max);
    _copyCounter++;
    _instances = <ViewerInstanceInfo>[
      ..._instances,
      ViewerInstanceInfo(
        id: '${source.id}-copy$_copyCounter',
        resource: source.resource,
        x: _width,
        y: 0,
        order: order + 1,
      ),
    ];
    _width = _width * 2;
    return _frame();
  }

  @override
  Future<ViewerFrame> grayscale(String instanceId) async {
    calls.add('grayscale:$instanceId');
    _push();
    final index = _instances.indexWhere(
      (instance) => instance.id == instanceId,
    );
    if (index < 0) {
      throw const ViewerException(
        kind: ViewerFailureKind.engine,
        code: 'notFound',
        detail: 'instance.not_found',
      );
    }
    _instances = <ViewerInstanceInfo>[
      for (final instance in _instances)
        if (instance.id == instanceId)
          ViewerInstanceInfo(
            id: instance.id,
            resource: '${instance.id}-gray',
            x: instance.x,
            y: instance.y,
            order: instance.order,
          )
        else
          instance,
    ];
    return _frame();
  }

  @override
  Future<ViewerFrame> crop({
    required int x,
    required int y,
    required int width,
    required int height,
  }) async {
    calls.add('crop:$x,$y,$width,$height');
    if (x < 0 ||
        y < 0 ||
        width <= 0 ||
        height <= 0 ||
        x + width > _width ||
        y + height > _height) {
      throw const ViewerException(
        kind: ViewerFailureKind.engine,
        code: 'outOfRange',
        detail: 'crop.out_of_bounds',
      );
    }
    _push();
    _instances = <ViewerInstanceInfo>[
      for (final instance in _instances)
        if (instance.x >= x &&
            instance.y >= y &&
            instance.x < x + width &&
            instance.y < y + height)
          ViewerInstanceInfo(
            id: instance.id,
            resource: instance.resource,
            x: instance.x - x,
            y: instance.y - y,
            order: instance.order,
          ),
    ];
    _width = width;
    _height = height;
    return _frame();
  }

  @override
  Future<ViewerFrame> rotateAngle(double degrees) => rotate(quarterTurns: 1);

  @override
  Future<ViewerFrame> rotate({required int quarterTurns}) async {
    calls.add('rotate:$quarterTurns');
    if (!const <int>[1, 2, 3].contains(quarterTurns)) {
      throw const ViewerException(
        kind: ViewerFailureKind.engine,
        code: 'outOfRange',
        detail: 'rotate.quarters',
      );
    }
    _push();
    if (quarterTurns.isOdd) {
      final oldWidth = _width;
      _width = _height;
      _height = oldWidth;
    }
    return _frame();
  }

  @override
  Future<ViewerFrame> scale({
    required int numerator,
    required int denominator,
  }) async {
    calls.add('scale:$numerator/$denominator');
    if (numerator <= 0 || denominator <= 0) {
      throw const ViewerException(
        kind: ViewerFailureKind.engine,
        code: 'outOfRange',
        detail: 'scale.ratio',
      );
    }
    _push();
    _width = scaledExtent(_width, numerator, denominator);
    _height = scaledExtent(_height, numerator, denominator);
    return _frame();
  }

  @override
  Future<ViewerFrame> undo() async {
    calls.add('undo');
    if (_history.isEmpty) {
      throw const ViewerException(
        kind: ViewerFailureKind.engine,
        code: 'state',
        detail: 'undo.empty',
      );
    }
    final state = _history.removeLast();
    _width = state.width;
    _height = state.height;
    _instances = state.instances;
    _opaque = state.opaque;
    return _frame();
  }

  @override
  Future<Uint8List> originalRgba() async {
    calls.add('original');
    return _originalRgba;
  }

  @override
  Future<Uint8List> encode(
    ViewerExportFormat format, {
    PngMetadata metadata = PngMetadata.pixels,
  }) async {
    calls.add('encode:${format.name}');
    if (format == ViewerExportFormat.jpeg && !_opaque) {
      throw const ViewerException(
        kind: ViewerFailureKind.engine,
        code: 'fidelityLoss',
        detail: 'encode.jpeg.alpha_not_opaque',
        operation: 'qwi_encode',
        message: 'JPEG export requires an opaque canvas.',
      );
    }
    return Uint8List.fromList(utf8.encode('fake-${format.name}'));
  }

  @override
  Future<void> close() async {
    closed = true;
    calls.add('close');
  }
}

class FakeViewerBackend implements ViewerBackend {
  FakeViewerBackend({
    this.width = 480,
    this.height = 320,
    this.opaque = true,
    this.openingDelay = Duration.zero,
    this.failures = const <String, ViewerException>{},
    this.fileSizes = const <String, int>{},
    this.source = ViewerSourceFormat.png,
  });

  final int width;
  final int height;
  final bool opaque;
  final Duration openingDelay;
  final Map<String, ViewerException> failures;
  final Map<String, int> fileSizes;
  final ViewerSourceFormat source;
  final List<String> events = <String>[];
  final List<FakeViewerDocument> documents = <FakeViewerDocument>[];
  bool disposed = false;

  @override
  Future<ViewerDocument> open(String path) async {
    events.add('open:$path');
    if (openingDelay > Duration.zero) await Future<void>.delayed(openingDelay);
    for (final entry in failures.entries) {
      if (path.contains(entry.key)) throw entry.value;
    }
    final name = fileNameOf(path);
    final transparent = name.toLowerCase().contains('transparent')
        ? false
        : opaque;
    final document = FakeViewerDocument(
      path: path,
      width: width,
      height: height,
      opaque: transparent,
      fileSize: fileSizes[name] ?? 2400,
      source: source,
    );
    documents.add(document);
    return document;
  }

  @override
  Future<void> dispose() async {
    disposed = true;
    events.add('dispose');
  }
}
