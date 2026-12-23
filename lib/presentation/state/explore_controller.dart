import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;

import '../../domain/explore/backup_reader.dart';
import '../../domain/explore/note_entry.dart';
import '../../domain/explore/note_exporter.dart';
import '../../domain/explore/note_search.dart';
import '../../infrastructure/platform/backup_io.dart';

enum ExplorePhase { idle, loading, loaded, error }

enum ExportFormat { markdown, csv, json }

/// Drives the Explore screen: picks a single backup, reads its notes
/// read-only via [BackupReader], and exports the currently filtered list.
///
/// Deliberately separate from [MergeController]: no shared fields, no calls
/// into `JwMergeEngine`, and its own small file-picker calls rather than
/// reusing [BackupIo]'s merge-specific pick/save methods (those stay
/// untouched and multi-select/`.jwlibrary`-only, which this screen doesn't
/// want). The only thing borrowed from [BackupIo] is its `workDirectory()`
/// helper, called as-is - a temp-dir lookup, nothing that can affect a
/// merge.
class ExploreController extends ChangeNotifier {
  ExploreController({
    BackupReader? reader,
    NoteExporter? exporter,
    BackupIo? io,
  })  : _reader = reader ?? const BackupReader(),
        _exporter = exporter ?? const NoteExporter(),
        _io = io ?? const BackupIo();

  final BackupReader _reader;
  final NoteExporter _exporter;
  final BackupIo _io;

  ExplorePhase phase = ExplorePhase.idle;
  String? errorMessage;

  /// Sanitized technical detail under [errorMessage]: what stage failed
  /// and why, with file paths reduced to the file name. Gives a user
  /// reporting a problem (and anyone debugging it) somewhere to start,
  /// without showing raw exception text or full paths.
  String? errorDetail;
  String sourceFileName = '';
  List<NoteEntry> allNotes = const <NoteEntry>[];
  String filterText = '';
  String? exportedPath;

  /// Word-boundary-anchored search over [filterText] - see [NoteSearch] for
  /// why this replaced a naive substring `contains()` check (it was
  /// matching "loss" inside "Colossians"). Exposed so the screen can reuse
  /// the exact same match ranges for highlighting instead of re-deriving
  /// them differently.
  NoteSearch get search => NoteSearch(filterText);

  List<NoteEntry> get filteredNotes {
    final s = search;
    return s.isEmpty
        ? allNotes
        : allNotes.where(s.matches).toList(growable: false);
  }

  bool get hasResults => filteredNotes.isNotEmpty;

  List<String> get sortedGroupKeys =>
      filteredNotes.map((n) => n.groupKey).toSet().toList()..sort();

  /// Consumes the pending "just exported" notice, same one-shot pattern as
  /// [MergeController.clearDropRejection] - the screen calls this once it's
  /// shown the confirmation, so the same path doesn't re-notify later.
  void clearExportedPath() {
    if (exportedPath == null) return;
    exportedPath = null;
    notifyListeners();
  }

  void setFilter(String value) {
    filterText = value;
    notifyListeners();
  }

