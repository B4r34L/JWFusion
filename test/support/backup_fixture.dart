/// Synthetic `.jwlibrary` backup fixtures for merge-engine tests.
///
/// Everything is generated in code at test time: a minimal SQLite database
/// with the tables/columns/UNIQUE constraints the merge engine touches,
/// a `manifest.json`, and any media files, zipped with the app's own
/// archive writer. No binary blobs, no real user data.
///
/// The schema mirrors the real JW Library user-data schema only where the
/// engine depends on it (column names, natural-key UNIQUE constraints,
/// foreign keys). It is a test double, not a copy of the full schema.
library;

import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:jw_fusion/domain/merge/backup_manifest.dart';
import 'package:jw_fusion/infrastructure/archive/jwlibrary_archive.dart';
import 'package:path/path.dart' as p;
import 'package:sqlite3/sqlite3.dart';

/// Which UNIQUE rules the fixture's `Location` table carries.
enum LocationLayout {
  /// Specialty/Edition columns, but the older document constraint that
  /// ignores them. Not a real JW Library layout; kept as the default for
  /// the tests written against it.
  mixed,

  /// Schema 14: no Specialty/Edition columns, both table constraints.
  v14,

  /// Schema 16: Specialty/Edition are TEXT, the chapter constraint is
  /// unchanged, and the document constraint became the unique index
  /// IX_Location_Media, which also covers Specialty/Edition.
  v16,
}

/// Builds one synthetic backup and writes it to `<dir>/<name>.jwlibrary`.
class BackupFixture {
  BackupFixture(
    this.dir,
    this.name, {
    required this.lastModified,
    this.schemaVersion = 14,
    this.noteHasCreated = true,
    this.playlistTables = true,
    this.legacyPlaylistOnly = false,
    this.omitSchemaVersion = false,
    this.manifestHashOverride,
    this.databaseName = 'userData.db',
    this.locationLayout = LocationLayout.mixed,
  });

  final Directory dir;
  final String name;

  /// Written to both the manifest and the `LastModified` table; the engine
  /// uses it to pick the newest backup as the merge base.
  final String lastModified;
  final int schemaVersion;

  /// Old schemas (v8-era) have no `Note.Created` column.
  final bool noteHasCreated;

  /// Include the modern playlist tables.
  final bool playlistTables;

  /// Include only a bare legacy `PlaylistItem` table (pre-modern layout),
  /// which the engine should skip with a warning.
  final bool legacyPlaylistOnly;

  /// Phase 2: leave schemaVersion out of the manifest entirely.
  final bool omitSchemaVersion;

  /// Phase 2: write this hash into the manifest instead of the real one.
  final String? manifestHashOverride;

  /// Phase 2: store the database under this archive name and declare it
  /// in the manifest.
  final String databaseName;

  final LocationLayout locationLayout;

  final Map<String, List<int>> _mediaFiles = <String, List<int>>{};

  /// Adds a media file to the archive (flat name, like real backups).
  void addMediaFile(String fileName, List<int> bytes) {
    _mediaFiles[fileName] = bytes;
  }

  /// Creates the database, lets [populate] insert rows, then packages the
  /// backup. Returns the `.jwlibrary` file.
  Future<File> build(void Function(Database db) populate) async {
    final staging = Directory(p.join(dir.path, '${name}_staging'));
    await staging.create(recursive: true);
    final dbPath = p.join(staging.path, databaseName);
    final db = sqlite3.open(dbPath);
    try {
      _createSchema(db);
      insert(db, 'LastModified', <String, Object?>{
        'LastModified': lastModified,
      });
      populate(db);
    } finally {
      db.close();
    }

    for (final entry in _mediaFiles.entries) {
      await File(p.join(staging.path, entry.key))
          .writeAsBytes(entry.value, flush: true);
    }

    final dbBytes = await File(dbPath).readAsBytes();
    final manifest = BackupManifest.forMergedBackup(
      name: name,
      databaseHash: sha256.convert(dbBytes).toString(),
      schemaVersion: schemaVersion,
      deviceName: 'FixtureDevice',
      now: DateTime.parse(lastModified),
    );
    var manifestJson = manifest.toJsonString();
    if (omitSchemaVersion || manifestHashOverride != null ||
        databaseName != 'userData.db') {
      final decoded = json.decode(manifestJson) as Map<String, dynamic>;
      final backup = decoded['userDataBackup'] as Map<String, dynamic>;
      if (omitSchemaVersion) backup.remove('schemaVersion');
      if (manifestHashOverride != null) backup['hash'] = manifestHashOverride;
      backup['databaseName'] = databaseName;
      manifestJson = json.encode(decoded);
    }
    await File(p.join(staging.path, 'manifest.json'))
        .writeAsString(manifestJson, flush: true);

    final out = File(p.join(dir.path, '$name.jwlibrary'));
    await const JwLibraryArchive().compressDirectory(staging, out);
    await staging.delete(recursive: true);
    return out;
  }

