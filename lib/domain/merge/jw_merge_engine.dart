import 'dart:io';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;
import 'package:sqlite3/sqlite3.dart';

import '../../infrastructure/archive/jwlibrary_archive.dart';
import '../settings/app_settings.dart';
import 'backup_manifest.dart';
import 'merge_report.dart';
import 'newer_schema_exception.dart';

/// Progress callback: [progress] is 0.0..1.0, [message] is a short
/// human-readable description of the current stage.
typedef MergeProgress = void Function(double progress, String message);

/// Merges any number of `.jwlibrary` backups into a single valid backup.
///
/// Strategy ("Smart Merge"):
/// * The newest backup (by its database `LastModified` value) becomes the
///   BASE. Its database is copied verbatim to the output, so the base is
///   always a byte-perfect, schema-correct JW Library database.
/// * Every other backup is merged INTO the base, newest first. Records are
///   matched on their natural keys, never on raw integer primary keys:
///     - Note            -> Guid (UNIQUE)
///     - UserMark        -> UserMarkGuid (UNIQUE)
///     - Tag             -> (Type, Name)
///     - Location        -> full column tuple / schema UNIQUE constraints
///     - IndependentMedia-> content Hash
///     - Bookmark        -> (PublicationLocationId, Slot)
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
///   first record seen).
///
/// The engine is pure Dart (dart:io + sqlite3 + archive + crypto) so it runs
/// identically from a terminal on Windows and inside the Flutter app on
/// Android/iOS/macOS. Platform specifics (file picking, temp directories)
/// are injected by the caller.
class JwMergeEngine {
  JwMergeEngine({this.onProgress, AppSettings? settings})
      : settings = settings ?? AppSettings.instance;

  final MergeProgress? onProgress;
  final AppSettings settings;
  final JwLibraryArchive _archive = const JwLibraryArchive();
  final Random _random = Random.secure();

  /// Highest JW Library database schema version this build has been
  /// verified against (real exports seen: 13, 14, 16). Phase 2 / audit
  /// M2: a newer schema is blocked with a clear message rather than
  /// merged blind, because fixed column lists would silently drop
  /// whatever the new schema added. Bump only after verifying against
  /// a real export of the new version.
  static const int maxSupportedSchemaVersion = 16;

  static const List<String> _playlistTables = <String>[
    'PlaylistItem',
    'PlaylistItemAccuracy',
    'PlaylistItemIndependentMediaMap',
    'PlaylistItemLocationMap',
    'PlaylistItemMarker',
  ];

  /// `Tag.Type` of a playlist. JW Library stores playlists as tags.
  static const int _playlistTagType = 2;

  /// Minimum number of rows added/updated/repaired across the whole merge
  /// before a full `VACUUM` rewrite of the output database is worth its cost.
  static const int _vacuumRowThreshold = 200;

