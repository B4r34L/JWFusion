import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;
import 'package:sqlite3/sqlite3.dart';

import '../../infrastructure/archive/jwlibrary_archive.dart';
import 'backup_manifest.dart';
import 'locations.dart';
import 'merge_exceptions.dart';
import 'merge_report.dart';
import 'merge_tables.dart';

/// What the engine is doing, for the progress screen.
enum MergeStage { starting, reading, merging, checking, packing, done }

/// Progress callback: [progress] is 0.0..1.0. [fileName] is the backup being
/// read or merged.
typedef MergeProgress = void Function(
    double progress, MergeStage stage, String? fileName);

/// Merges any number of `.jwlibrary` backups into a single valid backup.
///
/// Strategy ("Smart Merge"):
/// * The newest backup (by its database `LastModified` value) becomes the
///   BASE. Its database is copied verbatim to the output, so the base is
///   always a byte-perfect, schema-correct JW Library database.
/// * Every other backup is merged INTO the base, newest first. Records are
///   matched on their natural keys, never on raw integer primary keys:
///     - Note            -> Guid
///     - UserMark        -> UserMarkGuid, or exactly the same words
///     - Tag             -> (Type, Name)
///     - Location        -> see locations.dart
///     - IndependentMedia-> content Hash
///     - Bookmark        -> the place it marks, whatever its slot
///     - InputField      -> (LocationId, TextTag)
///     - PlaylistItem    -> full content signature (label, trims, media
///                          hashes, locations, markers)
/// * Unique records are inserted with freshly assigned primary keys and all
///   foreign keys remapped.
/// Deletion policy (audit M3, explicit product decision): this is a
/// union merge with no tombstones. A note/highlight/bookmark deleted
/// on one device WILL come back if it still exists in another backup
/// being merged. That is the intended "without losing data" behaviour:
/// JW Fusion never decides a record should stay deleted. Users who
/// want a deletion to stick must delete it again after importing the
/// merged backup, and not merge older backups afterwards.
///
/// * Conflicting records use "latest timestamp wins": Note rows compare
///   their own LastModified column; UserMark rows compare Version; tables
///   without per-row timestamps resolve in favour of the newer backup
///   (guaranteed by processing sources newest-to-oldest and keeping the
///   first record seen). An empty text box never beats typed text.
///
/// The record-by-record rules are in merge_tables.dart.
///
/// The engine is pure Dart (dart:io + sqlite3 + archive + crypto) so it runs
/// identically from a terminal on Windows and inside the Flutter app on
/// Android/iOS/macOS. Platform specifics (file picking, temp directories)
/// are injected by the caller.
class JwMergeEngine {
  JwMergeEngine({this.onProgress, this.isCancelled});

  final MergeProgress? onProgress;

  /// Asked before every stage. True stops the merge with a
  /// [MergeCancelledException], after its unpacked files are deleted.
  final bool Function()? isCancelled;
  final JwLibraryArchive _archive = const JwLibraryArchive();

  /// Highest JW Library database schema version this build has been
  /// verified against (real exports seen: 13, 14, 16). Phase 2 / audit
  /// M2: a newer schema is blocked with a clear message rather than
  /// merged blind, because fixed column lists would silently drop
  /// whatever the new schema added. Bump only after verifying against
  /// a real export of the new version.
  static const int maxSupportedSchemaVersion = 16;

  /// Minimum number of rows added/updated/repaired across the whole merge
  /// before a full `VACUUM` rewrite of the output database is worth its cost.
  static const int _vacuumRowThreshold = 200;

