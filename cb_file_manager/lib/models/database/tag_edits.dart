/// The difference between the common tags shown on open and the saved chips.
/// Keys match the case-insensitive uniqueness constraint on file_tags.
class TagEdits {
  TagEdits(Iterable<String> original, Iterable<String> selected) {
    final before = _byKey(original);
    final after = _byKey(selected);
    remove = before.keys.toSet().difference(after.keys.toSet());
    add = after..removeWhere((key, _) => before.containsKey(key));
  }

  static Map<String, String> _byKey(Iterable<String> tags) => {
    for (final tag in tags)
      if (tag.trim().isNotEmpty) tag.trim().toLowerCase(): tag.trim(),
  };

  late final Map<String, String> add;
  late final Set<String> remove;
  bool get isEmpty => add.isEmpty && remove.isEmpty;

  final changed = <String, List<String>>{};
  int added = 0;
  int removed = 0;

  /// Calculate each file's actual changes from its latest persisted tags.
  ({Set<String> deleted, Map<String, String> inserted}) apply(
    String path,
    List<String> tags,
  ) {
    final current = _byKey(tags);
    final deleted = remove.intersection(current.keys.toSet());
    final inserted = Map.of(add)
      ..removeWhere((key, _) => current.containsKey(key));
    if (deleted.isNotEmpty || inserted.isNotEmpty) {
      added += inserted.length;
      removed += deleted.length;
      current.removeWhere((key, _) => deleted.contains(key));
      changed[path] = [...current.values, ...inserted.values];
    }
    return (deleted: deleted, inserted: inserted);
  }
}