  String _locationSchema() {
    const documentKey =
        'KeySymbol, IssueTagNumber, MepsLanguage, DocumentId, Track, Type';
    final editionColumns = switch (locationLayout) {
      LocationLayout.mixed => 'Specialty INTEGER, Edition INTEGER,',
      LocationLayout.v14 => '',
      LocationLayout.v16 => 'Specialty TEXT, Edition TEXT,',
    };
    final v16 = locationLayout == LocationLayout.v16;
    return '''
      CREATE TABLE Location (
        LocationId INTEGER PRIMARY KEY,
        BookNumber INTEGER,
        ChapterNumber INTEGER,
        DocumentId INTEGER,
        Track INTEGER,
        IssueTagNumber INTEGER,
        KeySymbol TEXT,
        MepsLanguage TEXT,
        Type INTEGER NOT NULL DEFAULT 0,
        $editionColumns
        Title TEXT,
        ${v16 ? '' : 'UNIQUE ($documentKey),'}
        UNIQUE (BookNumber, ChapterNumber, KeySymbol, MepsLanguage, Type)
      );
      ${v16 ? "CREATE UNIQUE INDEX IX_Location_Media ON Location ("
            "$documentKey, COALESCE(Specialty, ''), COALESCE(Edition, ''));" : ''}
    ''';
  }

