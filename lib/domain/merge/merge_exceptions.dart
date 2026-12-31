/// Why a merge stopped, for the message people see. Anything else that goes
/// wrong surfaces as whatever was thrown.
library;

/// A backup that can't be read: damaged, or not from JW Library.
class BadBackupException extends FormatException {
  BadBackupException(this.fileName, super.message);

  final String fileName;
}

/// Thrown when a backup comes from a newer JW Library database schema than
/// this build has been verified against. Merging it could silently lose data
/// the new schema added, so the merge stops instead.
class NewerSchemaException extends FormatException {
  NewerSchemaException({
    required this.fileName,
    required int schemaVersion,
    required int maxSupported,
  }) : super('"$fileName" uses JW Library database schema version '
            '$schemaVersion, which is newer than this version of JW Fusion '
            'supports (up to $maxSupported).');

  final String fileName;
}

/// The person pressed Cancel.
class MergeCancelledException implements Exception {
  const MergeCancelledException();
}
