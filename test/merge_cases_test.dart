/// Runs the merge cases that the website's engine has to pass too.
library;

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:jw_fusion/domain/merge/jw_merge_engine.dart';

import 'support/backup_fixture.dart';

void main() {
  final file = File('test/merge_cases.json').readAsStringSync();
  final cases = (json.decode(file) as Map<String, dynamic>)['cases'] as List;

  for (final item in cases.cast<Map<String, dynamic>>()) {
    test('both engines: ${item['name']}', () async {
      final dir = await Directory.systemTemp.createTemp('jwfusion_cases_');
      addTearDown(() => dir.delete(recursive: true));
      final backups = (item['backups'] as List).cast<Map<String, dynamic>>();
      final files = <String>[];
      for (final (i, tables) in backups.indexed) {
        final backup = BackupFixture(dir, 'backup$i',
            lastModified: '2026-06-${28 - i}T00:00:00Z');
        files.add((await backup.build((db) {
          db.execute('PRAGMA foreign_keys = OFF;');
          tables.forEach((table, rows) {
            for (final row in (rows as List).cast<Map<String, dynamic>>()) {
              insert(db, table, {
                if (table == 'Location') ...{
                  'MepsLanguage': 0,
                  'IssueTagNumber': 0,
                },
                ...row,
              });
            }
          });
        }))
            .path);
      }

      final output = File('${dir.path}/merged.jwlibrary');
      final report = await JwMergeEngine().merge(
          inputPaths: files, outputPath: output.path, workDir: dir);
      expect(report.integrityOk, isTrue, reason: '${report.warnings}');

      final merged = await MergedOutput.open(output, dir);
      addTearDown(merged.close);
      (item['expect'] as Map<String, dynamic>).forEach((table, wanted) {
        final rows = merged.rows('SELECT * FROM $table ORDER BY 1, 2;');
        expect([
          for (final (i, want) in (wanted as List).indexed)
            {
              for (final column in (want as Map).keys)
                column: i < rows.length ? '${rows[i][column]}' : null,
            },
        ], [
          for (final want in wanted)
            {for (final e in (want as Map).entries) e.key: '${e.value}'},
        ], reason: '$table: $rows');
        expect(rows, hasLength(wanted.length), reason: '$table: $rows');
      });
      expect({
        for (final e in report.noticeCounts.entries) e.key.name: e.value,
      }, item['notices'] ?? <String, dynamic>{});
    });
  }
}
