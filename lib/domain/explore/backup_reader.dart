import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:sqlite3/sqlite3.dart';

import '../../infrastructure/archive/jwlibrary_archive.dart';
import 'note_entry.dart';

/// Reads the notes in one backup for the Explore screen. Read-only: it never
/// touches the original file, and deletes what it unpacks when finished. The
/// website's explore-core.js names the places in the same way.
class BackupReader {
  const BackupReader();

  final JwLibraryArchive _archive = const JwLibraryArchive();

  /// Extracts [backupFile] into a fresh subdirectory of [workDir] (which the
  /// caller owns) and returns its notes. [monthName] writes the month of a
  /// magazine or workbook, e.g. "May 2023".
  Future<List<NoteEntry>> readNotes({
    required File backupFile,
    required Directory workDir,
    String Function(DateTime month) monthName = _englishMonth,
  }) async {
    final session = Directory(p.join(workDir.path,
        'jwfusion_explore_${DateTime.now().millisecondsSinceEpoch}'));
    await session.create(recursive: true);
    Database? db;
    try {
      await _archive.extract(backupFile, session);
      final dbFile = File(p.join(session.path, 'userData.db'));
      if (!dbFile.existsSync()) {
        throw FormatException('No userData.db found inside '
            '${backupFile.path} - not a JW Library backup.');
      }
      db = sqlite3.open(dbFile.path, mode: OpenMode.readOnly);
      return _readNotes(db, monthName);
    } finally {
      db?.close();
      try {
        await session.delete(recursive: true);
      } on FileSystemException {
        // Non-fatal; OS temp cleanup collects leftovers.
      }
    }
  }

  List<NoteEntry> _readNotes(
      Database db, String Function(DateTime month) monthName) {
    Set<String> names(String sql) =>
        {for (final row in db.select(sql)) row['name'] as String};
    final tables = names("SELECT name FROM sqlite_master WHERE type = 'table';");
    if (!tables.contains('Note')) return const <NoteEntry>[];

    final tagsByNote = <int, List<String>>{};
    if (tables.containsAll(const ['TagMap', 'Tag'])) {
      for (final row in db.select(
          'SELECT tm.NoteId AS NoteId, t.Name AS Name FROM TagMap tm '
          'JOIN Tag t ON t.TagId = tm.TagId WHERE tm.NoteId IS NOT NULL '
          'ORDER BY t.Name;')) {
        (tagsByNote[row['NoteId'] as int] ??= <String>[])
            .add(row['Name'] as String);
      }
    }

    // Old layouts have no Created, and some columns of Location came later.
    final noteColumns = names('PRAGMA table_info(Note);');
    final hasPlaces = tables.contains('Location');
    final placeColumns = hasPlaces
        ? names('PRAGMA table_info(Location);')
        : const <String>{};
    String place(String column) =>
        '${placeColumns.contains(column) ? 'l.$column' : 'NULL'} '
        'AS Place$column';
    final rows = db.select('SELECT n.NoteId, n.Title, n.Content, '
        'n.LastModified, '
        '${noteColumns.contains('Created') ? 'n.Created' : 'NULL'} AS Created, '
        '${place('Title')}, ${place('BookNumber')}, '
        '${place('ChapterNumber')}, ${place('KeySymbol')}, '
        '${place('IssueTagNumber')} FROM Note n'
        '${hasPlaces ? ' LEFT JOIN Location l ON l.LocationId = n.LocationId' : ''}'
        ' ORDER BY n.NoteId;');

    return [
      for (final row in rows)
        NoteEntry(
          title: (row['Title'] as String?)?.trim() ?? '',
          content: (row['Content'] as String?) ?? '',
          reference: _reference(row, monthName),
          tags: tagsByNote[row['NoteId']] ?? const <String>[],
          date: _date(row['Created']) ?? _date(row['LastModified']),
        ),
    ];
  }

  static DateTime? _date(Object? value) =>
      value is String ? DateTime.tryParse(value) : null;

  /// The name of the place a note belongs to. Notes in publications often
  /// have no title there, only the publication's short code and its issue.
  static String? _reference(
      Row row, String Function(DateTime month) monthName) {
    final title = row['PlaceTitle'];
    if (title is String && title.trim().isNotEmpty) return title.trim();
    final book = row['PlaceBookNumber'], chapter = row['PlaceChapterNumber'];
    if (book is int && book > 0 && chapter is int && chapter > 0) {
      return 'Bible $book:$chapter';
    }
    final symbol = row['PlaceKeySymbol'];
    if (symbol is! String || symbol.isEmpty) return null;
    // 20230500 is the issue of May 2023.
    final issue = row['PlaceIssueTagNumber'];
    if (issue is int) {
      final year = issue ~/ 10000, month = issue % 10000 ~/ 100;
      if (year > 1950 && month >= 1 && month <= 12) {
        return '$symbol \u2014 ${monthName(DateTime(year, month))}';
      }
    }
    return symbol;
  }
}

String _englishMonth(DateTime month) => '${const [
      'January', 'February', 'March', 'April', 'May', 'June', 'July', //
      'August', 'September', 'October', 'November', 'December',
    ][month.month - 1]} ${month.year}';
