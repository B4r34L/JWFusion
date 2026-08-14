/// A single browsable/exportable `Note` row, read out of a `.jwlibrary`
/// backup for the Explore screen. Deliberately separate from anything in
/// `domain/merge` — this is a read-only view model, not a merge-engine type,
/// and the two should never need to import each other.
class NoteEntry {
  const NoteEntry({
    required this.guid,
    required this.title,
    required this.content,
    required this.locationTitle,
    required this.tags,
    required this.created,
    required this.lastModified,
  });

  final String guid;

  /// May be empty - JW Library allows untitled notes.
  final String title;
  final String content;

  /// Human-readable citation from the note's linked `Location.Title`
  /// (e.g. "1 John 4:5"), or null if the note has no linked location.
  final String? locationTitle;

  final List<String> tags;

  /// ISO-8601 strings as stored in the database, kept as-is rather than
  /// parsed to `DateTime` - this screen only displays and exports them, it
  /// never compares or sorts by timestamp the way the merge engine does.
  final String? created;
  final String? lastModified;

  /// Grouping key for the note list, matching the "Ungrouped" fallback
  /// noted as an open question in EXPLORE_FEATURE_SCOPE.md.
  String get groupKey => locationTitle ?? 'Ungrouped';
}
