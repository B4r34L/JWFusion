import 'dart:async';
import 'dart:io';
import 'dart:isolate';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;

import '../../domain/merge/jw_merge_engine.dart';
import '../../domain/merge/merge_exceptions.dart';
import '../../domain/merge/merge_report.dart';
import '../../infrastructure/archive/backup_details.dart';
import '../../infrastructure/platform/backup_io.dart';
import '../../infrastructure/platform/share_backup.dart';
import '../../infrastructure/platform/work_folder.dart';
import '../../l10n/l10n.dart';
import 'error_details.dart';

/// UI states of the dashboard.
enum MergePhase { idle, processing, success, failure }

/// Drives the dashboard: holds the selected files, runs the merge engine in
/// a background isolate (so the window never freezes), and exposes progress
/// and results for the UI to render.
class MergeController extends ChangeNotifier {
  MergeController({BackupIo? io}) : _io = io ?? const BackupIo();

  final BackupIo _io;

  MergePhase phase = MergePhase.idle;
  final List<String> selectedFiles = <String>[];
  double progress = 0;
  Message progressMessage = _starting;
  MergeReport? report;
  Message? errorMessage;

  /// Technical reason behind [errorMessage], in English.
  String? errorDetail;
  String? savedPath;

  /// The last save failed. The merged backup is still there to try again.
  bool saveFailed = false;

  final List<Message> _notices = <Message>[];

  /// The merge whose progress or result is on screen.
  _MergeRun? _run;

  /// Content hash (SHA-256) per selected path, so the same backup picked
  /// twice is caught as a duplicate even when the picker hands back a
  /// different path each time - which Android's SAF picker does routinely,
  /// since it copies the picked document into a fresh cache file per pick
  /// rather than returning a stable path. Comparing paths alone missed this.
  final Map<String, String> _pathHashCache = {};

  final Map<String, BackupDetails> _details = {};

  /// Date and device stated inside the backup at [path].
  BackupDetails detailsOf(String path) =>
      _details[path] ?? const BackupDetails();

  bool get canMerge =>
      selectedFiles.length >= 2 && phase != MergePhase.processing;

  bool get canCancel => phase == MergePhase.processing;

  /// Audit H5: a merge that failed its integrity check must not be
  /// saveable as if it were a good backup.
  bool get canSaveResult =>
      _run != null && (report?.integrityOk ?? false);

  /// What to tell the user about files that weren't added. Each message is
  /// handed out once.
  List<Message> takeNotices() {
    final taken = List<Message>.of(_notices);
    _notices.clear();
    return taken;
  }

  Future<void> addFiles({required String title}) async =>
      _addPaths(_acceptedNames(await _io.pickBackupFiles(title)));

  /// Adds files dropped onto the window.
  Future<void> addDroppedPaths(List<String> paths) =>
      _addPaths(_acceptedNames(paths));

  /// Adds backups shared from another app. They wait for nothing: during a
  /// merge, or before its result is saved, the user is told to share again.
  Future<void> receive(List<String> paths) async {
    if (phase == MergePhase.processing ||
        (phase == MergePhase.success && savedPath == null && canSaveResult)) {
      paths.forEach(_io.discardCopy);
      _notices.add((l) => l.receivedBusy);
      notifyListeners();
      return;
    }
    if (phase == MergePhase.success) reset();
    if (phase == MergePhase.failure) retryAfterFailure();
    // Whatever the name: other apps rename attachments, and the content is
    // checked next. An empty path is a file the other app didn't hand over.
    final readable = paths.where((path) => path.isNotEmpty).toList();
    final missing = paths.length - readable.length;
    if (missing > 0) _notices.add((l) => l.skippedInvalid(missing));
    await _addPaths(readable);
  }

  List<String> _acceptedNames(List<String> paths) {
    final accepted = paths.where(isAcceptedBackupPath).toList();
    final skipped = paths.length - accepted.length;
    if (skipped > 0) {
      paths
          .where((path) => !isAcceptedBackupPath(path))
          .forEach(_io.discardCopy);
      _notices.add((l) => l.skippedType(skipped));
    }
    return accepted;
  }