  void _createSchema(Database db) {
    db.execute('''
      CREATE TABLE LastModified (LastModified TEXT NOT NULL);

      ${_locationSchema()}

      CREATE TABLE UserMark (
        UserMarkId INTEGER PRIMARY KEY,
        ColorIndex INTEGER NOT NULL DEFAULT 0,
        LocationId INTEGER NOT NULL REFERENCES Location (LocationId),
        StyleIndex INTEGER NOT NULL DEFAULT 0,
        UserMarkGuid TEXT NOT NULL UNIQUE,
        Version INTEGER NOT NULL DEFAULT 1
      );

      CREATE TABLE BlockRange (
        BlockRangeId INTEGER PRIMARY KEY,
        BlockType INTEGER NOT NULL DEFAULT 0,
        Identifier INTEGER NOT NULL DEFAULT 0,
        StartToken INTEGER,
        EndToken INTEGER,
        UserMarkId INTEGER NOT NULL REFERENCES UserMark (UserMarkId)
      );

      CREATE TABLE Note (
        NoteId INTEGER PRIMARY KEY,
        Guid TEXT NOT NULL UNIQUE,
        UserMarkId INTEGER REFERENCES UserMark (UserMarkId),
        LocationId INTEGER REFERENCES Location (LocationId),
        Title TEXT,
        Content TEXT,
        LastModified TEXT,
        ${noteHasCreated ? 'Created TEXT,' : ''}
        BlockType INTEGER NOT NULL DEFAULT 0,
        BlockIdentifier INTEGER NOT NULL DEFAULT 0
      );

      CREATE TABLE Tag (
        TagId INTEGER PRIMARY KEY,
        Type INTEGER NOT NULL DEFAULT 0,
        Name TEXT NOT NULL,
        UNIQUE (Type, Name)
      );

      CREATE TABLE IndependentMedia (
        IndependentMediaId INTEGER PRIMARY KEY,
        OriginalFilename TEXT,
        FilePath TEXT NOT NULL,
        MimeType TEXT,
        Hash TEXT NOT NULL UNIQUE
      );

      CREATE TABLE Bookmark (
        BookmarkId INTEGER PRIMARY KEY,
        LocationId INTEGER NOT NULL REFERENCES Location (LocationId),
        PublicationLocationId INTEGER NOT NULL
          REFERENCES Location (LocationId),
        Slot INTEGER NOT NULL,
        Title TEXT,
        Snippet TEXT,
        BlockType INTEGER NOT NULL DEFAULT 0,
        BlockIdentifier INTEGER NOT NULL DEFAULT 0,
        UNIQUE (PublicationLocationId, Slot)
      );

      CREATE TABLE InputField (
        LocationId INTEGER NOT NULL REFERENCES Location (LocationId),
        TextTag TEXT NOT NULL,
        Value TEXT,
        PRIMARY KEY (LocationId, TextTag)
      );
    ''');

    if (legacyPlaylistOnly) {
      // Pre-modern layout: a PlaylistItem table with none of the companion
      // tables and without ThumbnailFilePath/Accuracy columns.
      db.execute('''
        CREATE TABLE PlaylistItem (
          PlaylistItemId INTEGER PRIMARY KEY,
          Label TEXT
        );
      ''');
    }

    if (playlistTables) {
      db.execute('''
        CREATE TABLE PlaylistItemAccuracy (
          PlaylistItemAccuracyId INTEGER PRIMARY KEY,
          Description TEXT NOT NULL
        );

        CREATE TABLE PlaylistItem (
          PlaylistItemId INTEGER PRIMARY KEY,
          Label TEXT NOT NULL,
          StartTrimOffsetTicks INTEGER,
          EndTrimOffsetTicks INTEGER,
          Accuracy INTEGER,
          EndAction INTEGER NOT NULL DEFAULT 0,
          ThumbnailFilePath TEXT
        );

        CREATE TABLE PlaylistItemIndependentMediaMap (
          PlaylistItemId INTEGER NOT NULL
            REFERENCES PlaylistItem (PlaylistItemId),
          IndependentMediaId INTEGER NOT NULL
            REFERENCES IndependentMedia (IndependentMediaId),
          DurationTicks INTEGER,
          PRIMARY KEY (PlaylistItemId, IndependentMediaId)
        );

        CREATE TABLE PlaylistItemLocationMap (
          PlaylistItemId INTEGER NOT NULL
            REFERENCES PlaylistItem (PlaylistItemId),
          LocationId INTEGER NOT NULL REFERENCES Location (LocationId),
          MajorMultimediaType INTEGER,
          BaseDurationTicks INTEGER,
          PRIMARY KEY (PlaylistItemId, LocationId)
        );

        CREATE TABLE PlaylistItemMarker (
          PlaylistItemMarkerId INTEGER PRIMARY KEY,
          PlaylistItemId INTEGER NOT NULL
            REFERENCES PlaylistItem (PlaylistItemId),
          Label TEXT,
          StartTimeTicks INTEGER,
          DurationTicks INTEGER,
          EndTransitionDurationTicks INTEGER
        );

        CREATE TABLE PlaylistItemMarkerBibleVerseMap (
          PlaylistItemMarkerId INTEGER NOT NULL
            REFERENCES PlaylistItemMarker (PlaylistItemMarkerId),
          VerseId INTEGER NOT NULL,
          PRIMARY KEY (PlaylistItemMarkerId, VerseId)
        );

        CREATE TABLE PlaylistItemMarkerParagraphMap (
          PlaylistItemMarkerId INTEGER NOT NULL
            REFERENCES PlaylistItemMarker (PlaylistItemMarkerId),
          MepsDocumentId INTEGER NOT NULL,
          ParagraphIndex INTEGER NOT NULL,
          MarkerIndexWithinParagraph INTEGER NOT NULL,
          PRIMARY KEY (PlaylistItemMarkerId, MepsDocumentId,
            ParagraphIndex, MarkerIndexWithinParagraph)
        );
      ''');
    }

    // TagMap references PlaylistItem, so it is created last. When playlist
    // tables are absent the PlaylistItemId column still exists (the engine
    // selects it) but carries no foreign key.
    final playlistFk =
        playlistTables ? 'REFERENCES PlaylistItem (PlaylistItemId)' : '';
    db.execute('''
      CREATE TABLE TagMap (
        TagMapId INTEGER PRIMARY KEY,
        PlaylistItemId INTEGER $playlistFk,
        LocationId INTEGER REFERENCES Location (LocationId),
        NoteId INTEGER REFERENCES Note (NoteId),
        TagId INTEGER NOT NULL REFERENCES Tag (TagId),
        Position INTEGER NOT NULL,
        UNIQUE (TagId, Position),
        UNIQUE (TagId, NoteId),
        UNIQUE (TagId, LocationId),
        CHECK (
          (NoteId IS NOT NULL) + (LocationId IS NOT NULL) +
            (PlaylistItemId IS NOT NULL) = 1
        )
      );
    ''');
  }
}

