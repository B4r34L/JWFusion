import 'dart:io';
import 'dart:math';

import 'package:path/path.dart' as p;
import 'package:sqlite3/sqlite3.dart';

import 'locations.dart';
import 'merge_report.dart';

/// Merges the records of one opened backup after another into [db], the
/// database that becomes the merged backup.
///
/// [db] starts as the newest backup and [mergeSource] is called newest first,
/// so where a table has no date per row, what [db] already has wins.
///
/// The website does the same job in `merger-core.js`. Both have to pass
/// `test/merge_cases.json`, which is the same file in both repositories.
class TableMerger {
  TableMerger(this.db, this.outDir, this.report) : _writer = _Writer(db) {
    _loadBase();
  }

  final Database db;

  /// Where the merged backup's photos and other files are collected.
  final Directory outDir;
  final MergeReport report;
  final _Writer _writer;
  final Random _random = Random.secure();
  late final Set<String> _tables = tableNames(db);

  late final LocationIndex _locations = LocationIndex(_rows(db, 'Location'));
  final Map<String, _Mark> _marks = {}; // by GUID
  final Map<String, int> _marksByWords = {};
  final Map<int, String?> _wordsOfMark = {};
  final Map<String, _Note> _notes = {}; // by GUID
  final Map<String, int> _tags = {};
  final Map<String, (int, String)> _media = {}; // by content hash
  final Set<String> _mediaNames = {};
  final Map<String, int> _accuracies = {};
  final Map<String, int> _playlistItems = {}; // by signature
  final Set<String> _tagTargets = {};
  final Map<int, Set<int>> _tagPositions = {};
  final Set<String> _bookmarks = {};
  final Map<int, Set<int>> _bookmarkSlots = {};
  final Map<String, String?> _answers = {};

  static const _playlistTables = <String>[
    'PlaylistItem',
    'PlaylistItemAccuracy',
    'PlaylistItemIndependentMediaMap',
    'PlaylistItemLocationMap',
    'PlaylistItemMarker',
  ];

  static const _markerTables = <String>[
    'PlaylistItemMarkerBibleVerseMap',
    'PlaylistItemMarkerParagraphMap',
  ];

  static const _knownTables = <String>{
    'LastModified',
    'Location',
    'UserMark',
    'BlockRange',
    'Note',
    'Tag',
    'IndependentMedia',
    'Bookmark',
    'InputField',
    'TagMap',
    ..._playlistTables,
    ..._markerTables,
  };

  /// `Tag.Type` of a playlist. JW Library stores playlists as tags.
  static const _playlistTagType = 2;

  /// JW Library shows slots 0 to 9 for each publication.
  static const _slotsPerPublication = 10;

  void dispose() => _writer.dispose();

  /// Merges the backup opened as [src], unpacked in [dir]. [name] is its file
  /// name, for messages.
  void mergeSource(Database src, Directory dir, String name) {
    _reportWhatCannotBeKept(src, name);
    final locations = _mergeLocations(src, name);
    final (media, mediaNames) = _mergeMedia(src, dir, name);
    final marks = _mergeMarks(src, name, locations);
    final notes = _mergeNotes(src, name, locations, marks);
    final tags = _mergeTags(src);
    final items = _mergePlaylists(src, name, locations, media, mediaNames);
    _mergeTagMaps(src, name, tags, notes, locations, items);
    _mergeBookmarks(src, name, locations);
    _mergeAnswers(src, locations);
  }

