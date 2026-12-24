/// Phase 2 tests: schema resilience (audit M2/M3).
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:jw_fusion/domain/merge/jw_merge_engine.dart';
import 'package:jw_fusion/domain/merge/merge_report.dart';
import 'package:jw_fusion/domain/merge/newer_schema_exception.dart';
import 'package:jw_fusion/presentation/state/merge_controller.dart';
import 'package:path/path.dart' as p;
import 'package:sqlite3/sqlite3.dart';

import 'support/backup_fixture.dart';

const _baseDate = '2026-01-02T00:00:00Z';
const _olderDate = '2026-01-01T00:00:00Z';

void main() {
  late Directory tempDir;
  late JwMergeEngine engine;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('jwfusion_p2_');
    engine = JwMergeEngine();
  });
  tearDown(() async {
    if (tempDir.existsSync()) await tempDir.delete(recursive: true);
  });

  BackupFixture fixture(
    String name, {
    String lastModified = _olderDate,
    int schemaVersion = 14,
    bool omitSchemaVersion = false,
    String? manifestHashOverride,
    String databaseName = 'userData.db',
  }) =>
      BackupFixture(
        tempDir,
        name,
        lastModified: lastModified,
        schemaVersion: schemaVersion,
        omitSchemaVersion: omitSchemaVersion,
        manifestHashOverride: manifestHashOverride,
        databaseName: databaseName,
      );

  void seedNote(Database db, String guid) {
    insert(db, 'Location', locationRow(1));
    insert(db, 'Note', <String, Object?>{
      'NoteId': 1,
      'Guid': guid,
      'LocationId': 1,
      'Title': 't-$guid',
      'Content': 'c',
      'LastModified': _olderDate,
      'Created': _olderDate,
    });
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

  group('schema version gate (M2)', () {
    test('newer-than-supported schema blocks with a clear message',
        () async {
      final base = await fixture('base', lastModified: _baseDate)
          .build((db) => seedNote(db, 'base-note'));
      final newer = await fixture('newer', schemaVersion: 17)
          .build((db) => seedNote(db, 'new-note'));
      expect(
        () => engine.merge(
          inputPaths: <String>[base.path, newer.path],
          outputPath: p.join(tempDir.path, 'out.jwlibrary'),
          workDir: tempDir,
        ),
        throwsA(isA<NewerSchemaException>()
            .having((e) => e.message, 'message', contains('schema version 17'))
            .having(friendlyMergeError, 'shown to the user',
                allOf(contains('"newer.jwlibrary"'),
                    contains('update that supports it is coming')))),
      );
    });

    test('schema 16 (newest verified) merges', () async {
      final base = await fixture('base',
              lastModified: _baseDate, schemaVersion: 16)
          .build((db) => seedNote(db, 'base-note'));
      final older = await fixture('older', schemaVersion: 13)
          .build((db) => seedNote(db, 'old-note'));
      final (report, merged) = await merge(<File>[base, older]);
      expect(merged.count('Note'), 2);
      expect(merged.manifest.schemaVersion, 16);
      expect(report.warnings.where((w) => w.contains('schema')), isEmpty);
    });

    test('absent schemaVersion warns instead of defaulting to 14',
        () async {
      final base = await fixture('base',
              lastModified: _baseDate, omitSchemaVersion: true)
          .build((db) => seedNote(db, 'base-note'));
      final older = await fixture('older', schemaVersion: 13)
          .build((db) => seedNote(db, 'old-note'));
      final (report, merged) = await merge(<File>[base, older]);
      expect(
        report.warnings.any((w) => w.contains('does not state')),
        isTrue,
      );
      // Output falls back to newest stated version, not invented 14.
      expect(merged.manifest.schemaVersion, 13);
    });
  });

  group('manifest hash + databaseName (M2)', () {
    test('hash mismatch warns but still merges', () async {
      final base = await fixture('base', lastModified: _baseDate)
          .build((db) => seedNote(db, 'base-note'));
      final bad = await fixture('bad',
              manifestHashOverride: '0' * 64)
          .build((db) => seedNote(db, 'bad-note'));
      final (report, merged) = await merge(<File>[base, bad]);
      expect(merged.count('Note'), 2);
      expect(
        report.warnings.any((w) => w.contains('does not match the hash')),
        isTrue,
      );
    });

    test('nonstandard databaseName is read and normalized', () async {
      final base = await fixture('base',
              lastModified: _baseDate, databaseName: 'custom.db')
          .build((db) => seedNote(db, 'base-note'));
      final older = await fixture('older')
          .build((db) => seedNote(db, 'old-note'));
      final (report, merged) = await merge(<File>[base, older]);
      expect(merged.count('Note'), 2);
      expect(merged.fileNames, contains('userData.db'));
      expect(merged.fileNames, isNot(contains('custom.db')));
      expect(
        report.warnings.any((w) => w.contains('custom.db')),
        isTrue,
      );
    });
  });

  group('unknown columns/tables (M2)', () {
    test('column present on both sides is carried forward', () async {
      final base = await fixture('base', lastModified: _baseDate).build((db) {
        db.execute('ALTER TABLE Note ADD COLUMN FutureField TEXT;');
        seedNote(db, 'base-note');
      });
      final older = await fixture('older').build((db) {
        db.execute('ALTER TABLE Note ADD COLUMN FutureField TEXT;');
        insert(db, 'Location', locationRow(1));
        insert(db, 'Note', <String, Object?>{
          'NoteId': 1,
          'Guid': 'old-note',
          'LocationId': 1,
          'Title': 't',
          'Content': 'c',
          'LastModified': _olderDate,
          'Created': _olderDate,
          'FutureField': 'carried-value',
        });
      });
      final (report, merged) = await merge(<File>[base, older]);
      final row = merged.row(
          "SELECT FutureField FROM Note WHERE Guid = 'old-note';");
      expect(row?['FutureField'], 'carried-value');
      expect(
        report.warnings.any((w) => w.contains('Note.FutureField')),
        isTrue,
      );
      expect(merged.integrityClean, isTrue);
      expect(merged.foreignKeysClean, isTrue);
    });

    test('source-only column with data is reported, not silent', () async {
      final base = await fixture('base', lastModified: _baseDate)
          .build((db) => seedNote(db, 'base-note'));
      final older = await fixture('older').build((db) {
        db.execute('ALTER TABLE Note ADD COLUMN FutureField TEXT;');
        insert(db, 'Location', locationRow(1));
        insert(db, 'Note', <String, Object?>{
          'NoteId': 1,
          'Guid': 'old-note',
          'LocationId': 1,
          'Title': 't',
          'Content': 'c',
          'LastModified': _olderDate,
          'Created': _olderDate,
          'FutureField': 'lost-value',
        });
      });
      final (report, merged) = await merge(<File>[base, older]);
      expect(merged.count('Note'), 2);
      expect(
        report.warnings
            .any((w) => w.contains('Note.FutureField') && w.contains('not merged')),
        isTrue,
      );
    });

    test('unknown table with rows in non-base is reported', () async {
      final base = await fixture('base', lastModified: _baseDate)
          .build((db) => seedNote(db, 'base-note'));
      final older = await fixture('older').build((db) {
        seedNote(db, 'old-note');
        db.execute('CREATE TABLE FutureThing (Id INTEGER PRIMARY KEY, '
            'Label TEXT);');
        insert(db, 'FutureThing',
            <String, Object?>{'Id': 1, 'Label': 'x'});
      });
      final (report, merged) = await merge(<File>[base, older]);
      expect(merged.count('Note'), 2);
      expect(
        report.warnings
            .any((w) => w.contains('FutureThing') && w.contains('not merged')),
        isTrue,
      );
    });

    test('updated note carries unknown column too', () async {
      final base = await fixture('base', lastModified: _baseDate).build((db) {
        db.execute('ALTER TABLE Note ADD COLUMN FutureField TEXT;');
        seedNote(db, 'same-note');
      });
      // Older file but newer note timestamp wins the update path.
      final older = await fixture('older').build((db) {
        db.execute('ALTER TABLE Note ADD COLUMN FutureField TEXT;');
        insert(db, 'Location', locationRow(1));
        insert(db, 'Note', <String, Object?>{
          'NoteId': 1,
          'Guid': 'same-note',
          'LocationId': 1,
          'Title': 'newer title',
          'Content': 'c2',
          'LastModified': '2026-01-03T00:00:00Z',
          'Created': _olderDate,
          'FutureField': 'updated-value',
        });
      });
      final (_, merged) = await merge(<File>[base, older]);
      final row = merged.row(
          "SELECT Title, FutureField FROM Note WHERE Guid = 'same-note';");
      expect(row?['Title'], 'newer title');
      expect(row?['FutureField'], 'updated-value');
    });
  });
}
