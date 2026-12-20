import 'dart:async';
import 'dart:collection';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';

import '../engine/thumbnail_provider.dart';
import 'image_cache.dart' show decodeRgbaToImage;

class _ThumbEntry {
  const _ThumbEntry(this.image, this.opaque);
  final ui.Image image;
  final bool opaque;
}

/// Bounded, on-demand thumbnail cache and scheduler. Tiles register only when
/// mounted by the horizontal virtual list; when a strip is collapsed the
/// worker is stopped but decoded thumbnails remain in the bounded LRU so a
/// quick reopen is immediate. No thumbnail is ever written to disk.
class ThumbnailController extends ChangeNotifier {
  ThumbnailController({
    required this.providerFactory,
    this.byteBudget = 32 * 1024 * 1024,
    this.maxEntries = 128,
  }) : assert(byteBudget > 0),
       assert(maxEntries > 0);

  final Future<ThumbnailProvider> Function() providerFactory;
  final int byteBudget;
  final int maxEntries;

  final LinkedHashMap<String, _ThumbEntry> _entries =
      LinkedHashMap<String, _ThumbEntry>();
  final Map<String, int> _wanted = <String, int>{};
  final Set<String> _failed = <String>{};
  ThumbnailProvider? _provider;
  Future<ThumbnailProvider>? _providerFuture;
  bool _disposed = false;
  int _tick = 0;
  int _loadGeneration = 0;
  String? _currentPath;
  String? _inFlightPath;
  int _inFlightToken = 0;
  bool _pumpScheduled = false;

  int get count => _entries.length;
  int get bytes => _entries.values.fold<int>(
    0,
    (total, entry) => total + entry.image.width * entry.image.height * 4,
  );
  bool get hasProvider => _provider != null;

  ui.Image? imageFor(String path) => _entries[path]?.image;
  bool isOpaque(String path) => _entries[path]?.opaque ?? true;
  bool isFailed(String path) => _failed.contains(path);
  bool isWanted(String path) => _wanted.containsKey(path);

  void register(String path) {
    if (_disposed) return;
    _wanted[path] = ++_tick;
    _schedulePump();
  }

  void unregister(String path) {
    _wanted.remove(path);
    if (_currentPath == path) _currentPath = null;
  }

  void setCurrent(String? path) {
    _currentPath = path;
    if (path != null && _wanted.containsKey(path)) {
      _wanted[path] = ++_tick;
    }
    _schedulePump();
  }

  void _schedulePump() {
    if (_disposed || _pumpScheduled) return;
    _pumpScheduled = true;
    Future<void>.microtask(() {
      _pumpScheduled = false;
      if (!_disposed) unawaited(_pump());
    });
  }

  String? _choosePath() {
    final current = _currentPath;
    if (current != null &&
        _wanted.containsKey(current) &&
        !_entries.containsKey(current) &&
        !_failed.contains(current) &&
        _inFlightPath != current) {
      return current;
    }
    String? best;
    var bestTick = -1;
    for (final entry in _wanted.entries) {
      final path = entry.key;
      if (_entries.containsKey(path) ||
          _failed.contains(path) ||
          path == _inFlightPath) {
        continue;
      }
      if (entry.value > bestTick) {
        bestTick = entry.value;
        best = path;
      }
    }
    return best;
  }

  Future<void> _pump() async {
    if (_disposed || _inFlightPath != null) return;
    final path = _choosePath();
    if (path == null) return;
    final generation = _loadGeneration;
    final ThumbnailProvider ready;
    final existing = _provider;
    if (existing != null) {
      ready = existing;
    } else {
      final ThumbnailProvider started;
      try {
        started = await (_providerFuture ??= providerFactory());
      } catch (_) {
        _providerFuture = null;
        if (generation == _loadGeneration) {
          _failed.add(path);
          notifyListeners();
        }
        return;
      }
      if (_disposed) {
        await started.close();
        return;
      }
      if (_loadGeneration != generation) {
        // Worker was released while starting; leave it for the latest pump.
        _providerFuture = null;
        await started.close();
        return;
      }
      _provider = started;
      ready = started;
    }
    if (_disposed || _inFlightPath != null || generation != _loadGeneration) {
      return;
    }
    final token = ++_inFlightToken;
    _inFlightPath = path;
    try {
      final data = await ready.load(path);
      if (_disposed || generation != _loadGeneration) return;
      final ui.Image decoded;
      try {
        decoded = await decodeRgbaToImage(data.width, data.height, data.rgba);
      } catch (_) {
        _failed.add(path);
        return;
      }
      if (_disposed || generation != _loadGeneration) {
        decoded.dispose();
        return;
      }
      _put(path, decoded, data.opaque);
    } catch (_) {
      if (!_disposed && generation == _loadGeneration) _failed.add(path);
    } finally {
      if (_inFlightToken == token) {
        _inFlightPath = null;
        if (!_disposed) {
          notifyListeners();
          _schedulePump();
        }
      }
    }
  }

  void _put(String path, ui.Image image, bool opaque) {
    _entries.remove(path)?.image.dispose();
    _entries[path] = _ThumbEntry(image, opaque);
    while (_entries.length > maxEntries || bytes > byteBudget) {
      final oldest = _entries.keys.first;
      final removed = _entries.remove(oldest);
      removed?.image.dispose();
      // A mounted tile whose thumbnail no longer fits the bound must not
      // immediately re-enqueue the same evicted entry forever. It stays a
      // quiet placeholder until it is scrolled away/re-registered or budget
      // increases; the bound always wins over an unbounded reload loop.
      _wanted.remove(oldest);
    }
  }

  /// Stops the worker and drops pending requests but keeps decoded thumbnails
  /// within the cache budget for a quick reopen of the strip.
  Future<void> closeWorker() async {
    _loadGeneration++;
    _inFlightPath = null;
    _wanted.clear();
    _currentPath = null;
    final provider = _provider;
    final future = _providerFuture;
    _provider = null;
    _providerFuture = null;
    if (provider != null) {
      try {
        await provider.close();
      } catch (_) {}
    } else if (future != null) {
      unawaited(
        future.then((value) async {
          try {
            await value.close();
          } catch (_) {}
        }).catchError((_) {}),
      );
    }
  }

  /// New group: disposes cached pixels, invalidates in-flight work and stops
  /// the thumbnail worker. The next strip open lazily starts a fresh worker.
  Future<void> reset() async {
    _loadGeneration++;
    for (final entry in _entries.values) {
      entry.image.dispose();
    }
    _entries.clear();
    _failed.clear();
    _wanted.clear();
    _inFlightPath = null;
    _currentPath = null;
    final provider = _provider;
    final future = _providerFuture;
    _provider = null;
    _providerFuture = null;
    if (provider != null) {
      try {
        await provider.close();
      } catch (_) {}
    } else if (future != null) {
      unawaited(
        future.then((value) async {
          try {
            await value.close();
          } catch (_) {}
        }).catchError((_) {}),
      );
    }
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    _loadGeneration++;
    for (final entry in _entries.values) {
      entry.image.dispose();
    }
    _entries.clear();
    final provider = _provider;
    final future = _providerFuture;
    _provider = null;
    _providerFuture = null;
    if (provider != null) {
      unawaited(provider.close().catchError((_) {}));
    } else if (future != null) {
      unawaited(
        future.then((value) async {
          try {
            await value.close();
          } catch (_) {}
        }).catchError((_) {}),
      );
    }
    super.dispose();
  }
}