  /// Merges [inputPaths] (2 or more `.jwlibrary` files) and writes the
  /// result to [outputPath]. [workDir] is a scratch directory; the
  /// engine deletes what it unpacks there when finished.
  Future<MergeReport> merge({
    required List<String> inputPaths,
    required String outputPath,
    required Directory workDir,
  }) async {
    if (inputPaths.length < 2) {
      throw ArgumentError('At least two .jwlibrary files are required.');
    }
    final started = DateTime.now();
    final report = MergeReport();
    final session = Directory(
        p.join(workDir.path, 'jwfusion_${started.millisecondsSinceEpoch}'));
    await session.create(recursive: true);

    final sources = <_Source>[];
    Database? out;
    TableMerger? merger;
    try {
      // ---- 1. Extract every archive and open its database read-only. ----
      for (var i = 0; i < inputPaths.length; i++) {
        _progress(0.05 + 0.15 * (i / inputPaths.length), MergeStage.reading,
            p.basename(inputPaths[i]));
        final dir = Directory(p.join(session.path, 'src_$i'));
        try {
          await _archive.extract(File(inputPaths[i]), dir);
          sources.add(await _openSource(inputPaths[i], dir, report));
        } on NewerSchemaException {
          rethrow;
        } on FileSystemException {
          rethrow; // a full disk says nothing about the backup
        } on Object catch (e) {
          throw BadBackupException(p.basename(inputPaths[i]),
              e is FormatException ? e.message : e.toString());
        }
      }

      // ---- 2. Newest backup becomes the base. ----
      sources.sort((a, b) => a.lastModified.compareTo(b.lastModified));
      final base = sources.last;
      final others = sources.sublist(0, sources.length - 1).reversed.toList();

      for (final s in sources) {
        report.sources.add(SourceSummary(
          path: s.originalPath,
          lastModified: s.lastModified,
          schemaVersion: s.schemaVersion,
          isBase: identical(s, base),
        ));
      }

      final outDir = Directory(p.join(session.path, 'out'));
      await outDir.create(recursive: true);

      // Copy the base's full contents (database, thumbnail, media files).
      for (final f in base.dir.listSync().whereType<File>()) {
        final name = p.basename(f.path);
        if (name == 'manifest.json') continue; // regenerated below
        if (name == base.databaseFileName && name != 'userData.db') {
          continue; // copied to the standard name just below
        }
        await f.copy(p.join(outDir.path, name));
      }
      if (base.databaseFileName != 'userData.db') {
        await File(p.join(base.dir.path, base.databaseFileName))
            .copy(p.join(outDir.path, 'userData.db'));
      }
      final outDbPath = p.join(outDir.path, 'userData.db');
      base.db.close();
      base.disposed = true;

      out = sqlite3.open(outDbPath);
      out.execute('PRAGMA foreign_keys = OFF;'); // remapping handles FKs
      // Audit H3: the base DB is copied verbatim, so a crafted backup
      // could ship triggers/views that fire during the merge and persist
      // in the output. Strip unrecognized ones before any merge statement
      // runs, keeping JW Library's own LastModified bookkeeping triggers
      // (real backups carry ~23 of them on the content tables).
      _stripUntrustedSchemaObjects(out, report);
      if (_normalizeDestinationSchema(out)) {
        report.warnings.add(
            'The newest backup uses an older database layout; a missing '
            'Note.Created column was added so newer records could merge. '
            'The output manifest keeps the newest backup\'s schema '
            'version (${base.schemaVersion}) because the rest of the '
            'database layout is unchanged.');
      }
      // Audit H2 (base side): media paths already in the base must not
      // point outside the archive either.
      _sanitizeBaseMediaPaths(out, report);
      _repairFavorites(out, report);
      merger = TableMerger(out, outDir, report);

      // ---- 3. Merge every other source into the base, newest first. ----
      var done = 0;
      var rowsChanged = 0;
      for (final src in others) {
        final name = p.basename(src.originalPath);
        _progress(
            0.25 + 0.55 * (done / others.length), MergeStage.merging, name);
        out.execute('BEGIN;');
        try {
          merger.mergeSource(src.db, src.dir, name);
          out.execute('COMMIT;');
        } on Object {
          out.execute('ROLLBACK;');
          rethrow;
        }
        done++;
      }
      for (final counts in report.tables.values) {
        rowsChanged += counts.added + counts.updated;
      }

      // ---- 4. Repair orphaned records (JW Library itself sometimes leaves
      // dangling rows behind in real backups; clean them so the merged file
      // is healthier than its inputs). ----
      _progress(0.82, MergeStage.checking);
      final repaired = _cleanOrphans(out);
      if (repaired > 0) {
        rowsChanged += repaired;
        report.warnings.add(
            'Repaired $repaired orphaned record(s) inherited from the '
            'source backups.');
      }

      // ---- 4b. Reconcile referenced media files. A base backup can
      // reference a media file its own archive is missing (seen in a real
      // merged backup); if another source has the file, copy it in so the
      // output is not left with a dangling reference. ----
      _reconcileReferencedMedia(out, outDir, others, report);

      // ---- 5. Finalise the database. ----
      final nowIso = _isoNow();
      if (tableNames(out).contains('LastModified')) {
        // Newer schemas (v15+) protect this table with RAISE triggers that
        // forbid INSERT/DELETE and keep it current automatically; UPDATE is
        // always the safe path, with INSERT only for old, empty tables.
        try {
          out.execute('UPDATE LastModified SET LastModified = ?;',
              <Object?>[nowIso]);
          final count = out
              .select('SELECT COUNT(*) AS c FROM LastModified;')
              .first['c'] as int;
          if (count == 0) {
            out.execute('INSERT INTO LastModified (LastModified) VALUES (?);',
                <Object?>[nowIso]);
          }
        } on SqliteException {
          // Trigger-guarded table already maintained by the schema itself.
        }
      }
      final fkIssues = out.select('PRAGMA foreign_key_check;');
      if (fkIssues.isNotEmpty) {
        report.warnings.add(
            'Foreign key check reported ${fkIssues.length} issue(s); '
            'first: ${fkIssues.first}');
      }
      final integrity = out.select('PRAGMA integrity_check;');
      report.integrityOk = fkIssues.isEmpty &&
          integrity.length == 1 &&
          integrity.first.values.first == 'ok';
      if (!report.integrityOk) {
        // Audit H5: surfaced as a hard gate in the UI/CLI, not just a
        // warning - a merged file that fails integrity must not be
        // presented as a successful, saveable backup.
        report.warnings.add(
            'Database integrity check FAILED; the merged file should '
            'not be used.');
      }
      report
        ..totalNotes = _count(out, 'Note')
        ..totalHighlights = _count(out, 'UserMark');
      merger.dispose();
      // VACUUM rewrites the entire file, which is only worth the cost when a
      // meaningful number of rows actually changed - a merge of two backups
      // that were already almost identical shouldn't pay for a full rewrite.
      if (rowsChanged >= _vacuumRowThreshold) {
        out.execute('VACUUM;');
      }
      out.close();
      out = null;

      // ---- 6. Manifest + repack. ----
      _progress(0.92, MergeStage.packing);
      final dbBytes = await File(outDbPath).readAsBytes();
      final manifest = BackupManifest.forMergedBackup(
        name: p.basenameWithoutExtension(outputPath),
        databaseHash: sha256.convert(dbBytes).toString(),
        // If the base manifest omitted its schema version, fall back to
        // the newest version any source did state (already warned about
        // at load); never emit the old invented default of 14.
        schemaVersion: base.schemaVersion > 0
            ? base.schemaVersion
            : sources
                .map((s) => s.schemaVersion)
                .fold(0, (a, b) => a > b ? a : b),
        deviceName: 'JW Fusion',
      );
      await File(p.join(outDir.path, 'manifest.json'))
          .writeAsString(manifest.toJsonString(), flush: true);

      await _archive.compressDirectory(outDir, File(outputPath));

      report.outputPath = outputPath;
      report.elapsed = DateTime.now().difference(started);
      _progress(1.0, MergeStage.done);
      return report;
    } finally {
      merger?.dispose();
      out?.close();
      for (final s in sources) {
        if (!s.disposed) s.db.close();
      }
      try {
        await session.delete(recursive: true);
      } on FileSystemException {
        // Non-fatal: OS temp cleanup will collect leftovers.
      }
    }
  }