  void _loadBase() {
    final ranges = _groupBy(_rows(db, 'BlockRange'), 'UserMarkId');
    for (final m in _rows(db, 'UserMark')) {
      final id = m['UserMarkId'] as int;
      _marks[m['UserMarkGuid'] as String] = _Mark(id, m['Version'] as int? ?? 1);
      _setWords(
          id, _words(m['LocationId'] as int, m['StyleIndex'], ranges[id]));
    }
    for (final n in _rows(db, 'Note')) {
      _notes[n['Guid'] as String] = _Note(n['NoteId'] as int, _time(n),
          _noteText(n), n['UserMarkId'] as int?, n['LocationId'] as int?);
    }
    for (final t in _rows(db, 'Tag')) {
      _tags[_key(t, const ['Type', 'Name'])] = t['TagId'] as int;
    }
    for (final m in _rows(db, 'IndependentMedia')) {
      final path = m['FilePath'] as String;
      _media[m['Hash'] as String] = (m['IndependentMediaId'] as int, path);
      _mediaNames.add(path);
    }
    for (final a in _rows(db, 'PlaylistItemAccuracy')) {
      _accuracies[a['Description'] as String] =
          a['PlaylistItemAccuracyId'] as int;
    }
    if (_playlistTables.every(_tables.contains)) {
      _playlistSignatures(db)
          .forEach((id, signature) => _playlistItems[signature] = id);
    }
    for (final t in _rows(db, 'TagMap')) {
      _tagTargets.add(_key(t, _tagTarget));
      (_tagPositions[t['TagId'] as int] ??= {}).add(t['Position'] as int);
    }
    for (final b in _rows(db, 'Bookmark')) {
      _bookmarks.add(_key(b, _bookmarkKey));
      (_bookmarkSlots[b['PublicationLocationId'] as int] ??= {})
          .add(b['Slot'] as int);
    }
    for (final f in _rows(db, 'InputField')) {
      _answers[_key(f, _answerKey)] = f['Value'] as String?;
    }
  }

  /// Rows of [table] that the merged backup has a table for.
  Iterable<Row> _sourceRows(Database src, String table) =>
      _tables.contains(table) ? _rows(src, table) : const [];

  // ---- What the newest backup's layout has no place for ------------------

  void _reportWhatCannotBeKept(Database src, String name) {
    void leftOut(String what, int count, String why) {
      if (count == 0) return;
      report.warnings
          .add('"$name" has data in "$what" ($count record(s)) that $why; it '
              'was not merged.');
      report.notice(MergeNotice.dataLeftOut, what);
    }

    int count(String query) => src.select(query).first.columnAt(0) as int;

    for (final table in tableNames(src)) {
      if (table.startsWith('sqlite_')) continue;
      if (!_knownTables.contains(table)) {
        leftOut(table, count('SELECT COUNT(*) FROM ${quoted(table)};'),
            'this version of JW Fusion does not know');
      } else if (!_tables.contains(table)) {
        // Playlists have a warning of their own.
        if (table.startsWith('Playlist')) continue;
        leftOut(table, count('SELECT COUNT(*) FROM $table;'),
            "the newest backup's layout cannot hold");
      } else {
        for (final column
            in columnNames(src, table).difference(columnNames(db, table))) {
          leftOut(
              '$table.$column',
              count('SELECT COUNT(*) FROM $table '
                  'WHERE ${quoted(column)} IS NOT NULL;'),
              "the newest backup's layout cannot hold");
        }
      }
    }
  }

  // ---- Location ----------------------------------------------------------

  Map<int, int> _mergeLocations(Database src, String name) {
    final map = <int, int>{};
    final counts = report.counts('Location');
    var otherEditions = 0;
    var guessable = 0;
    for (final row in _sourceRows(src, 'Location')) {
      final oldId = row['LocationId'] as int;
      final (:match, :ambiguous) = _locations.find(row);
      if (match != null) {
        map[oldId] = match['LocationId'] as int;
        counts.skipped++;
        continue;
      }
      try {
        // JW Library looks favorites up with NULL, not 0.
        final document = {'DocumentId': zeroToNull(row['DocumentId'])};
        final id = _writer.insert('Location', row, document, 'LocationId')!;
        _locations.add({...row, ...document, 'LocationId': id});
        map[oldId] = id;
        counts.added++;
        if (ambiguous) guessable++;
      } on SqliteException {
        // The same place is there already under one of the table's two
        // unique keys, which leave out some of the columns.
        counts.skipped++;
        final conflict = _locations.findConflict(row);
        if (conflict == null) {
          report.warnings.add('A location in "$name" could not be merged; '
              'highlights and bookmarks there were skipped, and notes were '
              'kept without it.');
          continue;
        }
        map[oldId] = conflict['LocationId'] as int;
        if (!sameEdition(conflict, row)) otherEditions++;
      }
    }
    if (guessable > 0) {
      report.warnings.add('$guessable location(s) in "$name" did not say '
          'which chapter they belong to, and several chapters matched. They '
          'were kept as separate locations instead of guessing.');
    }
    if (otherEditions > 0) {
      report.warnings.add('$otherEditions location(s) in "$name" are already '
          'in the newest backup under another edition; their notes and '
          'highlights were attached to the same chapter or document there.');
    }
    return map;
  }

