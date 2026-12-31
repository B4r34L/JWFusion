import 'dart:async';
import 'dart:io';
import 'dart:isolate';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;

import '../../domain/merge/jw_merge_engine.dart';
import '../../domain/merge/merge_report.dart';
import '../../domain/merge/newer_schema_exception.dart';
import '../../infrastructure/archive/backup_details.dart';
import '../../infrastructure/platform/backup_io.dart';
import '../../infrastructure/platform/share_backup.dart';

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
  String progressMessage = '';
  MergeReport? report;
  String? errorMessage;
  String? savedPath;
  String? dropRejectionMessage;
  String? _mergedTempPath;
  Isolate? _isolate;
  ReceivePort? _receivePort;
  String? _pendingOutputPath;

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
      _mergedTempPath != null && (report?.integrityOk ?? false);

  Future<void> addFiles() async {
    final picked = await _io.pickBackupFiles();
    await _addPaths(picked);
  }

  /// Adds files dropped directly onto the window. Non-`.jwlibrary` files are
  /// rejected with [dropRejectionMessage] set for the UI to surface, rather
  /// than being silently ignored.
  Future<void> addDroppedPaths(List<String> paths) async {
    final valid = <String>[];
    var rejected = 0;
    for (final path in paths) {
      if (isAcceptedBackupPath(path)) {
        valid.add(path);
      } else {
        rejected++;
      }
    }
    dropRejectionMessage = rejected == 0
        ? null
        : (rejected == 1
            ? '1 file was skipped - only .jwlibrary backups are supported.'
            : '$rejected files were skipped - only .jwlibrary backups are '
                'supported.');
    await _addPaths(valid);
  }

  /// Adds [paths] to the selection, skipping anything that's already
  /// selected - by content, not just by path, since the same backup can
  /// arrive under a different path each time it's picked (see
  /// [_pathHashCache]'s doc comment) - and skipping anything that doesn't
  /// look like a real backup archive at all, rather than only discovering
  /// that at Merge time. Duplicates and invalid files are both reported
  /// through [dropRejectionMessage].
  Future<void> _addPaths(List<String> paths) async {
    var added = false;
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
        added = true;
        continue;
      }
      if (!probe.looksLikeZip) {
        invalid++;
        continue;
      }
      final isDuplicateContent = selectedFiles
          .any((existing) => _pathHashCache[existing] == probe.hash);
      if (isDuplicateContent) {
        duplicates++;
        continue;
      }
      _pathHashCache[path] = probe.hash;
      _details[path] = probe.details;
      selectedFiles.add(path);
      added = true;
    }
    if (duplicates > 0) {
      final dupMessage = duplicates == 1
          ? "Skipped 1 file - it's identical to one already in your list."
          : 'Skipped $duplicates files - they\'re identical to ones already '
              'in your list.';
      dropRejectionMessage = dropRejectionMessage == null
          ? dupMessage
          : '${dropRejectionMessage!} $dupMessage';
    }
    if (invalid > 0) {
      final invalidMessage = invalid == 1
          ? "1 file wasn't added - it doesn't look like a valid JW Library "
              'backup.'
          : "$invalid files weren't added - they don't look like valid JW "
              'Library backups.';
      dropRejectionMessage = dropRejectionMessage == null
          ? invalidMessage
          : '${dropRejectionMessage!} $invalidMessage';
    }
    if (added || dropRejectionMessage != null) notifyListeners();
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

  void clearDropRejection() {
    if (dropRejectionMessage == null) return;
    dropRejectionMessage = null;
    notifyListeners();
  }

  void removeFile(String path) {
    selectedFiles.remove(path);
    _pathHashCache.remove(path);
    _details.remove(path);
    notifyListeners();
  }

  Future<void> startMerge() async {
    if (!canMerge) return;
    phase = MergePhase.processing;
    progress = 0;
    progressMessage = 'Starting...';
    errorMessage = null;
    savedPath = null;
    report = null;
    notifyListeners();

    final workDir = await _io.workDirectory();
    final outputName = 'JWFusion_merged_${_dateStamp()}.jwlibrary';
    final outputPath = p.join(workDir.path, outputName);
    _pendingOutputPath = outputPath;

    final receivePort = ReceivePort();
    _receivePort = receivePort;
    try {
      _isolate = await Isolate.spawn(
        _mergeIsolateEntry,
        _MergeRequest(
          sendPort: receivePort.sendPort,
          inputPaths: List<String>.of(selectedFiles),
          outputPath: outputPath,
          workDirPath: workDir.path,
        ),
        errorsAreFatal: true,
        onError: receivePort.sendPort,
      );
    } on Object catch (e) {
      receivePort.close();
      _receivePort = null;
      _fail('Could not start the merge: $e');
      return;
    }

    await for (final message in receivePort) {
      if (message is _MergeProgressMsg) {
        progress = message.progress;
        progressMessage = '${message.stage.name} ${message.fileName ?? ''}';
        notifyListeners();
      } else if (message is _MergeDoneMsg) {
        receivePort.close();
        _receivePort = null;
        _isolate = null;
        _pendingOutputPath = null;
        _mergedTempPath = outputPath;
        report = message.report;
        phase = MergePhase.success;
        notifyListeners();
        return;
      } else if (message is _MergeErrorMsg) {
        receivePort.close();
        _receivePort = null;
        _isolate = null;
        _pendingOutputPath = null;
        _fail(message.message);
        return;
      } else if (message is List) {
        // Uncaught isolate error delivered via onError port.
        receivePort.close();
        _receivePort = null;
        _isolate = null;
        _pendingOutputPath = null;
        _fail('${message.isNotEmpty ? message.first : 'Unknown error'}');
        return;
      }
    }
  }

  /// Cancels an in-progress merge: stops the background isolate immediately,
  /// deletes any partial output file, and returns to the idle screen with
  /// the selected file list untouched. Original backup files are never
  /// touched either way.
  void cancelMerge() {
    if (phase != MergePhase.processing) return;
    _isolate?.kill(priority: Isolate.immediate);
    _isolate = null;
    _receivePort?.close();
    _receivePort = null;

    final outputPath = _pendingOutputPath;
    _pendingOutputPath = null;
    if (outputPath != null) {
      final file = File(outputPath);
      if (file.existsSync()) {
        try {
          file.deleteSync();
        } on FileSystemException {
          // Best-effort; OS temp cleanup will collect it eventually.
        }
      }
    }

    phase = MergePhase.idle;
    progress = 0;
    progressMessage = '';
    errorMessage = null;
    report = null;
    _mergedTempPath = null;
    notifyListeners();
  }

  Future<void> saveResult() async {
    if (report != null && !report!.integrityOk) {
      // Audit H5 gate (dashboard also hides the save button).
      return;
    }
    final tempPath = _mergedTempPath;
    if (tempPath == null || !File(tempPath).existsSync()) {
      _fail('The merged file is no longer available. Please merge again.');
      return;
    }
    final destination =
        await _io.saveMergedFile(tempPath, p.basename(tempPath));
    if (destination != null) {
      savedPath = destination;
      notifyListeners();
    }
  }

  /// Offers the merged backup to another app or device (Android).
  Future<bool> shareResult() async {
    final tempPath = _mergedTempPath;
    return canSaveResult && tempPath != null && await shareBackup(tempPath);
  }

  @override
  void dispose() {
    _isolate?.kill(priority: Isolate.immediate);
    _receivePort?.close();
    super.dispose();
  }

  void reset() {
    phase = MergePhase.idle;
    selectedFiles.clear();
    _pathHashCache.clear();
    _details.clear();
    progress = 0;
    progressMessage = '';
    report = null;
    errorMessage = null;
    savedPath = null;
    _mergedTempPath = null;
    notifyListeners();
  }

  /// Same as [reset] but keeps the selected file list (and its hash cache)
  /// intact - for the failure screen's "Try again". [reset] is for "Start a
  /// new merge" after success, where clearing everything is the right
  /// behaviour; after a *failed* merge the user almost always just needs to
  /// swap out the one bad file, not rebuild the whole list.
  void retryAfterFailure() {
    phase = MergePhase.idle;
    progress = 0;
    progressMessage = '';
    report = null;
    errorMessage = null;
    savedPath = null;
    _mergedTempPath = null;
    notifyListeners();
  }

  void _fail(String message) {
    errorMessage = message;
    phase = MergePhase.failure;
    notifyListeners();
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

class _MergeRequest {
  const _MergeRequest({
    required this.sendPort,
    required this.inputPaths,
    required this.outputPath,
    required this.workDirPath,
  });

  final SendPort sendPort;
  final List<String> inputPaths;
  final String outputPath;
  final String workDirPath;
}

class _MergeProgressMsg {
  const _MergeProgressMsg(this.progress, this.stage, this.fileName);
  final double progress;
  final MergeStage stage;
  final String? fileName;
}

class _MergeDoneMsg {
  const _MergeDoneMsg(this.report);
  final MergeReport report;
}

class _MergeErrorMsg {
  const _MergeErrorMsg(this.message);
  final String message;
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

Future<void> _mergeIsolateEntry(_MergeRequest request) async {
  try {
    final engine = JwMergeEngine(
      onProgress: (progress, stage, fileName) =>
          request.sendPort.send(_MergeProgressMsg(progress, stage, fileName)),
    );
    final report = await engine.merge(
      inputPaths: request.inputPaths,
      outputPath: request.outputPath,
      workDir: Directory(request.workDirPath),
    );
    request.sendPort.send(_MergeDoneMsg(report));
  } on Object catch (e) {
    request.sendPort.send(_MergeErrorMsg(friendlyMergeError(e)));
  }
}

/// Translates whatever the merge engine throws into a short, human message
/// with no internal file paths or exception class names - QA correctly
/// flagged that a raw `FormatException: ... /data/user/0/...` looks
/// unfinished and gives the user nothing actionable. The engine's own
/// exception text is still useful for *us*, so nothing here changes what
/// gets thrown - only what the UI shows.
@visibleForTesting
String friendlyMergeError(Object error) {
  if (error is NewerSchemaException) return error.userMessage;
  final text = error.toString();
  if (text.contains('Not a valid .jwlibrary (ZIP) file') ||
      text.contains('Archive contained no files')) {
    return "One of your files isn't a valid JW Library backup. Remove it "
        'and try again.';
  }
  if (text.contains('No userData.db found')) {
    return "One of your files doesn't look like a JW Library backup - it's "
        'missing its database. Remove it and try again.';
  }
  return 'Something went wrong while merging your backups. Your original '
      'files were not changed - please try again.';
}