  // ---------------------------------------------------------------------
  // Source loading
  // ---------------------------------------------------------------------

  Future<_Source> _openSource(
      String originalPath, Directory dir, MergeReport report) async {
    final fileName = p.basename(originalPath);
    BackupManifest? manifest;
    final manifestFile = File(p.join(dir.path, 'manifest.json'));
    if (manifestFile.existsSync()) {
      manifest =
          BackupManifest.fromJsonString(await manifestFile.readAsString());
    } else {
      report.warnings.add(
          '"$fileName" has no manifest.json, so its schema version and '
          'database hash could not be verified.');
    }

    // Audit M2: honour manifest databaseName instead of assuming
    // userData.db, but only as a flat file name inside the archive.
    var databaseFileName = 'userData.db';
    final declaredName = manifest?.databaseName ?? 'userData.db';
    if (declaredName != 'userData.db') {
      final safe = flatFileName(declaredName);
      if (safe != null && File(p.join(dir.path, safe)).existsSync()) {
        databaseFileName = safe;
        report.warnings.add(
            '"$fileName" names its database "$declaredName" instead of '
            'userData.db; it was read as-is and the merged output uses '
            'the standard name.');
      } else {
        report.warnings.add(
            '"$fileName" names its database "$declaredName", which was '
            'not found in the archive; falling back to userData.db.');
      }
    }
    final dbFile = File(p.join(dir.path, databaseFileName));
    if (!dbFile.existsSync()) {
      throw FormatException(
          'No $databaseFileName found inside $originalPath - not a user '
          'data backup.');
    }

    // Audit M2: verify the manifest hash against the actual database
    // bytes (same SHA-256 the output manifest generation uses).
    // Mismatch warns rather than blocks: JW Library itself has shipped
    // backups whose hash lags the database, and the data may still be
    // perfectly mergeable - but the user should know the file is not
    // exactly what its manifest claims.
    if (manifest != null) {
      if (manifest.hash.isEmpty) {
        report.warnings.add(
            '"$fileName" manifest has no database hash, so the '
            'database could not be verified.');
      } else {
        final actual =
            sha256.convert(await dbFile.readAsBytes()).toString();
        if (actual.toLowerCase() != manifest.hash.toLowerCase()) {
          report.warnings.add(
              '"$fileName" database does not match the hash in its '
              'manifest; the file may have been modified or corrupted. '
              'It was merged anyway - check the result carefully.');
        }
      }
    }

    final schemaVersion = manifest?.schemaVersion ?? 0;
    if (manifest != null && !manifest.schemaVersionPresent) {
      report.warnings.add(
          '"$fileName" manifest does not state a database schema '
          'version; it was merged without schema-version checks.');
    }
    if (schemaVersion > maxSupportedSchemaVersion) {
      throw NewerSchemaException(
        fileName: fileName,
        schemaVersion: schemaVersion,
        maxSupported: maxSupportedSchemaVersion,
      );
    }

    final db = sqlite3.open(dbFile.path, mode: OpenMode.readOnly);
    var lastModified = (await File(originalPath).stat()).modified.toUtc();
    if (manifest != null) {
      lastModified = manifest.parsedLastModified()?.toUtc() ?? lastModified;
    }
    // The database's own LastModified row is the most trustworthy signal.
    final tables = tableNames(db);
    if (tables.contains('LastModified')) {
      final rows = db.select('SELECT LastModified FROM LastModified LIMIT 1;');
      if (rows.isNotEmpty) {
        final parsed = DateTime.tryParse(rows.first.values.first as String? ?? '');
        if (parsed != null) lastModified = parsed.toUtc();
      }
    }
    return _Source(
      originalPath: originalPath,
      dir: dir,
      db: db,
      tables: tables,
      lastModified: lastModified,
      schemaVersion: schemaVersion,
      databaseFileName: databaseFileName,
    );
  }

