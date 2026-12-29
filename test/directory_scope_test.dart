import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:lumaleaf_viewer/src/browser/directory_scope.dart';
import 'package:lumaleaf_viewer/src/browser/viewer_sequence.dart';
import 'package:path/path.dart' as p;

class _OpenPolicy implements DirectoryAccessPolicy {
  const _OpenPolicy({this.allowDir = true, this.allowFile = true});
  final bool allowDir;
  final bool allowFile;

  @override
  Future<bool> allowDirectory(String directoryPath) async => allowDir;

  @override
  Future<bool> allowPrefetchFile(String filePath) async => allowFile;
}

void main() {
  group('natural file-name ordering', () {
    test('numeric runs compare by value, including multiple digits', () {
      final names = <String>['img10.png', 'img2.png', 'img1.png', 'img01.png'];
      names.sort(naturalComparePaths);
      expect(names, <String>['img1.png', 'img01.png', 'img2.png', 'img10.png']);
      final plain = <String>['10.png', '2.png', '1.png', '0.png'];
      plain.sort(naturalComparePaths);
      expect(plain, <String>['0.png', '1.png', '2.png', '10.png']);
    });

    test('Chinese, English, digits and punctuation stay deterministic', () {
      final names = <String>['图10.png', '图2.png', '图1.png', 'img10.png', 'img2.png', 'img1.png', '10.png', '2.png', '1.png', 'b.png', 'B.png', 'a.png', 'A.png', '_x.png', '-x.png'];
      final sorted = List<String>.of(names)..sort(naturalComparePaths);
      expect(sorted.indexOf('1.png'), lessThan(sorted.indexOf('2.png')));
      expect(sorted.indexOf('2.png'), lessThan(sorted.indexOf('10.png')));
      expect(sorted.indexOf('img1.png'), lessThan(sorted.indexOf('img2.png')));
      expect(sorted.indexOf('img2.png'), lessThan(sorted.indexOf('img10.png')));
      expect(sorted.indexOf('图1.png'), lessThan(sorted.indexOf('图2.png')));
      expect(sorted.indexOf('图2.png'), lessThan(sorted.indexOf('图10.png')));
      expect(sorted.indexOf('A.png'), lessThan(sorted.indexOf('a.png')));
      expect(sorted.indexOf('B.png'), lessThan(sorted.indexOf('b.png')));
      expect(sorted, hasLength(names.length));
    });

    test('full long paths sort by basename and remain stable for ties', () {
      final root = p.joinAll(<String>['C:', 'a very long directory name with spaces', '子目录', 'and-more', 'segments']);
      final a = p.join(root, 'photo2.png');
      final b = p.join(root, 'photo10.png');
      expect(naturalComparePaths(a, b), lessThan(0));
      expect(naturalCompareNames('Photo10.png', 'photo2.png'), greaterThan(0));
      expect(naturalCompareNames('same.png', 'same.png'), 0);
    });
  });

  group('candidate and format predicates', () {
    test('only raster extensions are directory candidates', () {
      for (final name in <String>['a.png', 'a.PNG', 'b.jpg', 'b.JPEG', 'x.apng', 'a.gif', 'a.WEBP', 'a.bmp', 'x.TIF', 'x.tiff', r'C:\x\c.png']) {
        expect(isRasterCandidateExtension(name), isTrue, reason: name);
      }
      for (final name in <String>['a.qwir', 'a.qwb', 'noextension']) {
        expect(isRasterCandidateExtension(name), isFalse, reason: name);
      }
    });

    test('projects and images are explicit open extensions but projects never auto-expand', () {
      expect(isProjectExtension('design.QWB'), isTrue);
      expect(isProjectExtension('design.qwir'), isTrue);
      expect(isSupportedOpenExtension('x.png'), isTrue);
      expect(isSupportedOpenExtension('x.tiff'), isTrue);
    });

    test('cloud path heuristic recognizes common synced folder names', () {
      for (final path in <String>[
        r'C:\Users\me\OneDrive\Pictures\a.png',
        r'C:\Users\me\OneDrive - Contoso\Pictures\a.png',
        r'D:\Dropbox\Photos\a.png',
        r'D:\Google Drive\a.png',
        r'E:\iCloudDrive\a.png',
        r'C:\Users\me\Box Sync\a.png',
      ]) {
        expect(LocalOnlyDirectoryPolicy.isLikelyCloudPath(path), isTrue, reason: path);
      }
      expect(LocalOnlyDirectoryPolicy.isLikelyCloudPath(r'C:\Pictures\OneDrive-backup\a.png'), isFalse);
      expect(LocalOnlyDirectoryPolicy.isLikelyCloudPath(r'C:\Pictures\a.png'), isFalse);
    });

    test('local-only policy rejects UNC, cloud names and relative/nonexistent paths', () async {
      const policy = LocalOnlyDirectoryPolicy();
      expect(await policy.allowDirectory(r'\\server\share\pics'), isFalse);
      expect(await policy.allowDirectory(r'C:\Users\me\OneDrive\Pictures'), isFalse);
      expect(await policy.allowDirectory('relative/folder'), isFalse);
      expect(await policy.allowDirectory(r'Z:\this-drive-does-not-exist-xyz\pics'), isFalse);
      expect(await policy.allowPrefetchFile(r'\\server\share\a.png'), isFalse);
    });
  });

  group('local directory neighbor source', () {
    late Directory temp;
    late String root;

    setUp(() async {
      temp = await Directory.systemTemp.createTemp('lumaleaf-viewer-dir-');
      root = temp.path;
      for (final name in <String>['10.png', '2.png', 'a.JPG', '图10.png', '图2.png', 'note.txt', 'design.qwir']) {
        await File(p.join(root, name)).writeAsBytes(<int>[0], flush: true);
      }
      final sub = Directory(p.join(root, 'sub'));
      await sub.create();
      await File(p.join(sub.path, '3.png')).writeAsBytes(<int>[0], flush: true);
    });

    tearDown(() async {
      if (await temp.exists()) await temp.delete(recursive: true);
    });

    test('lists only current-level raster files, naturally sorted, including the opened file', () async {
      final source = const LocalDirectoryNeighborSource(policy: _OpenPolicy());
      final opened = p.join(root, '2.png');
      final result = await source.listNeighbors(opened);
      expect(result, isNotNull);
      expect(result!.map(p.basename).toList(), <String>['2.png', '10.png', 'a.JPG', '图2.png', '图10.png']);
      expect(result.any((path) => p.basename(path) == 'note.txt'), isFalse);
      expect(result.any((path) => p.basename(path) == 'design.qwir'), isFalse);
      expect(result.any((path) => p.basename(path) == '3.png'), isFalse);
      expect(result.any((path) => p.basename(path) == '2.png'), isTrue);
    });

    test('explicit unsupported extension or missing/denied directory never expands', () async {
      final source = const LocalDirectoryNeighborSource(policy: _OpenPolicy());
      expect(await source.listNeighbors(p.join(root, 'note.txt')), isNull);
      expect(await source.listNeighbors(p.join(root, 'design.qwir')), isNull);
      expect(await source.listNeighbors(p.join(root, 'missing.png')), isNull);
      const denied = LocalDirectoryNeighborSource(policy: _OpenPolicy(allowDir: false));
      expect(await denied.listNeighbors(p.join(root, '2.png')), isNull);
      expect(denied.canExpandSingle(p.join(root, 'design.qwb')), isFalse);
      expect(denied.canExpandSingle(p.join(root, '2.png')), isTrue);
    });

    test('prefetch permission is per file and directory', () async {
      final allowed = const LocalDirectoryNeighborSource(policy: _OpenPolicy());
      expect(await allowed.canPrefetch(p.join(root, '2.png')), isTrue);
      expect(await allowed.canPrefetch(p.join(root, 'note.txt')), isFalse);
      final denied = const LocalDirectoryNeighborSource(policy: _OpenPolicy(allowFile: false));
      expect(await denied.canPrefetch(p.join(root, '2.png')), isFalse);
    });

    test('real local policy permits a plain repo/temp-like fixed-drive directory', () async {
      const policy = LocalOnlyDirectoryPolicy();
      // The test temp directory lives on the workspace's fixed local drive.
      // On a machine whose temp is redirected to a network/cloud path this is
      // intentionally false; only assert the positive case when detected local.
      if (!LocalOnlyDirectoryPolicy.isLikelyCloudPath(root) && !root.startsWith(r'\\')) {
        expect(await policy.allowDirectory(root), isTrue, reason: root);
        final opened = p.join(root, '2.png');
        expect(await policy.allowPrefetchFile(opened), isTrue, reason: opened);
      }
    });
  });

  group('ViewerSequence scope invariant', () {
    test('explicit multi selection preserves order and removes duplicates', () {
      final seq = ViewerSequence.selected(const <String>['b.png', 'a.png', 'b.png', 'c.png']);
      expect(seq.items, <String>['b.png', 'a.png', 'c.png']);
      expect(seq.index, 0);
      expect(seq.fixedScope, isTrue);
      expect(seq.directoryResolved, isTrue);
      expect(seq.canResolveDirectory, isFalse);
      expect(seq.resolveDirectory(const <String>['x.png', 'b.png']).items, seq.items);
    });

    test('single file resolves to its directory while keeping it current', () {
      final seq = ViewerSequence.single('b.png');
      expect(seq.canResolveDirectory, isTrue);
      final resolved = seq.resolveDirectory(const <String>['a.png', 'b.png', 'c.png']);
      expect(resolved.items, <String>['a.png', 'b.png', 'c.png']);
      expect(resolved.index, 1);
      expect(resolved.canResolveDirectory, isFalse);
      expect(resolved.directoryResolved, isTrue);
    });

    test('single file missing from candidates or disabled resolution stays single', () {
      final seq = ViewerSequence.single('b.png');
      final missing = seq.resolveDirectory(const <String>['a.png']);
      expect(missing.items, <String>['b.png']);
      expect(missing.canResolveDirectory, isFalse);
      final disabled = ViewerSequence.single('b.qwir', allowDirectory: false);
      expect(disabled.canResolveDirectory, isFalse);
      expect(disabled.resolveDirectory(const <String>['b.qwir']).items, <String>['b.qwir']);
    });

    test('empty selection stays empty and navigation bounds are derived from index', () {
      final empty = ViewerSequence.selected(const <String>[' ', '']);
      expect(empty.isEmpty, isTrue);
      expect(empty.length, 0);
      final seq = ViewerSequence.selected(const <String>['a.png', 'b.png']);
      expect(seq.hasNext, isTrue);
      expect(seq.hasPrevious, isFalse);
      final end = seq.withIndex(9);
      expect(end.index, 1);
      expect(end.hasNext, isFalse);
      expect(end.hasPrevious, isTrue);
    });
  });
}
