/// The groups the results screen counts, in display order. Each one is
/// something people know from JW Library, so places (`Location`) and the
/// parts of a highlight or playlist item are left out.
enum MergeCategory {
  notes(['Note']),
  highlights(['UserMark']),
  bookmarks(['Bookmark']),
  typedAnswers(['InputField']),
  tags(['Tag']),
  taggedItems(['TagMap']),
  playlists([]),
  playlistItems(['PlaylistItem']),
  photosAndFiles(['IndependentMedia']);

  const MergeCategory(this.tables);

  final List<String> tables;
}

class CategorySummary {
  const CategorySummary(this.category, this.added, this.updated);

  final MergeCategory category;
  final int added;
  final int updated;
}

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

/// Result of a completed merge, for the results screen and the command line.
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

  /// What the merged backup holds.
  int totalNotes = 0;
  int totalHighlights = 0;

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

  /// What the merge changed, without the groups where nothing did.
  List<CategorySummary> categorySummaries() {
    final result = <CategorySummary>[];
    for (final category in MergeCategory.values) {
      var added = switch (category) {
        MergeCategory.tags => -playlistsAdded,
        MergeCategory.taggedItems => -playlistEntriesAdded,
        MergeCategory.playlists => playlistsAdded,
        _ => 0,
      };
      var updated = 0;
      for (final table in category.tables) {
        added += tables[table]?.added ?? 0;
        updated += tables[table]?.updated ?? 0;
      }
      if (added > 0 || updated > 0) {
        result.add(CategorySummary(category, added, updated));
      }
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
