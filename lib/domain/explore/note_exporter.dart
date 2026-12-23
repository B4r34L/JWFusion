import 'dart:convert';

import 'note_entry.dart';

/// Turns an already-filtered list of [NoteEntry] into exportable text.
/// Pure functions only, no file I/O - saving the result to disk is the
/// controller's job, so each piece can be checked independently.
class NoteExporter {
  const NoteExporter();

  String toMarkdown(List<NoteEntry> notes) {
    final buffer = StringBuffer('# JW Fusion — Exported Notes\n\n');
    final byGroup = <String, List<NoteEntry>>{};
    for (final n in notes) {
      byGroup.putIfAbsent(n.groupKey, () => <NoteEntry>[]).add(n);
    }
    for (final group in byGroup.keys.toList()..sort()) {
      buffer.writeln('## $group\n');
      for (final n in byGroup[group]!) {
        final heading = n.title.isNotEmpty
            ? n.title
            : (n.content.isEmpty
                ? '(untitled note)'
                : (n.content.length > 40
                    ? '${n.content.substring(0, 40)}...'
                    : n.content));
        buffer.writeln('### $heading\n');
        if (n.content.isNotEmpty) buffer.writeln('${n.content}\n');
        if (n.tags.isNotEmpty) {
          buffer.writeln('_Tags: ${n.tags.join(', ')}_\n');
        }
        if (n.lastModified != null) {
          buffer.writeln('_Last modified: ${n.lastModified}_\n');
        }
      }
    }
    return buffer.toString();
  }

  String toCsv(List<NoteEntry> notes) {
    final buffer = StringBuffer();
    buffer.writeln(
        ['Title', 'Content', 'Location', 'Tags', 'Created', 'LastModified']
            .map(_csvField)
            .join(','));
    for (final n in notes) {
      buffer.writeln([
        n.title,
        n.content,
        n.locationTitle ?? '',
        n.tags.join('; '),
        n.created ?? '',
        n.lastModified ?? '',
      ].map(_csvField).join(','));
    }
    return buffer.toString();
  }

  String toJson(List<NoteEntry> notes) {
    final list = notes
        .map((n) => {
              'guid': n.guid,
              'title': n.title,
              'content': n.content,
              'location': n.locationTitle,
              'tags': n.tags,
              'created': n.created,
              'lastModified': n.lastModified,
            })
        .toList();
    return const JsonEncoder.withIndent('  ').convert(list);
  }

  /// RFC-4180-ish escaping: quote any field containing a comma, quote, or
  /// newline, doubling up embedded quotes. Good enough for Excel/Sheets
  /// without pulling in a CSV package for six columns.
  String _csvField(String value) {
    // Audit L1: neutralize spreadsheet formula injection. A note
    // starting with =, +, -, @ (optionally after whitespace) would
    // otherwise execute as a formula in Excel/Sheets.
    final trimmed = value.trimLeft();
    if (trimmed.startsWith('=') ||
        trimmed.startsWith('+') ||
        trimmed.startsWith('-') ||
        trimmed.startsWith('@') ||
        trimmed.startsWith('\t') ||
        trimmed.startsWith('\r')) {
      value = "'$value";
    }
    final needsQuoting =
        value.contains(',') || value.contains('"') || value.contains('\n');
    if (!needsQuoting) return value;
    return '"${value.replaceAll('"', '""')}"';
  }
}
