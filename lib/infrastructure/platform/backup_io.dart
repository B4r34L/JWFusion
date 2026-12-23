import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';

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

/// Platform adapter for picking backup files, providing scratch space, and
/// saving the merged result. Keeps every platform difference out of the
/// domain layer and the UI.
class BackupIo {
  const BackupIo();

  /// Lets the user pick one or more `.jwlibrary` files.
  /// Returns absolute paths (empty list if the user cancelled).
  Future<List<String>> pickBackupFiles() async {
    // file_picker 12.x: static API. `allowMultiple` is passed explicitly
    // rather than relied on as a default - QA found users were only ever
    // able to add one file per picker session, so whatever this build's
    // beta version of file_picker actually defaults to, it wasn't this.
    FilePickerResult? result;
    if (Platform.isAndroid || Platform.isIOS) {
      // Mobile pickers filter by MIME type; the .jwlibrary extension has no
      // registered MIME type, so show all files rather than none.
      result = await FilePicker.pickFiles(
        type: FileType.any,
        allowMultiple: true,
        dialogTitle: 'Choose your backup files',
      );
    } else {
      result = await FilePicker.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['jwlibrary'],
        allowMultiple: true,
        dialogTitle: 'Choose your backup files',
      );
    }
    if (result == null) return const [];
    return result.paths
        .whereType<String>()
        .where(isAcceptedBackupPath)
        .toList();
  }

  /// Temp directory for extraction and the intermediate merged file.
  /// Uses the app cache directory, which maps to the internal app cache on
  /// Android and the user temp directory on desktop.
  Future<Directory> workDirectory() => getTemporaryDirectory();

  /// Asks the user where to save [mergedTempPath] and writes it there.
  /// Returns the destination the user chose, or null if they cancelled.
  Future<String?> saveMergedFile(
      String mergedTempPath, String suggestedName) async {
    // file_picker 12.x requires `bytes` on every platform and writes the
    // file itself (SAF on mobile, direct write on desktop).
    final bytes = await File(mergedTempPath).readAsBytes();
    if (Platform.isAndroid) {
      // file_picker 12.0.0-beta.7's Android saveFile ignores
      // type/allowedExtensions and sets the SAF intent type from
      // content-sniffing the bytes - a backup sniffs as application/zip,
      // so SAF appends .zip and the plugin renames the result to
      // `...jwlibrary.zip.jwlibrary` (confirmed on-device Dec 2026).
      // Bypass it: MainActivity runs ACTION_CREATE_DOCUMENT with
      // application/octet-stream, which has no registered extension, so
      // the suggested name is kept exactly. Returns the document URI,
      // or null if the user cancelled.
      const channel = MethodChannel('com.b4r34l.jwfusion/save_file');
      return channel.invokeMethod<String>('saveFile', {
        'fileName': suggestedName,
        'bytes': bytes,
      });
    }
    if (Platform.isIOS) {
      return FilePicker.saveFile(
        fileName: suggestedName,
        type: FileType.custom,
        allowedExtensions: const ['jwlibrary'],
        bytes: bytes,
        dialogTitle: 'Save your merged backup',
      );
    }
    final target = await FilePicker.saveFile(
      fileName: suggestedName,
      type: FileType.custom,
      allowedExtensions: ['jwlibrary'],
      bytes: bytes,
      dialogTitle: 'Save your merged backup',
    );
    if (target == null) return null;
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
}