/// Parameterized INSERT helper for fixture population:
/// `insert(db, 'Note', {'NoteId': 1, 'Guid': '...', ...})`.
void insert(Database db, String table, Map<String, Object?> row) {
  final columns = row.keys.join(', ');
  final placeholders = List<String>.filled(row.length, '?').join(', ');
  db.execute(
    'INSERT INTO $table ($columns) VALUES ($placeholders);',
    row.values.toList(),
  );
}

/// A Bible-verse style location row with sensible defaults; override the
/// fields a test cares about.
Map<String, Object?> locationRow(
  int id, {
  int? book = 40,
  int? chapter = 5,
  int? documentId,
  int? track,
  int issueTag = 0,
  String? keySymbol = 'nwtsty',
  String? language = 'E',
  int type = 0,
  int? specialty,
  int? edition,
  String? title,
}) {
  return <String, Object?>{
    'LocationId': id,
    'BookNumber': book,
    'ChapterNumber': chapter,
    'DocumentId': documentId,
    'Track': track,
    'IssueTagNumber': issueTag,
    'KeySymbol': keySymbol,
    'MepsLanguage': language,
    'Type': type,
    'Specialty': specialty,
    'Edition': edition,
    'Title': title,
  };
}

/// Opens a merged `.jwlibrary` output for assertions: extracted database,
/// manifest, and archive file list.
class MergedOutput {
  MergedOutput._(this.dir, this.db, this.manifest, this.fileNames);

  final Directory dir;
  final Database db;
  final BackupManifest manifest;
  final List<String> fileNames;

  static Future<MergedOutput> open(File output, Directory parent) async {
    final dir = Directory(p.join(parent.path, 'merged_out'));
    final extracted = await const JwLibraryArchive().extract(output, dir);
    final manifest = BackupManifest.fromJsonString(
      await File(p.join(dir.path, 'manifest.json')).readAsString(),
    );
    final db = sqlite3.open(
      p.join(dir.path, 'userData.db'),
      mode: OpenMode.readOnly,
    );
    return MergedOutput._(
      dir,
      db,
      manifest,
      extracted.map(p.basename).toList()..sort(),
    );
  }

  int count(String table) =>
      db.select('SELECT COUNT(*) AS c FROM $table;').first['c'] as int;

  List<Row> rows(String sql, [List<Object?> params = const <Object?>[]]) =>
      db.select(sql, params).toList();

  Row? row(String sql, [List<Object?> params = const <Object?>[]]) {
    final result = rows(sql, params);
    return result.isEmpty ? null : result.first;
  }

  bool get foreignKeysClean => db.select('PRAGMA foreign_key_check;').isEmpty;

  bool get integrityClean {
    final result = db.select('PRAGMA integrity_check;');
    return result.length == 1 && result.first.values.first == 'ok';
  }

  /// SHA-256 of the extracted database file, for manifest-hash assertions.
  Future<String> databaseHash() async {
    final bytes = await File(p.join(dir.path, 'userData.db')).readAsBytes();
    return sha256.convert(bytes).toString();
  }

  void close() => db.close();
}

/// Decodes a manifest JSON string (kept here so tests don't import
/// dart:convert just for one assertion).
Map<String, dynamic> decodeManifest(String source) =>
    json.decode(source) as Map<String, dynamic>;
