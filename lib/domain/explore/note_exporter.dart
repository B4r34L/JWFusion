import 'dart:convert';

import 'note_entry.dart';

/// Turns notes into the text of a file. The website writes the same files
/// (explore-core.js), with the same columns, oldest note first.
class NoteExporter {
  const NoteExporter();

  String toMarkdown(List<NoteEntry> notes) {
    final buffer = StringBuffer('# JW Fusion Notes Export\n\n');
    for (final note in _oldestFirst(notes)) {
      buffer.writeln('## ${_title(note)}');
      final about = [?note.reference, ?_day(note.date)].join(' \u2014 ');
      if (about.isNotEmpty) buffer.writeln('*$about*');
      if (note.tags.isNotEmpty) {
        buffer.writeln('\nTags: ${note.tags.join(', ')}');
      }
      buffer.writeln('\n${note.content}\n\n---\n');
    }
    return buffer.toString();
  }

  /// Starts with a byte order mark: without one, Excel garbles accents.
  String toCsv(List<NoteEntry> notes) => '\uFEFF${[
        ['Title', 'Reference', 'Date', 'Tags', 'Content'],
        for (final note in _oldestFirst(notes))
          [
            _title(note),
            note.reference ?? '',
            _day(note.date) ?? '',
            note.tags.join('; '),
            note.content,
          ],
      ].map((row) => row.map(_csvField).join(',')).join('\r\n')}';

  String toJson(List<NoteEntry> notes) =>
      const JsonEncoder.withIndent('  ').convert([
        for (final note in _oldestFirst(notes))
          {
            'title': note.title.isEmpty ? null : note.title,
            'reference': note.reference,
            'date': _day(note.date),
            'tags': note.tags,
            'content': note.content,
          },
      ]);

  static List<NoteEntry> _oldestFirst(List<NoteEntry> notes) {
    int time(NoteEntry note) => note.date?.millisecondsSinceEpoch ?? 0;
    // The index keeps notes of the same moment in order.
    return (notes.indexed.toList()
          ..sort((a, b) {
            final order = time(a.$2).compareTo(time(b.$2));
            return order != 0 ? order : a.$1.compareTo(b.$1);
          }))
        .map((entry) => entry.$2)
        .toList(growable: false);
  }

  static String _title(NoteEntry note) =>
      note.title.isEmpty ? '(Untitled note)' : note.title;

  static String? _day(DateTime? date) =>
      date?.toLocal().toIso8601String().substring(0, 10);

  static String _csvField(String value) {
    // A note that starts with one of these would run as a formula in Excel
    // or Sheets (audit L1).
    if (value.trimLeft().startsWith(RegExp(r'[=+\-@]')) ||
        value.startsWith(RegExp(r'[\t\r]'))) {
      value = "'$value";
    }
    return value.contains(RegExp(r'[",\r\n]'))
        ? '"${value.replaceAll('"', '""')}"'
        : value;
  }
}
