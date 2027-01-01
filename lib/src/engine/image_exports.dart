import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:quirewise_image/quirewise_image.dart';

import '../models.dart';
import 'browse_source.dart';

const _personal = {'eXIf', 'tEXt', 'zTXt', 'iTXt', 'tIME'};
const _colour = {
  'iCCP',
  'gAMA',
  'cHRM',
  'sRGB',
  'sBIT',
  'cICP',
  'mDCV',
  'cLLI',
};

/// Copy only chunks valid for the edited pixel layout. Geometry-dependent
/// EXIF, histograms and significant-bit declarations are never transplanted.
Uint8List copyCompatibleChunks(
  Uint8List source,
  Uint8List png, {
  required bool privateCopy,
}) {
  final out = BytesBuilder(copy: false)..add(Uint8List.sublistView(png, 0, 33));
  final data = ByteData.sublistView(source);
  final sameLayout = source[24] == png[24] && source[25] == png[25];
  for (var offset = 8; offset + 12 <= source.length;) {
    final end = offset + data.getUint32(offset) + 12;
    if (end > source.length) throw const FormatException('PNG 数据不完整');
    final type = String.fromCharCodes(source, offset + 4, offset + 8);
    if (type == 'IEND') break;
    if (type == 'pHYs' ||
        (sameLayout && _colour.contains(type) && type != 'sBIT') ||
        (!privateCopy &&
            const {'tEXt', 'zTXt', 'iTXt', 'tIME'}.contains(type))) {
      out.add(Uint8List.sublistView(source, offset, end));
    }
    offset = end;
  }
  out.add(Uint8List.sublistView(png, 33));
  return out.takeBytes();
}

/// Keep compressed image data and transparency intact. Only selected ancillary
/// chunks are removed. Unknown chunks are never advertised as anonymized.
Uint8List filterPng(Uint8List bytes, {required bool stripAll}) {
  final output = BytesBuilder(copy: false)
    ..add(Uint8List.sublistView(bytes, 0, 8));
  final data = ByteData.sublistView(bytes);
  var offset = 8;
  while (offset + 12 <= bytes.length) {
    final end = offset + 12 + data.getUint32(offset);
    if (end > bytes.length) throw const FormatException('PNG 数据不完整');
    final type = String.fromCharCodes(bytes, offset + 4, offset + 8);
    if (type == 'acTL') throw const FormatException('请选择静态 PNG');
    final ancillary = bytes[offset + 4] & 32 != 0;
    if (!_personal.contains(type) &&
        !(stripAll && ancillary && type != 'tRNS')) {
      output.add(Uint8List.sublistView(bytes, offset, end));
    }
    if (type == 'IEND') return output.takeBytes();
    offset = end;
  }
  throw const FormatException('PNG 缺少结束标记');
}

Future<({String summary, Uint8List bytes})> inspectPng(
  String library,
  String path,
) => Isolate.run(() async {
  final file = File(path);
  if (await file.length() > viewerMaxEncodedBytes) {
    throw const FormatException('文件过大');
  }
  final bytes = await file.readAsBytes();
  final runtime = QuirewiseImageRuntime.load(libraryPath: library);
  try {
    final metadata = QuirewisePrecision.openMetadata(runtime, bytes);
    try {
      final info = metadata.info;
      const names = [
        '',
        'cHRM',
        'gAMA',
        'iCCP',
        'sBIT',
        'sRGB',
        'cICP',
        'mDCV',
        'cLLI',
        'bKGD',
        'hIST',
        'pHYs',
        'sPLT',
        'tEXt',
        'zTXt',
        'iTXt',
        'eXIf',
        'tIME',
      ];
      final tags = [
        for (var i = 1; i < names.length; i++)
          if (info.presentMask & (1 << i) != 0) names[i],
      ];
      String list(Set<String> types) => tags.where(types.contains).join('、');
      final personal = list(_personal), colour = list(_colour);
      final other = tags
          .where((s) => !_personal.contains(s) && !_colour.contains(s))
          .join('、');
      return (
        summary:
            '${info.width} × ${info.height}  ·  ${info.bitDepth} 位 / 通道\n\nEXIF、文本与时间    ${personal.isEmpty ? "未检测到" : personal}\n色彩信息    ${colour.isEmpty ? "未检测到" : colour}\n其他信息    ${other.isEmpty ? "无" : other}',
        bytes: bytes,
      );
    } finally {
      metadata.release();
    }
  } finally {
    await runtime.close();
  }
});

