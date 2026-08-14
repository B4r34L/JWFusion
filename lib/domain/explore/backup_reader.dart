import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:sqlite3/sqlite3.dart';

import '../../infrastructure/archive/jwlibrary_archive.dart';
import 'note_entry.dart';

/// Reads a single `.jwlibrary` backup and returns its notes as [NoteEntry]
/// values, for the Explore screen. Strictly read-only: opens the extracted
/// database with `OpenMode.readOnly`, runs SELECTs only, and deletes its own
/// scratch directory when finished. Never touches the original file.
///
/// Deliberately independent of `JwMergeEngine` in `domain/merge` - no shared
/// state, no shared SQL, no imports between the two files. That separation
/// is intentional: nothing this class does can affect merge behaviour, and
/// nothing here needs to be as careful as the merge engine does about
/// primary keys, foreign keys, or conflict resolution, because it never
/// writes anything back.
class BackupReader {
  const BackupReader();

  final JwLibraryArchive _archive = const JwLibraryArchive();

  /// Extracts [backupFile] into a fresh subdirectory of [workDir] (which the
  /// caller owns) and returns every `Note` row it contains, each carrying
  /// its linked location title and tag names.
  Future<List<NoteEntry>> readNotes({
    required File backupFile,
    required Directory workDir,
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
      return _readNotes(db);
    } finally {
      db?.dispose();
      try {
        await session.delete(recursive: true);
      } on FileSystemException {
        // Non-fatal; OS temp cleanup collects leftovers.
      }
    }
  }

  List<NoteEntry> _readNotes(Database db) {
    final tables = db
        .select("SELECT name FROM sqlite_master WHERE type = 'table';")
        .map((row) => row['name'] as String)
        .toSet();
    if (!tables.contains('Note')) return const <NoteEntry>[];

    // Old schemas (v8) have no Created column - same guard the merge
    // engine uses on the read side.
    final hasCreated = db
        .select('PRAGMA table_info(Note);')
        .map((row) => row['name'] as String)
        .contains('Created');

    // Tags per NoteId, gathered once rather than re-queried per note.
    final tagsByNote = <int, List<String>>{};
    if (tables.contains('TagMap') && tables.contains('Tag')) {
      for (final row in db.select(
          'SELECT tm.NoteId AS NoteId, t.Name AS Name FROM TagMap tm '
          'JOIN Tag t ON t.TagId = tm.TagId WHERE tm.NoteId IS NOT NULL;')) {
        tagsByNote
            .putIfAbsent(row['NoteId'] as int, () => <String>[])
            .add(row['Name'] as String);
      }
    }

    final createdExpr = hasCreated ? 'n.Created' : 'NULL';
    final sql = tables.contains('Location')
        ? 'SELECT n.NoteId AS NoteId, n.Guid AS Guid, n.Title AS Title, '
            'n.Content AS Content, n.LastModified AS LastModified, '
            '$createdExpr AS Created, l.Title AS LocationTitle '
            'FROM Note n LEFT JOIN Location l ON l.LocationId = n.LocationId;'
        : 'SELECT n.NoteId AS NoteId, n.Guid AS Guid, n.Title AS Title, '
            'n.Content AS Content, n.LastModified AS LastModified, '
            '$createdExpr AS Created, NULL AS LocationTitle FROM Note n;';

    final entries = <NoteEntry>[];
    for (final row in db.select(sql)) {
      final noteId = row['NoteId'] as int;
      entries.add(NoteEntry(
        guid: row['Guid'] as String,
        title: (row['Title'] as String?) ?? '',
        content: (row['Content'] as String?) ?? '',
        locationTitle: row['LocationTitle'] as String?,
        tags: tagsByNote[noteId] ?? const <String>[],
        created: row['Created'] as String?,
        lastModified: row['LastModified'] as String?,
      ));
    }
    return entries;
  }
}
