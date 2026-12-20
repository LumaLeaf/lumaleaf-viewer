import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:lumaleaf_viewer/src/persistence.dart';
import 'package:path/path.dart' as p;

void main() {
  late Directory temp;

  setUp(() async {
    temp = await Directory.systemTemp.createTemp('lumaleaf-viewer-prefs-');
  });

  tearDown(() async {
    if (await temp.exists()) await temp.delete(recursive: true);
  });

  test('missing preferences produce documented defaults', () {
    final store = FilePreferencesStore(File(p.join(temp.path, 'preferences.json')));
    final prefs = store.loadSync();
    expect(prefs.dark, isFalse);
    expect(prefs.bottomBarMode, BottomBarMode.pinned);
    expect(prefs.backdrop, TransparentBackdrop.checker);
  });

  test('saves only the small preference object atomically', () async {
    final file = File(p.join(temp.path, 'preferences.json'));
    final store = FilePreferencesStore(file);
    const prefs = ViewerPreferences(
      dark: true,
      bottomBarMode: BottomBarMode.auto,
      backdrop: TransparentBackdrop.black,
    );
    await store.save(prefs);
    final raw = jsonDecode(await file.readAsString()) as Map<String, dynamic>;
    expect(raw.keys.toSet(), <String>{'version', 'dark', 'bottomBar', 'backdrop'});
    expect(raw['version'], 1);
    expect(raw['dark'], isTrue);
    expect(raw['bottomBar'], 'auto');
    expect(raw['backdrop'], 'black');
    expect(raw.containsKey('recents'), isFalse);
    final reloaded = FilePreferencesStore(file).loadSync();
    expect(reloaded.dark, isTrue);
    expect(reloaded.bottomBarMode, BottomBarMode.auto);
    expect(reloaded.backdrop, TransparentBackdrop.black);
    final leftovers = temp.listSync().where((e) => e.path.endsWith('.tmp')).toList();
    expect(leftovers, isEmpty);
  });

  test('rapid saves are serialized and the newest revision wins', () async {
    final file = File(p.join(temp.path, 'preferences.json'));
    final store = FilePreferencesStore(file);
    final first = store.save(const ViewerPreferences(dark: true));
    final second = store.save(
      const ViewerPreferences(
        dark: false,
        bottomBarMode: BottomBarMode.auto,
        backdrop: TransparentBackdrop.white,
      ),
    );
    final third = store.save(
      const ViewerPreferences(
        dark: true,
        bottomBarMode: BottomBarMode.auto,
        backdrop: TransparentBackdrop.black,
      ),
    );
    await Future.wait(<Future<void>>[first, second, third]);
    final loaded = store.loadSync();
    expect(loaded.dark, isTrue);
    expect(loaded.bottomBarMode, BottomBarMode.auto);
    expect(loaded.backdrop, TransparentBackdrop.black);
  });

  test('legacy state.json is only a first-run dark fallback and is never modified', () async {
    final legacy = File(p.join(temp.path, 'state.json'));
    final legacyBytes = utf8.encode(
      jsonEncode(<String, Object?>{
        'version': 1,
        'dark': true,
        'recents': <Map<String, Object?>>[
          <String, Object?>{
            'path': r'C:\private\old-photo.png',
            'title': 'old-photo.png',
            'width': 10,
            'height': 20,
            'source': 'png',
            'updatedAt': '2026-01-02T03:04:05.000',
          },
        ],
      }),
    );
    await legacy.writeAsBytes(legacyBytes, flush: true);
    final prefsFile = File(p.join(temp.path, 'preferences.json'));
    final store = FilePreferencesStore(prefsFile);
    expect(store.hasLegacyFile, isTrue);
    final initial = store.loadSync();
    expect(initial.dark, isTrue);
    expect(initial.bottomBarMode, BottomBarMode.pinned);
    // Reading legacy recents would be unnecessary; the new model cannot hold
    // them, and the only file written is preferences.json.
    await store.save(const ViewerPreferences(dark: false));
    expect(await legacy.readAsBytes(), orderedEquals(legacyBytes));
    final parsedNew = jsonDecode(await prefsFile.readAsString()) as Map;
    expect(parsedNew.containsKey('recents'), isFalse);
    expect(store.loadSync().dark, isFalse);
    expect(store.loadSync().bottomBarMode, BottomBarMode.pinned);
  });

  test('legacy dark only applies until new preferences exist', () async {
    final legacy = File(p.join(temp.path, 'state.json'));
    await legacy.writeAsString(jsonEncode(<String, Object?>{'version': 1, 'dark': true, 'recents': []}));
    final file = File(p.join(temp.path, 'preferences.json'));
    final store = FilePreferencesStore(file);
    expect(store.loadSync().dark, isTrue);
    await store.save(const ViewerPreferences(dark: false));
    expect(store.loadSync().dark, isFalse);
    expect(await legacy.exists(), isTrue);
  });

  test('malformed files fall back harmlessly and unknown enum values use defaults', () async {
    final file = File(p.join(temp.path, 'preferences.json'));
    await file.writeAsString('{not json');
    final store = FilePreferencesStore(file);
    expect(store.loadSync().dark, isFalse);
    await file.writeAsString(
      jsonEncode(<String, Object?>{'dark': true, 'bottomBar': 'nope', 'backdrop': 42}),
    );
    final partial = store.loadSync();
    expect(partial.dark, isTrue);
    expect(partial.bottomBarMode, BottomBarMode.pinned);
    expect(partial.backdrop, TransparentBackdrop.checker);
    final legacy = File(p.join(temp.path, 'state.json'));
    await legacy.writeAsString('not json either');
    await file.delete();
    expect(store.loadSync().dark, isFalse);
  });

  test('memory store is synchronous and updates its value', () async {
    final store = MemoryPreferencesStore();
    expect(store.loadSync().dark, isFalse);
    await store.save(const ViewerPreferences(dark: true, bottomBarMode: BottomBarMode.auto));
    expect(store.value.dark, isTrue);
    expect(store.loadSync().bottomBarMode, BottomBarMode.auto);
  });
}