  // ---- IndependentMedia --------------------------------------------------

  /// Returns the new ids, and the names files got in the merged backup.
  (Map<int, int>, Map<String, String>) _mergeMedia(
      Database src, Directory dir, String name) {
    final ids = <int, int>{};
    final names = <String, String>{};
    final counts = report.counts('IndependentMedia');
    for (final row in _sourceRows(src, 'IndependentMedia')) {
      final oldId = row['IndependentMediaId'] as int;
      final oldPath = row['FilePath'] as String;
      final hash = row['Hash'] as String;
      // Never trust a path from the database: the unpacked backup is flat, so
      // the last part is the real file.
      final flat = flatFileName(oldPath);
      if (flat == null) {
        report.warnings.add('Media entry $oldId in "$name" had an unusable '
            'file path and was skipped.');
        counts.skipped++;
        continue;
      }
      if (_media[hash] case (final id, final path)) {
        ids[oldId] = id;
        names[oldPath] = path;
        counts.skipped++;
        continue;
      }
      // Same name, different content: rename to keep both.
      var path = flat;
      while (_mediaNames.contains(path)) {
        path = '${_random.nextInt(1 << 32).toRadixString(16)}_$flat';
      }
      final file = File(p.join(dir.path, flat));
      if (file.existsSync()) {
        file.copySync(p.join(outDir.path, path));
      } else {
        report.warnings.add('Media file "$oldPath" listed in "$name" was '
            'missing from the archive; its database entry was merged anyway.');
      }
      final id = _writer.insert('IndependentMedia', row, {'FilePath': path},
          'IndependentMediaId')!;
      _media[hash] = (id, path);
      _mediaNames.add(path);
      ids[oldId] = id;
      names[oldPath] = path;
      counts.added++;
    }
    return (ids, names);
  }

  // ---- UserMark and its BlockRanges --------------------------------------

  /// The words a highlight covers and how, or null when that is unknown.
  static String? _words(int location, Object? style, List<Row>? ranges) {
    if (ranges == null) return null;
    final parts = [
      for (final r in ranges)
        _key(r, const ['BlockType', 'Identifier', 'StartToken', 'EndToken']),
    ]..sort();
    return '$location|$style|${parts.join('|')}';
  }

  void _setWords(int markId, String? words) {
    final before = _wordsOfMark[markId];
    if (_marksByWords[before] == markId) _marksByWords.remove(before);
    _wordsOfMark[markId] = words;
    if (words != null) _marksByWords.putIfAbsent(words, () => markId);
  }

  /// Highlights are matched by GUID, and the later version wins.
  ///
  /// The same words highlighted on two devices have two GUIDs. Kept both, they
  /// lie on top of each other, so the one already there stays, with its color.
  /// Only exactly the same words count; anything else stays a highlight of
  /// its own.
  Map<int, int> _mergeMarks(
      Database src, String name, Map<int, int> locations) {
    final map = <int, int>{};
    final counts = report.counts('UserMark');
    final ranges = _groupBy(_sourceRows(src, 'BlockRange'), 'UserMarkId');
    for (final row in _sourceRows(src, 'UserMark')) {
      final oldId = row['UserMarkId'] as int;
      final guid = row['UserMarkGuid'] as String;
      final version = row['Version'] as int? ?? 1;
      final location = locations[row['LocationId']];
      final found = _marks[guid];
      if (found != null) map[oldId] = found.id;
      if (found != null && version <= found.version) {
        counts.skipped++;
        continue;
      }
      if (location == null) {
        report.warnings
            .add('Highlight $guid skipped: its location could not be merged.');
        report.notice(MergeNotice.highlightsSkipped, guid);
        counts.skipped++;
        continue;
      }
      final words = _words(location, row['StyleIndex'], ranges[oldId]);
      final same = found == null ? _marksByWords[words] : null;
      if (same != null) {
        map[oldId] = same;
        report.notice(MergeNotice.highlightsCombined, guid);
        counts.skipped++;
        continue;
      }
      final int id;
      if (found != null) {
        id = found.id;
        found.version = version;
        _writer.update('UserMark', 'UserMarkId', id, row,
            {'LocationId': location});
        _writer.run('DELETE FROM BlockRange WHERE UserMarkId = ?;', [id]);
        counts.updated++;
      } else {
        id = _writer.insert(
            'UserMark', row, {'LocationId': location}, 'UserMarkId')!;
        _marks[guid] = _Mark(id, version);
        map[oldId] = id;
        counts.added++;
      }
      _setWords(id, words);
      for (final range in ranges[oldId] ?? const <Row>[]) {
        _writer.insert(
            'BlockRange', range, {'UserMarkId': id}, 'BlockRangeId');
        report.counts('BlockRange').added++;
      }
    }
    return map;
  }