  /// The base backup's database is copied verbatim to become the
  /// destination, so if the base happens to be an older export (e.g. a
  /// pre-2021 backup where `Note` predates the `Created` column), the
  /// destination inherits that gap. The merge INSERTs below always target a
  /// fixed, current column list, so bring the destination's schema up to
  /// date first — otherwise inserting rows from a newer source into an
  /// old-schema destination fails outright ("table Note has no column named
  /// Created"), even though the read side already tolerates missing columns
  /// on the *source* via `hasCreated` below.
  /// Audit H3: drops views and unrecognized triggers inherited from the
  /// base backup. Real JW Library backups (verified against schema
  /// 13/14/16 exports) carry ~23 of JW Library's own triggers: bookkeeping
  /// triggers ON the content tables (Note, UserMark, Tag, ...) whose only
  /// action is stamping LastModified, plus two RAISE guards protecting
  /// the LastModified table itself. Those exact shapes are kept — the
  /// output needs them to keep LastModified current inside JW Library.
  /// Anything else could alter rows during the merge or ship in the
  /// output and fire later, so it is dropped.
  static void _stripUntrustedSchemaObjects(
      Database out, MergeReport report) {
    final objects = out.select(
        'SELECT type, name, tbl_name, sql FROM sqlite_master '
        "WHERE type IN ('trigger', 'view');");
    var dropped = 0;
    for (final row in objects) {
      final type = row['type'] as String;
      final name = row['name'] as String;
      if (type == 'trigger' &&
          _isJwLibraryTrigger(
              row['tbl_name'] as String? ?? '', row['sql'] as String? ?? '')) {
        continue;
      }
      final quoted = '"${name.replaceAll('"', '""')}"';
      out.execute(
          type == 'trigger' ? 'DROP TRIGGER $quoted;' : 'DROP VIEW $quoted;');
      dropped++;
    }
    if (dropped > 0) {
      report.warnings.add(
          'Removed $dropped unrecognized database trigger/view object(s) '
          'from the newest backup.');
    }
  }

