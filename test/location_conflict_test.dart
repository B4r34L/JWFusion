/// Locations that collide with one already in the newest backup must map to
/// that same Bible chapter or document, never to another one.
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:jw_fusion/domain/merge/jw_merge_engine.dart';
import 'package:jw_fusion/domain/merge/merge_report.dart';
import 'package:path/path.dart' as p;
import 'package:sqlite3/sqlite3.dart';

import 'support/backup_fixture.dart';

const _newest = '2026-01-02T00:00:00Z';
const _older = '2026-01-01T00:00:00Z';

void main() {
  late Directory tempDir;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('jwfusion_location_');
  });

  tearDown(() async {
    if (tempDir.existsSync()) await tempDir.delete(recursive: true);
  });

  Future<(MergeReport, MergedOutput)> merge({
    required LocationLayout base,
    required LocationLayout source,
    required void Function(Database db) fillBase,
    required void Function(Database db) fillSource,
  }) async {
    int version(LocationLayout l) => l == LocationLayout.v16 ? 16 : 14;
    final newest = await BackupFixture(tempDir, 'newest',
            lastModified: _newest,
            schemaVersion: version(base),
            locationLayout: base)
        .build(fillBase);
    final older = await BackupFixture(tempDir, 'older',
            lastModified: _older,
            schemaVersion: version(source),
            locationLayout: source)
        .build(fillSource);
    final output = File(p.join(tempDir.path, 'merged.jwlibrary'));
    final report = await JwMergeEngine().merge(
      inputPaths: <String>[newest.path, older.path],
      outputPath: output.path,
      workDir: tempDir,
    );
    final merged = await MergedOutput.open(output, tempDir);
    addTearDown(merged.close);
    return (report, merged);
  }

  void addLocation(Database db, int id, Map<String, Object?> values) {
    final row = locationRow(id)..addAll(values);
    final columns = db
        .select('PRAGMA table_info(Location);')
        .map((c) => c['name'] as String)
        .toSet();
    row.removeWhere((column, _) => !columns.contains(column));
    insert(db, 'Location', row);
  }

  void addNote(Database db, int id, String guid, int locationId,
      {String modified = _older}) {
    insert(db, 'Note', <String, Object?>{
      'NoteId': id,
      'Guid': guid,
      'LocationId': locationId,
      'Title': guid,
      'Content': guid,
      'LastModified': modified,
      'Created': _older,
      'BlockType': 2,
      'BlockIdentifier': 1,
    });
  }

  Object? noteValue(MergedOutput merged, String guid, String column) =>
      merged.row(
          'SELECT l.$column AS v FROM Note n LEFT JOIN Location l '
          'ON l.LocationId = n.LocationId WHERE n.Guid = ?;',
          <Object?>[guid])!['v'];

  /// Matthew 1 to 5, so a wrong chapter is always there to be picked.
  void matthew(Database db, Map<String, Object?> values) {
    for (var chapter = 1; chapter <= 5; chapter++) {
      addLocation(db, chapter, {'ChapterNumber': chapter, ...values});
    }
  }

  void notePerChapter(Database db) {
    for (var chapter = 1; chapter <= 5; chapter++) {
      addNote(db, chapter, 'note-$chapter', chapter);
    }
  }

  void expectOwnChapters(MergedOutput merged) {
    expect(
      <Object?>[
        for (var chapter = 1; chapter <= 5; chapter++)
          noteValue(merged, 'note-$chapter', 'ChapterNumber'),
      ],
      <int>[1, 2, 3, 4, 5],
    );
    expect(merged.integrityClean, isTrue);
    expect(merged.foreignKeysClean, isTrue);
  }

  group('Bible chapters', () {
    test('schema 14 on both sides keeps every note on its chapter', () async {
      final (_, merged) = await merge(
        base: LocationLayout.v14,
        source: LocationLayout.v14,
        fillBase: (db) => matthew(db, {}),
        fillSource: (db) {
          matthew(db, {});
          notePerChapter(db);
        },
      );
      expectOwnChapters(merged);
    });

    test('schema 16 source with an Edition into a schema 14 base', () async {
      final (_, merged) = await merge(
        base: LocationLayout.v14,
        source: LocationLayout.v16,
        fillBase: (db) => matthew(db, {}),
        fillSource: (db) {
          matthew(db, {'Edition': 'E1'});
          notePerChapter(db);
        },
      );
      expectOwnChapters(merged);
    });

    test('schema 16 on both sides, empty text against NULL', () async {
      final (report, merged) = await merge(
        base: LocationLayout.v16,
        source: LocationLayout.v16,
        fillBase: (db) => matthew(db, {}),
        fillSource: (db) {
          matthew(db, {'Specialty': '', 'Edition': ''});
          notePerChapter(db);
        },
      );
      expectOwnChapters(merged);
      expect(report.warnings.where((w) => w.contains('edition')), isEmpty);
    });

    test('schema 14 source into a schema 16 base that has an Edition',
        () async {
      final (report, merged) = await merge(
        base: LocationLayout.v16,
        source: LocationLayout.v14,
        fillBase: (db) => matthew(db, {'Edition': 'E1'}),
        fillSource: (db) {
          matthew(db, {});
          notePerChapter(db);
        },
      );
      expectOwnChapters(merged);
      expect(report.warnings.where((w) => w.contains('another edition')),
          hasLength(1));
    });

    test('different IssueTagNumber', () async {
      final (_, merged) = await merge(
        base: LocationLayout.v14,
        source: LocationLayout.v14,
        fillBase: (db) {
          matthew(db, {});
          // Something else in the base with the source's issue tag, so the
          // document columns have a candidate to match by mistake.
          addLocation(db, 9, {'ChapterNumber': 9, 'IssueTagNumber': 7});
        },
        fillSource: (db) {
          matthew(db, {'IssueTagNumber': 7});
          notePerChapter(db);
        },
      );
      expectOwnChapters(merged);
    });

    test('a newer edit does not move a note already in the base', () async {
      final (_, merged) = await merge(
        base: LocationLayout.v16,
        source: LocationLayout.v16,
        fillBase: (db) {
          matthew(db, {});
          addNote(db, 1, 'shared', 5);
        },
        fillSource: (db) {
          matthew(db, {'Edition': 'E1'});
          addNote(db, 1, 'shared', 5, modified: '2026-01-01T12:00:00Z');
        },
      );
      expect(noteValue(merged, 'shared', 'ChapterNumber'), 5);
    });

    test('highlights, bookmarks and text fields follow their chapter',
        () async {
      final (_, merged) = await merge(
        base: LocationLayout.v16,
        source: LocationLayout.v16,
        fillBase: (db) => matthew(db, {}),
        fillSource: (db) {
          matthew(db, {'Edition': 'E1'});
          insert(db, 'UserMark', <String, Object?>{
            'UserMarkId': 1,
            'LocationId': 4,
            'UserMarkGuid': 'mark',
          });
          addLocation(db, 6, {
            'BookNumber': null,
            'ChapterNumber': null,
            'Type': 1,
          });
          insert(db, 'Bookmark', <String, Object?>{
            'BookmarkId': 1,
            'LocationId': 4,
            'PublicationLocationId': 6,
            'Slot': 0,
          });
          insert(db, 'InputField', <String, Object?>{
            'LocationId': 4,
            'TextTag': 'field',
            'Value': 'x',
          });
        },
      );
      for (final table in <String>['UserMark', 'Bookmark', 'InputField']) {
        expect(
          merged.row('SELECT l.ChapterNumber AS c FROM $table t '
              'JOIN Location l ON l.LocationId = t.LocationId;')!['c'],
          4,
          reason: table,
        );
      }
    });
  });

  group('documents and media', () {
    Map<String, Object?> media(Object? edition) => <String, Object?>{
          'BookNumber': null,
          'ChapterNumber': null,
          'DocumentId': 100,
          'Track': 1,
          'Type': 2,
          'Edition': edition,
        };

    test('empty Edition matches the NULL one, not another edition', () async {
      final (_, merged) = await merge(
        base: LocationLayout.v16,
        source: LocationLayout.v16,
        fillBase: (db) {
          addLocation(db, 1, media('E1'));
          addLocation(db, 2, media(null));
        },
        fillSource: (db) {
          addLocation(db, 1, media(''));
          addNote(db, 1, 'note', 1);
        },
      );
      expect(noteValue(merged, 'note', 'LocationId'), 2);
    });

    test('an edition the schema 14 base cannot hold maps to its document',
        () async {
      final (_, merged) = await merge(
        base: LocationLayout.v14,
        source: LocationLayout.v16,
        fillBase: (db) {
          addLocation(db, 1, {...media(null), 'DocumentId': 99});
          addLocation(db, 2, media(null));
        },
        fillSource: (db) {
          addLocation(db, 1, media('E1'));
          addNote(db, 1, 'note', 1);
        },
      );
      expect(noteValue(merged, 'note', 'DocumentId'), 100);
    });

    test('a document clash naming another chapter is left unlinked and '
        'reported', () async {
      final (report, merged) = await merge(
        base: LocationLayout.v14,
        source: LocationLayout.v14,
        fillBase: (db) => addLocation(
            db, 1, {'ChapterNumber': 3, 'DocumentId': 100, 'Track': 1}),
        fillSource: (db) {
          addLocation(
              db, 1, {'ChapterNumber': 5, 'DocumentId': 100, 'Track': 1});
          addNote(db, 1, 'note', 1);
        },
      );
      expect(noteValue(merged, 'note', 'ChapterNumber'), isNull);
      expect(report.warnings.join(), contains('could not be merged'));
    });
  });
}
