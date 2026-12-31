/// A friendly, user-facing rollup of raw table results - e.g. "Highlights"
/// for the `UserMark` table.
class CategorySummary {
  const CategorySummary(this.label, this.added, this.updated);

  final String label;
  final int added;
  final int updated;

  int get total => added + updated;
}

/// Raw table names grouped into the categories a JW Library user would
/// actually recognise. Order here is the display order.
const Map<String, List<String>> _categoryTables = <String, List<String>>{
  'Notes': ['Note'],
  'Highlights': ['UserMark'],
  'Bookmarks': ['Bookmark'],
  'Tags': ['Tag'],
  'Tag assignments': ['TagMap'],
  'Playlists': [],
  'Playlist items': [
    'PlaylistItem',
    'PlaylistItemAccuracy',
    'PlaylistItemIndependentMediaMap',
    'PlaylistItemLocationMap',
    'PlaylistItemMarker',
    'PlaylistItemMarkerBibleVerseMap',
    'PlaylistItemMarkerParagraphMap',
  ],
};

/// Tables that only hold part of a record already counted above. A highlight
/// is one `UserMark` row plus a `BlockRange` row for each stretch of text it
/// covers, so counting the ranges too would report more highlights than exist.
const Set<String> _uncountedTables = <String>{'BlockRange'};

/// What happened to people's own words and marks that they should hear about,
/// in the order the results screen lists them. The website counts the same
/// things under the same names.
enum MergeNotice {
  /// A note had different text in two backups; the later edit was kept.
  notesDiffer,

  /// A text box had different answers; the newer backup's was kept.
  answersDiffer,

  /// The same words were highlighted on two devices; one highlight was kept.
  highlightsCombined,

  /// A publication had no bookmark slot left.
  bookmarksFull,

  /// A highlight's place could not be matched.
  highlightsSkipped,

  /// A note's text was kept, but not the place it belongs to.
  notesDetached,

  /// Playlists use an old layout.
  playlistsSkipped,

  /// No backup had a photo or other file that one of them mentions.
  mediaMissing,

  /// Something the newest backup's layout has no place for.
  dataLeftOut,
}

/// Per-table merge counters.
class TableCounts {
  int added = 0;
  int updated = 0;
  int skipped = 0;

  @override
  String toString() => 'added: $added, updated: $updated, skipped: $skipped';
}

/// Summary of one source backup that participated in the merge.
class SourceSummary {
  SourceSummary({
    required this.path,
    required this.lastModified,
    required this.schemaVersion,
    required this.isBase,
  });

  final String path;
  final DateTime lastModified;
  final int schemaVersion;

  /// True for the newest backup, which is used as the merge base.
  final bool isBase;
}

/// Result of a completed merge, suitable for console output (Phase 2)
/// and for rendering in the UI (Phase 3).
class MergeReport {
  MergeReport();

  final Map<String, TableCounts> tables = <String, TableCounts>{};

  /// Technical details in English, for "Show details" and for support.
  /// [noticeCounts] is what people need to know.
  final List<String> warnings = <String>[];
  final Map<MergeNotice, Set<String>> _notices = <MergeNotice, Set<String>>{};
  final List<SourceSummary> sources = <SourceSummary>[];

  String outputPath = '';
  Duration elapsed = Duration.zero;
  bool integrityOk = false;

  /// How many of the added `Tag` rows are playlists, and how many of the
  /// added `TagMap` rows put an item in a playlist. JW Library keeps
  /// playlists in the tag tables, so [tables] counts them as tags.
  int playlistsAdded = 0;
  int playlistEntriesAdded = 0;

  /// [record] names the note, highlight, ..., so that one that differs in
  /// three backups counts once.
  void notice(MergeNotice kind, String record) =>
      (_notices[kind] ??= <String>{}).add(record);

  Map<MergeNotice, int> get noticeCounts => <MergeNotice, int>{
        for (final kind in MergeNotice.values)
          if (_notices[kind] case final records?) kind: records.length,
      };

  TableCounts counts(String table) =>
      tables.putIfAbsent(table, TableCounts.new);

  /// Rolls the raw per-table counts up into a handful of categories a user
  /// would recognise from JW Library (Notes, Highlights, Bookmarks, Tags,
  /// Playlists, ...), in a fixed display order. Categories with no activity are
  /// left out. Anything not covered by a named category (Location,
  /// IndependentMedia, InputField, ...) is folded into "Other data", except
  /// [_uncountedTables], which are left out entirely.
  List<CategorySummary> categorySummaries() {
    final claimed = <String>{};
    final result = <CategorySummary>[];

    _categoryTables.forEach((label, tableNames) {
      var added = 0;
      var updated = 0;
      for (final name in tableNames) {
        final counts = tables[name];
        if (counts == null) continue;
        added += counts.added;
        updated += counts.updated;
        claimed.add(name);
      }
      if (label == 'Tags') added -= playlistsAdded;
      if (label == 'Tag assignments') added -= playlistEntriesAdded;
      if (label == 'Playlists') added += playlistsAdded;
      if (added > 0 || updated > 0) {
        result.add(CategorySummary(label, added, updated));
      }
    });

    var otherAdded = 0;
    var otherUpdated = 0;
    tables.forEach((name, counts) {
      if (claimed.contains(name) || _uncountedTables.contains(name)) return;
      otherAdded += counts.added;
      otherUpdated += counts.updated;
    });
    if (otherAdded > 0 || otherUpdated > 0) {
      result.add(CategorySummary('Other data', otherAdded, otherUpdated));
    }
    return result;
  }

  String toConsoleString() {
    final buffer = StringBuffer();
    buffer.writeln('=== JW Fusion merge report ===');
    buffer.writeln('Sources (newest is used as base):');
    for (final s in sources) {
      final tag = s.isBase ? ' [BASE]' : '';
      buffer.writeln(
          '  - ${s.path}$tag  (lastModified: ${s.lastModified.toIso8601String()}, schema v${s.schemaVersion})');
    }
    buffer.writeln('Table results (records merged INTO the base):');
    final names = tables.keys.toList()..sort();
    for (final name in names) {
      buffer.writeln('  ${name.padRight(28)} ${tables[name]}');
    }
    noticeCounts.forEach(
        (kind, count) => buffer.writeln('Notice: ${kind.name} $count'));
    if (warnings.isEmpty) {
      buffer.writeln('Warnings: none');
    } else {
      buffer.writeln('Warnings:');
      for (final w in warnings) {
        buffer.writeln('  ! $w');
      }
    }
    buffer.writeln('Database integrity check: ${integrityOk ? 'OK' : 'FAILED'}');
    buffer.writeln('Output: $outputPath');
    buffer.writeln('Elapsed: ${elapsed.inMilliseconds} ms');
    return buffer.toString();
  }
}