  /// True only for the two trigger shapes JW Library itself ships:
  /// a body that does nothing but stamp LastModified with the current
  /// time, or a RAISE guard on the LastModified table. The whole body has
  /// to match, so nothing can follow an innocent-looking first statement.
  static bool _isJwLibraryTrigger(String table, String sql) {
    final normalized =
        sql.toUpperCase().replaceAll(RegExp(r'\s+'), ' ').trim();
    final begin = normalized.indexOf(' BEGIN ');
    if (begin < 0) return false;
    var body = normalized.substring(begin + ' BEGIN '.length).trim();
    if (body.endsWith('END')) {
      body = body.substring(0, body.length - 'END'.length).trim();
    }
    const stamp = 'UPDATE LASTMODIFIED SET LASTMODIFIED = '
        "STRFTIME('%Y-%M-%DT%H:%M:%SZ', 'NOW');";
    if (body == stamp) return true;
    return table == 'LastModified' &&
        RegExp(r'^SELECT RAISE ?\( ?(IGNORE|(ABORT|FAIL|ROLLBACK) ?, ?'
                r'\x27([^\x27]|\x27\x27)*\x27) ?\) ?;$')
            .hasMatch(body);
  }

  /// Audit H2 (base side): rewrites IndependentMedia.FilePath and
  /// PlaylistItem.ThumbnailFilePath values in the copied base database
  /// to flat file names, matching how the files themselves were copied
  /// into the output directory.
  static void _sanitizeBaseMediaPaths(Database out, MergeReport report) {
    var fixed = 0;
    final tables = tableNames(out);
    if (tables.contains('IndependentMedia')) {
      for (final row in out.select(
          'SELECT IndependentMediaId, FilePath FROM IndependentMedia;')) {
        final raw = row['FilePath'] as String?;
        final safe = flatFileName(raw);
        if (safe != raw) {
          out.execute(
              'UPDATE IndependentMedia SET FilePath = ? WHERE '
              'IndependentMediaId = ?;',
              <Object?>[safe ?? 'media_${row['IndependentMediaId']}',
                row['IndependentMediaId']]);
          fixed++;
        }
      }
    }
    if (tables.contains('PlaylistItem') &&
        columnNames(out, 'PlaylistItem').contains('ThumbnailFilePath')) {
      for (final row in out.select(
          'SELECT PlaylistItemId, ThumbnailFilePath FROM PlaylistItem '
          'WHERE ThumbnailFilePath IS NOT NULL;')) {
        final raw = row['ThumbnailFilePath'] as String;
        final safe = flatFileName(raw);
        if (safe != raw) {
          out.execute(
              'UPDATE PlaylistItem SET ThumbnailFilePath = ? WHERE '
              'PlaylistItemId = ?;',
              <Object?>[safe, row['PlaylistItemId']]);
          fixed++;
        }
      }
    }
    if (fixed > 0) {
      report.warnings.add(
          'Corrected $fixed media file path(s) in the newest backup '
          'that pointed outside the backup archive.');
    }
  }

