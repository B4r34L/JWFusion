import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import 'work_folder.dart';

/// Whether [path]'s name looks like a backup this app should try to open.
///
/// Accepts `.jwlibrary`, the double-extension names older Android saves
/// produced (`.jwlibrary.zip`, `.jwlibrary.zip.jwlibrary`), and plain
/// `.zip`: on Android the picker copies the chosen document to a cache
/// path whose extension comes from its MIME type, and a backup's bytes
/// sniff as ZIP, so a correctly named file can come back as `*.zip`.
/// Name tolerance is safe because content is validated downstream (ZIP
/// signature probe on merge add, full backup read in Explore) and invalid
/// files get a visible error instead of being silently dropped.
bool isAcceptedBackupPath(String path) {
  final lower = path.toLowerCase();
  return lower.endsWith('.jwlibrary') || lower.endsWith('.zip');
}

/// Picking backups, scratch space and saving files. Keeps every platform
/// difference out of the domain layer and the UI.
class BackupIo {
  const BackupIo();

  static final Future<WorkFolder> _workFolder =
      getTemporaryDirectory().then(WorkFolder.new);

  /// Phones give the app a copy of what was picked, not the file itself.
  static final bool _picksAreCopies = Platform.isAndroid || Platform.isIOS;

  // Phone pickers filter by MIME type, and .jwlibrary has none.
  static final FileType _type =
      _picksAreCopies ? FileType.any : FileType.custom;
  static final List<String>? _extensions =
      _picksAreCopies ? null : const ['jwlibrary'];

  /// Lets the user pick one or more backups. Empty if they cancelled.
  Future<List<String>> pickBackupFiles(String title) async {
    final files = await FilePicker.pickFiles(
        type: _type, allowedExtensions: _extensions, dialogTitle: title);
    return files.map((file) => file.path).whereType<String>().toList();
  }

  /// Lets the user pick one backup. Null if they cancelled.
  Future<String?> pickBackupFile(String title) async {
    final file = await FilePicker.pickFile(
        type: _type, allowedExtensions: _extensions, dialogTitle: title);
    return file?.path;
  }

  /// A new folder for one merge or one reading. The caller deletes it.
  Future<Directory> workDirectory() async =>
      (await (await _workFolder).open()).createTemp('work_');

  /// Deletes a picked or received backup that the app no longer needs, if
  /// [path] is the app's own copy. Never a file of the user's.
  Future<void> discardCopy(String path) async {
    if (!_picksAreCopies) return;
    final cache = (await getTemporaryDirectory()).path;
    if (p.isWithin(cache, path)) await deleteQuietly(File(path));
  }

  /// Asks the user where to save [mergedTempPath] and writes it there.
  /// Returns the destination the user chose, or null if they cancelled.
  Future<String?> saveMergedFile(
      String mergedTempPath, String suggestedName, String title) async {
    // file_picker requires `bytes` on every platform and writes the
    // file itself (SAF on mobile, direct write on desktop).
    final bytes = await File(mergedTempPath).readAsBytes();
    if (Platform.isAndroid) {
      // Do NOT use file_picker's saveFile here. The 12.0.0-beta.7 build
      // this app shipped with ignored type/allowedExtensions on Android
      // and set the SAF intent type by content-sniffing the bytes - a
      // backup sniffs as application/zip, so SAF appended .zip and the
      // plugin renamed the result to `...jwlibrary.zip.jwlibrary`
      // (confirmed on-device Dec 2026). Whether stable 13.x still does
      // this is unverified, so the bypass stays: MainActivity runs
      // ACTION_CREATE_DOCUMENT with application/octet-stream, which has
      // no registered extension, so the suggested name is kept exactly.
      // Returns the document URI, or null if the user cancelled.
      const channel = MethodChannel('com.b4r34l.jwfusion/save_file');
      return channel.invokeMethod<String>('saveFile', {
        'fileName': suggestedName,
        'bytes': bytes,
      });
    }
    // file_picker 13.x saveFile returns the saved file's Uri. The save
    // extension filter moved from the deprecated allowedExtensions
    // parameter into the per-platform options.
    final saved = await FilePicker.saveFile(
      fileName: suggestedName,
      bytes: bytes,
      dialogTitle: title,
      darwinOptions: const DarwinOptions(saveExtensions: ['jwlibrary']),
      windowsOptions: const WindowsOptions(saveExtensions: ['jwlibrary']),
      linuxOptions: const LinuxOptions(saveExtensions: ['jwlibrary']),
    );
    if (saved == null) return null;
    if (Platform.isIOS) {
      // iOS hands back a document URL, not a plain path we can copy to.
      return saved.scheme == 'file' ? saved.toFilePath() : saved.toString();
    }
    final target = saved.toFilePath();
    final destination =
        target.toLowerCase().endsWith('.jwlibrary') ? target : '$target.jwlibrary';
    // Belt and braces: if the plugin did not (fully) write the file at the
    // chosen location, copy the merged archive there ourselves.
    final destFile = File(destination);
    if (!destFile.existsSync() || destFile.lengthSync() != bytes.length) {
      await File(mergedTempPath).copy(destination);
    }
    return destination;
  }

  /// Asks where to save the notes in [bytes]. False if the user cancelled.
  /// Unlike a backup, these file types are known to Android, so the plugin
  /// keeps their names.
  Future<bool> saveNotes(
      Uint8List bytes, String suggestedName, String title) async {
    final extensions = [p.extension(suggestedName).substring(1)];
    return await FilePicker.saveFile(
          fileName: suggestedName,
          bytes: bytes,
          dialogTitle: title,
          darwinOptions: DarwinOptions(saveExtensions: extensions),
          windowsOptions: WindowsOptions(saveExtensions: extensions),
          linuxOptions: LinuxOptions(saveExtensions: extensions),
        ) !=
        null;
  }
}
