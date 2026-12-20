import '../models.dart';

/// Immutable browsing range. This is separate from viewport memory and from
/// native edit sessions. A single explicit file can be expanded to its local
/// directory once; a multi-file selection stays exactly as selected.
class ViewerSequence {
  const ViewerSequence._({
    required this.items,
    required this.index,
    required this.fixedScope,
    required this.directoryResolved,
  });

  const ViewerSequence.empty()
    : items = const <String>[],
      index = 0,
      fixedScope = true,
      directoryResolved = true;

  factory ViewerSequence.single(String path, {bool allowDirectory = true}) =>
      ViewerSequence._(
        items: List<String>.unmodifiable(<String>[path]),
        index: 0,
        fixedScope: !allowDirectory,
        directoryResolved: !allowDirectory,
      );

  factory ViewerSequence.selected(List<String> paths) {
    final seen = <String>{};
    final items = <String>[];
    for (final raw in paths) {
      final path = raw.trim();
      if (path.isEmpty) continue;
      if (seen.add(pathKey(path))) items.add(path);
    }
    if (items.isEmpty) return const ViewerSequence.empty();
    if (items.length == 1) return ViewerSequence.single(items.single);
    return ViewerSequence._(
      items: List<String>.unmodifiable(items),
      index: 0,
      fixedScope: true,
      directoryResolved: true,
    );
  }

  final List<String> items;
  final int index;
  final bool fixedScope;
  final bool directoryResolved;

  int get length => items.length;
  bool get isEmpty => items.isEmpty;
  bool get isNotEmpty => items.isNotEmpty;
  bool get isSingle => length == 1;
  String get currentPath => items[index.clamp(0, items.length - 1)];
  int get previousIndex => index - 1;
  int get nextIndex => index + 1;
  bool get hasPrevious => index > 0;
  bool get hasNext => index >= 0 && index < length - 1;
  bool get canResolveDirectory =>
      !fixedScope && !directoryResolved && items.length == 1;

  ViewerSequence withIndex(int newIndex) {
    if (isEmpty) return this;
    final clamped = newIndex.clamp(0, length - 1);
    return ViewerSequence._(
      items: items,
      index: clamped,
      fixedScope: fixedScope,
      directoryResolved: directoryResolved,
    );
  }

  ViewerSequence withItemsAndIndex(List<String> newItems, int newIndex) =>
      ViewerSequence._(
        items: List<String>.unmodifiable(newItems),
        index: newIndex.clamp(0, newItems.isEmpty ? 0 : newItems.length - 1),
        fixedScope: fixedScope,
        directoryResolved: directoryResolved,
      );

  ViewerSequence resolvedWithoutExpansion() {
    if (directoryResolved) return this;
    return ViewerSequence._(
      items: items,
      index: index,
      fixedScope: fixedScope,
      directoryResolved: true,
    );
  }

  /// Integrates a sorted directory listing while keeping the opened file as
  /// the current target. Returns this sequence unchanged when that file is not
  /// part of the safe directory candidate set.
  ViewerSequence resolveDirectory(List<String> directoryPaths) {
    if (!canResolveDirectory) return this;
    final currentKey = pathKey(items.single);
    final found = directoryPaths.indexWhere(
      (candidate) => pathKey(candidate) == currentKey,
    );
    if (found < 0 || directoryPaths.isEmpty) return resolvedWithoutExpansion();
    return ViewerSequence._(
      items: List<String>.unmodifiable(directoryPaths),
      index: found,
      fixedScope: fixedScope,
      directoryResolved: true,
    );
  }
}
