import 'dart:convert';
import 'dart:io';

/// Opt-in, local-only performance tracing for release verification.
///
/// Disabled unless the developer sets `LUMALEAF_VIEWER_PERF_LOG` to a writable
/// file path before launch. No network, telemetry or background activity is
/// involved; normal launches perform only a single null check per call.
class PerfTrace {
  PerfTrace._();

  static final String? _path = _resolvePath();
  static final Stopwatch _clock = Stopwatch()..start();
  static bool get enabled => _path != null;

  static String? _resolvePath() {
    try {
      final value = Platform.environment['LUMALEAF_VIEWER_PERF_LOG']?.trim();
      return value == null || value.isEmpty ? null : value;
    } catch (_) {
      return null;
    }
  }

  static void mark(String event, [Map<String, Object?>? data]) {
    final path = _path;
    if (path == null) return;
    try {
      final line = <String, Object?>{
        'pid': pid,
        't': DateTime.now().toUtc().toIso8601String(),
        'ms': (_clock.elapsedMicroseconds / 1000).toStringAsFixed(3),
        'event': event,
        ...?data,
      };
      File(path).writeAsStringSync(
        '${jsonEncode(line)}\n',
        mode: FileMode.append,
        flush: true,
      );
    } catch (_) {
      // Diagnostics must never affect opening or viewing a picture.
    }
  }
}
