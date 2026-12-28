import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';

/// When a backup was last changed and which device made it, as stated inside
/// the backup.
class BackupDetails {
  const BackupDetails({this.date, this.deviceName});

  /// Reads the details from the manifest in [bytes], a whole `.jwlibrary`
  /// file. Never throws: anything missing or damaged is left null, and the
  /// merge explains a file it can't use.
  ///
  /// The file's own date is not a substitute on phones. The picker hands the
  /// app a fresh copy, stamped with the moment it was picked.
  factory BackupDetails.read(Uint8List bytes) {
    try {
      final entry = ZipDecoder().decodeBytes(bytes).findFile('manifest.json');
      // No real manifest is near this size.
      if (entry == null || entry.size > 1024 * 1024) {
        return const BackupDetails();
      }
      final manifest = json.decode(utf8.decode(entry.content));
      final about = (manifest as Map<String, dynamic>)['userDataBackup'];
      if (about is! Map<String, dynamic>) return const BackupDetails();
      final date = about['lastModifiedDate'];
      final device = about['deviceName'];
      return BackupDetails(
        date: date is String ? DateTime.tryParse(date) : null,
        deviceName:
            device is String && device.trim().isNotEmpty ? device.trim() : null,
      );
    } on Object {
      return const BackupDetails();
    }
  }

  final DateTime? date;
  final String? deviceName;
}