  /// Adds [paths] to the selection, skipping anything that's already
  /// selected - by content, not just by path, since the same backup can
  /// arrive under a different path each time it's picked (see
  /// [_pathHashCache]'s doc comment) - and skipping anything that doesn't
  /// look like a real backup archive at all, rather than only discovering
  /// that at Merge time. Both are reported through [takeNotices].
  Future<void> _addPaths(List<String> paths) async {
    var duplicates = 0;
    var invalid = 0;
    for (final path in paths) {
      if (selectedFiles.contains(path)) {
        duplicates++;
        continue;
      }
      final probe = await _probeFile(path);
      if (probe == null) {
        // Couldn't read the file at all (permissions, moved, etc.) - let
        // Merge surface that rather than silently dropping it here.
        selectedFiles.add(path);
        continue;
      }
      if (!probe.looksLikeZip) {
        invalid++;
        unawaited(_io.discardCopy(path));
        continue;
      }
      final isDuplicateContent = selectedFiles
          .any((existing) => _pathHashCache[existing] == probe.hash);
      if (isDuplicateContent) {
        duplicates++;
        unawaited(_io.discardCopy(path));
        continue;
      }
      _pathHashCache[path] = probe.hash;
      _details[path] = probe.details;
      selectedFiles.add(path);
    }
    if (duplicates > 0) _notices.add((l) => l.skippedSame(duplicates));
    if (invalid > 0) _notices.add((l) => l.skippedInvalid(invalid));
    notifyListeners();
  }

  /// Reads [path] once and returns both its content hash (for duplicate
  /// detection) and a cheap structural check (for validity) - one file read
  /// instead of two. `.jwlibrary` files are ZIP archives, which always
  /// start with the four-byte "local file header" or "empty archive"
  /// signature (`PK..`); anything else definitely isn't a real backup, even
  /// though this alone doesn't guarantee the ZIP's *contents* are a valid
  /// JW Library export - that deeper check still happens at merge time.
  /// Returns null if the file couldn't be read at all.
  Future<_FileProbe?> _probeFile(String path) async {
    try {
      final bytes = await File(path).readAsBytes();
      final hash = sha256.convert(bytes).toString();
      final looksLikeZip = bytes.length >= 4 &&
          bytes[0] == 0x50 && // P
          bytes[1] == 0x4B && // K
          (bytes[2] == 0x03 || bytes[2] == 0x05 || bytes[2] == 0x07);
      return _FileProbe(
        hash: hash,
        looksLikeZip: looksLikeZip,
        details:
            looksLikeZip ? BackupDetails.read(bytes) : const BackupDetails(),
      );
    } on Object {
      return null;
    }
  }

  void removeFile(String path) {
    selectedFiles.remove(path);
    _pathHashCache.remove(path);
    _details.remove(path);
    unawaited(_io.discardCopy(path));
    notifyListeners();
  }

  Future<void> startMerge() async {
    if (!canMerge) return;
    _clearResult();
    phase = MergePhase.processing;
    notifyListeners();

    try {
      final run = _MergeRun(await _io.workDirectory(),
          'JWFusion_merged_${_dateStamp()}.jwlibrary');
      if (phase != MergePhase.processing || _run != null) {
        return await run.discard(); // cancelled already
      }
      _run = run;
      await for (final event in run.start(List<String>.of(selectedFiles))) {
        // Cancelled, and perhaps already followed by another merge.
        if (!identical(run, _run)) continue;
        switch (event) {
          case _Progress():
            progress = event.progress;
            progressMessage = _stageMessage(event.stage, event.fileName);
          case _Done():
            report = event.report;
            phase = MergePhase.success;
          case _Failed():
            _fail(mergeErrorMessage(event.error), event.error);
        }
        notifyListeners();
      }
    } on Object catch (error) {
      _fail(mergeErrorMessage(error), error);
      notifyListeners();
    }
  }

  static Message _stageMessage(MergeStage stage, String? fileName) {
    final file = fileName ?? '';
    return switch (stage) {
      MergeStage.starting => _starting,
      MergeStage.reading => (l) => l.stageReading(file),
      MergeStage.merging => (l) => l.stageMerging(file),
      MergeStage.checking => (l) => l.stageChecking,
      MergeStage.packing || MergeStage.done => (l) => l.stagePacking,
    };
  }

  static String _starting(AppLocalizations l10n) => l10n.stageStarting;

  /// Returns to the file list at once. The merge itself stops at its next
  /// step and then deletes what it unpacked.
  void cancelMerge() {
    if (phase == MergePhase.processing) retryAfterFailure();
  }

  Future<void> saveResult({String title = ''}) async {
    final run = _run;
    // A merge that failed its integrity check has no save button either.
    if (run == null || !canSaveResult) return;
    if (!File(run.outputPath).existsSync()) {
      _fail((l) => l.errorGone, null);
      notifyListeners();
      return;
    }
    saveFailed = false;
    notifyListeners();
    try {
      final saved = await _io.saveMergedFile(
          run.outputPath, p.basename(run.outputPath), title);
      if (!identical(run, _run) || saved == null) return;
      savedPath = saved;
    } on Object {
      saveFailed = true;
    }
    notifyListeners();
  }

  /// Offers the merged backup to another app or device (Android).
  Future<bool> shareResult() async {
    final run = _run;
    return canSaveResult && run != null && await shareBackup(run.outputPath);
  }