  /// Lets the user pick exactly one `.jwlibrary` file and loads its notes.
  Future<void> pickAndLoadBackup() async {
    FilePickerResult? result;
    if (Platform.isAndroid || Platform.isIOS) {
      result = await FilePicker.pickFiles(
        type: FileType.any,
        allowMultiple: false,
        dialogTitle: 'Choose a backup to browse',
      );
    } else {
      result = await FilePicker.pickFiles(
        type: FileType.custom,
        allowedExtensions: const ['jwlibrary'],
        allowMultiple: false,
        dialogTitle: 'Choose a backup to browse',
      );
    }
    if (result == null) return; // user cancelled

    final paths = result.paths.whereType<String>().toList();
    final path = paths.isEmpty ? null : paths.first;
    if (path == null || !isAcceptedBackupPath(path)) {
      errorMessage = 'Please choose a .jwlibrary backup file.';
      phase = ExplorePhase.error;
      notifyListeners();
      return;
    }

    phase = ExplorePhase.loading;
    errorMessage = null;
    errorDetail = null;
    exportedPath = null;
    notifyListeners();

    try {
      final workDir = await _io.workDirectory();
      final notes =
          await _reader.readNotes(backupFile: File(path), workDir: workDir);
      allNotes = notes;
      sourceFileName = p.basename(path);
      filterText = '';
      phase = ExplorePhase.loaded;
    } on Object catch (e) {
      // Audit L2: friendly headline, plus a sanitized detail line so a
      // failure can actually be diagnosed from a screenshot or report.
      final described = describeExploreError(e, p.basename(path));
      errorMessage = described.headline;
      errorDetail = described.detail;
      phase = ExplorePhase.error;
    }
    notifyListeners();
  }

  /// Exports whatever [filteredNotes] currently shows - respects the active
  /// filter, matching the website's "exports whatever's currently shown"
  /// behaviour rather than always exporting the full unfiltered set.
  Future<void> exportAs(ExportFormat format) async {
    final notes = filteredNotes;
    if (notes.isEmpty) return;

    final String content;
    final String extension;
    switch (format) {
      case ExportFormat.markdown:
        content = _exporter.toMarkdown(notes);
        extension = 'md';
        break;
      case ExportFormat.csv:
        content = _exporter.toCsv(notes);
        extension = 'csv';
        break;
      case ExportFormat.json:
        content = _exporter.toJson(notes);
        extension = 'json';
        break;
    }

    final baseName = sourceFileName.isEmpty
        ? 'jwfusion_notes'
        : p.basenameWithoutExtension(sourceFileName);
    final suggestedName = '${baseName}_notes.$extension';
    final bytes = Uint8List.fromList(utf8.encode(content));

    final target = await FilePicker.saveFile(
      fileName: suggestedName,
      type: FileType.custom,
      allowedExtensions: [extension],
      bytes: bytes,
      dialogTitle: 'Save exported notes',
    );
    if (target != null) {
      exportedPath = target;
      notifyListeners();
    }
  }

  void reset() {
    phase = ExplorePhase.idle;
    allNotes = const <NoteEntry>[];
    filterText = '';
    errorMessage = null;
    errorDetail = null;
    exportedPath = null;
    sourceFileName = '';
    notifyListeners();
  }
}

/// Two-layer Explore error: a plain-language [headline] for the user and
/// a [detail] line for debugging. The detail keeps the specific reason
/// (missing database, duplicate entry, size limit, ...) and the file
/// name, but strips directory paths and caps the length, so it is safe
/// to show in the UI and to paste into a bug report.
({String headline, String detail}) describeExploreError(
    Object error, String fileName) {
  String sanitize(String text) {
    var cleaned = text.replaceAll(RegExp(r'(/[\w.\- ]+)+/'), '');
    cleaned = cleaned.replaceAll(RegExp(r'([A-Za-z]:\\[\w.\- ]+\\)+'), '');
    cleaned = cleaned.trim();
    if (cleaned.length > 220) cleaned = '${cleaned.substring(0, 217)}...';
    return cleaned;
  }

  return switch (error) {
    FormatException e => (
        headline: 'That file does not look like a valid JW Library backup.',
        detail: 'Details: ${sanitize(e.message)} (file: $fileName)',
      ),
    FileSystemException e => (
        headline: 'That backup file could not be opened. It may have '
            'moved or been deleted.',
        detail: 'Details: ${sanitize(e.message)}'
            '${e.osError == null ? '' : ' (${e.osError!.message})'}'
            ' (file: $fileName)',
      ),
    _ => (
        headline: 'Could not read that backup. Please try another file.',
        detail: 'Details: ${error.runtimeType}: '
            '${sanitize(error.toString())} (file: $fileName)',
      ),
  };
}
