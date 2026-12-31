/// Tests for the category counts shown on the merge success screen.
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:jw_fusion/domain/merge/jw_merge_engine.dart';
import 'package:jw_fusion/domain/merge/merge_report.dart';
import 'package:path/path.dart' as p;
import 'package:sqlite3/sqlite3.dart';

import 'support/backup_fixture.dart';

void main() {
  late Directory tempDir;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('jwfusion_report_');
  });

  tearDown(() => tempDir.delete(recursive: true));

  /// Adds one highlight that covers [ranges] stretches of text.
  void highlight(Database db, int id, String guid,
      {int version = 1, int ranges = 1}) {
    insert(db, 'UserMark', <String, Object?>{
      'UserMarkId': id,
      'LocationId': 1,
      'UserMarkGuid': guid,
      'Version': version,
    });
    for (var i = 0; i < ranges; i++) {
      insert(db, 'BlockRange', <String, Object?>{
        'BlockType': 2,
        'Identifier': i + 1,
        'StartToken': 0,
        'EndToken': 5,
        'UserMarkId': id,
      });
    }
  }

  test('counts each highlight once, however many text ranges it has',
      () async {
    final newer = await BackupFixture(tempDir, 'newer',
            lastModified: '2026-01-02T00:00:00Z')
        .build((db) {
      insert(db, 'Location', locationRow(1));
      highlight(db, 1, 'shared');
    });
    final older = await BackupFixture(tempDir, 'older',
            lastModified: '2026-01-01T00:00:00Z')
        .build((db) {
      insert(db, 'Location', locationRow(1));
      highlight(db, 1, 'shared', version: 2, ranges: 2);
      highlight(db, 2, 'one-range');
      highlight(db, 3, 'three-ranges', ranges: 3);
    });

    final report = await JwMergeEngine().merge(
      inputPaths: <String>[newer.path, older.path],
      outputPath: p.join(tempDir.path, 'merged.jwlibrary'),
      workDir: tempDir,
    );

    expect(report.counts('BlockRange').added, 6);
    expect(report.totalHighlights, 3);
    // Highlights is the only category: the ranges have none of their own.
    final category = report.categorySummaries().single;
    expect(category.category, MergeCategory.highlights);
    expect(category.added, 2);
    expect(category.updated, 1);
  });

  test('separates tags, tag assignments and playlists', () async {
    void taggedNote(Database db, int id, String guid) {
      insert(db, 'Note', <String, Object?>{'NoteId': id, 'Guid': guid});
      insert(db, 'TagMap', <String, Object?>{
        'NoteId': id,
        'TagId': 1,
        'Position': id,
      });
    }

    final newer = await BackupFixture(tempDir, 'newer',
            lastModified: '2026-01-02T00:00:00Z')
        .build((db) {
      insert(db, 'Tag', <String, Object?>{
        'TagId': 1, 'Type': 1, 'Name': 'Shared',
      });
      taggedNote(db, 1, 'shared-note');
    });
    final older = await BackupFixture(tempDir, 'older',
            lastModified: '2026-01-01T00:00:00Z')
        .build((db) {
      for (final (id, type, name) in <(int, int, String)>[
        (1, 1, 'Shared'),
        (2, 1, 'New tag'),
        (3, 2, 'New playlist'),
      ]) {
        insert(db, 'Tag', <String, Object?>{
          'TagId': id, 'Type': type, 'Name': name,
        });
      }
      taggedNote(db, 1, 'shared-note');
      taggedNote(db, 2, 'note-2');
      taggedNote(db, 3, 'note-3');
      taggedNote(db, 4, 'note-4');
      insert(db, 'PlaylistItemAccuracy', <String, Object?>{
        'PlaylistItemAccuracyId': 1, 'Description': 'Accurate',
      });
      for (var i = 1; i <= 2; i++) {
        insert(db, 'PlaylistItem', <String, Object?>{
          'PlaylistItemId': i, 'Label': 'Item $i', 'Accuracy': 1,
        });
        insert(db, 'TagMap', <String, Object?>{
          'PlaylistItemId': i, 'TagId': 3, 'Position': i,
        });
      }
    });

    final report = await JwMergeEngine().merge(
      inputPaths: <String>[newer.path, older.path],
      outputPath: p.join(tempDir.path, 'merged.jwlibrary'),
      workDir: tempDir,
    );

    expect(
      <MergeCategory, int>{
        for (final c in report.categorySummaries()) c.category: c.added,
      },
      <MergeCategory, int>{
        MergeCategory.notes: 3,
        MergeCategory.tags: 1,
        MergeCategory.taggedItems: 3,
        MergeCategory.playlists: 1,
        MergeCategory.playlistItems: 2,
      },
    );
  });
}