  @override
  void dispose() {
    unawaited(_run?.discard());
    _run = null;
    super.dispose();
  }

  /// Back to an empty list, for a new merge.
  void reset() {
    selectedFiles.forEach(_io.discardCopy);
    selectedFiles.clear();
    _pathHashCache.clear();
    _details.clear();
    retryAfterFailure();
  }

  /// Back to the list with its files: after a failed merge, usually only one
  /// of them has to be swapped.
  void retryAfterFailure() {
    _clearResult();
    phase = MergePhase.idle;
    notifyListeners();
  }

  void _clearResult() {
    unawaited(_run?.discard());
    _run = null;
    progress = 0;
    progressMessage = _starting;
    report = null;
    errorMessage = null;
    errorDetail = null;
    savedPath = null;
    saveFailed = false;
  }

  void _fail(Message message, Object? error) {
    errorMessage = message;
    errorDetail = error == null ? null : errorDetails(error);
    phase = MergePhase.failure;
  }

  static String _dateStamp() {
    final now = DateTime.now();
    String two(int v) => v.toString().padLeft(2, '0');
    return '${now.year}-${two(now.month)}-${two(now.day)}';
  }
}

// ---------------------------------------------------------------------------
// Background isolate plumbing
// ---------------------------------------------------------------------------

/// One merge, in a folder of its own that [discard] deletes.
class _MergeRun {
  _MergeRun(this._folder, String outputName)
      : outputPath = p.join(_folder.path, outputName);

  final Directory _folder;
  final String outputPath;
  Completer<void>? _finished;

  /// The merge stops once this file exists. Killing the isolate instead
  /// would leave its unpacked files behind, and on Windows its open database
  /// could not even be deleted.
  late final File _cancelled = File(p.join(_folder.path, 'cancelled'));

  Stream<_MergeEvent> start(List<String> inputPaths) async* {
    final finished = _finished = Completer<void>();
    final port = ReceivePort();
    try {
      final isolate = await Isolate.spawn(
        _mergeInBackground,
        (
          port: port.sendPort,
          inputPaths: inputPaths,
          outputPath: outputPath,
          cancelledPath: _cancelled.path,
        ),
        onError: port.sendPort,
        onExit: port.sendPort,
      );
      await for (final message in port) {
        if (message is _MergeEvent) {
          yield message;
          if (message is! _Progress) break;
        } else {
          // An uncaught error, or an end without any result.
          isolate.kill();
          yield _Failed(StateError('${message is List ? message.first : message}'));
          break;
        }
      }
    } finally {
      port.close();
      finished.complete();
    }
  }

  Future<void> discard() async {
    if (_finished case final finished? when !finished.isCompleted) {
      try {
        await _cancelled.create();
      } on FileSystemException {
        // The merge runs to its end instead.
      }
      await finished.future;
    }
    await deleteQuietly(_folder);
  }
}

sealed class _MergeEvent {}

class _Progress extends _MergeEvent {
  _Progress(this.progress, this.stage, this.fileName);
  final double progress;
  final MergeStage stage;
  final String? fileName;
}

class _Done extends _MergeEvent {
  _Done(this.report);
  final MergeReport report;
}

class _Failed extends _MergeEvent {
  _Failed(this.error);
  final Object error;
}

Future<void> _mergeInBackground(
    ({
      SendPort port,
      List<String> inputPaths,
      String outputPath,
      String cancelledPath,
    }) request) async {
  final port = request.port;
  try {
    final engine = JwMergeEngine(
      onProgress: (progress, stage, fileName) =>
          port.send(_Progress(progress, stage, fileName)),
      isCancelled: File(request.cancelledPath).existsSync,
    );
    port.send(_Done(await engine.merge(
      inputPaths: request.inputPaths,
      outputPath: request.outputPath,
      workDir: File(request.outputPath).parent,
    )));
  } on FormatException catch (e) {
    port.send(_Failed(e));
  } on Object catch (e) {
    // Other errors may hold things that can't cross isolates.
    port.send(_Failed(StateError('$e')));
  }
}

/// Result of [MergeController._probeFile]: a content hash plus a cheap
/// structural validity check, read together in one file pass.
class _FileProbe {
  const _FileProbe({
    required this.hash,
    required this.looksLikeZip,
    required this.details,
  });
  final String hash;
  final bool looksLikeZip;
  final BackupDetails details;
}

/// What people read when a merge stops with [error].
@visibleForTesting
Message mergeErrorMessage(Object error) => switch (error) {
      NewerSchemaException(:final fileName) => (l) => l.errorNewer(fileName),
      BadBackupException(:final fileName) => (l) =>
          l.errorBadBackup(fileName),
      _ => (l) => l.errorMerge,
    };