  // ---- Note --------------------------------------------------------------

  static DateTime? _time(Row row) =>
      DateTime.tryParse(row['LastModified'] as String? ?? '')?.toUtc();

  static String _noteText(Row row) =>
      '${row['Title'] ?? ''}\u0001${row['Content'] ?? ''}';

  /// Notes are matched by GUID, and the later edit wins.
  Map<int, int> _mergeNotes(Database src, String name, Map<int, int> locations,
      Map<int, int> marks) {
    final map = <int, int>{};
    final counts = report.counts('Note');
    for (final row in _sourceRows(src, 'Note')) {
      final oldId = row['NoteId'] as int;
      final guid = row['Guid'] as String;
      final location = locations[row['LocationId']];
      final mark = marks[row['UserMarkId']];
      final time = _time(row);
      final text = _noteText(row);
      final found = _notes[guid];

      if (found == null) {
        // The text is always kept, attached to something or not.
        if ((row['UserMarkId'] != null && mark == null) ||
            (row['LocationId'] != null && location == null)) {
          report.warnings.add('Note $guid from "$name" was merged without '
              'its highlight or location link, which could not be matched.');
          report.notice(MergeNotice.notesDetached, guid);
        }
        final id = _writer.insert(
            'Note',
            row,
            {
              'UserMarkId': mark,
              'LocationId': location,
              // Old backups (version 8) have no such column.
              if (!row.containsKey('Created')) 'Created': row['LastModified'],
            },
            'NoteId')!;
        _notes[guid] = _Note(id, time, text, mark, location);
        map[oldId] = id;
        counts.added++;
        continue;
      }

      map[oldId] = found.id;
      if (text != found.text) report.notice(MergeNotice.notesDiffer, guid);
      if (time == null || !(found.time?.isBefore(time) ?? true)) {
        counts.skipped++;
        continue;
      }
      // Never detach the note because the later edit has no usable link.
      if ((mark == null && found.markId != null) ||
          (location == null && found.locationId != null)) {
        report.warnings.add('Note $guid was updated from "$name", but its '
            'highlight or location link could not be matched there; the '
            'existing link was kept.');
      }
      found
        ..markId = mark ?? found.markId
        ..locationId = location ?? found.locationId
        ..time = time
        ..text = text;
      _writer.update('Note', 'NoteId', found.id, row,
          {'UserMarkId': found.markId, 'LocationId': found.locationId},
          keep: const {'Created'});
      counts.updated++;
    }
    return map;
  }

  // ---- Tag ---------------------------------------------------------------

  Map<int, int> _mergeTags(Database src) {
    final map = <int, int>{};
    final counts = report.counts('Tag');
    for (final row in _sourceRows(src, 'Tag')) {
      final key = _key(row, const ['Type', 'Name']);
      final found = _tags[key];
      if (found != null) {
        counts.skipped++;
      } else {
        _tags[key] = _writer.insert('Tag', row, const {}, 'TagId')!;
        counts.added++;
        if (row['Type'] == _playlistTagType) report.playlistsAdded++;
      }
      map[row['TagId'] as int] = _tags[key]!;
    }
    return map;
  }

  // ---- Playlists ---------------------------------------------------------