  /// Merges [inputPaths] (2 or more `.jwlibrary` files) and writes the
  /// result to [outputPath]. [workDir] is a scratch directory the engine
  /// may fill and that the caller owns (pass a fresh temp directory; the
  /// engine deletes its own subdirectories when finished).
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
    _MergeContext? ctx;
    try {
      // ---- 1. Extract every archive and open its database read-only. ----
      for (var i = 0; i < inputPaths.length; i++) {
        _progress(0.05 + 0.15 * (i / inputPaths.length),
            'Reading ${p.basename(inputPaths[i])}');
        final dir = Directory(p.join(session.path, 'src_$i'));
        await _archive.extract(File(inputPaths[i]), dir);
        sources.add(await _openSource(inputPaths[i], dir, report));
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
      ctx = _MergeContext(out, outDir, report);
      ctx.loadBaseIndexes();

      // ---- 3. Merge every other source into the base, newest first. ----
      var done = 0;
      var rowsChanged = 0;
      for (final src in others) {
        _progress(0.25 + 0.55 * (done / others.length),
            'Merging ${p.basename(src.originalPath)}');
        out.execute('BEGIN;');
        try {
          _mergeSource(ctx, src);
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
      _progress(0.82, 'Repairing orphaned records');
      final repaired = _cleanOrphans(ctx);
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
      _reconcileReferencedMedia(ctx, others);

      // ---- 5. Finalise the database. ----
      _progress(0.85, 'Finalising database');
      final nowIso = _isoNow();
      if (ctx.tableExists('LastModified')) {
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
      ctx.disposeStatements();
      // VACUUM rewrites the entire file, which is only worth the cost when a
      // meaningful number of rows actually changed - a merge of two backups
      // that were already almost identical shouldn't pay for a full rewrite.
      if (rowsChanged >= _vacuumRowThreshold) {
        _progress(0.88, 'Optimising database');
        out.execute('VACUUM;');
      }
      out.close();
      out = null;

      // ---- 6. Manifest + repack. ----
      _progress(0.92, 'Writing manifest and packaging');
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
        deviceName: settings.deviceName,
      );
      await File(p.join(outDir.path, 'manifest.json'))
          .writeAsString(manifest.toJsonString(), flush: true);

      await _archive.compressDirectory(outDir, File(outputPath));

      report.outputPath = outputPath;
      report.elapsed = DateTime.now().difference(started);
      _progress(1.0, 'Done');
      return report;
    } finally {
      ctx?.disposeStatements();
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
      final safe = _safeMediaFileName(declaredName);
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
    final tables = _tableNames(db);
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

  static Set<String> _tableNames(Database db) => db
      .select("SELECT name FROM sqlite_master WHERE type = 'table';")
      .map((row) => row['name'] as String)
      .toSet();

  static Set<String> _columnNames(Database db, String table) => db
      .select('PRAGMA table_info($table);')
      .map((row) => row['name'] as String)
      .toSet();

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
    final tables = _tableNames(out);
    if (tables.contains('IndependentMedia')) {
      for (final row in out.select(
          'SELECT IndependentMediaId, FilePath FROM IndependentMedia;')) {
        final raw = row['FilePath'] as String?;
        final safe = _safeMediaFileName(raw);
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
        _columnNames(out, 'PlaylistItem').contains('ThumbnailFilePath')) {
      for (final row in out.select(
          'SELECT PlaylistItemId, ThumbnailFilePath FROM PlaylistItem '
          'WHERE ThumbnailFilePath IS NOT NULL;')) {
        final raw = row['ThumbnailFilePath'] as String;
        final safe = _safeMediaFileName(raw);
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
    final noteCols = _columnNames(out, 'Note');
    if (noteCols.isNotEmpty && !noteCols.contains('Created')) {
      out.execute('ALTER TABLE Note ADD COLUMN Created TEXT;');
      return true;
    }
    return false;
  }

  // ---------------------------------------------------------------------
  // Per-source merge
  // ---------------------------------------------------------------------

  /// Columns each merge step writes explicitly, per table. Anything else
  /// present in BOTH source and destination is an unknown (future JW
  /// Library) column and is carried forward generically; anything only
  /// in the source cannot be carried and is reported (audit M2).
  static const Map<String, Set<String>> _handledColumns = <String, Set<String>>{
    'Location': {
      'LocationId',
      'BookNumber',
      'ChapterNumber',
      'DocumentId',
      'Track',
      'IssueTagNumber',
      'KeySymbol',
      'MepsLanguage',
      'Type',
      'Title',
      'Specialty',
      'Edition',
    },
    'IndependentMedia': {
      'IndependentMediaId',
      'OriginalFilename',
      'FilePath',
      'MimeType',
      'Hash',
    },
    'UserMark': {
      'UserMarkId',
      'ColorIndex',
      'LocationId',
      'StyleIndex',
      'UserMarkGuid',
      'Version',
    },
    'BlockRange': {
      'BlockRangeId',
      'BlockType',
      'Identifier',
      'StartToken',
      'EndToken',
      'UserMarkId',
    },
    'Note': {
      'NoteId',
      'Guid',
      'UserMarkId',
      'LocationId',
      'Title',
      'Content',
      'LastModified',
      'Created',
      'BlockType',
      'BlockIdentifier',
    },
    'Tag': {'TagId', 'Type', 'Name'},
    'PlaylistItemAccuracy': {'PlaylistItemAccuracyId', 'Description'},
    'PlaylistItem': {
      'PlaylistItemId',
      'Label',
      'StartTrimOffsetTicks',
      'EndTrimOffsetTicks',
      'Accuracy',
      'EndAction',
      'ThumbnailFilePath',
    },
    'PlaylistItemIndependentMediaMap': {
      'PlaylistItemId',
      'IndependentMediaId',
      'DurationTicks',
    },
    'PlaylistItemLocationMap': {
      'PlaylistItemId',
      'LocationId',
      'MajorMultimediaType',
      'BaseDurationTicks',
    },
    'PlaylistItemMarker': {
      'PlaylistItemMarkerId',
      'PlaylistItemId',
      'Label',
      'StartTimeTicks',
      'DurationTicks',
      'EndTransitionDurationTicks',
    },
    'PlaylistItemMarkerBibleVerseMap': {'PlaylistItemMarkerId', 'VerseId'},
    'PlaylistItemMarkerParagraphMap': {
      'PlaylistItemMarkerId',
      'MepsDocumentId',
      'ParagraphIndex',
      'MarkerIndexWithinParagraph',
    },
    'TagMap': {
      'TagMapId',
      'PlaylistItemId',
      'LocationId',
      'NoteId',
      'TagId',
      'Position',
    },
    'Bookmark': {
      'BookmarkId',
      'LocationId',
      'PublicationLocationId',
      'Slot',
      'Title',
      'Snippet',
      'BlockType',
      'BlockIdentifier',
    },
    'InputField': {'LocationId', 'TextTag', 'Value'},
    'LastModified': {'LastModified'},
  };

  static bool _safeIdentifier(String name) =>
      RegExp(r'^[A-Za-z_][A-Za-z0-9_]*$').hasMatch(name);

  /// Unknown columns present in both [src] and the destination for
  /// [table] - the ones generic carry-forward can preserve.
  List<String> _extraColumns(_MergeContext ctx, _Source src, String table) {
    return ctx.extraColumnsCache.putIfAbsent('${src.originalPath}|$table', () {
      if (!src.tables.contains(table) || !ctx.tables.contains(table)) {
        return const <String>[];
      }
      final handled = _handledColumns[table] ?? const <String>{};
      final srcCols = _columnNames(src.db, table);
      return _columnNames(ctx.db, table)
          .where((c) =>
              srcCols.contains(c) && !handled.contains(c) && _safeIdentifier(c))
          .toList();
    });
  }

  /// Copies unknown-column values from a source [row] onto the
  /// destination row identified by [where] (column -> value), after the
  /// fixed-column INSERT/UPDATE for that record. No-op when the schemas
  /// match what this build knows.
  void _carryExtraColumns(_MergeContext ctx, _Source src, String table, Row row,
      Map<String, Object?> where) {
    final extras = _extraColumns(ctx, src, table);
    if (extras.isEmpty) return;
    final sets = extras.map((c) => '"$c" = ?').join(', ');
    final conditions = where.keys.map((c) => '"$c" IS ?').join(' AND ');
    ctx.execPrepared(
      'carry:$table:${extras.join(',')}:${where.keys.join(',')}',
      'UPDATE "$table" SET $sets WHERE $conditions;',
      <Object?>[
        for (final c in extras) _rowValue(row, c),
        ...where.values,
      ],
    );
  }

  /// Audit M2: schema differences between a source and the destination
  /// must never be silent. Unknown tables/columns with data that cannot
  /// be carried are named in the report; unknown columns present on
  /// both sides are carried forward and that is stated too.
  void _reportSchemaDifferences(_MergeContext ctx, _Source src) {
    final fileName = p.basename(src.originalPath);
    for (final table in src.tables) {
      if (table == 'sqlite_sequence' || !_safeIdentifier(table)) continue;
      if (!ctx.tables.contains(table)) {
        final count = src.db
            .select('SELECT COUNT(*) AS c FROM "$table";')
            .first['c'] as int;
        if (count > 0) {
          ctx.report.warnings
              .add('"$fileName" contains a table "$table" ($count record(s)) '
                  'that the newest backup does not have; those records were '
                  'not merged.');
        }
        continue;
      }
      final srcCols = _columnNames(src.db, table);
      final destCols = _columnNames(ctx.db, table);
      for (final col in srcCols.difference(destCols)) {
        if (!_safeIdentifier(col)) continue;
        final count = src.db
            .select('SELECT COUNT(*) AS c FROM "$table" '
                'WHERE "$col" IS NOT NULL;')
            .first['c'] as int;
        if (count > 0) {
          ctx.report.warnings
              .add('"$fileName" has data in "$table.$col" ($count record(s)) '
                  'that the newest backup\'s layout cannot hold; that data '
                  'was not merged.');
        }
      }
      final extras = _extraColumns(ctx, src, table);
      if (extras.isNotEmpty) {
        if (table == 'LastModified') {
          ctx.report.warnings
              .add('"$fileName" has extra LastModified column(s) '
                  '(${extras.join(', ')}) that were not merged; only the '
                  'timestamp is carried.');
        } else {
          ctx.report.warnings.add('"$fileName" has newer-layout column(s) '
              '${extras.map((c) => '$table.$c').join(', ')}; values were '
              'carried forward for new and updated records. Records '
              'already in the newest backup keep its values.');
        }
      }
      // Destination columns the source lacks and the merge does not
      // fill: merged rows get NULL/default. Only worth reporting when
      // the column is required with no default to fall back on.
      final handled = _handledColumns[table] ?? const <String>{};
      for (final info in ctx.db.select('PRAGMA table_info("$table");')) {
        final col = info['name'] as String;
        if (srcCols.contains(col) || handled.contains(col)) continue;
        if (info['notnull'] == 1 &&
            info['dflt_value'] == null &&
            info['pk'] == 0) {
          ctx.report.warnings
              .add('The newest backup requires "$table.$col", which '
                  '"$fileName" does not have; records merged from it have '
                  'no value there.');
        }
      }
    }
  }

  void _mergeSource(_MergeContext ctx, _Source src) {
    _reportSchemaDifferences(ctx, src);
    final locMap = _mergeLocations(ctx, src);
    final mediaMaps = _mergeIndependentMedia(ctx, src);
    final markMap = _mergeUserMarks(ctx, src, locMap);
    final noteMap = _mergeNotes(ctx, src, locMap, markMap);
    final tagMap = _mergeTags(ctx, src);
    final playlistMap = _mergePlaylists(ctx, src, locMap, mediaMaps);
    _mergeTagMaps(ctx, src, tagMap, noteMap, locMap, playlistMap);
    _mergeBookmarks(ctx, src, locMap);
    _mergeInputFields(ctx, src, locMap);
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
    final tables = _tableNames(db);
    if (!tables.contains('Location')) return;
    final references = <(String, String)>[
      for (final entry in _locationReferences.entries)
        if (tables.contains(entry.key))
          for (final column in entry.value)
            if (_columnNames(db, entry.key).contains(column))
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
      samePlace.putIfAbsent(_locationKey(row), () => <Row>[]).add(row);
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

  // ---- Location ---------------------------------------------------------

  Map<int, int> _mergeLocations(_MergeContext ctx, _Source src) {
    final map = <int, int>{};
    if (!src.tables.contains('Location')) return map;
    final counts = ctx.report.counts('Location');

    final destColumns = _columnNames(ctx.db, 'Location');
    final hasSpecialty = destColumns.contains('Specialty');
    final hasEdition = destColumns.contains('Edition');
    var otherEditions = 0;

    for (final row in src.db.select('SELECT * FROM Location;')) {
      final oldId = row['LocationId'] as int;
      final key = _locationKey(row);
      final existing = ctx.locationsByKey[key];
      if (existing != null) {
        map[oldId] = existing;
        counts.skipped++;
        continue;
      }
      final newId = ++ctx.maxLocationId;
      try {
        // BUGS.md #1: carry Specialty/Edition through instead of
        // dropping them on insert (when the destination schema has
        // those columns; older bases may not).
        final extraColumns = <String>[
          if (hasSpecialty) 'Specialty',
          if (hasEdition) 'Edition',
        ];
        ctx.execPrepared(
          'insertLocation:${extraColumns.join(',')}',
          'INSERT INTO Location (LocationId, BookNumber, ChapterNumber, '
          'DocumentId, Track, IssueTagNumber, KeySymbol, MepsLanguage, Type, '
          'Title${extraColumns.isEmpty ? '' : ', ${extraColumns.join(', ')}'}) '
          'VALUES (${List<String>.filled(10 + extraColumns.length, '?').join(', ')});',
          <Object?>[
            newId,
            row['BookNumber'],
            row['ChapterNumber'],
            // JW Library looks favorites up with NULL, not 0.
            _zeroToNull(row['DocumentId']),
            row['Track'],
            row['IssueTagNumber'],
            row['KeySymbol'],
            row['MepsLanguage'],
            row['Type'],
            row['Title'],
            if (hasSpecialty) _rowValue(row, 'Specialty'),
            if (hasEdition) _rowValue(row, 'Edition'),
          ],
        );
        _carryExtraColumns(ctx, src, 'Location', row,
            <String, Object?>{'LocationId': newId});
        ctx.locationsByKey[key] = newId;
        map[oldId] = newId;
        counts.added++;
      } on SqliteException {
        // A UNIQUE constraint fired: an equivalent location exists in the
        // base under one of the schema's two natural keys (they can match
        // even when the full column tuple differs, e.g. differing Title).
        final matched = _findConflictingLocation(ctx.db, row);
        if (matched != null) {
          map[oldId] = matched['LocationId'] as int;
          counts.skipped++;
          if (hasEdition && !_sameEdition(matched, row)) otherEditions++;
        } else {
          ctx.report.warnings.add(
              'Location $oldId from ${p.basename(src.originalPath)} could '
              'not be merged (constraint conflict); dependent records were '
              'skipped.');
          counts.skipped++;
        }
      }
    }
    if (otherEditions > 0) {
      ctx.report.warnings.add(
          '$otherEditions location(s) in ${p.basename(src.originalPath)} are '
          'already in the newest backup under another edition; their notes and '
          'highlights were attached to the same chapter or document there.');
    }
    return map;
  }

  /// What makes two Location rows the same place. JW Library's own CHECK
  /// rules read 0 as "none" for a book, chapter or document, and backups
  /// use NULL and 0 interchangeably there. Its UNIQUE rules don't catch the
  /// mix, so without this one publication became two locations, and a
  /// favorite on it showed up twice. MepsLanguage 0 is English and Track 0
  /// may be real, so those are compared as they are.
  static String _locationKey(Row row) => <Object?>[
        _zeroToNull(row['BookNumber']),
        _zeroToNull(row['ChapterNumber']),
        _zeroToNull(row['DocumentId']),
        row['Track'],
        _zeroToNull(row['IssueTagNumber']),
        row['KeySymbol'],
        row['MepsLanguage'],
        row['Type'],
        // BUGS.md #1: locations differing only by Specialty/Edition are
        // distinct locations, not duplicates.
        _editionValue(row, 'Specialty'),
        _editionValue(row, 'Edition'),
      ].map((v) => v?.toString() ?? '\u0000').join('\u0001');

  static Object? _zeroToNull(Object? value) => value == 0 ? null : value;

  /// Reads [column] from [row], returning null when an older schema
  /// does not have that column at all.
  static Object? _rowValue(Row row, String column) {
    try {
      return row[column];
    } on Object {
      return null;
    }
  }

  /// A Specialty/Edition value for comparing locations. JW Library's own
  /// unique index uses COALESCE(..., ''), so NULL and '' are one value.
  static Object? _editionValue(Row row, String column) {
    final value = _rowValue(row, column);
    return value == '' ? null : value;
  }

  static bool _sameEdition(Row a, Row b) =>
      _editionValue(a, 'Specialty')?.toString() ==
          _editionValue(b, 'Specialty')?.toString() &&
      _editionValue(a, 'Edition')?.toString() ==
          _editionValue(b, 'Edition')?.toString();

  /// Audit H2: reduces a database-supplied media path to a flat file
  /// name inside the archive, mirroring the archive extractor's
  /// zip-slip flattening. Returns null for empty/dot paths.
  static String? _safeMediaFileName(String? path) {
    if (path == null) return null;
    final name = p.basename(path.replaceAll('\\', '/'));
    if (name.isEmpty || name == '.' || name == '..') return null;
    return name;
  }

  /// The two sets of columns JW Library keeps unique in Location. Schema 16
  /// adds Specialty/Edition to the first one.
  static const List<String> _documentKey = <String>[
    'KeySymbol',
    'IssueTagNumber',
    'MepsLanguage',
    'DocumentId',
    'Track',
    'Type',
  ];
  static const List<String> _chapterKey = <String>[
    'BookNumber',
    'ChapterNumber',
    'KeySymbol',
    'MepsLanguage',
    'Type',
  ];

  /// Finds the destination location that made inserting [row] fail, or null
  /// when no unique key explains the failure.
  ///
  /// SQLite never treats NULLs as equal in a UNIQUE constraint, so a key
  /// with a NULL column cannot be the cause and must not be searched: every
  /// Bible chapter has a NULL DocumentId and Track, so matching on those
  /// would return an arbitrary chapter.
  static Row? _findConflictingLocation(Database db, Row row) {
    List<Row> matches(List<String> key) {
      if (key.any((column) => row[column] == null)) return const <Row>[];
      return db.select(
        'SELECT * FROM Location WHERE '
        '${key.map((column) => '$column = ?').join(' AND ')} '
        'ORDER BY LocationId;',
        <Object?>[for (final column in key) row[column]],
      );
    }

    // Never cross chapters: two rows that both name one must name the same.
    bool sameChapter(Row other) =>
        <String>['BookNumber', 'ChapterNumber'].every((column) =>
            other[column] == null ||
            row[column] == null ||
            other[column] == row[column]);

    // Schema 16 can hold several editions of one document; prefer the same.
    final candidates = <Row>[...matches(_chapterKey), ...matches(_documentKey)]
        .where(sameChapter)
        .toList();
    for (final candidate in candidates) {
      if (_sameEdition(candidate, row)) return candidate;
    }
    return candidates.isEmpty ? null : candidates.first;
  }

  // ---- IndependentMedia -------------------------------------------------

  _MediaMaps _mergeIndependentMedia(_MergeContext ctx, _Source src) {
    final maps = _MediaMaps();
    if (!src.tables.contains('IndependentMedia')) return maps;
    final counts = ctx.report.counts('IndependentMedia');

    for (final row in src.db.select('SELECT * FROM IndependentMedia;')) {
      final oldId = row['IndependentMediaId'] as int;
      final oldPath = row['FilePath'] as String;
      final hash = row['Hash'] as String;
      // Audit H2: never trust the DB path for read or write; the
      // extracted archive is flat, so the basename is the real file.
      final safeOldPath = _safeMediaFileName(oldPath);
      if (safeOldPath == null) {
        ctx.report.warnings.add(
            'Media entry $oldId in ${p.basename(src.originalPath)} had '
            'an unusable file path and was skipped.');
        counts.skipped++;
        continue;
      }

      final byHash = ctx.mediaByHash[hash];
      if (byHash != null) {
        maps.idMap[oldId] = byHash.id;
        maps.pathMap[oldPath] = byHash.filePath;
        counts.skipped++;
        continue;
      }

      var filePath = safeOldPath;
      if (ctx.mediaPathsInUse.contains(filePath)) {
        // Same name, different content: rename to keep both files.
        filePath = '${_randomHex(8)}_$safeOldPath';
        while (ctx.mediaPathsInUse.contains(filePath)) {
          filePath = '${_randomHex(8)}_$safeOldPath';
        }
      }
      final sourceFile = File(p.join(src.dir.path, safeOldPath));
      if (sourceFile.existsSync()) {
        sourceFile.copySync(p.join(ctx.outDir.path, filePath));
      } else {
        ctx.report.warnings.add(
            'Media file "$oldPath" listed in ${p.basename(src.originalPath)} '
            'was missing from the archive; its database entry was merged '
            'anyway.');
      }

      final newId = ++ctx.maxMediaId;
      ctx.execPrepared(
        'insertMedia',
        'INSERT INTO IndependentMedia (IndependentMediaId, OriginalFilename, '
        'FilePath, MimeType, Hash) VALUES (?, ?, ?, ?, ?);',
        <Object?>[
          newId,
          row['OriginalFilename'],
          filePath,
          row['MimeType'],
          hash,
        ],
      );
      _carryExtraColumns(ctx, src, 'IndependentMedia', row,
          <String, Object?>{'IndependentMediaId': newId});
      ctx.mediaByHash[hash] = _MediaRef(newId, filePath);
      ctx.mediaPathsInUse.add(filePath);
      maps.idMap[oldId] = newId;
      maps.pathMap[oldPath] = filePath;
      counts.added++;
    }
    return maps;
  }

  /// Copies in any media file the output database references but the
  /// output archive does not contain, taking it from a source backup that
  /// has it. IndependentMedia files are matched by content Hash (never by
  /// name alone); playlist thumbnails, which have no hash, are matched by
  /// file name. Anything no source can supply is reported, not hidden.
  void _reconcileReferencedMedia(_MergeContext ctx, List<_Source> others) {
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
        final safe = _safeMediaFileName(row['FilePath'] as String?);
        if (safe == null) continue;
        final file = File(p.join(src.dir.path, safe));
        if (file.existsSync()) {
          byHash.putIfAbsent(row['Hash'] as String, () => file);
        }
      }
    }

    var recovered = 0;
    final stillMissing = <String>{};

    if (ctx.tableExists('IndependentMedia')) {
      for (final row in ctx.db
          .select('SELECT FilePath, Hash FROM IndependentMedia;')) {
        final safe = _safeMediaFileName(row['FilePath'] as String?);
        if (safe == null) continue;
        final dest = File(p.join(ctx.outDir.path, safe));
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

    if (ctx.tableExists('PlaylistItem') &&
        _columnNames(ctx.db, 'PlaylistItem').contains('ThumbnailFilePath')) {
      for (final row in ctx.db.select(
          'SELECT DISTINCT ThumbnailFilePath FROM PlaylistItem '
          'WHERE ThumbnailFilePath IS NOT NULL;')) {
        final safe = _safeMediaFileName(row['ThumbnailFilePath'] as String?);
        if (safe == null) continue;
        final dest = File(p.join(ctx.outDir.path, safe));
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
      ctx.report.warnings.add(
          'Recovered $recovered media file(s) that were referenced by '
          'the newest backup but missing from its archive, using copies '
          'from the other backup(s).');
    }
    for (final name in stillMissing) {
      ctx.report.warnings.add(
          'Media file "$name" is referenced by the merged backup but '
          'was missing from every source archive.');
    }
  }

  // ---- UserMark + BlockRange ---------------------------------------------

  Map<int, int> _mergeUserMarks(
      _MergeContext ctx, _Source src, Map<int, int> locMap) {
    final map = <int, int>{};
    if (!src.tables.contains('UserMark')) return map;
    final counts = ctx.report.counts('UserMark');
    final rangeCounts = ctx.report.counts('BlockRange');

    // UserMark ids (already remapped) whose BlockRanges must be (re)written.
    final needRanges = <int, int>{}; // new UserMarkId -> old UserMarkId

    for (final row in src.db.select('SELECT * FROM UserMark;')) {
      final oldId = row['UserMarkId'] as int;
      final guid = row['UserMarkGuid'] as String;
      final mappedLoc = locMap[row['LocationId'] as int];
      final existing = ctx.userMarksByGuid[guid];

      if (existing != null) {
        map[oldId] = existing.id;
        final incomingVersion = row['Version'] as int;
        if (incomingVersion > existing.version) {
          // Latest version wins: replace the highlight and its ranges.
          if (mappedLoc == null) {
            counts.skipped++;
            continue;
          }
          ctx.execPrepared(
            'updateUserMark',
            'UPDATE UserMark SET ColorIndex = ?, LocationId = ?, '
            'StyleIndex = ?, Version = ? WHERE UserMarkId = ?;',
            <Object?>[
              row['ColorIndex'],
              mappedLoc,
              row['StyleIndex'],
              incomingVersion,
              existing.id,
            ],
          );
          ctx.execPrepared(
              'deleteBlockRangesForMark',
              'DELETE FROM BlockRange WHERE UserMarkId = ?;',
              <Object?>[existing.id]);
          _carryExtraColumns(ctx, src, 'UserMark', row,
              <String, Object?>{'UserMarkId': existing.id});
          ctx.userMarksByGuid[guid] = _UserMarkRef(existing.id, incomingVersion);
          needRanges[existing.id] = oldId;
          counts.updated++;
        } else {
          counts.skipped++;
        }
        continue;
      }

      if (mappedLoc == null) {
        ctx.report.warnings.add(
            'Highlight $guid skipped: its location could not be merged.');
        counts.skipped++;
        continue;
      }
      final newId = ++ctx.maxUserMarkId;
      ctx.execPrepared(
        'insertUserMark',
        'INSERT INTO UserMark (UserMarkId, ColorIndex, LocationId, '
        'StyleIndex, UserMarkGuid, Version) VALUES (?, ?, ?, ?, ?, ?);',
        <Object?>[
          newId,
          row['ColorIndex'],
          mappedLoc,
          row['StyleIndex'],
          guid,
          row['Version'],
        ],
      );
      _carryExtraColumns(ctx, src, 'UserMark', row,
          <String, Object?>{'UserMarkId': newId});
      ctx.userMarksByGuid[guid] = _UserMarkRef(newId, row['Version'] as int);
      map[oldId] = newId;
      needRanges[newId] = oldId;
      counts.added++;
    }

    if (needRanges.isNotEmpty && src.tables.contains('BlockRange')) {
      final byOldMark = <int, List<Row>>{};
      for (final row in src.db.select('SELECT * FROM BlockRange;')) {
        byOldMark
            .putIfAbsent(row['UserMarkId'] as int, () => <Row>[])
            .add(row);
      }
      needRanges.forEach((newMarkId, oldMarkId) {
        for (final row in byOldMark[oldMarkId] ?? const <Row>[]) {
          ctx.execPrepared(
            'insertBlockRange',
            'INSERT INTO BlockRange (BlockRangeId, BlockType, Identifier, '
            'StartToken, EndToken, UserMarkId) VALUES (?, ?, ?, ?, ?, ?);',
            <Object?>[
              ++ctx.maxBlockRangeId,
              row['BlockType'],
              row['Identifier'],
              row['StartToken'],
              row['EndToken'],
              newMarkId,
            ],
          );
          _carryExtraColumns(ctx, src, 'BlockRange', row,
              <String, Object?>{'BlockRangeId': ctx.maxBlockRangeId});
          rangeCounts.added++;
        }
      });
    }
    return map;
  }

  // ---- Note ---------------------------------------------------------------

  Map<int, int> _mergeNotes(_MergeContext ctx, _Source src,
      Map<int, int> locMap, Map<int, int> markMap) {
    final map = <int, int>{};
    if (!src.tables.contains('Note')) return map;
    final counts = ctx.report.counts('Note');
    // Old schemas (v8) have no Created column; fall back to LastModified.
    final hasCreated = _columnNames(src.db, 'Note').contains('Created');

    for (final row in src.db.select('SELECT * FROM Note;')) {
      final oldId = row['NoteId'] as int;
      final guid = row['Guid'] as String;
      final mappedLoc = _mapNullable(row['LocationId'] as int?, locMap);
      final mappedMark = _mapNullable(row['UserMarkId'] as int?, markMap);
      final existing = ctx.notesByGuid[guid];

      if (existing != null) {
        map[oldId] = existing.id;
        final incoming = _parseTs(row['LastModified'] as String?);
        if (incoming != null &&
            (existing.lastModified == null ||
                incoming.isAfter(existing.lastModified!))) {
          // Latest timestamp wins for content. Audit H4: never null
          // out an existing highlight/location link just because the
          // incoming reference could not be mapped - keep the base
          // reference and warn instead of silently detaching the note.
          final effectiveMark = mappedMark ?? existing.userMarkId;
          final effectiveLoc = mappedLoc ?? existing.locationId;
          if ((mappedMark == null && existing.userMarkId != null) ||
              (mappedLoc == null && existing.locationId != null)) {
            ctx.report.warnings.add(
                'Note $guid was updated from '
                '${p.basename(src.originalPath)}, but its highlight/'
                'location link could not be matched there; the existing '
                'link was kept.');
          }
          ctx.execPrepared(
            'updateNote',
            'UPDATE Note SET UserMarkId = ?, LocationId = ?, Title = ?, '
            'Content = ?, LastModified = ?, BlockType = ?, '
            'BlockIdentifier = ? WHERE NoteId = ?;',
            <Object?>[
              effectiveMark,
              effectiveLoc,
              row['Title'],
              row['Content'],
              row['LastModified'],
              row['BlockType'],
              row['BlockIdentifier'],
              existing.id,
            ],
          );
          _carryExtraColumns(ctx, src, 'Note', row,
              <String, Object?>{'NoteId': existing.id});
          ctx.notesByGuid[guid] =
              _NoteRef(existing.id, incoming, effectiveMark, effectiveLoc);
          counts.updated++;
        } else {
          counts.skipped++;
        }
        continue;
      }

      if ((row['UserMarkId'] != null && mappedMark == null) ||
          (row['LocationId'] != null && mappedLoc == null)) {
        ctx.report.warnings.add(
            'Note $guid from ${p.basename(src.originalPath)} was '
            'merged without its highlight/location link, which could '
            'not be matched.');
      }
      final newId = ++ctx.maxNoteId;
      ctx.execPrepared(
        'insertNote',
        'INSERT INTO Note (NoteId, Guid, UserMarkId, LocationId, Title, '
        'Content, LastModified, Created, BlockType, BlockIdentifier) '
        'VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?);',
        <Object?>[
          newId,
          guid,
          mappedMark,
          mappedLoc,
          row['Title'],
          row['Content'],
          row['LastModified'],
          hasCreated ? row['Created'] : row['LastModified'],
          row['BlockType'],
          row['BlockIdentifier'],
        ],
      );
      _carryExtraColumns(
          ctx, src, 'Note', row, <String, Object?>{'NoteId': newId});
      ctx.notesByGuid[guid] = _NoteRef(
          newId, _parseTs(row['LastModified'] as String?), mappedMark,
          mappedLoc);
      map[oldId] = newId;
      counts.added++;
    }
    return map;
  }

  // ---- Tag ----------------------------------------------------------------

  Map<int, int> _mergeTags(_MergeContext ctx, _Source src) {
    final map = <int, int>{};
    if (!src.tables.contains('Tag')) return map;
    final counts = ctx.report.counts('Tag');

    for (final row in src.db.select('SELECT * FROM Tag;')) {
      final oldId = row['TagId'] as int;
      final key = '${row['Type']}\u0001${row['Name']}';
      final existing = ctx.tagsByKey[key];
      if (existing != null) {
        map[oldId] = existing;
        counts.skipped++;
        continue;
      }
      final newId = ++ctx.maxTagId;
      ctx.execPrepared(
        'insertTag',
        'INSERT INTO Tag (TagId, Type, Name) VALUES (?, ?, ?);',
        <Object?>[newId, row['Type'], row['Name']],
      );
      _carryExtraColumns(
          ctx, src, 'Tag', row, <String, Object?>{'TagId': newId});
      ctx.tagsByKey[key] = newId;
      map[oldId] = newId;
      counts.added++;
      if (row['Type'] == _playlistTagType) ctx.report.playlistsAdded++;
    }
    return map;
  }

  // ---- Playlists ------------------------------------------------------------

  Map<int, int> _mergePlaylists(_MergeContext ctx, _Source src,
      Map<int, int> locMap, _MediaMaps mediaMaps) {
    final map = <int, int>{};
    if (!_playlistTables.every(src.tables.contains) ||
        !_playlistTables.every(ctx.tables.contains)) {
      if (src.tables.contains('PlaylistItem') ||
          src.tables.contains('PlaylistMedia')) {
        ctx.report.warnings.add(
            'Playlists in ${p.basename(src.originalPath)} use an older '
            'database schema and were skipped; notes, highlights, tags and '
            'bookmarks were merged normally.');
      }
      return map;
    }
    final expected = _columnNames(src.db, 'PlaylistItem');
    if (!expected.contains('ThumbnailFilePath') ||
        !expected.contains('Accuracy')) {
      ctx.report.warnings.add(
          'Playlists in ${p.basename(src.originalPath)} use an unsupported '
          'PlaylistItem layout and were skipped.');
      return map;
    }
    final counts = ctx.report.counts('PlaylistItem');

    // Accuracy lookup table.
    final accuracyMap = <int, int>{};
    for (final row in src.db.select('SELECT * FROM PlaylistItemAccuracy;')) {
      final desc = row['Description'] as String;
      final oldId = row['PlaylistItemAccuracyId'] as int;
      final existing = ctx.accuracyByDesc[desc];
      if (existing != null) {
        accuracyMap[oldId] = existing;
      } else {
        final newId = ++ctx.maxAccuracyId;
        ctx.execPrepared(
          'insertAccuracy',
          'INSERT INTO PlaylistItemAccuracy (PlaylistItemAccuracyId, '
          'Description) VALUES (?, ?);',
          <Object?>[newId, desc],
        );
        ctx.accuracyByDesc[desc] = newId;
        _carryExtraColumns(ctx, src, 'PlaylistItemAccuracy', row,
            <String, Object?>{'PlaylistItemAccuracyId': newId});
        accuracyMap[oldId] = newId;
      }
    }

    final srcSignatures = _playlistSignatures(src.db);
    for (final row in src.db.select('SELECT * FROM PlaylistItem;')) {
      final oldId = row['PlaylistItemId'] as int;
      final signature = srcSignatures[oldId] ?? 'item:$oldId';
      final existing = ctx.playlistBySignature[signature];
      if (existing != null) {
        map[oldId] = existing;
        counts.skipped++;
        continue;
      }

      final newId = ++ctx.maxPlaylistItemId;
      final thumb = row['ThumbnailFilePath'] as String?;
      ctx.execPrepared(
        'insertPlaylistItem',
        'INSERT INTO PlaylistItem (PlaylistItemId, Label, '
        'StartTrimOffsetTicks, EndTrimOffsetTicks, Accuracy, EndAction, '
        'ThumbnailFilePath) VALUES (?, ?, ?, ?, ?, ?, ?);',
        <Object?>[
          newId,
          row['Label'],
          row['StartTrimOffsetTicks'],
          row['EndTrimOffsetTicks'],
          accuracyMap[row['Accuracy'] as int] ?? row['Accuracy'],
          row['EndAction'],
          // Audit H2: thumbnail paths get the same flattening.
          thumb == null
              ? null
              : (mediaMaps.pathMap[thumb] ?? _safeMediaFileName(thumb)),
        ],
      );
      _carryExtraColumns(ctx, src, 'PlaylistItem', row,
          <String, Object?>{'PlaylistItemId': newId});
      ctx.playlistBySignature[signature] = newId;
      map[oldId] = newId;
      counts.added++;

      for (final m in src.db.select(
          'SELECT * FROM PlaylistItemIndependentMediaMap WHERE '
          'PlaylistItemId = ?;',
          <Object?>[oldId])) {
        final mediaId = mediaMaps.idMap[m['IndependentMediaId'] as int];
        if (mediaId == null) continue;
        ctx.execPrepared(
          'insertPlaylistMediaMap',
          'INSERT OR IGNORE INTO PlaylistItemIndependentMediaMap '
          '(PlaylistItemId, IndependentMediaId, DurationTicks) '
          'VALUES (?, ?, ?);',
          <Object?>[newId, mediaId, m['DurationTicks']],
        );
        _carryExtraColumns(
            ctx, src, 'PlaylistItemIndependentMediaMap', m,
            <String, Object?>{
              'PlaylistItemId': newId,
              'IndependentMediaId': mediaId,
            });
      }
      for (final m in src.db.select(
          'SELECT * FROM PlaylistItemLocationMap WHERE PlaylistItemId = ?;',
          <Object?>[oldId])) {
        final mappedLoc = locMap[m['LocationId'] as int];
        if (mappedLoc == null) continue;
        ctx.execPrepared(
          'insertPlaylistLocationMap',
          'INSERT OR IGNORE INTO PlaylistItemLocationMap (PlaylistItemId, '
          'LocationId, MajorMultimediaType, BaseDurationTicks) '
          'VALUES (?, ?, ?, ?);',
          <Object?>[
            newId,
            mappedLoc,
            m['MajorMultimediaType'],
            m['BaseDurationTicks'],
          ],
        );
        _carryExtraColumns(ctx, src, 'PlaylistItemLocationMap', m,
            <String, Object?>{
              'PlaylistItemId': newId,
              'LocationId': mappedLoc,
            });
      }
      for (final marker in src.db.select(
          'SELECT * FROM PlaylistItemMarker WHERE PlaylistItemId = ?;',
          <Object?>[oldId])) {
        final oldMarkerId = marker['PlaylistItemMarkerId'] as int;
        final newMarkerId = ++ctx.maxPlaylistMarkerId;
        ctx.execPrepared(
          'insertPlaylistMarker',
          'INSERT INTO PlaylistItemMarker (PlaylistItemMarkerId, '
          'PlaylistItemId, Label, StartTimeTicks, DurationTicks, '
          'EndTransitionDurationTicks) VALUES (?, ?, ?, ?, ?, ?);',
          <Object?>[
            newMarkerId,
            newId,
            marker['Label'],
            marker['StartTimeTicks'],
            marker['DurationTicks'],
            marker['EndTransitionDurationTicks'],
          ],
        );
        _carryExtraColumns(ctx, src, 'PlaylistItemMarker', marker,
            <String, Object?>{'PlaylistItemMarkerId': newMarkerId});
        if (src.tables.contains('PlaylistItemMarkerBibleVerseMap')) {
          for (final v in src.db.select(
              'SELECT * FROM PlaylistItemMarkerBibleVerseMap WHERE '
              'PlaylistItemMarkerId = ?;',
              <Object?>[oldMarkerId])) {
            ctx.execPrepared(
              'insertMarkerVerseMap',
              'INSERT OR IGNORE INTO PlaylistItemMarkerBibleVerseMap '
              '(PlaylistItemMarkerId, VerseId) VALUES (?, ?);',
              <Object?>[newMarkerId, v['VerseId']],
            );
            _carryExtraColumns(
                ctx, src, 'PlaylistItemMarkerBibleVerseMap', v,
                <String, Object?>{
                  'PlaylistItemMarkerId': newMarkerId,
                  'VerseId': v['VerseId'],
                });
          }
        }
        if (src.tables.contains('PlaylistItemMarkerParagraphMap')) {
          for (final v in src.db.select(
              'SELECT * FROM PlaylistItemMarkerParagraphMap WHERE '
              'PlaylistItemMarkerId = ?;',
              <Object?>[oldMarkerId])) {
            ctx.execPrepared(
              'insertMarkerParagraphMap',
              'INSERT OR IGNORE INTO PlaylistItemMarkerParagraphMap '
              '(PlaylistItemMarkerId, MepsDocumentId, ParagraphIndex, '
              'MarkerIndexWithinParagraph) VALUES (?, ?, ?, ?);',
              <Object?>[
                newMarkerId,
                v['MepsDocumentId'],
                v['ParagraphIndex'],
                v['MarkerIndexWithinParagraph'],
              ],
            );
            _carryExtraColumns(
                ctx, src, 'PlaylistItemMarkerParagraphMap', v,
                <String, Object?>{
                  'PlaylistItemMarkerId': newMarkerId,
                  'MepsDocumentId': v['MepsDocumentId'],
                  'ParagraphIndex': v['ParagraphIndex'],
                });
          }
        }
      }
    }
    return map;
  }

  /// Content signature per PlaylistItem so identical items merged from two
  /// backups are recognised even though their integer ids differ.
  static Map<int, String> _playlistSignatures(Database db) {
    final mediaHashes = <int, List<String>>{};
    for (final row in db.select(
        'SELECT m.PlaylistItemId, i.Hash FROM '
        'PlaylistItemIndependentMediaMap m '
        'JOIN IndependentMedia i ON i.IndependentMediaId = '
        'm.IndependentMediaId;')) {
      mediaHashes
          .putIfAbsent(row['PlaylistItemId'] as int, () => <String>[])
          .add(row['Hash'] as String);
    }
    final locKeys = <int, List<String>>{};
    for (final row in db.select(
        'SELECT m.PlaylistItemId, l.* FROM PlaylistItemLocationMap m '
        'JOIN Location l ON l.LocationId = m.LocationId;')) {
      locKeys
          .putIfAbsent(row['PlaylistItemId'] as int, () => <String>[])
          .add(_locationKey(row));
    }
    final markerKeys = <int, List<String>>{};
    for (final row in db.select('SELECT * FROM PlaylistItemMarker;')) {
      markerKeys
          .putIfAbsent(row['PlaylistItemId'] as int, () => <String>[])
          .add('${row['Label']}|${row['StartTimeTicks']}|'
              '${row['DurationTicks']}');
    }

    final signatures = <int, String>{};
    for (final row in db.select('SELECT * FROM PlaylistItem;')) {
      final id = row['PlaylistItemId'] as int;
      final media = (mediaHashes[id] ?? <String>[])..sort();
      final locs = (locKeys[id] ?? <String>[])..sort();
      final markers = (markerKeys[id] ?? <String>[])..sort();
      signatures[id] = <String>[
        row['Label'] as String,
        '${row['StartTrimOffsetTicks']}',
        '${row['EndTrimOffsetTicks']}',
        '${row['EndAction']}',
        media.join(','),
        locs.join(','),
        markers.join(','),
      ].join('\u0002');
    }
    return signatures;
  }

  // ---- TagMap ---------------------------------------------------------------

  void _mergeTagMaps(
    _MergeContext ctx,
    _Source src,
    Map<int, int> tagMap,
    Map<int, int> noteMap,
    Map<int, int> locMap,
    Map<int, int> playlistMap,
  ) {
    if (!src.tables.contains('TagMap')) return;
    final columns = _columnNames(src.db, 'TagMap');
    if (!columns.contains('NoteId')) {
      ctx.report.warnings.add(
          'Tag assignments in ${p.basename(src.originalPath)} use a legacy '
          'TagMap layout and were skipped (tags and notes themselves were '
          'merged).');
      return;
    }
    final counts = ctx.report.counts('TagMap');

    for (final row in src.db.select(
        'SELECT * FROM TagMap ORDER BY TagId, Position;')) {
      final mappedTag = tagMap[row['TagId'] as int];
      if (mappedTag == null) {
        counts.skipped++;
        continue;
      }
      int? noteId;
      int? locationId;
      int? playlistItemId;
      String targetKey;
      if (row['NoteId'] != null) {
        noteId = noteMap[row['NoteId'] as int];
        if (noteId == null) {
          counts.skipped++;
          continue;
        }
        targetKey = 'n$noteId';
      } else if (row['LocationId'] != null) {
        locationId = locMap[row['LocationId'] as int];
        if (locationId == null) {
          counts.skipped++;
          continue;
        }
        targetKey = 'l$locationId';
      } else if (row['PlaylistItemId'] != null) {
        playlistItemId = playlistMap[row['PlaylistItemId'] as int];
        if (playlistItemId == null) {
          counts.skipped++;
          continue;
        }
        targetKey = 'p$playlistItemId';
      } else {
        counts.skipped++;
        continue;
      }

      final dedupeKey = '$mappedTag\u0001$targetKey';
      if (ctx.tagMapTargets.contains(dedupeKey)) {
        counts.skipped++;
        continue;
      }
      // BUGS.md #2: keep the original ordering position when it is
      // still free for this tag; only fall back to appending.
      final position =
          ctx.claimTagPosition(mappedTag, row['Position'] as int?);
      ctx.execPrepared(
        'insertTagMap',
        'INSERT INTO TagMap (TagMapId, PlaylistItemId, LocationId, NoteId, '
        'TagId, Position) VALUES (?, ?, ?, ?, ?, ?);',
        <Object?>[
          ++ctx.maxTagMapId,
          playlistItemId,
          locationId,
          noteId,
          mappedTag,
          position,
        ],
      );
      _carryExtraColumns(ctx, src, 'TagMap', row,
          <String, Object?>{'TagMapId': ctx.maxTagMapId});
      ctx.tagMapTargets.add(dedupeKey);
      counts.added++;
      if (playlistItemId != null) ctx.report.playlistEntriesAdded++;
    }
  }

  // ---- Bookmark ---------------------------------------------------------------

  void _mergeBookmarks(_MergeContext ctx, _Source src, Map<int, int> locMap) {
    if (!src.tables.contains('Bookmark')) return;
    final counts = ctx.report.counts('Bookmark');

    for (final row in src.db.select('SELECT * FROM Bookmark;')) {
      final mappedLoc = locMap[row['LocationId'] as int];
      final mappedPubLoc = locMap[row['PublicationLocationId'] as int];
      if (mappedLoc == null || mappedPubLoc == null) {
        counts.skipped++;
        continue;
      }
      var slot = row['Slot'] as int;
      final occupant = ctx.bookmarkSlots['$mappedPubLoc:$slot'];
      if (occupant != null) {
        if (occupant == mappedLoc) {
          counts.skipped++; // same bookmark already present
          continue;
        }
        // Slot conflict with a different target: JW Library shows 10 slots
        // per publication (0-9). Move the older bookmark to a free slot;
        // if none is free the newer backup's bookmark (already in the base)
        // wins.
        int? freeSlot;
        for (var s = 0; s < 10; s++) {
          if (!ctx.bookmarkSlots.containsKey('$mappedPubLoc:$s')) {
            freeSlot = s;
            break;
          }
        }
        if (freeSlot == null) {
          counts.skipped++;
          continue;
        }
        slot = freeSlot;
      }
      ctx.execPrepared(
        'insertBookmark',
        'INSERT INTO Bookmark (BookmarkId, LocationId, '
        'PublicationLocationId, Slot, Title, Snippet, BlockType, '
        'BlockIdentifier) VALUES (?, ?, ?, ?, ?, ?, ?, ?);',
        <Object?>[
          ++ctx.maxBookmarkId,
          mappedLoc,
          mappedPubLoc,
          slot,
          row['Title'],
          row['Snippet'],
          row['BlockType'],
          row['BlockIdentifier'],
        ],
      );
      _carryExtraColumns(ctx, src, 'Bookmark', row,
          <String, Object?>{'BookmarkId': ctx.maxBookmarkId});
      ctx.bookmarkSlots['$mappedPubLoc:$slot'] = mappedLoc;
      counts.added++;
    }
  }

  // ---- InputField ---------------------------------------------------------------

  void _mergeInputFields(_MergeContext ctx, _Source src, Map<int, int> locMap) {
    if (!src.tables.contains('InputField') ||
        !ctx.tables.contains('InputField')) {
      return;
    }
    final counts = ctx.report.counts('InputField');

    for (final row in src.db.select('SELECT * FROM InputField;')) {
      final mappedLoc = locMap[row['LocationId'] as int];
      if (mappedLoc == null) {
        counts.skipped++;
        continue;
      }
      final key = '$mappedLoc\u0001${row['TextTag']}';
      if (ctx.inputFieldKeys.contains(key)) {
        counts.skipped++; // newer backup's value already present
        continue;
      }
      ctx.execPrepared(
        'insertInputField',
        'INSERT INTO InputField (LocationId, TextTag, Value) '
        'VALUES (?, ?, ?);',
        <Object?>[mappedLoc, row['TextTag'], row['Value']],
      );
      _carryExtraColumns(ctx, src, 'InputField', row, <String, Object?>{
        'LocationId': mappedLoc,
        'TextTag': row['TextTag'],
      });
      ctx.inputFieldKeys.add(key);
      counts.added++;
    }
  }

  // ---------------------------------------------------------------------
  // Orphan repair
  // ---------------------------------------------------------------------

  /// Deletes or detaches rows whose foreign keys point at records that do
  /// not exist. These orphans are found in real-world backups produced by
  /// JW Library itself; removing them makes `foreign_key_check` pass.
  /// Returns the number of rows repaired.
  int _cleanOrphans(_MergeContext ctx) {
    var repaired = 0;
    int changes() =>
        ctx.db.select('SELECT changes() AS c;').first['c'] as int;

    void run(String table, String sql) {
      if (!ctx.tableExists(table)) return;
      ctx.db.execute(sql);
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
    if (ctx.tableExists('PlaylistItem')) {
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

  static int? _mapNullable(int? id, Map<int, int> map) =>
      id == null ? null : map[id];

  static DateTime? _parseTs(String? value) =>
      value == null ? null : DateTime.tryParse(value)?.toUtc();

  static String _isoNow() {
    final ts = DateTime.now().toUtc();
    String two(int v) => v.toString().padLeft(2, '0');
    return '${ts.year}-${two(ts.month)}-${two(ts.day)}T'
        '${two(ts.hour)}:${two(ts.minute)}:${two(ts.second)}Z';
  }

  String _randomHex(int length) {
    const chars = '0123456789abcdef';
    return List<String>.generate(
        length, (_) => chars[_random.nextInt(chars.length)]).join();
  }

  void _progress(double value, String message) =>
      onProgress?.call(value.clamp(0.0, 1.0), message);
}

// ---------------------------------------------------------------------------
// Internal types
// ---------------------------------------------------------------------------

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

class _UserMarkRef {
  const _UserMarkRef(this.id, this.version);
  final int id;
  final int version;
}

class _NoteRef {
  const _NoteRef(this.id, this.lastModified,
      [this.userMarkId, this.locationId]);
  final int id;
  final DateTime? lastModified;
  final int? userMarkId;
  final int? locationId;
}

class _MediaRef {
  const _MediaRef(this.id, this.filePath);
  final int id;
  final String filePath;
}

class _MediaMaps {
  final Map<int, int> idMap = <int, int>{};
  final Map<String, String> pathMap = <String, String>{};
}

/// Mutable indexes over the base (output) database. Loaded once and updated
/// incrementally as rows are inserted, so merging N backups stays fast.
class _MergeContext {
  _MergeContext(this.db, this.outDir, this.report);

  final Database db;
  final Directory outDir;
  final MergeReport report;

  // Prepared statements are keyed by a short label and reused across every
  // source backup in the merge, instead of re-parsing the same INSERT/UPDATE
  // SQL text on every single row. Disposed once at the end of the merge.
  final Map<String, PreparedStatement> _statements = <String, PreparedStatement>{};

  /// Cache for unknown-column detection, keyed by source path + table.
  final Map<String, List<String>> extraColumnsCache =
      <String, List<String>>{};

  /// Runs [sql] (cached under [key] the first time it's seen) with
  /// [params], reusing the same prepared statement on subsequent calls.
  void execPrepared(String key, String sql, List<Object?> params) {
    final stmt = _statements.putIfAbsent(key, () => db.prepare(sql));
    stmt.execute(params);
  }

  void disposeStatements() {
    for (final stmt in _statements.values) {
      stmt.close();
    }
    _statements.clear();
  }

  late final Set<String> tables = db
      .select("SELECT name FROM sqlite_master WHERE type = 'table';")
      .map((row) => row['name'] as String)
      .toSet();

  final Map<String, int> locationsByKey = <String, int>{};
  final Map<String, _UserMarkRef> userMarksByGuid = <String, _UserMarkRef>{};
  final Map<String, _NoteRef> notesByGuid = <String, _NoteRef>{};
  final Map<String, int> tagsByKey = <String, int>{};
  final Map<String, _MediaRef> mediaByHash = <String, _MediaRef>{};
  final Set<String> mediaPathsInUse = <String>{};
  final Map<String, int> accuracyByDesc = <String, int>{};
  final Map<String, int> playlistBySignature = <String, int>{};
  final Set<String> tagMapTargets = <String>{};
  final Map<String, int> bookmarkSlots = <String, int>{}; // pubLoc:slot -> loc
  final Set<String> inputFieldKeys = <String>{};
  final Map<int, Set<int>> _usedTagPositions = <int, Set<int>>{};

  int maxLocationId = 0;
  int maxUserMarkId = 0;
  int maxBlockRangeId = 0;
  int maxNoteId = 0;
  int maxTagId = 0;
  int maxTagMapId = 0;
  int maxBookmarkId = 0;
  int maxMediaId = 0;
  int maxPlaylistItemId = 0;
  int maxPlaylistMarkerId = 0;
  int maxAccuracyId = 0;

  bool tableExists(String name) => tables.contains(name);

  int _maxId(String table, String column) {
    if (!tableExists(table)) return 0;
    final rs = db.select('SELECT COALESCE(MAX($column), 0) AS m FROM $table;');
    return rs.first['m'] as int;
  }

  /// Claims [desired] position for [tagId] if free (BUGS.md #2:
  /// preserve original ordering), otherwise appends after the current
  /// maximum. Positions already in the base are loaded lazily per tag.
  int claimTagPosition(int tagId, int? desired) {
    final used = _usedTagPositions.putIfAbsent(tagId, () {
      if (!tableExists('TagMap')) return <int>{};
      return db
          .select('SELECT Position FROM TagMap WHERE TagId = ?;',
              <Object?>[tagId])
          .map((row) => row['Position'] as int)
          .toSet();
    });
    if (desired != null && desired >= 0 && !used.contains(desired)) {
      used.add(desired);
      return desired;
    }
    var next = used.isEmpty ? 0 : used.reduce((a, b) => a > b ? a : b) + 1;
    while (used.contains(next)) {
      next++;
    }
    used.add(next);
    return next;
  }

  void loadBaseIndexes() {
    maxLocationId = _maxId('Location', 'LocationId');
    maxUserMarkId = _maxId('UserMark', 'UserMarkId');
    maxBlockRangeId = _maxId('BlockRange', 'BlockRangeId');
    maxNoteId = _maxId('Note', 'NoteId');
    maxTagId = _maxId('Tag', 'TagId');
    maxTagMapId = _maxId('TagMap', 'TagMapId');
    maxBookmarkId = _maxId('Bookmark', 'BookmarkId');
    maxMediaId = _maxId('IndependentMedia', 'IndependentMediaId');
    maxPlaylistItemId = _maxId('PlaylistItem', 'PlaylistItemId');
    maxPlaylistMarkerId = _maxId('PlaylistItemMarker', 'PlaylistItemMarkerId');
    maxAccuracyId = _maxId('PlaylistItemAccuracy', 'PlaylistItemAccuracyId');

    if (tableExists('Location')) {
      for (final row in db.select('SELECT * FROM Location;')) {
        locationsByKey[JwMergeEngine._locationKey(row)] =
            row['LocationId'] as int;
      }
    }
    if (tableExists('UserMark')) {
      for (final row in db.select(
          'SELECT UserMarkId, UserMarkGuid, Version FROM UserMark;')) {
        userMarksByGuid[row['UserMarkGuid'] as String] = _UserMarkRef(
            row['UserMarkId'] as int, row['Version'] as int);
      }
    }
    if (tableExists('Note')) {
      for (final row in db.select(
          'SELECT NoteId, Guid, LastModified, UserMarkId, LocationId '
          'FROM Note;')) {
        notesByGuid[row['Guid'] as String] = _NoteRef(
          row['NoteId'] as int,
          JwMergeEngine._parseTs(row['LastModified'] as String?),
          row['UserMarkId'] as int?,
          row['LocationId'] as int?,
        );
      }
    }
    if (tableExists('Tag')) {
      for (final row in db.select('SELECT TagId, Type, Name FROM Tag;')) {
        tagsByKey['${row['Type']}\u0001${row['Name']}'] = row['TagId'] as int;
      }
    }
    if (tableExists('IndependentMedia')) {
      for (final row in db.select(
          'SELECT IndependentMediaId, FilePath, Hash FROM '
          'IndependentMedia;')) {
        mediaByHash[row['Hash'] as String] = _MediaRef(
            row['IndependentMediaId'] as int, row['FilePath'] as String);
        mediaPathsInUse.add(row['FilePath'] as String);
      }
    }
    if (tableExists('PlaylistItemAccuracy')) {
      for (final row in db.select('SELECT * FROM PlaylistItemAccuracy;')) {
        accuracyByDesc[row['Description'] as String] =
            row['PlaylistItemAccuracyId'] as int;
      }
    }
    if (JwMergeEngine._playlistTables.every(tableExists)) {
      JwMergeEngine._playlistSignatures(db)
          .forEach((id, sig) => playlistBySignature[sig] = id);
    }
    if (tableExists('TagMap')) {
      for (final row in db.select('SELECT * FROM TagMap;')) {
        final tagId = row['TagId'] as int;
        String? targetKey;
        if (row['NoteId'] != null) targetKey = 'n${row['NoteId']}';
        if (row['LocationId'] != null) targetKey = 'l${row['LocationId']}';
        if (row['PlaylistItemId'] != null) {
          targetKey = 'p${row['PlaylistItemId']}';
        }
        if (targetKey != null) tagMapTargets.add('$tagId\u0001$targetKey');
      }
    }
    if (tableExists('Bookmark')) {
      for (final row in db.select(
          'SELECT LocationId, PublicationLocationId, Slot FROM Bookmark;')) {
        bookmarkSlots['${row['PublicationLocationId']}:${row['Slot']}'] =
            row['LocationId'] as int;
      }
    }
    if (tableExists('InputField')) {
      for (final row
          in db.select('SELECT LocationId, TextTag FROM InputField;')) {
        inputFieldKeys.add('${row['LocationId']}\u0001${row['TextTag']}');
      }
    }
  }
}