/// Render full-resolution composed frames, never the reduced viewport preview.
typedef PreviewFrame = ({Uint8List png, int delay});
Future<({Uint8List bytes, List<PreviewFrame> preview})> renderSequence(
  String library,
  List<String> paths, {
  int? singleFrame,
  int? delayMs,
  int? loops,
}) => Isolate.run(() async {
  if (paths.isEmpty || paths.length > 512) {
    throw const FormatException('请选择 1 至 512 张图片');
  }
  final runtime = QuirewiseImageRuntime.load(libraryPath: library);
  try {
    await runtime.setMemoryBudget(256 * 1024 * 1024);
    final frames = <ImageApngFrame>[];
    final preview = <PreviewFrame>[];
    int? width, height, iterations;
    for (final path in paths) {
      if (await File(path).length() > viewerMaxEncodedBytes) {
        throw const FormatException('输入超过 128 MiB');
      }
      final source = await BrowseSource.open(runtime, path);
      try {
        final timeline = source.timeline;
        final plan = await timeline?.info();
        if (paths.length > 1 &&
            (timeline != null || source.info.frameCount > 1)) {
          throw const FormatException('合成时请选择单帧静态图片');
        }
        final count = singleFrame == null ? plan?.frameCount ?? 1 : 1;
        if (count > 512 || count < 1) {
          throw const FormatException('动画最多支持 512 帧');
        }
        iterations = plan?.iterationCount;
        for (var i = 0; i < count; i++) {
          final index = singleFrame ?? i;
          final timing = await timeline?.frame(index);
          final frame = timing?.viewFrameIndex ?? index;
          final cost = await source.view.estimate(
            ImageViewRequest(viewportWidth: 1, viewportHeight: 1, frame: frame),
          );
          final w = cost.displayWidth, h = cost.displayHeight;
          width ??= w;
          height ??= h;
          if (width != w || height != h) {
            throw const FormatException('合成图片的尺寸必须一致');
          }
          if (w > viewerMaxDimension ||
              h > viewerMaxDimension ||
              w * h > viewerMaxPixels ||
              w * h * 4 * (paths.length > 1 ? paths.length : count) >
                  96 * 1024 * 1024) {
            throw const FormatException('画面过大，全部帧的 RGBA 数据最多 96 MiB');
          }
          final result = await source.view.render(
            ImageViewRequest(viewportWidth: w, viewportHeight: h, frame: frame),
          );
          if (singleFrame != null) {
            final project = await runtime.fromRgba(result.raster);
            try {
              final snapshot = await project.snapshot();
              try {
                return (
                  bytes: await snapshot.encode(ImageOutput.png),
                  preview: preview,
                );
              } finally {
                await snapshot.close();
              }
            } finally {
              await project.close();
            }
          }
          final ms = delayMs ?? timing?.delayMs ?? 100;
          if (ms < 0 || ms > 65535) throw const FormatException('帧时长超出可导出范围');
          final edge = w > h ? w : h;
          final scale = edge > 240 ? 240 : edge;
          final small = await source.view.render(
            ImageViewRequest(
              viewportWidth: (w * scale ~/ edge).clamp(1, w),
              viewportHeight: (h * scale ~/ edge).clamp(1, h),
              scaleNumerator: scale,
              scaleDenominator: edge,
              frame: frame,
            ),
          );
          final thumb = await runtime.fromRgba(small.raster);
          try {
            final snapshot = await thumb.snapshot();
            try {
              preview.add((
                png: await snapshot.encode(ImageOutput.png),
                delay: ms,
              ));
            } finally {
              await snapshot.close();
            }
          } finally {
            await thumb.close();
          }
          frames.add(
            ImageApngFrame(
              width: w,
              height: h,
              delayNum: ms,
              delayDen: 1000,
              samples: result.rgba,
            ),
          );
        }
      } finally {
        await source.close();
      }
    }
    if (frames.length < 2) throw const FormatException('至少需要两帧');
    return (
      preview: preview,
      bytes: QuirewisePrecision.encodeApng(
        runtime,
        ImageApngSpec(
          width: width!,
          height: height!,
          colorType: 6,
          bitDepth: 8,
          loopCount: loops ?? iterations ?? 0,
          frames: frames,
        ),
      ),
    );
  } finally {
    await runtime.close();
  }
});

Future<void> writeNewCopy(String path, Uint8List bytes) async {
  final file = File(path);
  await file.create(exclusive: true);
  try {
    await file.writeAsBytes(bytes, flush: true);
  } catch (_) {
    await file.delete();
    rethrow;
  }
}