  Map<int, int> _mergePlaylists(Database src, String name,
      Map<int, int> locations, Map<int, int> media, Map<String, String> names) {
    final map = <int, int>{};
    final sourceTables = tableNames(src);
    if (!_playlistTables.every(sourceTables.contains) ||
        !_playlistTables.every(_tables.contains) ||
        !columnNames(src, 'PlaylistItem')
            .containsAll(const ['ThumbnailFilePath', 'Accuracy'])) {
      if (sourceTables.contains('PlaylistItem') ||
          sourceTables.contains('PlaylistMedia')) {
        report.warnings.add('Playlists in "$name" use an older database '
            'layout and were skipped; notes, highlights, tags and bookmarks '
            'were merged normally.');
        report.notice(MergeNotice.playlistsSkipped, name);
      }
      return map;
    }

    final accuracies = <int, int>{};
    for (final row in _rows(src, 'PlaylistItemAccuracy')) {
      accuracies[row['PlaylistItemAccuracyId'] as int] =
          _accuracies[row['Description'] as String] ??= _writer.insert(
              'PlaylistItemAccuracy', row, const {}, 'PlaylistItemAccuracyId')!;
    }

    final counts = report.counts('PlaylistItem');
    final signatures = _playlistSignatures(src);
    Map<Object?, List<Row>> byItem(String table) =>
        _groupBy(_rows(src, table), 'PlaylistItemId');
    final itemMedia = byItem('PlaylistItemIndependentMediaMap');
    final itemLocations = byItem('PlaylistItemLocationMap');
    final itemMarkers = byItem('PlaylistItemMarker');
    final markerRows = {
      for (final table in _markerTables)
        table: _groupBy(_sourceRows(src, table), 'PlaylistItemMarkerId'),
    };

    for (final row in _rows(src, 'PlaylistItem')) {
      final oldId = row['PlaylistItemId'] as int;
      final signature = signatures[oldId]!;
      final found = _playlistItems[signature];
      if (found != null) {
        map[oldId] = found;
        counts.skipped++;
        continue;
      }
      final thumbnail = row['ThumbnailFilePath'] as String?;
      final id = _writer.insert(
          'PlaylistItem',
          row,
          {
            'Accuracy': accuracies[row['Accuracy']] ?? row['Accuracy'],
            'ThumbnailFilePath': names[thumbnail] ?? flatFileName(thumbnail),
          },
          'PlaylistItemId')!;
      _playlistItems[signature] = id;
      map[oldId] = id;
      counts.added++;

      // Two rows of the source can become one here, so repeats are skipped.
      void link(String table, List<Row>? rows, String column,
          Map<int, int> ids) {
        final linked = <int>{};
        for (final r in rows ?? const <Row>[]) {
          final target = ids[r[column]];
          if (target == null || !linked.add(target)) continue;
          _writer.insert(table, r, {'PlaylistItemId': id, column: target});
        }
      }

      link('PlaylistItemIndependentMediaMap', itemMedia[oldId],
          'IndependentMediaId', media);
      link('PlaylistItemLocationMap', itemLocations[oldId], 'LocationId',
          locations);
      for (final marker in itemMarkers[oldId] ?? const <Row>[]) {
        final markerId = _writer.insert('PlaylistItemMarker', marker,
            {'PlaylistItemId': id}, 'PlaylistItemMarkerId')!;
        markerRows.forEach((table, rows) {
          for (final r
              in rows[marker['PlaylistItemMarkerId']] ?? const <Row>[]) {
            _writer.insert(table, r, {'PlaylistItemMarkerId': markerId});
          }
        });
      }
    }
    return map;
  }

  /// What makes a playlist item itself: its label and trims, and also its
  /// media, places and markers. So the same item in two backups is recognised
  /// even though its number differs.
  static Map<int, String> _playlistSignatures(Database db) {
    Map<Object?, List<String>> parts(String query, String Function(Row) of) =>
        _groupBy(db.select(query), 'PlaylistItemId').map(
            (id, rows) => MapEntry(id, rows.map(of).toList()..sort()));
    final media = parts(
        'SELECT m.PlaylistItemId, i.Hash FROM '
        'PlaylistItemIndependentMediaMap m JOIN IndependentMedia i '
        'USING (IndependentMediaId);',
        (r) => r['Hash'] as String);
    final places = parts(
        'SELECT m.PlaylistItemId, l.* FROM PlaylistItemLocationMap m '
        'JOIN Location l ON l.LocationId = m.LocationId;',
        locationKey);
    final markers = parts(
        'SELECT * FROM PlaylistItemMarker;',
        (r) => _key(r, const ['Label', 'StartTimeTicks', 'DurationTicks']));
    return {
      for (final row in _rows(db, 'PlaylistItem'))
        row['PlaylistItemId'] as int: [
          _key(row, const [
            'Label',
            'StartTrimOffsetTicks',
            'EndTrimOffsetTicks',
            'EndAction',
          ]),
          for (final part in [media, places, markers])
            (part[row['PlaylistItemId']] ?? const <String>[]).join(','),
        ].join('\u0002'),
    };
  }

