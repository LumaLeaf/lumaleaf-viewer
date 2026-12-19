import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:lumaleaf_viewer/src/models.dart';
import 'package:lumaleaf_viewer/src/persistence.dart';
import 'package:path/path.dart' as p;

void main() {
  late Directory temp;

  setUp(() async {
    temp = await Directory.systemTemp.createTemp('lumaleaf-viewer-store-');
  });

  tearDown(() async {
    if (await temp.exists()) await temp.delete(recursive: true);
  });

  test('missing and malformed state files are harmless', () async {
    final store = FileViewerStore(File(p.join(temp.path, 'state.json')));
    final empty = await store.load();
    expect(empty.dark, isFalse);
    expect(empty.recents, isEmpty);

    await store.file.writeAsString('not-json{');
    final broken = await store.load();
    expect(broken.recents, isEmpty);

    await store.file.writeAsString('[1,2,3]');
    final wrongShape = await store.load();
    expect(wrongShape.recents, isEmpty);
  });

  test('saves preferences and recents atomically, then reloads them', () async {
    final file = File(p.join(temp.path, 'nested', 'state.json'));
    final store = FileViewerStore(file);
    final when = DateTime(2026, 12, 19, 9, 30);
    await store.save(
      ViewerStoredState(
        dark: true,
        recents: <RecentImage>[
          RecentImage(
            path: r'C:\Pictures\garden.png',
            title: 'garden.png',
            width: 1600,
            height: 1200,
            source: ViewerSourceFormat.png,
            updatedAt: when,
          ),
          RecentImage(
            path: r'C:\Pictures\late.qwir',
            title: 'late.qwir',
            width: 48,
            height: 32,
            source: ViewerSourceFormat.qwir,
            updatedAt: when.subtract(const Duration(days: 1)),
          ),
        ],
      ),
    );
    expect(await file.exists(), isTrue);
    final restored = await FileViewerStore(file).load();
    expect(restored.dark, isTrue);
    expect(restored.recents, hasLength(2));
    expect(restored.recents.first.title, 'garden.png');
    expect(restored.recents.first.width, 1600);
    expect(restored.recents.first.source, ViewerSourceFormat.png);
    expect(restored.recents.first.updatedAt, when);
    expect(restored.recents.last.source, ViewerSourceFormat.qwir);
  });

  test('drops entries without a path but keeps valid neighbours', () async {
    final file = File(p.join(temp.path, 'state.json'));
    await file.writeAsString(
      '{"version":1,"dark":false,"recents":['
      '{"path":"","title":"missing","width":1,"height":1,"source":"png"},'
      '{"path":"C:/ok.png","title":"ok.png","width":12,"height":10,"source":"png"}'
      ']}',
    );
    final restored = await FileViewerStore(file).load();
    expect(restored.recents, hasLength(1));
    expect(restored.recents.single.path, 'C:/ok.png');
  });

  test('serializes rapid saves so the newest revision wins', () async {
    final store = FileViewerStore(File(p.join(temp.path, 'state.json')));
    final futures = <Future<void>>[];
    for (var i = 0; i < 8; i++) {
      futures.add(
        store.save(
          ViewerStoredState(
            dark: i.isEven,
            recents: <RecentImage>[
              RecentImage(
                path: 'C:/$i.png',
                title: '$i.png',
                width: i + 1,
                height: 1,
                source: ViewerSourceFormat.png,
                updatedAt: DateTime(2026, 12, 19, 12, i),
              ),
            ],
          ),
        ),
      );
    }
    await Future.wait(futures);
    final restored = await store.load();
    expect(restored.dark, isFalse);
    expect(restored.recents.single.title, '7.png');
  });

  test('memory store is a synchronous-completing test double', () async {
    final store = MemoryViewerStore(
      initial: ViewerStoredState(
        recents: <RecentImage>[
          RecentImage(
            path: 'C:/a.png',
            title: 'a.png',
            width: 4,
            height: 3,
            source: ViewerSourceFormat.png,
            updatedAt: DateTime(2026),
          ),
        ],
      ),
    );
    final loaded = await store.load();
    expect(loaded.recents.single.title, 'a.png');
    await store.save(const ViewerStoredState(dark: true));
    expect(store.value.dark, isTrue);
  });
}
