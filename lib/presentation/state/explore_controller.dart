import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;

import '../../domain/explore/backup_reader.dart';
import '../../domain/explore/note_entry.dart';
import '../../domain/explore/note_exporter.dart';
import '../../domain/explore/note_search.dart';
import '../../infrastructure/platform/backup_io.dart';
import '../../infrastructure/platform/work_folder.dart';
import '../../l10n/l10n.dart';
import 'error_details.dart';

enum ExplorePhase { idle, loading, loaded, error }

enum ExportFormat { md, csv, json }

/// Drives the Explore screen: picks one backup, reads its notes (it never
/// changes the file), and saves the notes on screen to a file.
class ExploreController extends ChangeNotifier {
  ExploreController({BackupIo? io}) : _io = io ?? const BackupIo();

  final BackupIo _io;

  ExplorePhase phase = ExplorePhase.idle;
  Message? errorMessage;

  /// Technical reason behind [errorMessage], in English.
  String? errorDetail;
  String sourceFileName = '';
  List<NoteEntry> allNotes = const <NoteEntry>[];

  NoteSearch search = NoteSearch('');
  Message? _notice;
  bool _closed = false;

  List<NoteEntry> get filteredNotes => search.isEmpty
      ? allNotes
      : allNotes.where(search.matches).toList(growable: false);

  /// Whether the last export worked. Handed out once.
  Message? takeNotice() {
    final notice = _notice;
    _notice = null;
    return notice;
  }

  void setFilter(String value) {
    search = NoteSearch(value);
    notifyListeners();
  }

  /// Lets the user pick a backup and reads its notes. [monthName] is for the
  /// names of magazine issues.
  Future<void> pickAndLoadBackup({
    required String title,
    required String Function(DateTime month) monthName,
  }) async {
    final path = await _io.pickBackupFile(title);
    if (path == null) return;
    if (!isAcceptedBackupPath(path)) {
      await _io.discardCopy(path);
      _fail((l) => l.exploreWrongType, null);
      return;
    }

    phase = ExplorePhase.loading;
    notifyListeners();
    Directory? workDir;
    try {
      workDir = await _io.workDirectory();
      allNotes = await const BackupReader().readNotes(
          backupFile: File(path), workDir: workDir, monthName: monthName);
      sourceFileName = p.basename(path);
      search = NoteSearch('');
      phase = ExplorePhase.loaded;
      notifyListeners();
    } on Object catch (e) {
      _fail(exploreErrorMessage(e), '${errorDetails(e)} (${p.basename(path)})');
    } finally {
      if (workDir != null) await deleteQuietly(workDir);
      await _io.discardCopy(path);
    }
  }

  /// Saves the notes on screen: all of them, or those the search found.
  Future<void> exportAs(ExportFormat format, {required String title}) async {
    final notes = filteredNotes;
    const exporter = NoteExporter();
    final content = switch (format) {
      ExportFormat.md => exporter.toMarkdown(notes),
      ExportFormat.csv => exporter.toCsv(notes),
      ExportFormat.json => exporter.toJson(notes),
    };
    final name =
        '${p.basenameWithoutExtension(sourceFileName)}_notes.${format.name}';
    try {
      if (!await _io.saveNotes(utf8.encode(content), name, title)) return;
      _notice = (l) => l.exportSaved;
    } on Object {
      _notice = (l) => l.exportFailed;
    }
    notifyListeners();
  }

  @override
  void dispose() {
    _closed = true;
    super.dispose();
  }

  // The screen can be closed while a backup is read or saved.
  @override
  void notifyListeners() {
    if (!_closed) super.notifyListeners();
  }

  void reset() {
    phase = ExplorePhase.idle;
    allNotes = const <NoteEntry>[];
    search = NoteSearch('');
    errorMessage = null;
    errorDetail = null;
    sourceFileName = '';
    notifyListeners();
  }

  void _fail(Message message, String? detail) {
    errorMessage = message;
    errorDetail = detail;
    phase = ExplorePhase.error;
    notifyListeners();
  }
}

/// What people read when a backup can't be opened.
@visibleForTesting
Message exploreErrorMessage(Object error) => switch (error) {
      FormatException() => (l) => l.exploreInvalid,
      FileSystemException() => (l) => l.exploreGone,
      _ => (l) => l.exploreUnreadable,
    };
