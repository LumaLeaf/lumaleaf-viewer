enum ViewerFailureKind { engine, file, library, write, protocol }

/// A user-presentable failure. [detail] is the stable SDK token, while
/// [technical] keeps the original diagnostic available for troubleshooting.
class ViewerException implements Exception {
  const ViewerException({
    required this.kind,
    required this.code,
    required this.detail,
    this.operation,
    this.message = '',
    this.technical = '',
  });

  final ViewerFailureKind kind;
  final String code;
  final String detail;
  final String? operation;
  final String message;
  final String technical;

  String get friendlyMessage {
    if (kind == ViewerFailureKind.library || code == 'incompatibleLibrary') {
      return '图片引擎无法加载。请确认应用目录中的 data\\quirewise_image_sdk.dll 完整，且未被其他版本替换。';
    }
    final token = detail.toLowerCase();
    if (token.contains('alpha_not_opaque') || code == 'fidelityLoss') {
      return '当前画布包含透明或半透明像素，不能导出为 JPEG。请改用 PNG；透明度和颜色会无损保留。';
    }
    if (token == 'png.animated') {
      return '动画 PNG 仅供浏览，不能进入编辑。';
    }
    if (token == 'png.multi_frame') {
      return '多帧 PNG 仅供浏览，不能进入编辑。';
    }
    if (token == 'png.bit_depth' || token == 'lowdepth') {
      return '编辑仅支持 8 位 PNG。';
    }
    if (token == 'png.color_type') {
      return '这个 PNG 的通道组合不受当前图片引擎支持。';
    }
    if (token == 'jpeg.precision') {
      return '当前图片引擎只支持 8 位 JPEG。';
    }
    if (token == 'png.signature' || code == 'unsupported') {
      return '不支持这个文件的格式或编码。可打开 PNG、JPEG、APNG、GIF、无损动画 WebP、BMP、TIFF 或 QWIR/QWB 工程。';
    }
    if (token == 'crop.out_of_bounds' || token == 'crop.region') {
      return '裁剪区域必须完整位于画布内，且宽高至少为 1 像素。';
    }
    if (token == 'scale.ratio') {
      return '缩放比例必须是正数。';
    }
    if (token.startsWith('budget.') || token == 'view.fallback') {
      return '此图片的解码方式或所需内存超出浏览预算，无法显示当前画面。';
    }
    if (code == 'tooLarge' || token.startsWith('limit.') || token == 'input.too_large') {
      return '图片超过当前操作的限制。输入文件最多 128 MiB，编辑时每边最多 8192 像素，总计最多 16,777,216 像素。';
    }
    if (code == 'malformed' || code == 'outOfRange' || token.startsWith('jpeg.')) {
      return '文件内容损坏、被截断，或不符合当前支持的格式。';
    }
    if (code == 'undo.empty') {
      return '没有可以撤销的编辑。';
    }
    if (kind == ViewerFailureKind.file || code == 'io') {
      return '无法读取这个文件。请检查路径是否存在，以及是否有访问权限。';
    }
    if (kind == ViewerFailureKind.write) {
      return '无法写入目标文件。请检查文件夹权限、磁盘空间，以及文件是否被其他程序占用。';
    }
    if (code == 'closed') {
      return '当前文档已经关闭，请重新打开文件。';
    }
    if (message.isNotEmpty) return message;
    return '操作未能完成。请重试，或查看下方技术细节。';
  }

  String get technicalLabel {
    final parts = <String>[
      if (kind.name.isNotEmpty) kind.name,
      if (code.isNotEmpty) code,
      if (detail.isNotEmpty) detail,
      if (operation != null && operation!.isNotEmpty) operation!,
    ];
    return parts.join(' · ');
  }

  Map<String, Object?> toMap() => <String, Object?>{
    'kind': kind.name,
    'code': code,
    'detail': detail,
    if (operation != null) 'operation': operation,
    'message': message,
    'technical': technical,
  };

  factory ViewerException.fromMap(Map<Object?, Object?> map) {
    final kindName = map['kind'] as String? ?? 'engine';
    final kind = ViewerFailureKind.values.firstWhere(
      (value) => value.name == kindName,
      orElse: () => ViewerFailureKind.engine,
    );
    return ViewerException(
      kind: kind,
      code: map['code'] as String? ?? '',
      detail: map['detail'] as String? ?? '',
      operation: map['operation'] as String?,
      message: map['message'] as String? ?? '',
      technical: map['technical'] as String? ?? '',
    );
  }

  @override
  String toString() =>
      'ViewerException(${technicalLabel.isNotEmpty ? technicalLabel : friendlyMessage})';
}
