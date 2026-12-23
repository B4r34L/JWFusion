import 'package:flutter_test/flutter_test.dart';
import 'package:jw_fusion/infrastructure/platform/backup_io.dart';

void main() {
  group('isAcceptedBackupPath', () {
    test('accepts a normal backup name', () {
      expect(isAcceptedBackupPath('/x/JWFusion_merged_2026-12-23.jwlibrary'),
          isTrue);
      expect(isAcceptedBackupPath('UserDataBackup.JWLIBRARY'), isTrue);
    });

    test('accepts double-extension names from older Android saves', () {
      expect(
          isAcceptedBackupPath(
              'JWFusion_merged_2026-12-23.jwlibrary.zip.jwlibrary'),
          isTrue);
      expect(isAcceptedBackupPath('JWFusion_merged_2026-12-23.jwlibrary.zip'),
          isTrue);
    });

    test('accepts plain .zip (Android picker cache-name case)', () {
      expect(isAcceptedBackupPath('/cache/file_picker/1234.zip'), isTrue);
    });

    test('rejects unrelated files', () {
      expect(isAcceptedBackupPath('notes.txt'), isFalse);
      expect(isAcceptedBackupPath('photo.jpg'), isFalse);
      expect(isAcceptedBackupPath('backup.jwlibrary.bak'), isFalse);
      expect(isAcceptedBackupPath('jwlibrary'), isFalse);
    });
  });
}