  // ---- TagMap ------------------------------------------------------------

  static const _tagTarget = <String>[
    'TagId',
    'NoteId',
    'LocationId',
    'PlaylistItemId',
  ];

  void _mergeTagMaps(
      Database src,
      String name,
      Map<int, int> tags,
      Map<int, int> notes,
      Map<int, int> locations,
      Map<int, int> items) {
    if (!tableNames(src).contains('TagMap')) return;
    if (!columnNames(src, 'TagMap').contains('NoteId')) {
      report.warnings.add('Tag assignments in "$name" use an old layout and '
          'were skipped (tags and notes themselves were merged).');
      report.notice(MergeNotice.dataLeftOut, 'TagMap');
      return;
    }
    final counts = report.counts('TagMap');
    for (final row in _tables.contains('TagMap')
        ? src.select('SELECT * FROM TagMap ORDER BY TagId, Position;')
        : const <Row>[]) {
      final target = <String, Object?>{
        'TagId': tags[row['TagId']],
        'NoteId': notes[row['NoteId']],
        'LocationId': locations[row['LocationId']],
        'PlaylistItemId': items[row['PlaylistItemId']],
      };
      if (target['TagId'] == null ||
          target.values.nonNulls.length < 2 ||
          !_tagTargets.add(_key(target, _tagTarget))) {
        counts.skipped++;
        continue;
      }
      // Keep its place in the tag when that is free, otherwise go last.
      final used = _tagPositions[target['TagId'] as int] ??= {};
      var position = row['Position'] as int;
      if (position < 0 || used.contains(position)) {
        position = used.isEmpty ? 0 : used.reduce(max) + 1;
      }
      used.add(position);
      _writer.insert(
          'TagMap', row, {...target, 'Position': position}, 'TagMapId');
      counts.added++;
      if (target['PlaylistItemId'] != null) report.playlistEntriesAdded++;
    }
  }

  // ---- Bookmark ----------------------------------------------------------

  static const _bookmarkKey = <String>[
    'LocationId',
    'PublicationLocationId',
    'BlockType',
    'BlockIdentifier',
  ];

  /// The same place in the same publication is the same bookmark, whatever
  /// slot it is in. A different one moves to a free slot if its own is taken.
  void _mergeBookmarks(Database src, String name, Map<int, int> locations) {
    final counts = report.counts('Bookmark');
    for (final row in _sourceRows(src, 'Bookmark')) {
      final location = locations[row['LocationId']];
      final publication = locations[row['PublicationLocationId']];
      if (location == null || publication == null) {
        counts.skipped++;
        continue;
      }
      final ids = {
        'LocationId': location,
        'PublicationLocationId': publication,
      };
      final key = _key({...row, ...ids}, _bookmarkKey);
      if (_bookmarks.contains(key)) {
        counts.skipped++;
        continue;
      }
      final used = _bookmarkSlots[publication] ??= {};
      var slot = row['Slot'] as int;
      if (used.contains(slot)) {
        slot = 0;
        while (used.contains(slot)) {
          slot++;
        }
        if (slot >= _slotsPerPublication) {
          report.warnings.add('A bookmark from "$name" was skipped because '
              'all $_slotsPerPublication bookmarks of its publication are in '
              'use.');
          report.notice(MergeNotice.bookmarksFull, key);
          counts.skipped++;
          continue;
        }
      }
      used.add(slot);
      _bookmarks.add(key);
      _writer.insert('Bookmark', row, {...ids, 'Slot': slot}, 'BookmarkId');
      counts.added++;
    }
  }

  // ---- InputField: answers typed in a publication ------------------------

  static const _answerKey = <String>['LocationId', 'TextTag'];

  static bool _isBlank(String? text) => text == null || text.trim().isEmpty;

  /// The newer backup's answer wins, but text always beats an empty box.
  void _mergeAnswers(Database src, Map<int, int> locations) {
    final counts = report.counts('InputField');
    for (final row in _sourceRows(src, 'InputField')) {
      final location = locations[row['LocationId']];
      if (location == null) {
        counts.skipped++;
        continue;
      }
      final value = row['Value'] as String?;
      final key = _key({...row, 'LocationId': location}, _answerKey);
      if (!_answers.containsKey(key)) {
        _writer.insert('InputField', row, {'LocationId': location});
        counts.added++;
      } else if (_isBlank(value) || value == _answers[key]) {
        counts.skipped++;
        continue;
      } else if (_isBlank(_answers[key])) {
        _writer.run(
            'UPDATE InputField SET Value = ? '
            'WHERE LocationId = ? AND TextTag = ?;',
            [value, location, row['TextTag']]);
        counts.updated++;
      } else {
        report.notice(MergeNotice.answersDiffer, key);
        counts.skipped++;
        continue;
      }
      _answers[key] = value;
    }
  }
}

