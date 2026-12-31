/// Explore: reading and naming notes, the search, the files it saves, and
/// the screen.
library;

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jw_fusion/domain/explore/backup_reader.dart';
import 'package:jw_fusion/domain/explore/note_entry.dart';
import 'package:jw_fusion/domain/explore/note_exporter.dart';
import 'package:jw_fusion/domain/explore/note_search.dart';
import 'package:jw_fusion/infrastructure/platform/backup_io.dart';
import 'package:jw_fusion/presentation/screens/explore_screen.dart';
import 'package:jw_fusion/presentation/state/explore_controller.dart';

import 'support/backup_fixture.dart';

class _Io extends BackupIo {
  _Io(this.temp, this.picked);

  final Directory temp;
  final String picked;
  Future<bool> Function() save = () async => true;
  String? savedName;

  @override
  Future<String?> pickBackupFile(String title) async => picked;

  @override
  Future<Directory> workDirectory() => temp.createTemp('work_');

  @override
  Future<bool> saveNotes(Uint8List bytes, String name, String title) {
    savedName = name;
    return save();
  }
}

void main() {
  group('reading a backup', () {
    late Directory dir;
    setUp(() async => dir = await Directory.systemTemp.createTemp('jwf_ex_'));
    tearDown(() => dir.delete(recursive: true));

    test('names every place, and brings tags and dates', () async {
      final places = <Map<String, Object?>>[
        {'Title': '1 John 4', 'BookNumber': 62, 'ChapterNumber': 4},
        {'BookNumber': 40, 'ChapterNumber': 5, 'KeySymbol': 'nwtsty'},
        {'KeySymbol': 'mwb', 'IssueTagNumber': 20230500},
        {'KeySymbol': 'lff', 'IssueTagNumber': 0},
        {'KeySymbol': null},
      ];
      final backup = await BackupFixture(dir, 'notes',
              lastModified: '2026-01-01T00:00:00Z').build((db) {
        for (final (i, place) in places.indexed) {
          insert(db, 'Location', {
            ...locationRow(i + 1),
            'Title': null,
            'BookNumber': null,
            'ChapterNumber': null,
            ...place,
          });
          insert(db, 'Note', <String, Object?>{
            'NoteId': i + 1,
            'Guid': 'n$i',
            'Title': ' Note $i ',
            'Content': 'Text',
            'LocationId': i + 1,
            'LastModified': '2026-02-0${i + 1}T00:00:00Z',
          });
        }
        insert(db, 'Note', <String, Object?>{'NoteId': 9, 'Guid': 'n9'});
        for (final (id, name) in [(1, 'Zeal'), (2, 'Faith')]) {
          insert(db, 'Tag',
              <String, Object?>{'TagId': id, 'Type': 1, 'Name': name});
          insert(db, 'TagMap',
              <String, Object?>{'NoteId': 1, 'TagId': id, 'Position': 0});
        }
      });
      final notes = await const BackupReader()
          .readNotes(backupFile: backup, workDir: dir);
      expect(notes.map((note) => note.reference), [
        '1 John 4',
        'Bible 40:5',
        'mwb \u2014 May 2023',
        'lff',
        null,
        null,
      ]);
      expect(notes.first.title, 'Note 0');
      expect(notes.first.tags, ['Faith', 'Zeal']);
      expect(notes.first.date, DateTime.utc(2026, 2));
      expect(dir.listSync(), hasLength(1), reason: 'only the backup is left');
    });

    test('refuses what is not a backup, and leaves nothing', () async {
      final file = File('${dir.path}/x.jwlibrary')..writeAsStringSync('x');
      await expectLater(
          const BackupReader().readNotes(backupFile: file, workDir: dir),
          throwsFormatException);
      expect(dir.listSync(), hasLength(1));
    });
  });

  test('groups go by name, numbers by value, and no place last', () {
    final names = [null, 'Psalm 10', 'mwb', 'Psalm 9', 'Bible 1:2']
      ..sort(compareReferences);
    expect(names, ['Bible 1:2', 'mwb', 'Psalm 9', 'Psalm 10', null]);
  });

  group('search', () {
    const note = NoteEntry(
        title: 'La última carta',
        content: 'Losses (and joy) in Colossians',
        reference: 'Salmo 83',
        tags: ['Fe']);
    bool finds(String query) => NoteSearch(query).matches(note);

    test('finds the start of words, in every part of a note', () {
      for (final query in [
        '', 'loss', 'JOY', 'última', 'ÚLTIMA', 'colo', 'salmo 83', 'fe', //
        'joy última', '(and',
      ]) {
        expect(finds(query), isTrue, reason: query);
      }
      for (final query in ['ossians', 'ltima', 'joy missing', '.*', '[']) {
        expect(finds(query), isFalse, reason: query);
      }
    });

    test('marks every match, joined where they overlap', () {
      final matches = NoteSearch('loss lo').matchesIn('Loss, a loss');
      expect(matches.map((m) => (m.start, m.end)), [(0, 4), (8, 12)]);
    });
  });

  group('saved files', () {
    final notes = [
      NoteEntry(
          title: 'Later', content: 'b', date: DateTime(2026, 2, 3, 12)),
      NoteEntry(
          content: 'He said "hi",\nthen left',
          reference: 'lff',
          tags: const ['Faith', 'Zeal'],
          date: DateTime(2026, 1, 2, 12)),
    ];

    test('CSV', () {
      expect(
          const NoteExporter().toCsv(notes),
          '\uFEFFTitle,Reference,Date,Tags,Content\r\n'
          '(Untitled note),lff,2026-01-02,Faith; Zeal,'
          '"He said ""hi"",\nthen left"\r\n'
          'Later,,2026-02-03,,b');
    });

    test('JSON', () {
      expect(json.decode(const NoteExporter().toJson(notes)), [
        {
          'title': null,
          'reference': 'lff',
          'date': '2026-01-02',
          'tags': ['Faith', 'Zeal'],
          'content': 'He said "hi",\nthen left',
        },
        {
          'title': 'Later',
          'reference': null,
          'date': '2026-02-03',
          'tags': <String>[],
          'content': 'b',
        },
      ]);
    });

    test('Markdown', () {
      final text = const NoteExporter().toMarkdown(notes);
      expect(text,
          contains('## (Untitled note)\n*lff \u2014 2026-01-02*\n\nTags: '));
      expect(text.indexOf('Untitled'), lessThan(text.indexOf('Later')));
    });
  });

  group('the screen', () {
    final long = List.filled(80, 'words').join(' ');

    Future<_Io> open(WidgetTester tester, List<NoteEntry> notes) async {
      tester.view
        ..physicalSize = const Size(800, 1400)
        ..devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final io = _Io(Directory.systemTemp, 'x.jwlibrary');
      final controller = ExploreController(io: io)
        ..allNotes = notes
        ..sourceFileName = 'x.jwlibrary'
        ..phase = ExplorePhase.loaded;
      await tester
          .pumpWidget(MaterialApp(home: ExploreScreen(controller: controller)));
      return io;
    }

    testWidgets('long notes open and close, and a search shows them whole',
        (tester) async {
      await open(tester, [
        NoteEntry(content: '$long needle', reference: 'lff'),
        const NoteEntry(content: 'short', reference: 'lff'),
      ]);
      expect(find.text('Show more'), findsOneWidget);
      final text = find.textContaining('words needle');
      final small = tester.getSize(text).height;
      await tester.tap(find.text('Show more'));
      await tester.pump();
      final whole = tester.getSize(text).height;
      expect(whole, greaterThan(small));
      await tester.tap(find.text('Show less'));
      await tester.pump();
      expect(tester.getSize(text).height, small);

      await tester.enterText(find.byType(SearchBar), 'needle');
      await tester.pump();
      expect(find.text('1 of 2 notes match'), findsOneWidget);
      expect(find.text('short'), findsNothing);
      expect(tester.getSize(find.textContaining('words needle')).height, whole);
    });

    testWidgets('groups close and open', (tester) async {
      await open(tester, const [
        NoteEntry(content: 'one', reference: 'lff'),
        NoteEntry(content: 'two'),
      ]);
      expect(find.text('Notes without a place'), findsOneWidget);
      await tester.tap(find.text('lff'));
      await tester.pump();
      expect(find.text('one'), findsNothing);
      await tester.tap(find.text('Collapse all'));
      await tester.pump();
      expect(find.text('two'), findsNothing);
      await tester.tap(find.text('Expand all'));
      await tester.pump();
      expect(find.text('one'), findsOneWidget);
      expect(find.text('two'), findsOneWidget);
    });

    testWidgets('says whether the notes were saved', (tester) async {
      final io = await open(tester, const [NoteEntry(content: 'one')]);
      await tester.tap(find.text('Spreadsheet (CSV)'));
      await tester.pump();
      expect(io.savedName, 'x_notes.csv');
      expect(find.text('Your notes were saved.'), findsOneWidget);

      io.save = () async => throw const FileSystemException('disk full');
      await tester.tap(find.text('Text (Markdown)'));
      await tester.pumpAndSettle();
      expect(find.textContaining("The notes weren't saved"), findsOneWidget);
    });
  });
}
