import 'note_entry.dart';

/// A single matched character range within a piece of text, used to drive
/// highlighting in the UI. `[start, end)`, same convention as `Match`.
class TextMatch {
  const TextMatch(this.start, this.end);
  final int start;
  final int end;
}

/// Word-boundary-anchored, multi-token, case-insensitive search over
/// [NoteEntry] fields.
///
/// Deliberately not naive substring matching: a plain `contains()` search
/// for "loss" would also match inside "Colossians" (the letters happen to
/// line up mid-word). Anchoring every token to a word boundary (`\b`) means
/// a match only counts when the term actually starts a word - "loss"
/// matches "lost" or "loss" itself, but not the middle of "Colossians".
/// This is the same behaviour real search boxes use, and it's what makes
/// the earlier plain-substring version inaccurate.
///
/// A multi-word query ("faith trial") requires every token to match
/// somewhere in the note (AND, not "match the exact phrase") - the more
/// common and more forgiving behaviour for a personal-notes search box.
class NoteSearch {
  NoteSearch(String query) : _patterns = _buildPatterns(query);

  final List<RegExp> _patterns;

  static List<RegExp> _buildPatterns(String query) => query
      .trim()
      .split(RegExp(r'\s+'))
      .where((token) => token.isNotEmpty)
      .map((token) => RegExp(r'\b' + RegExp.escape(token), caseSensitive: false))
      .toList(growable: false);

  bool get isEmpty => _patterns.isEmpty;

  /// True if every token matches somewhere across the note's searchable
  /// fields - title, content, linked location's citation, and tags.
  bool matches(NoteEntry note) {
    if (_patterns.isEmpty) return true;
    final haystack = <String>[
      note.title,
      note.content,
      note.locationTitle ?? '',
      note.tags.join(' '),
    ].join('\n');
    return _patterns.every((pattern) => pattern.hasMatch(haystack));
  }

  /// Every matched range within [text] (for any token), merged where they
  /// overlap and sorted left-to-right, for highlighting. Independent of
  /// [matches] - a given field can have zero matches even when the note as
  /// a whole matches, if the hit was in a different field.
  List<TextMatch> matchesIn(String text) {
    if (_patterns.isEmpty || text.isEmpty) return const <TextMatch>[];
    final raw = <TextMatch>[];
    for (final pattern in _patterns) {
      for (final m in pattern.allMatches(text)) {
        raw.add(TextMatch(m.start, m.end));
      }
    }
    if (raw.isEmpty) return const <TextMatch>[];
    raw.sort((a, b) => a.start.compareTo(b.start));

    final merged = <TextMatch>[raw.first];
    for (final next in raw.skip(1)) {
      final last = merged.last;
      if (next.start <= last.end) {
        if (next.end > last.end) {
          merged[merged.length - 1] = TextMatch(last.start, next.end);
        }
      } else {
        merged.add(next);
      }
    }
    return merged;
  }
}