  /// Returns true when the destination schema was actually mutated, so
  /// the caller can report that the output database no longer matches
  /// the base schema version byte-for-byte (audit M2). The manifest
  /// still reports the base version: claiming a newer version would be
  /// false, since only this one column was added.
  static bool _normalizeDestinationSchema(Database out) {
    final noteCols = columnNames(out, 'Note');
    if (noteCols.isNotEmpty && !noteCols.contains('Created')) {
      out.execute('ALTER TABLE Note ADD COLUMN Created TEXT;');
      return true;
    }
    return false;
  }

  // ---- Favorites --------------------------------------------------------

  /// Every column that points at a Location.
  static const Map<String, List<String>> _locationReferences =
      <String, List<String>>{
    'UserMark': <String>['LocationId'],
    'Note': <String>['LocationId'],
    'Bookmark': <String>['LocationId', 'PublicationLocationId'],
    'InputField': <String>['LocationId'],
    'TagMap': <String>['LocationId'],
    'PlaylistItemLocationMap': <String>['LocationId'],
  };

  /// Repairs favorites that JW Library shows but cannot remove.
  ///
  /// Some backups write a missing document as 0 and others as NULL. Merges
  /// up to 0.4.1 stored both, so one video became two locations, with the
  /// favorite on the 0 one. JW Library looks up the NULL one, finds no
  /// favorite there and only offers to add it again (seen in a real backup).
  /// So locations that are the same place are joined, keeping the NULL one,
  /// and a 0 that is left becomes NULL.
  ///
  /// A record that cannot move without colliding with another stays where it
  /// is, together with its location, so nothing but a repeat is removed.
  void _repairFavorites(Database db, MergeReport report) {
    final tables = tableNames(db);
    if (!tables.contains('Location')) return;
    final references = <(String, String)>[
      for (final entry in _locationReferences.entries)
        if (tables.contains(entry.key))
          for (final column in entry.value)
            if (columnNames(db, entry.key).contains(column))
              (entry.key, column),
    ];
    final hasFavorites = references.contains(('TagMap', 'LocationId'));
    int favoritesOn(String locations, [List<Object?> args = const <Object?>[]]) =>
        hasFavorites
            ? db.select('SELECT COUNT(*) AS c FROM TagMap WHERE LocationId IN '
                '($locations);', args).first['c'] as int
            : 0;

    final samePlace = <String, List<Row>>{};
    for (final row in db.select('SELECT * FROM Location ORDER BY LocationId;')) {
      samePlace.putIfAbsent(locationKey(row), () => <Row>[]).add(row);
    }

    var repaired = 0;
    for (final rows in samePlace.values.where((rows) => rows.length > 1)) {
      final kept = rows.firstWhere((row) => row['DocumentId'] == null,
          orElse: () => rows.first);
      final keep = kept['LocationId'] as int;
      for (final row in rows.where((row) => !identical(row, kept))) {
        final id = row['LocationId'] as int;
        repaired += favoritesOn('?', <Object?>[id]);
        db.execute(
            'UPDATE Location SET Title = COALESCE(Title, ?) '
            'WHERE LocationId = ?;',
            <Object?>[row['Title'], keep]);
        for (final (table, column) in references) {
          db.execute('UPDATE OR IGNORE $table SET $column = ? '
              'WHERE $column = ?;', <Object?>[keep, id]);
        }
        if (hasFavorites) {
          // Whatever is left has the same tag on the kept location already.
          db.execute(
              'DELETE FROM TagMap WHERE LocationId = ?;', <Object?>[id]);
        }
        final inUse = references.any((reference) => db.select(
            'SELECT 1 FROM ${reference.$1} WHERE ${reference.$2} = ? LIMIT 1;',
            <Object?>[id]).isNotEmpty);
        if (!inUse) {
          db.execute(
              'DELETE FROM Location WHERE LocationId = ?;', <Object?>[id]);
        }
      }
    }

    repaired +=
        favoritesOn('SELECT LocationId FROM Location WHERE DocumentId = 0');
    db.execute('UPDATE Location SET DocumentId = NULL WHERE DocumentId = 0;');
    if (repaired > 0) {
      report.warnings.add('Repaired $repaired favorite(s) from the newest '
          'backup that JW Library may not have let you remove.');
    }
  }

