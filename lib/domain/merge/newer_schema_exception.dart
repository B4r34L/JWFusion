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

  /// What the user sees. A new JW Library release can put many people here
  /// at once, so it says what happened, that a fix is on its way, and what
  /// to do meanwhile.
  String get userMessage =>
      '"$fileName" comes from a newer version of JW Library than this '
      'version of JW Fusion supports. The merge was stopped so that nothing '
      'gets lost. A JW Fusion update that supports it is coming. Keep your '
      'backups, update JW Fusion when it is available, then merge again.';
}
