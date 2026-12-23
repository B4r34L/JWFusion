/// Phase 1 unit tests: CSV formula neutralization (audit L1) and the
/// integrity-failure save gate (audit H5).
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:jw_fusion/domain/explore/note_entry.dart';
import 'package:jw_fusion/domain/explore/note_exporter.dart';
import 'package:jw_fusion/domain/merge/merge_report.dart';
import 'package:jw_fusion/presentation/state/explore_controller.dart';
import 'package:jw_fusion/presentation/state/merge_controller.dart';

NoteEntry note(String title, [String content = '']) => NoteEntry(
      guid: 'g-$title',
      title: title,
      content: content,
      locationTitle: null,
      tags: const <String>[],
      created: null,
      lastModified: null,
    );

void main() {
  group('CSV formula injection (audit L1)', () {
    test('formula-leading fields are neutralized', () {
      final csv = const NoteExporter().toCsv(<NoteEntry>[
        note('=cmd|calc'),
        note('+2+2'),
        note('-2+2'),
        note('@SUM(A1:A9)'),
        note('  =indirect'),
        note('Normal title', '=content formula'),
      ]);
      final lines = csv.trim().split('\n');
      expect(lines[1], startsWith("'=cmd|calc"));
      expect(lines[2], startsWith("'+2+2"));
      expect(lines[3], startsWith("'-2+2"));
      expect(lines[4], startsWith("'@SUM"));
      expect(lines[5], startsWith("'  =indirect"));
      expect(lines[6], contains("'=content formula"));
      expect(lines[6], startsWith('Normal title'));
    });
  });

  group('integrity gate (audit H5)', () {
    test('failed integrity cannot be saved', () async {
      final controller = MergeController();
      addTearDown(controller.dispose);
      controller.report = MergeReport()..integrityOk = false;
      expect(controller.canSaveResult, isFalse);
      // saveResult must be a no-op rather than opening the save flow.
      await controller.saveResult();
      expect(controller.savedPath, isNull);
      expect(controller.phase, MergePhase.idle);
    });
  });

  group('Explore error detail (audit L2)', () {
    test('friendly headline plus sanitized, specific detail', () {
      final described = describeExploreError(
        const FormatException(
            'No userData.db found inside /home/pedro/Downloads/x.jwlibrary'),
        'x.jwlibrary',
      );
      expect(described.headline, contains('does not look like'));
      expect(described.detail, contains('No userData.db found inside'));
      expect(described.detail, contains('x.jwlibrary'));
      expect(described.detail, isNot(contains('/home/pedro')));
    });

    test('unknown errors keep their type for debugging', () {
      final described =
          describeExploreError(StateError('boom'), 'x.jwlibrary');
      expect(described.detail, contains('StateError'));
      expect(described.detail, contains('boom'));
    });
  });
}
