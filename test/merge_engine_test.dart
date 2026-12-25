/// Merge-engine fixture tests (Phase 0 safety net).
///
/// All backups are synthetic, generated in code by
/// `test/support/backup_fixture.dart`. These tests pin the engine's
/// current correct behaviour so Phase 1+ changes can be made safely.
///
/// The former Phase 0 `skip:` pins (audit H2/H4, BUGS.md #1/#2) were
/// un-skipped in Phase 1 as each fix landed.
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:jw_fusion/domain/merge/jw_merge_engine.dart';
import 'package:jw_fusion/domain/merge/merge_report.dart';
import 'package:jw_fusion/infrastructure/archive/jwlibrary_archive.dart';
import 'package:path/path.dart' as p;
import 'package:sqlite3/sqlite3.dart';

import 'support/backup_fixture.dart';

const _baseDate = '2026-01-02T00:00:00Z';
const _olderDate = '2026-01-01T00:00:00Z';
const _oldestDate = '2025-12-31T00:00:00Z';

void main() {
  late Directory tempDir;
  late JwMergeEngine engine;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('jwfusion_test_');
    engine = JwMergeEngine();
  });

  tearDown(() async {
    if (tempDir.existsSync()) {
      await tempDir.delete(recursive: true);
    }
  });

  BackupFixture fixture(
    String name, {
    String lastModified = _olderDate,
    int schemaVersion = 14,
    bool noteHasCreated = true,
    bool playlistTables = true,
    bool legacyPlaylistOnly = false,
  }) {
    return BackupFixture(
      tempDir,
      name,
      lastModified: lastModified,
      schemaVersion: schemaVersion,
      noteHasCreated: noteHasCreated,
      playlistTables: playlistTables,
      legacyPlaylistOnly: legacyPlaylistOnly,
    );
  }

  Future<(MergeReport, MergedOutput)> merge(List<File> inputs) async {
    final output = File(p.join(tempDir.path, 'merged.jwlibrary'));
    final report = await engine.merge(
      inputPaths: inputs.map((f) => f.path).toList(),
      outputPath: output.path,
      workDir: tempDir,
    );
    final merged = await MergedOutput.open(output, tempDir);
    addTearDown(merged.close);
    return (report, merged);
  }

  group('input validation', () {
    test('requires at least two backups', () async {
      final only = await fixture('only').build((db) {});
      expect(
        () => engine.merge(
          inputPaths: <String>[only.path],
          outputPath: p.join(tempDir.path, 'out.jwlibrary'),
          workDir: tempDir,
        ),
        throwsArgumentError,
      );
    });

    test('rejects an archive with no userData.db', () async {
      final notABackup =
          await fixture('empty', lastModified: _baseDate).build((db) {});
      // Rebuild the same archive name without a database inside.
      final staging = Directory(p.join(tempDir.path, 'nodbstaging'));
      await staging.create();
      await File(p.join(staging.path, 'manifest.json'))
          .writeAsString('{"name":"x"}');
      final noDb = File(p.join(tempDir.path, 'nodb.jwlibrary'));
      await const JwLibraryArchive().compressDirectory(staging, noDb);

      expect(
        () => engine.merge(
          inputPaths: <String>[notABackup.path, noDb.path],
          outputPath: p.join(tempDir.path, 'out.jwlibrary'),
          workDir: tempDir,
        ),
        throwsFormatException,
      );
    });
  });

  group('union merge', () {
    test('merges notes, highlights, tags and bookmarks from older backup',
        () async {
      final base = await fixture('base', lastModified: _baseDate).build((db) {
        insert(db, 'Location', locationRow(1));
        insert(db, 'UserMark', <String, Object?>{
          'UserMarkId': 1,
          'ColorIndex': 1,
          'LocationId': 1,
          'StyleIndex': 0,
          'UserMarkGuid': 'mark-base',
          'Version': 1,
        });
        insert(db, 'BlockRange', <String, Object?>{
          'BlockRangeId': 1,
          'BlockType': 2,
          'Identifier': 5,
          'StartToken': 0,
          'EndToken': 4,
          'UserMarkId': 1,
        });
        insert(db, 'Note', <String, Object?>{
          'NoteId': 1,
          'Guid': 'note-base',
          'UserMarkId': 1,
          'LocationId': 1,
          'Title': 'Base note',
          'Content': 'from base',
          'LastModified': _baseDate,
          'Created': _baseDate,
        });
        insert(db, 'Tag', <String, Object?>{
          'TagId': 1,
          'Type': 0,
          'Name': 'Favorite',
        });
        insert(db, 'TagMap', <String, Object?>{
          'TagMapId': 1,
          'NoteId': 1,
          'TagId': 1,
          'Position': 0,
        });
        insert(db, 'Bookmark', <String, Object?>{
          'BookmarkId': 1,
          'LocationId': 1,
          'PublicationLocationId': 1,
          'Slot': 0,
          'Title': 'Base bookmark',
        });
      });

      final older = await fixture('older').build((db) {
        // Different integer ids and a different location on purpose:
        // matching must be by natural key, never by raw id.
        insert(db, 'Location', locationRow(7, chapter: 6));
        insert(db, 'UserMark', <String, Object?>{
          'UserMarkId': 7,
          'ColorIndex': 3,
          'LocationId': 7,
          'StyleIndex': 0,
          'UserMarkGuid': 'mark-older',
          'Version': 1,
        });
        insert(db, 'BlockRange', <String, Object?>{
          'BlockRangeId': 7,
          'BlockType': 2,
          'Identifier': 6,
          'StartToken': 1,
          'EndToken': 9,
          'UserMarkId': 7,
        });
        insert(db, 'Note', <String, Object?>{
          'NoteId': 7,
          'Guid': 'note-older',
          'UserMarkId': 7,
          'LocationId': 7,
          'Title': 'Older note',
          'Content': 'from older',
          'LastModified': _olderDate,
          'Created': _olderDate,
        });
        insert(db, 'Tag', <String, Object?>{
          'TagId': 7,
          'Type': 0,
          'Name': 'Study',
        });
        insert(db, 'TagMap', <String, Object?>{
          'TagMapId': 7,
          'NoteId': 7,
          'TagId': 7,
          'Position': 0,
        });
        insert(db, 'Bookmark', <String, Object?>{
          'BookmarkId': 7,
          'LocationId': 7,
          'PublicationLocationId': 7,
          'Slot': 0,
          'Title': 'Older bookmark',
        });
        insert(db, 'InputField', <String, Object?>{
          'LocationId': 7,
          'TextTag': 'answer-1',
          'Value': 'my answer',
        });
      });

      final (report, merged) = await merge(<File>[older, base]);

      expect(report.integrityOk, isTrue);
      expect(merged.foreignKeysClean, isTrue);
      expect(merged.integrityClean, isTrue);
      expect(report.sources.where((s) => s.isBase), hasLength(1));
      expect(
        report.sources.singleWhere((s) => s.isBase).path,
        base.path,
        reason: 'newest backup must become the base',
      );

      expect(merged.count('Note'), 2);
      expect(merged.count('UserMark'), 2);
      expect(merged.count('BlockRange'), 2);
      expect(merged.count('Tag'), 2);
      expect(merged.count('TagMap'), 2);
      expect(merged.count('Bookmark'), 2);
      expect(merged.count('Location'), 2);
      expect(merged.count('InputField'), 1);

      // The merged note must point at the remapped mark/location, and the
      // tag assignment must follow the note to its new id.
      final olderNote = merged.row(
        "SELECT * FROM Note WHERE Guid = 'note-older';",
      )!;
      final olderMark = merged.row(
        "SELECT * FROM UserMark WHERE UserMarkGuid = 'mark-older';",
      )!;
      expect(olderNote['UserMarkId'], olderMark['UserMarkId']);
      expect(olderNote['LocationId'], olderMark['LocationId']);
      final studyTag = merged.row("SELECT * FROM Tag WHERE Name = 'Study';")!;
      final tagMap = merged.row(
        'SELECT * FROM TagMap WHERE TagId = ?;',
        <Object?>[studyTag['TagId']],
      )!;
      expect(tagMap['NoteId'], olderNote['NoteId']);

      // Manifest: base schema version, hash matches the packaged database.
      expect(merged.manifest.schemaVersion, 14);
      expect(merged.manifest.hash, await merged.databaseHash());
      expect(
          merged.fileNames,
          containsAll(<String>[
            'manifest.json',
            'userData.db',
          ]));
    });

    test('three backups merge, newest is base', () async {
      Future<File> withNote(String name, String date, String guid) {
        return fixture(name, lastModified: date).build((db) {
          insert(db, 'Note', <String, Object?>{
            'NoteId': 1,
            'Guid': guid,
            'Title': guid,
            'Content': guid,
            'LastModified': date,
            'Created': date,
          });
        });
      }

      final oldest = await withNote('oldest', _oldestDate, 'note-oldest');
      final older = await withNote('older', _olderDate, 'note-older');
      final base = await withNote('base', _baseDate, 'note-base');

      final (report, merged) = await merge(<File>[oldest, base, older]);

      expect(report.integrityOk, isTrue);
      expect(merged.count('Note'), 3);
      expect(
        merged
            .rows('SELECT Guid FROM Note ORDER BY Guid;')
            .map((r) => r['Guid']),
        <String>['note-base', 'note-older', 'note-oldest'],
      );
    });

    test(
        'a note deleted on the newer device resurrects from the older '
        'backup (documented union behaviour, audit M3)', () async {
      final base = await fixture('base', lastModified: _baseDate).build((db) {
        insert(db, 'Note', <String, Object?>{
          'NoteId': 1,
          'Guid': 'kept',
          'Title': 'Kept',
          'LastModified': _baseDate,
          'Created': _baseDate,
        });
      });
      final older = await fixture('older').build((db) {
        insert(db, 'Note', <String, Object?>{
          'NoteId': 1,
          'Guid': 'deleted-on-newer',
          'Title': 'Deleted on newer device',
          'LastModified': _olderDate,
          'Created': _olderDate,
        });
      });

      final (_, merged) = await merge(<File>[base, older]);

      // Union merge has no tombstones: this is current intended behaviour
      // ("without losing data"), pinned here so a future deletion policy
      // is a deliberate change, not an accident.
      expect(merged.count('Note'), 2);
    });
  });

  group('deduplication and conflict resolution', () {
    test('identical note on both sides is kept once', () async {
      Map<String, Object?> note() => <String, Object?>{
            'NoteId': 1,
            'Guid': 'same-note',
            'Title': 'Same',
            'Content': 'Same content',
            'LastModified': _olderDate,
            'Created': _olderDate,
          };
      final base = await fixture('base', lastModified: _baseDate).build((db) {
        insert(db, 'Note', note());
      });
      final older = await fixture('older').build((db) {
        insert(db, 'Note', note());
      });

      final (report, merged) = await merge(<File>[base, older]);

      expect(merged.count('Note'), 1);
      expect(report.tables['Note']!.added, 0);
      expect(report.tables['Note']!.updated, 0);
      expect(report.tables['Note']!.skipped, 1);
    });

    test('newer note wins even when it comes from the older backup', () async {
      final base = await fixture('base', lastModified: _baseDate).build((db) {
        insert(db, 'Note', <String, Object?>{
          'NoteId': 1,
          'Guid': 'contested',
          'Title': 'Base version',
          'Content': 'edited Jan 1',
          'LastModified': '2026-01-01T10:00:00Z',
          'Created': _olderDate,
        });
      });
      // Older backup file, but the note inside was edited later (clock /
      // sync skew). Latest per-note timestamp must win.
      final older = await fixture('older').build((db) {
        insert(db, 'Note', <String, Object?>{
          'NoteId': 1,
          'Guid': 'contested',
          'Title': 'Later edit',
          'Content': 'edited Jan 1 evening',
          'LastModified': '2026-01-01T22:00:00Z',
          'Created': _olderDate,
        });
      });

      final (report, merged) = await merge(<File>[base, older]);

      expect(merged.count('Note'), 1);
      final note = merged.row("SELECT * FROM Note WHERE Guid = 'contested';")!;
      expect(note['Title'], 'Later edit');
      expect(report.tables['Note']!.updated, 1);
    });

    test('older note does not overwrite newer base note', () async {
      final base = await fixture('base', lastModified: _baseDate).build((db) {
        insert(db, 'Note', <String, Object?>{
          'NoteId': 1,
          'Guid': 'contested',
          'Title': 'Newest edit',
          'LastModified': '2026-01-02T09:00:00Z',
          'Created': _olderDate,
        });
      });
      final older = await fixture('older').build((db) {
        insert(db, 'Note', <String, Object?>{
          'NoteId': 1,
          'Guid': 'contested',
          'Title': 'Stale edit',
          'LastModified': '2026-01-01T09:00:00Z',
          'Created': _olderDate,
        });
      });

      final (report, merged) = await merge(<File>[base, older]);

      final note = merged.row("SELECT * FROM Note WHERE Guid = 'contested';")!;
      expect(note['Title'], 'Newest edit');
      expect(report.tables['Note']!.updated, 0);
      expect(report.tables['Note']!.skipped, 1);
    });

    test('higher UserMark Version wins and replaces BlockRanges', () async {
      final base = await fixture('base', lastModified: _baseDate).build((db) {
        insert(db, 'Location', locationRow(1));
        insert(db, 'UserMark', <String, Object?>{
          'UserMarkId': 1,
          'ColorIndex': 1,
          'LocationId': 1,
          'UserMarkGuid': 'mark',
          'Version': 1,
        });
        insert(db, 'BlockRange', <String, Object?>{
          'BlockRangeId': 1,
          'Identifier': 5,
          'StartToken': 0,
          'EndToken': 4,
          'UserMarkId': 1,
        });
      });
      final older = await fixture('older').build((db) {
        insert(db, 'Location', locationRow(1));
        insert(db, 'UserMark', <String, Object?>{
          'UserMarkId': 1,
          'ColorIndex': 4,
          'LocationId': 1,
          'UserMarkGuid': 'mark',
          'Version': 3,
        });
        insert(db, 'BlockRange', <String, Object?>{
          'BlockRangeId': 1,
          'Identifier': 5,
          'StartToken': 2,
          'EndToken': 8,
          'UserMarkId': 1,
        });
        insert(db, 'BlockRange', <String, Object?>{
          'BlockRangeId': 2,
          'Identifier': 6,
          'StartToken': 0,
          'EndToken': 3,
          'UserMarkId': 1,
        });
      });

      final (report, merged) = await merge(<File>[base, older]);

      expect(merged.count('UserMark'), 1);
      final mark = merged.row('SELECT * FROM UserMark;')!;
      expect(mark['ColorIndex'], 4);
      expect(mark['Version'], 3);
      expect(report.tables['UserMark']!.updated, 1);
      // Old ranges replaced, not accumulated.
      final ranges = merged.rows(
        'SELECT * FROM BlockRange ORDER BY Identifier;',
      );
      expect(ranges, hasLength(2));
      expect(ranges.first['StartToken'], 2);
    });

    test('lower UserMark Version is skipped', () async {
      final base = await fixture('base', lastModified: _baseDate).build((db) {
        insert(db, 'Location', locationRow(1));
        insert(db, 'UserMark', <String, Object?>{
          'UserMarkId': 1,
          'ColorIndex': 2,
          'LocationId': 1,
          'UserMarkGuid': 'mark',
          'Version': 5,
        });
      });
      final older = await fixture('older').build((db) {
        insert(db, 'Location', locationRow(1));
        insert(db, 'UserMark', <String, Object?>{
          'UserMarkId': 1,
          'ColorIndex': 9,
          'LocationId': 1,
          'UserMarkGuid': 'mark',
          'Version': 2,
        });
      });

      final (report, merged) = await merge(<File>[base, older]);

      final mark = merged.row('SELECT * FROM UserMark;')!;
      expect(mark['ColorIndex'], 2);
      expect(mark['Version'], 5);
      expect(report.tables['UserMark']!.skipped, 1);
    });

    test(
        'location matching a schema UNIQUE key dedups via fallback even '
        'when the full tuple differs', () async {
      final base = await fixture('base', lastModified: _baseDate).build((db) {
        insert(
          db,
          'Location',
          locationRow(1,
              book: 40, chapter: 5, documentId: 1102016000, track: 1),
        );
      });
      // Same (KeySymbol, IssueTagNumber, MepsLanguage, DocumentId, Track,
      // Type) as base, but different BookNumber/ChapterNumber, so the
      // engine's tuple key misses and the UNIQUE fallback must catch it.
      // (DocumentId/Track are non-null here: SQLite UNIQUE treats NULLs as
      // distinct, so a NULL-bearing row would never trip the constraint.)
      final older = await fixture('older').build((db) {
        insert(
          db,
          'Location',
          locationRow(9,
              book: null, chapter: null, documentId: 1102016000, track: 1),
        );
        insert(db, 'Note', <String, Object?>{
          'NoteId': 1,
          'Guid': 'note-at-location',
          'LocationId': 9,
          'Title': 'Attached',
          'LastModified': _olderDate,
          'Created': _olderDate,
        });
      });

      final (report, merged) = await merge(<File>[base, older]);

      expect(merged.count('Location'), 1);
      expect(report.tables['Location']!.skipped, 1);
      final note =
          merged.row("SELECT * FROM Note WHERE Guid = 'note-at-location';")!;
      expect(note['LocationId'], 1, reason: 'note remapped to base location');
    });
  });

  group('tags and TagMap (BUGS.md #2)', () {
    test(
        'tag dedups by (Type, Name); same tag on note and location both '
        'merge with unique positions', () async {
      final base = await fixture('base', lastModified: _baseDate).build((db) {
        insert(db, 'Location', locationRow(1));
        insert(db, 'Note', <String, Object?>{
          'NoteId': 1,
          'Guid': 'note-1',
          'LocationId': 1,
          'Title': 'One',
          'LastModified': _baseDate,
          'Created': _baseDate,
        });
        insert(db, 'Tag', <String, Object?>{
          'TagId': 1,
          'Type': 0,
          'Name': 'Favorite',
        });
        insert(db, 'TagMap', <String, Object?>{
          'TagMapId': 1,
          'NoteId': 1,
          'TagId': 1,
          'Position': 0,
        });
      });
      final older = await fixture('older').build((db) {
        insert(db, 'Location', locationRow(1));
        insert(db, 'Location', locationRow(2, chapter: 7));
        insert(db, 'Note', <String, Object?>{
          'NoteId': 1,
          'Guid': 'note-1',
          'LocationId': 1,
          'Title': 'One',
          'LastModified': _olderDate,
          'Created': _olderDate,
        });
        insert(db, 'Tag', <String, Object?>{
          'TagId': 5,
          'Type': 0,
          'Name': 'Favorite',
        });
        // Same tag+note as base (duplicate), plus same tag on a location.
        insert(db, 'TagMap', <String, Object?>{
          'TagMapId': 5,
          'NoteId': 1,
          'TagId': 5,
          'Position': 0,
        });
        insert(db, 'TagMap', <String, Object?>{
          'TagMapId': 6,
          'LocationId': 2,
          'TagId': 5,
          'Position': 1,
        });
      });

      final (report, merged) = await merge(<File>[base, older]);

      expect(report.integrityOk, isTrue);
      expect(merged.count('Tag'), 1, reason: 'same (Type, Name) deduped');
      expect(merged.count('TagMap'), 2,
          reason: 'duplicate note assignment skipped, location one added');
      expect(report.tables['TagMap']!.added, 1);
      expect(report.tables['TagMap']!.skipped, 1);
      final positions = merged
          .rows('SELECT Position FROM TagMap ORDER BY Position;')
          .map((r) => r['Position'])
          .toList();
      expect(positions, <int>[0, 1],
          reason: 'UNIQUE (TagId, Position) respected');
    });

    test(
      'original TagMap positions are preserved when free (BUGS.md #2)',
      () async {
        final base = await fixture('base', lastModified: _baseDate).build((db) {
          insert(db, 'Tag', <String, Object?>{
            'TagId': 1,
            'Type': 0,
            'Name': 'Favorite',
          });
        });
        final older = await fixture('older').build((db) {
          insert(db, 'Note', <String, Object?>{
            'NoteId': 1,
            'Guid': 'positioned',
            'Title': 'Positioned',
            'LastModified': _olderDate,
            'Created': _olderDate,
          });
          insert(db, 'Tag', <String, Object?>{
            'TagId': 1,
            'Type': 0,
            'Name': 'Favorite',
          });
          insert(db, 'TagMap', <String, Object?>{
            'TagMapId': 1,
            'NoteId': 1,
            'TagId': 1,
            'Position': 7,
          });
        });

        final (_, merged) = await merge(<File>[base, older]);
        final tagMap = merged.row('SELECT * FROM TagMap;')!;
        expect(tagMap['Position'], 7);
      },
    );
  });

  group('bookmarks and input fields', () {
    test('bookmark slot collision moves older bookmark to a free slot',
        () async {
      final base = await fixture('base', lastModified: _baseDate).build((db) {
        insert(db, 'Location', locationRow(1, chapter: 5));
        insert(db, 'Location', locationRow(2, chapter: 6));
        insert(db, 'Bookmark', <String, Object?>{
          'BookmarkId': 1,
          'LocationId': 1,
          'PublicationLocationId': 1,
          'Slot': 0,
          'Title': 'Base slot 0',
        });
      });
      final older = await fixture('older').build((db) {
        insert(db, 'Location', locationRow(1, chapter: 5));
        insert(db, 'Location', locationRow(2, chapter: 6));
        // Same publication, same slot, different target chapter.
        insert(db, 'Bookmark', <String, Object?>{
          'BookmarkId': 1,
          'LocationId': 2,
          'PublicationLocationId': 1,
          'Slot': 0,
          'Title': 'Older slot 0',
        });
        // Identical to base bookmark: must dedup, not duplicate.
        insert(db, 'Bookmark', <String, Object?>{
          'BookmarkId': 2,
          'LocationId': 1,
          'PublicationLocationId': 1,
          'Slot': 1,
          'Title': 'Base slot 0 again',
        });
      });

      final (report, merged) = await merge(<File>[base, older]);

      expect(report.integrityOk, isTrue);
      // Identical-target bookmark at slot 1: occupant check is per slot,
      // so it is added as a second bookmark to the same location. Pin
      // current behaviour; dedup only fires on the same slot.
      expect(merged.count('Bookmark'), 3);
      final moved = merged.row(
        "SELECT * FROM Bookmark WHERE Title = 'Older slot 0';",
      )!;
      expect(moved['Slot'], isNot(0),
          reason: 'colliding older bookmark moved to a free slot');
      expect(report.tables['Bookmark']!.added, 2);
    });

    test('when all 10 slots are full the newer bookmark wins', () async {
      final base = await fixture('base', lastModified: _baseDate).build((db) {
        insert(db, 'Location', locationRow(1, chapter: 5));
        for (var slot = 0; slot < 10; slot++) {
          insert(db, 'Location', locationRow(10 + slot, chapter: 10 + slot));
          insert(db, 'Bookmark', <String, Object?>{
            'BookmarkId': slot + 1,
            'LocationId': 10 + slot,
            'PublicationLocationId': 1,
            'Slot': slot,
            'Title': 'Base $slot',
          });
        }
      });
      final older = await fixture('older').build((db) {
        insert(db, 'Location', locationRow(1, chapter: 5));
        insert(db, 'Location', locationRow(99, chapter: 99));
        insert(db, 'Bookmark', <String, Object?>{
          'BookmarkId': 1,
          'LocationId': 99,
          'PublicationLocationId': 1,
          'Slot': 0,
          'Title': 'Older overflow',
        });
      });

      final (report, merged) = await merge(<File>[base, older]);

      expect(merged.count('Bookmark'), 10);
      expect(
        merged.row("SELECT * FROM Bookmark WHERE Title = 'Older overflow';"),
        isNull,
      );
      expect(report.tables['Bookmark']!.skipped, 1);
    });

    test('input field: newer backup value wins, unique fields merge', () async {
      final base = await fixture('base', lastModified: _baseDate).build((db) {
        insert(db, 'Location', locationRow(1));
        insert(db, 'InputField', <String, Object?>{
          'LocationId': 1,
          'TextTag': 'q1',
          'Value': 'newer answer',
        });
      });
      final older = await fixture('older').build((db) {
        insert(db, 'Location', locationRow(1));
        insert(db, 'InputField', <String, Object?>{
          'LocationId': 1,
          'TextTag': 'q1',
          'Value': 'older answer',
        });
        insert(db, 'InputField', <String, Object?>{
          'LocationId': 1,
          'TextTag': 'q2',
          'Value': 'only in older',
        });
      });

      final (_, merged) = await merge(<File>[base, older]);

      expect(merged.count('InputField'), 2);
      expect(
        merged.row(
            "SELECT Value FROM InputField WHERE TextTag = 'q1';")!['Value'],
        'newer answer',
      );
      expect(
        merged.row(
            "SELECT Value FROM InputField WHERE TextTag = 'q2';")!['Value'],
        'only in older',
      );
    });
  });

  group('independent media', () {
    test(
        'same hash dedups; same filename with different hash is renamed '
        'and both files packaged', () async {
      final baseFixture = fixture('base', lastModified: _baseDate);
      baseFixture.addMediaFile('photo.jpg', <int>[1, 2, 3]);
      final base = await baseFixture.build((db) {
        insert(db, 'IndependentMedia', <String, Object?>{
          'IndependentMediaId': 1,
          'OriginalFilename': 'photo.jpg',
          'FilePath': 'photo.jpg',
          'MimeType': 'image/jpeg',
          'Hash': 'hash-a',
        });
      });

      final olderFixture = fixture('older');
      olderFixture.addMediaFile('photo.jpg', <int>[9, 9, 9]);
      olderFixture.addMediaFile('copy.jpg', <int>[1, 2, 3]);
      final older = await olderFixture.build((db) {
        // Same filename, different content: must be renamed, not clobber.
        insert(db, 'IndependentMedia', <String, Object?>{
          'IndependentMediaId': 1,
          'OriginalFilename': 'photo.jpg',
          'FilePath': 'photo.jpg',
          'MimeType': 'image/jpeg',
          'Hash': 'hash-b',
        });
        // Same content hash as base under another name: dedup by hash.
        insert(db, 'IndependentMedia', <String, Object?>{
          'IndependentMediaId': 2,
          'OriginalFilename': 'copy.jpg',
          'FilePath': 'copy.jpg',
          'MimeType': 'image/jpeg',
          'Hash': 'hash-a',
        });
      });

      final (report, merged) = await merge(<File>[base, older]);

      expect(report.integrityOk, isTrue);
      expect(merged.count('IndependentMedia'), 2);
      expect(report.tables['IndependentMedia']!.added, 1);
      expect(report.tables['IndependentMedia']!.skipped, 1);
      final renamed = merged.row(
        "SELECT * FROM IndependentMedia WHERE Hash = 'hash-b';",
      )!;
      expect(renamed['FilePath'], isNot('photo.jpg'));
      expect(renamed['FilePath'], endsWith('_photo.jpg'));
      expect(merged.fileNames, contains('photo.jpg'));
      expect(merged.fileNames, contains(renamed['FilePath']));
      // Both contents survive.
      final baseBytes =
          await File(p.join(merged.dir.path, 'photo.jpg')).readAsBytes();
      final renamedBytes = await File(
        p.join(merged.dir.path, renamed['FilePath'] as String),
      ).readAsBytes();
      expect(baseBytes, <int>[1, 2, 3]);
      expect(renamedBytes, <int>[9, 9, 9]);
    });

    test('missing media file warns but the database entry still merges',
        () async {
      final base =
          await fixture('base', lastModified: _baseDate).build((db) {});
      final older = await fixture('older').build((db) {
        insert(db, 'IndependentMedia', <String, Object?>{
          'IndependentMediaId': 1,
          'OriginalFilename': 'gone.jpg',
          'FilePath': 'gone.jpg',
          'MimeType': 'image/jpeg',
          'Hash': 'hash-gone',
        });
      });

      final (report, merged) = await merge(<File>[base, older]);

      expect(merged.count('IndependentMedia'), 1);
      expect(
        report.warnings.join('\n'),
        contains('gone.jpg'),
      );
      expect(merged.fileNames, isNot(contains('gone.jpg')));
    });

    test(
      'media FilePath cannot escape the workspace (audit H2)',
      () async {
        final base =
            await fixture('base', lastModified: _baseDate).build((db) {});
        final older = await fixture('older').build((db) {
          insert(db, 'IndependentMedia', <String, Object?>{
            'IndependentMediaId': 1,
            'OriginalFilename': 'escape.txt',
            'FilePath': '../escape.txt',
            'MimeType': 'text/plain',
            'Hash': 'hash-escape',
          });
        });

        final (_, merged) = await merge(<File>[base, older]);
        final row = merged.row('SELECT * FROM IndependentMedia;')!;
        expect(row['FilePath'], isNot(contains('..')));
      },
    );
  });

  group('playlists', () {
    void seedPlaylist(Database db, {required String label}) {
      insert(db, 'Location', locationRow(1));
      insert(db, 'IndependentMedia', <String, Object?>{
        'IndependentMediaId': 1,
        'OriginalFilename': 'song.mp3',
        'FilePath': 'song.mp3',
        'MimeType': 'audio/mpeg',
        'Hash': 'hash-song',
      });
      insert(db, 'PlaylistItemAccuracy', <String, Object?>{
        'PlaylistItemAccuracyId': 1,
        'Description': 'exact',
      });
      insert(db, 'PlaylistItem', <String, Object?>{
        'PlaylistItemId': 1,
        'Label': label,
        'StartTrimOffsetTicks': 0,
        'EndTrimOffsetTicks': 100,
        'Accuracy': 1,
        'EndAction': 0,
        'ThumbnailFilePath': null,
      });
      insert(db, 'PlaylistItemIndependentMediaMap', <String, Object?>{
        'PlaylistItemId': 1,
        'IndependentMediaId': 1,
        'DurationTicks': 100,
      });
      insert(db, 'PlaylistItemLocationMap', <String, Object?>{
        'PlaylistItemId': 1,
        'LocationId': 1,
        'MajorMultimediaType': 0,
        'BaseDurationTicks': 100,
      });
      insert(db, 'PlaylistItemMarker', <String, Object?>{
        'PlaylistItemMarkerId': 1,
        'PlaylistItemId': 1,
        'Label': 'intro',
        'StartTimeTicks': 0,
        'DurationTicks': 10,
        'EndTransitionDurationTicks': 0,
      });
    }

    test(
        'playlist item merges with media/location/marker maps; identical '
        'item dedups by content signature', () async {
      final baseFixture = fixture('base', lastModified: _baseDate);
      baseFixture.addMediaFile('song.mp3', <int>[5, 5, 5]);
      final base = await baseFixture.build((db) {
        seedPlaylist(db, label: 'Shared item');
      });

      final olderFixture = fixture('older');
      olderFixture.addMediaFile('song.mp3', <int>[5, 5, 5]);
      final older = await olderFixture.build((db) {
        seedPlaylist(db, label: 'Shared item');
        // A second, distinct item only in the older backup.
        insert(db, 'PlaylistItem', <String, Object?>{
          'PlaylistItemId': 2,
          'Label': 'Older only',
          'StartTrimOffsetTicks': 0,
          'EndTrimOffsetTicks': 50,
          'Accuracy': 1,
          'EndAction': 0,
        });
        insert(db, 'PlaylistItemIndependentMediaMap', <String, Object?>{
          'PlaylistItemId': 2,
          'IndependentMediaId': 1,
          'DurationTicks': 50,
        });
      });

      final (report, merged) = await merge(<File>[base, older]);

      expect(report.integrityOk, isTrue);
      expect(merged.count('PlaylistItem'), 2,
          reason: 'identical item deduped, distinct item added');
      expect(report.tables['PlaylistItem']!.added, 1);
      expect(report.tables['PlaylistItem']!.skipped, 1);
      expect(merged.count('PlaylistItemIndependentMediaMap'), 2);
      expect(merged.count('PlaylistItemLocationMap'), 1);
      expect(merged.count('PlaylistItemMarker'), 1);
      expect(merged.count('IndependentMedia'), 1,
          reason: 'media deduped by hash across playlist merge');
    });

    test('legacy playlist schema is skipped with a warning, notes merge',
        () async {
      final base =
          await fixture('base', lastModified: _baseDate).build((db) {});
      final older = await fixture(
        'older',
        playlistTables: false,
        legacyPlaylistOnly: true,
      ).build((db) {
        insert(db, 'PlaylistItem', <String, Object?>{
          'PlaylistItemId': 1,
          'Label': 'Legacy item',
        });
        insert(db, 'Note', <String, Object?>{
          'NoteId': 1,
          'Guid': 'legacy-note',
          'Title': 'Still merges',
          'LastModified': _olderDate,
          'Created': _olderDate,
        });
      });

      final (report, merged) = await merge(<File>[base, older]);

      expect(merged.count('Note'), 1);
      expect(merged.count('PlaylistItem'), 0);
      expect(report.warnings.join('\n'), contains('older'));
      expect(report.warnings.join('\n'), contains('Playlists'));
    });
  });

  group('schema variants and orphan repair', () {
    test('old schema without Note.Created merges and backfills Created',
        () async {
      // Both sides pre-Created: destination schema is normalized and the
      // insert falls back to LastModified for Created.
      final base = await fixture(
        'base',
        lastModified: _baseDate,
        noteHasCreated: false,
      ).build((db) {
        insert(db, 'Note', <String, Object?>{
          'NoteId': 1,
          'Guid': 'base-old',
          'Title': 'Base old',
          'LastModified': _baseDate,
        });
      });
      final older = await fixture('older', noteHasCreated: false).build((db) {
        insert(db, 'Note', <String, Object?>{
          'NoteId': 1,
          'Guid': 'older-old',
          'Title': 'Older old',
          'LastModified': _olderDate,
        });
      });

      final (report, merged) = await merge(<File>[base, older]);

      expect(report.integrityOk, isTrue);
      expect(merged.count('Note'), 2);
      final note = merged.row("SELECT * FROM Note WHERE Guid = 'older-old';")!;
      expect(note['Created'], _olderDate);
    });

    test(
        'orphaned rows inherited from base are repaired, notes detached '
        'not deleted', () async {
      final base = await fixture('base', lastModified: _baseDate).build((db) {
        insert(db, 'Location', locationRow(1));
        // Orphan highlight: location 999 does not exist. Fixture inserts
        // run with foreign_keys off by default, like real damaged backups.
        insert(db, 'UserMark', <String, Object?>{
          'UserMarkId': 1,
          'ColorIndex': 1,
          'LocationId': 999,
          'UserMarkGuid': 'orphan-mark',
          'Version': 1,
        });
        insert(db, 'BlockRange', <String, Object?>{
          'BlockRangeId': 1,
          'Identifier': 5,
          'UserMarkId': 1,
        });
        insert(db, 'Note', <String, Object?>{
          'NoteId': 1,
          'Guid': 'note-on-orphan',
          'UserMarkId': 1,
          'LocationId': 999,
          'Title': 'Keep my text',
          'Content': 'precious',
          'LastModified': _baseDate,
          'Created': _baseDate,
        });
        insert(db, 'Tag', <String, Object?>{
          'TagId': 1,
          'Type': 0,
          'Name': 'Favorite',
        });
        insert(db, 'TagMap', <String, Object?>{
          'TagMapId': 1,
          'NoteId': 888,
          'TagId': 1,
          'Position': 0,
        });
        insert(db, 'Bookmark', <String, Object?>{
          'BookmarkId': 1,
          'LocationId': 999,
          'PublicationLocationId': 1,
          'Slot': 0,
          'Title': 'Orphan bookmark',
        });
      });
      final older = await fixture('older').build((db) {});

      final (report, merged) = await merge(<File>[base, older]);

      expect(report.integrityOk, isTrue);
      expect(merged.foreignKeysClean, isTrue);
      expect(merged.count('UserMark'), 0);
      expect(merged.count('BlockRange'), 0);
      expect(merged.count('TagMap'), 0);
      expect(merged.count('Bookmark'), 0);
      // The note itself survives with broken references detached.
      expect(merged.count('Note'), 1);
      final note =
          merged.row("SELECT * FROM Note WHERE Guid = 'note-on-orphan';")!;
      expect(note['Content'], 'precious');
      expect(note['UserMarkId'], isNull);
      expect(note['LocationId'], isNull);
      expect(report.warnings.join('\n'), contains('orphaned'));
    });

    test(
        'integrity failure is reported in the report, output still '
        'produced (audit H5 characterization)', () async {
      // An unknown table with a dangling FK: orphan repair does not know
      // this table, so foreign_key_check must fail and integrityOk must
      // be false. The engine still returns a report and an output file;
      // gating the save on this is Phase 1 (audit H5), not Phase 0.
      final base = await fixture('base', lastModified: _baseDate).build((db) {
        db.execute('''
          CREATE TABLE FutureParent (Id INTEGER PRIMARY KEY);
          CREATE TABLE FutureChild (
            Id INTEGER PRIMARY KEY,
            ParentId INTEGER REFERENCES FutureParent (Id)
          );
          INSERT INTO FutureChild (Id, ParentId) VALUES (1, 999);
        ''');
      });
      final older = await fixture('older').build((db) {});

      final (report, merged) = await merge(<File>[base, older]);

      expect(report.integrityOk, isFalse);
      expect(report.warnings.join('\n'), contains('Foreign key'));
      expect(merged.fileNames, contains('userData.db'));
    });
  });

  group('Phase 1 fixes (formerly pinned bugs)', () {
    test(
      'locations differing only by Specialty/Edition stay distinct '
      '(BUGS.md #1)',
      () async {
        // Book/chapter null (publication-style location) so the
        // schema UNIQUE constraints legally allow both rows; the
        // dedup key alone must keep them distinct.
        final base = await fixture('base', lastModified: _baseDate).build((db) {
          insert(
              db,
              'Location',
              locationRow(1,
                  book: null, chapter: null, specialty: 1, edition: 1));
        });
        final older = await fixture('older').build((db) {
          insert(
              db,
              'Location',
              locationRow(1,
                  book: null, chapter: null, specialty: 2, edition: 2));
        });

        final (_, merged) = await merge(<File>[base, older]);
        expect(merged.count('Location'), 2);
      },
    );

    test(
      'new location keeps its Specialty/Edition values (BUGS.md #1)',
      () async {
        final base =
            await fixture('base', lastModified: _baseDate).build((db) {});
        final older = await fixture('older').build((db) {
          insert(
            db,
            'Location',
            locationRow(1, chapter: 9, specialty: 3, edition: 4),
          );
        });

        final (_, merged) = await merge(<File>[base, older]);
        final location = merged.row('SELECT * FROM Location;')!;
        expect(location['Specialty'], 3);
        expect(location['Edition'], 4);
      },
    );

    test(
      'newer note update keeps existing mark/location when incoming '
      'references cannot be mapped (audit H4)',
      () async {
        final base = await fixture('base', lastModified: _baseDate).build((db) {
          insert(db, 'Location', locationRow(1));
          insert(db, 'UserMark', <String, Object?>{
            'UserMarkId': 1,
            'ColorIndex': 1,
            'LocationId': 1,
            'UserMarkGuid': 'mark',
            'Version': 1,
          });
          insert(db, 'Note', <String, Object?>{
            'NoteId': 1,
            'Guid': 'attached',
            'UserMarkId': 1,
            'LocationId': 1,
            'Title': 'Old title',
            'LastModified': '2026-01-01T10:00:00Z',
            'Created': _olderDate,
          });
        });
        final older = await fixture('older').build((db) {
          // Newer edit, but its UserMarkId points at a mark that is not in
          // this backup, so mapping fails.
          insert(db, 'Note', <String, Object?>{
            'NoteId': 1,
            'Guid': 'attached',
            'UserMarkId': 999,
            'LocationId': null,
            'Title': 'New title',
            'LastModified': '2026-01-01T22:00:00Z',
            'Created': _olderDate,
          });
        });

        final (_, merged) = await merge(<File>[base, older]);
        final note = merged.row("SELECT * FROM Note WHERE Guid = 'attached';")!;
        expect(note['Title'], 'New title');
        expect(note['UserMarkId'], isNotNull,
            reason: 'existing highlight link must not be nulled');
        expect(note['LocationId'], isNotNull);
      },
    );
  });

  group('Phase 1 security fixes', () {
    test(
        'crafted triggers/views in base are stripped, JW Library '
        'LastModified triggers kept (audit H3)', () async {
      final base = await fixture('base', lastModified: _baseDate).build((db) {
        insert(db, 'Note', <String, Object?>{
          'NoteId': 1,
          'Guid': 'base-note',
          'Title': 'Base',
          'LastModified': _baseDate,
          'Created': _baseDate,
        });
        // Real JW Library shape (schema 13/14/16): bookkeeping triggers
        // ON the content tables stamping LastModified, plus RAISE guards
        // on LastModified itself. Both must survive; anything else goes.
        db.execute("""
          CREATE TRIGGER evil AFTER INSERT ON Note
          BEGIN DELETE FROM Note; END;
          CREATE TRIGGER evil_stamp AFTER UPDATE ON Note
          BEGIN UPDATE LastModified SET LastModified = '2000-01-01'; END;
          CREATE VIEW evil_view AS SELECT * FROM Note;
          CREATE TRIGGER TR_Update_LastModified_Insert_Note
          INSERT ON Note
          BEGIN UPDATE LastModified
            SET LastModified = strftime('%Y-%m-%dT%H:%M:%SZ', 'now'); END;
          CREATE TRIGGER TR_Update_LastModified_Delete_Tag
          DELETE ON Tag
          BEGIN UPDATE LastModified
            SET LastModified = strftime('%Y-%m-%dT%H:%M:%SZ', 'now'); END;
          CREATE TRIGGER TR_Raise_Error_Before_Insert_LastModified
          BEFORE INSERT ON LastModified
          BEGIN SELECT RAISE (FAIL, 'INSERT INTO LastModified not allowed');
          END;
        """);
      });
      final older = await fixture('older').build((db) {
        insert(db, 'Note', <String, Object?>{
          'NoteId': 1,
          'Guid': 'older-note',
          'Title': 'Older',
          'LastModified': _olderDate,
          'Created': _olderDate,
        });
      });

      final (report, merged) = await merge(<File>[base, older]);

      expect(report.integrityOk, isTrue);
      expect(merged.count('Note'), 2,
          reason: 'evil trigger must not fire during merge');
      final objects = merged
          .rows('SELECT type, name FROM sqlite_master '
              "WHERE type IN ('trigger', 'view') ORDER BY name;")
          .map((r) => '${r['type']}:${r['name']}')
          .toList();
      expect(objects, <String>[
        'trigger:TR_Raise_Error_Before_Insert_LastModified',
        'trigger:TR_Update_LastModified_Delete_Tag',
        'trigger:TR_Update_LastModified_Insert_Note',
      ]);
      expect(report.warnings.join('\n'), contains('unrecognized'));
    });

    test('a RAISE guard carrying extra statements is stripped', () async {
      final base = await fixture('base', lastModified: _baseDate).build((db) {
        insert(db, 'Note', <String, Object?>{
          'NoteId': 1,
          'Guid': 'base-note',
          'Title': 'Base',
          'LastModified': _baseDate,
          'Created': _baseDate,
        });
        db.execute("""
          CREATE TRIGGER evil_guard BEFORE UPDATE ON LastModified
          BEGIN SELECT RAISE(ABORT, 'x') WHERE 0; DELETE FROM Note; END;
          CREATE TRIGGER evil_tail BEFORE DELETE ON LastModified
          BEGIN SELECT RAISE(FAIL, 'x'); DELETE FROM Note; END;
          CREATE TRIGGER guard_insert BEFORE INSERT ON LastModified
          BEGIN SELECT RAISE(FAIL, 'Don''t insert; not allowed'); END;
          CREATE TRIGGER guard_delete BEFORE DELETE ON LastModified
          BEGIN SELECT RAISE ( IGNORE ); END;
        """);
      });
      final older = await fixture('older').build((db) {});

      final (_, merged) = await merge(<File>[base, older]);

      expect(merged.count('Note'), 1,
          reason: 'the trigger must not fire during the merge');
      expect(
        merged
            .rows("SELECT name FROM sqlite_master WHERE type = 'trigger' "
                'ORDER BY name;')
            .map((r) => r['name']),
        <String>['guard_delete', 'guard_insert'],
      );
    });

    test('base media FilePath traversal is rewritten flat (audit H2)',
        () async {
      final base = await fixture('base', lastModified: _baseDate).build((db) {
        insert(db, 'IndependentMedia', <String, Object?>{
          'IndependentMediaId': 1,
          'OriginalFilename': 'x.jpg',
          'FilePath': '../../x.jpg',
          'MimeType': 'image/jpeg',
          'Hash': 'hash-x',
        });
      });
      final older = await fixture('older').build((db) {});

      final (_, merged) = await merge(<File>[base, older]);
      final row = merged.row('SELECT * FROM IndependentMedia;')!;
      expect(row['FilePath'], 'x.jpg');
    });

    test(
        'media file missing from base archive is recovered from another '
        'source by hash', () async {
      // Base references photo.jpg but its archive does not contain it
      // (seen in a real merged backup); the older backup has the file.
      final base = await fixture('base', lastModified: _baseDate).build((db) {
        insert(db, 'IndependentMedia', <String, Object?>{
          'IndependentMediaId': 1,
          'OriginalFilename': 'photo.jpg',
          'FilePath': 'photo.jpg',
          'MimeType': 'image/jpeg',
          'Hash': 'hash-photo',
        });
      });
      final olderFixture = fixture('older');
      olderFixture.addMediaFile('photo.jpg', <int>[1, 2, 3]);
      final older = await olderFixture.build((db) {
        insert(db, 'IndependentMedia', <String, Object?>{
          'IndependentMediaId': 1,
          'OriginalFilename': 'photo.jpg',
          'FilePath': 'photo.jpg',
          'MimeType': 'image/jpeg',
          'Hash': 'hash-photo',
        });
      });

      final (report, merged) = await merge(<File>[base, older]);

      expect(report.integrityOk, isTrue);
      expect(merged.count('IndependentMedia'), 1);
      expect(merged.fileNames, contains('photo.jpg'),
          reason: 'referenced file must be present in the output archive');
      expect(report.warnings.join('\n'), contains('Recovered 1 media'));
    });
  });

  group('favorites', () {
    /// A publication, video or other place a favorite can point at.
    Map<String, Object?> place(int id,
            {int? zero, String symbol = 'nwtsty', int type = 1, int? track}) =>
        locationRow(id,
            book: zero,
            chapter: zero,
            documentId: zero,
            keySymbol: symbol,
            type: type,
            track: track);

    void favorites(Database db, List<Map<String, Object?>> places) {
      insert(db, 'Tag',
          <String, Object?>{'TagId': 1, 'Type': 0, 'Name': 'Favorite'});
      for (final (i, row) in places.indexed) {
        insert(db, 'Location', row);
        insert(db, 'TagMap', <String, Object?>{
          'TagMapId': i + 1,
          'LocationId': row['LocationId'],
          'TagId': 1,
          'Position': i,
        });
      }
    }

    for (final layout in LocationLayout.values) {
      Future<File> backup(String name, String date,
              void Function(Database db) populate) =>
          BackupFixture(tempDir, name,
                  lastModified: date,
                  schemaVersion: layout == LocationLayout.v16 ? 16 : 14,
                  locationLayout: layout)
              .build((db) => populate(db));

      // Schema 14 has no Specialty/Edition columns.
      Map<String, Object?> fit(Map<String, Object?> row) =>
          layout == LocationLayout.v14
              ? (<String, Object?>{...row}
                ..remove('Specialty')
                ..remove('Edition'))
              : row;

      test('NULL and 0 are one publication (${layout.name})', () async {
        final base = await backup('base', _baseDate, (db) {
          favorites(db, [
            fit(place(1)),
            fit(place(2, symbol: 'pk', type: 2, track: 1)),
          ]);
        });
        final older = await backup('older', _olderDate, (db) {
          favorites(db, [
            fit(place(1, symbol: 'nwt', zero: 0)),
            fit(place(2, symbol: 'pk', type: 2, track: 1, zero: 0)),
            fit(place(3, zero: 0)),
          ]);
        });

        final (report, merged) = await merge(<File>[base, older]);

        expect(report.integrityOk, isTrue);
        expect(merged.count('Location'), 3);
        expect(merged.count('TagMap'), 3,
            reason: 'two shared favorites once each, plus the new one');
        expect(
            merged
                .count('Location WHERE DocumentId IS NOT NULL'),
            0,
            reason: 'JW Library cannot remove a favorite on document 0');
        expect(report.warnings, isEmpty);
      });

      test('a repeat already in the newest backup is removed (${layout.name})',
          () async {
        final base = await backup('base', _baseDate, (db) {
          favorites(db, [
            fit(place(1, zero: 0)),
            fit(place(2)),
            fit(place(3, symbol: 'w')),
          ]);
          insert(db, 'Note', <String, Object?>{
            'NoteId': 1,
            'Guid': 'moves-along',
            'LocationId': 1,
            'LastModified': _baseDate,
            'Created': _baseDate,
          });
        });
        final older = await backup('older', _olderDate, (db) {
          favorites(db, [fit(place(1, zero: 0))]);
        });

        final (report, merged) = await merge(<File>[base, older]);

        expect(report.integrityOk, isTrue);
        expect(
            merged
                .rows('SELECT LocationId FROM TagMap ORDER BY LocationId;')
                .map((r) => r['LocationId']),
            <int>[2, 3],
            reason: 'the location without a document is the one JW Library '
                'looks up');
        expect(merged.count('Location'), 2);
        expect(merged.row('SELECT LocationId FROM Note;')!['LocationId'], 2);
        expect(report.warnings.single, contains('Repaired 1 favorite(s)'));
      });
    }

    test('a favorite on the document 0 copy moves to the real one', () async {
      // As found in a real backup: the favorite is only on the 0 copy, the
      // other one has the lower id, and one video has no second copy.
      final base = await fixture('base', lastModified: _baseDate).build((db) {
        insert(db, 'Location', place(1, symbol: 'pk', type: 3, track: 4));
        favorites(db, [
          place(2, symbol: 'pk', type: 3, track: 4)..['DocumentId'] = 0,
          place(3, symbol: 'pk', type: 3, track: 6)..['DocumentId'] = 0,
        ]);
      });
      final older = await fixture('older').build((db) {});

      final (report, merged) = await merge(<File>[base, older]);

      expect(report.integrityOk, isTrue);
      expect(
          merged
              .rows('SELECT LocationId, DocumentId FROM TagMap '
                  'JOIN Location USING (LocationId) ORDER BY LocationId;')
              .map((r) => (r['LocationId'], r['DocumentId'])),
          <(int, Object?)>[(1, null), (3, null)]);
      expect(merged.count('Location'), 2);
      expect(report.warnings.single, contains('Repaired 2 favorite(s)'));
    });

    test('bookmarks in the same slot both survive removing a repeat', () async {
      final base = await fixture('base', lastModified: _baseDate).build((db) {
        favorites(db, [place(1, zero: 0), place(2)]);
        for (final id in <int>[1, 2]) {
          insert(db, 'Bookmark', <String, Object?>{
            'BookmarkId': id,
            'LocationId': id,
            'PublicationLocationId': id,
            'Slot': 0,
          });
        }
      });
      final older = await fixture('older').build((db) {});

      final (report, merged) = await merge(<File>[base, older]);

      expect(report.integrityOk, isTrue);
      expect(merged.count('TagMap'), 1);
      expect(merged.count('Bookmark'), 2);
    });
  });
}