// ---------------------------------------------------------------------------
// Helpers
// ---------------------------------------------------------------------------

class _Mark {
  _Mark(this.id, this.version);
  final int id;
  int version;
}

class _Note {
  _Note(this.id, this.time, this.text, this.markId, this.locationId);
  final int id;
  DateTime? time;
  String text;
  int? markId;
  int? locationId;
}

/// Inserts and updates for one merge. Every column that both databases have
/// is copied, including ones this version does not know. Column lists, next
/// ids and statements are kept, never made again per row, so large backups
/// stay fast.
class _Writer {
  _Writer(this._db);

  final Database _db;
  final Map<String, Set<String>> _columns = {};
  final Map<String, int> _lastIds = {};
  final Map<String, PreparedStatement> _statements = {};

  void run(String sql, List<Object?> values) =>
      (_statements[sql] ??= _db.prepare(sql)).execute(values);

  /// Copies [row], with [changes] in place of its own values. [idColumn] gets
  /// the next free number, which is returned.
  int? insert(String table, Row row, Map<String, Object?> changes,
      [String? idColumn]) {
    int? id;
    if (idColumn != null) {
      final last = _lastIds[table] ??= _db
          .select('SELECT COALESCE(MAX($idColumn), 0) FROM $table;')
          .first
          .columnAt(0) as int;
      id = last + 1;
    }
    final values = {...row, ...changes, ?idColumn: id};
    final columns = _shared(table, values).toList();
    run(
        'INSERT INTO $table (${columns.map(quoted).join(', ')}) '
        'VALUES (${List.filled(columns.length, '?').join(', ')});',
        [for (final c in columns) values[c]]);
    if (id != null) _lastIds[table] = id;
    return id;
  }

  /// Overwrites the row numbered [id], except for its columns in [keep].
  void update(String table, String idColumn, int id, Row row,
      Map<String, Object?> changes,
      {Set<String> keep = const {}}) {
    final values = {...row, ...changes};
    final columns = _shared(table, values)
        .where((c) => c != idColumn && !keep.contains(c))
        .toList();
    run(
        'UPDATE $table SET ${columns.map((c) => '${quoted(c)} = ?').join(', ')} '
        'WHERE $idColumn = ?;',
        [for (final c in columns) values[c], id]);
  }

  Iterable<String> _shared(String table, Map<String, Object?> values) =>
      (_columns[table] ??= columnNames(_db, table)).where(values.containsKey);

  void dispose() {
    for (final statement in _statements.values) {
      statement.close();
    }
    _statements.clear();
  }
}

String _key(Map<String, Object?> row, List<String> columns) =>
    columns.map((c) => row[c] ?? '\u0000').join('\u0001');

Map<Object?, List<Row>> _groupBy(Iterable<Row> rows, String column) {
  final groups = <Object?, List<Row>>{};
  for (final row in rows) {
    (groups[row[column]] ??= []).add(row);
  }
  return groups;
}

Iterable<Row> _rows(Database db, String table) => tableNames(db).contains(table)
    ? db.select('SELECT * FROM $table;')
    : const [];

Set<String> tableNames(Database db) => db
    .select("SELECT name FROM sqlite_master WHERE type = 'table';")
    .map((row) => row['name'] as String)
    .toSet();

Set<String> columnNames(Database db, String table) => db
    .select('PRAGMA table_info($table);')
    .map((row) => row['name'] as String)
    .toSet();

String quoted(String name) => '"${name.replaceAll('"', '""')}"';

/// Reduces a path from a database to a bare file name, as the unpacked backup
/// has it, so nothing can point outside. Null when nothing usable is left.
String? flatFileName(String? path) {
  if (path == null) return null;
  final name = p.basename(path.replaceAll('\\', '/'));
  return name.isEmpty || name == '.' || name == '..' ? null : name;
}