  /// Copies in any media file the output database references but the
  /// output archive does not contain, taking it from a source backup that
  /// has it. IndependentMedia files are matched by content Hash (never by
  /// name alone); playlist thumbnails, which have no hash, are matched by
  /// file name. Anything no source can supply is reported, not hidden.
  void _reconcileReferencedMedia(Database out, Directory outDir,
      List<_Source> others, MergeReport report) {
    final tables = tableNames(out);
    // Hash -> a source file with that content, from non-base backups
    // (base files were already copied into the output directory).
    final byHash = <String, File>{};
    final byName = <String, File>{};
    for (final src in others) {
      for (final f in src.dir.listSync().whereType<File>()) {
        byName.putIfAbsent(p.basename(f.path), () => f);
      }
      if (!src.tables.contains('IndependentMedia')) continue;
      for (final row
          in src.db.select('SELECT FilePath, Hash FROM IndependentMedia;')) {
        final safe = flatFileName(row['FilePath'] as String?);
        if (safe == null) continue;
        final file = File(p.join(src.dir.path, safe));
        if (file.existsSync()) {
          byHash.putIfAbsent(row['Hash'] as String, () => file);
        }
      }
    }

    var recovered = 0;
    final stillMissing = <String>{};

    if (tables.contains('IndependentMedia')) {
      for (final row in out
          .select('SELECT FilePath, Hash FROM IndependentMedia;')) {
        final safe = flatFileName(row['FilePath'] as String?);
        if (safe == null) continue;
        final dest = File(p.join(outDir.path, safe));
        if (dest.existsSync()) continue;
        final donor = byHash[row['Hash'] as String];
        if (donor != null) {
          donor.copySync(dest.path);
          recovered++;
        } else {
          stillMissing.add(safe);
        }
      }
    }

    if (tables.contains('PlaylistItem') &&
        columnNames(out, 'PlaylistItem').contains('ThumbnailFilePath')) {
      for (final row in out.select(
          'SELECT DISTINCT ThumbnailFilePath FROM PlaylistItem '
          'WHERE ThumbnailFilePath IS NOT NULL;')) {
        final safe = flatFileName(row['ThumbnailFilePath'] as String?);
        if (safe == null) continue;
        final dest = File(p.join(outDir.path, safe));
        if (dest.existsSync()) continue;
        final donor = byName[safe];
        if (donor != null) {
          donor.copySync(dest.path);
          recovered++;
        } else {
          stillMissing.add(safe);
        }
      }
    }

    if (recovered > 0) {
      report.warnings.add(
          'Recovered $recovered media file(s) that were referenced by '
          'the newest backup but missing from its archive, using copies '
          'from the other backup(s).');
    }
    for (final name in stillMissing) {
      report.notice(MergeNotice.mediaMissing, name);
      report.warnings.add(
          'Media file "$name" is referenced by the merged backup but '
          'was missing from every source archive.');
    }
  }

  // ---------------------------------------------------------------------
  // Orphan repair
  // ---------------------------------------------------------------------

