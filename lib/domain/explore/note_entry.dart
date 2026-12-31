/// One note in Explore, read from a backup.
class NoteEntry {
  const NoteEntry({
    this.title = '',
    this.content = '',
    this.reference,
    this.tags = const <String>[],
    this.date,
  });

  /// May be empty: JW Library allows untitled notes.
  final String title;
  final String content;

  /// Where the note is, e.g. "1 John 4", "Bible 40:5", "mwb \u2014 May 2023"
  /// or "lff". Null for a note without a place. Notes are grouped by it.
  final String? reference;

  final List<String> tags;

  /// When the note was made, or else last changed.
  final DateTime? date;
}

/// Order of the groups: by name, with numbers inside names by their value
/// ("Psalm 9" before "Psalm 10"), and notes without a place last.
int compareReferences(String? a, String? b) {
  if (a == null || b == null) return (a == null ? 1 : 0) - (b == null ? 1 : 0);
  final left = _parts(a), right = _parts(b);
  for (var i = 0; i < left.length && i < right.length; i++) {
    final numbers = (BigInt.tryParse(left[i]), BigInt.tryParse(right[i]));
    final order = switch (numbers) {
      (final x?, final y?) => x.compareTo(y),
      _ => left[i].compareTo(right[i]),
    };
    if (order != 0) return order;
  }
  final length = left.length.compareTo(right.length);
  return length != 0 ? length : a.compareTo(b);
}

List<String> _parts(String text) => RegExp(r'\d+|\D+')
    .allMatches(text.toLowerCase())
    .map((m) => m[0]!)
    .toList(growable: false);