  /// Deletes or detaches rows whose foreign keys point at records that do
  /// not exist. These orphans are found in real-world backups produced by
  /// JW Library itself; removing them makes `foreign_key_check` pass.
  /// Returns the number of rows repaired.
  int _cleanOrphans(Database out) {
    final tables = tableNames(out);
    var repaired = 0;
    int changes() =>
        out.select('SELECT changes() AS c;').first['c'] as int;

    void run(String table, String sql) {
      if (!tables.contains(table)) return;
      out.execute(sql);
      repaired += changes();
    }

    // Highlights pointing at missing locations (and everything under them).
    run('UserMark',
        'DELETE FROM UserMark WHERE LocationId NOT IN '
        '(SELECT LocationId FROM Location);');
    run('BlockRange',
        'DELETE FROM BlockRange WHERE UserMarkId NOT IN '
        '(SELECT UserMarkId FROM UserMark);');
    // Notes keep their text; broken references are detached, not deleted.
    run('Note',
        'UPDATE Note SET UserMarkId = NULL WHERE UserMarkId IS NOT NULL '
        'AND UserMarkId NOT IN (SELECT UserMarkId FROM UserMark);');
    run('Note',
        'UPDATE Note SET LocationId = NULL WHERE LocationId IS NOT NULL '
        'AND LocationId NOT IN (SELECT LocationId FROM Location);');
    run('TagMap',
        'DELETE FROM TagMap WHERE TagId NOT IN (SELECT TagId FROM Tag);');
    run('TagMap',
        'DELETE FROM TagMap WHERE NoteId IS NOT NULL AND NoteId NOT IN '
        '(SELECT NoteId FROM Note);');
    run('TagMap',
        'DELETE FROM TagMap WHERE LocationId IS NOT NULL AND LocationId '
        'NOT IN (SELECT LocationId FROM Location);');
    if (tables.contains('PlaylistItem')) {
      run('TagMap',
          'DELETE FROM TagMap WHERE PlaylistItemId IS NOT NULL AND '
          'PlaylistItemId NOT IN (SELECT PlaylistItemId FROM PlaylistItem);');
      run('PlaylistItemIndependentMediaMap',
          'DELETE FROM PlaylistItemIndependentMediaMap WHERE PlaylistItemId '
          'NOT IN (SELECT PlaylistItemId FROM PlaylistItem) OR '
          'IndependentMediaId NOT IN '
          '(SELECT IndependentMediaId FROM IndependentMedia);');
      run('PlaylistItemLocationMap',
          'DELETE FROM PlaylistItemLocationMap WHERE PlaylistItemId NOT IN '
          '(SELECT PlaylistItemId FROM PlaylistItem) OR LocationId NOT IN '
          '(SELECT LocationId FROM Location);');
      run('PlaylistItemMarker',
          'DELETE FROM PlaylistItemMarker WHERE PlaylistItemId NOT IN '
          '(SELECT PlaylistItemId FROM PlaylistItem);');
      run('PlaylistItemMarkerBibleVerseMap',
          'DELETE FROM PlaylistItemMarkerBibleVerseMap WHERE '
          'PlaylistItemMarkerId NOT IN '
          '(SELECT PlaylistItemMarkerId FROM PlaylistItemMarker);');
      run('PlaylistItemMarkerParagraphMap',
          'DELETE FROM PlaylistItemMarkerParagraphMap WHERE '
          'PlaylistItemMarkerId NOT IN '
          '(SELECT PlaylistItemMarkerId FROM PlaylistItemMarker);');
    }
    run('Bookmark',
        'DELETE FROM Bookmark WHERE LocationId NOT IN '
        '(SELECT LocationId FROM Location) OR PublicationLocationId NOT IN '
        '(SELECT LocationId FROM Location);');
    run('InputField',
        'DELETE FROM InputField WHERE LocationId NOT IN '
        '(SELECT LocationId FROM Location);');
    return repaired;
  }

  // ---------------------------------------------------------------------
  // Helpers
  // ---------------------------------------------------------------------

  static String _isoNow() {
    final ts = DateTime.now().toUtc();
    String two(int v) => v.toString().padLeft(2, '0');
    return '${ts.year}-${two(ts.month)}-${two(ts.day)}T'
        '${two(ts.hour)}:${two(ts.minute)}:${two(ts.second)}Z';
  }

  void _progress(double value, MergeStage stage, [String? fileName]) {
    if (isCancelled?.call() ?? false) throw const MergeCancelledException();
    onProgress?.call(value, stage, fileName);
  }

  static int _count(Database db, String table) =>
      db.select('SELECT COUNT(*) AS c FROM $table;').first['c'] as int;
}

class _Source {
  _Source({
    required this.originalPath,
    required this.dir,
    required this.db,
    required this.tables,
    required this.lastModified,
    required this.schemaVersion,
    this.databaseFileName = 'userData.db',
  });

  final String originalPath;
  final Directory dir;
  final Database db;
  final Set<String> tables;
  final DateTime lastModified;
  final int schemaVersion;
  final String databaseFileName;
  bool disposed = false;
}
