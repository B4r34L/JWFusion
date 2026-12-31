import 'dart:io';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;

/// This run of the app's own folder for unpacked backups and merged files,
/// inside the system's temporary folder.
///
/// Those are people's private notes, so none may stay behind. Each merge
/// deletes its own; whatever a crash or a closed window left is deleted the
/// next time the app opens. On Windows the app can be open twice, so each run
/// holds a lock on its folder, and only folders without one are deleted.
class WorkFolder {
  WorkFolder(this._temp);

  final Directory _temp;
  Future<Directory>? _mine;
  // Kept open for as long as the app runs: closing it gives up the lock.
  RandomAccessFile? _lock;

  /// The folder. The first call makes it, and deletes old leftovers.
  Future<Directory> open() async {
    try {
      return await (_mine ??= _open());
    } on Object {
      _mine = null; // a full disk, for example: the next merge tries again
      rethrow;
    }
  }

  Future<Directory> _open() async {
    final all = Directory(p.join(_temp.path, 'jw_fusion'));
    await all.create(recursive: true);
    await _deleteLeftovers(all);
    final name = '${pid}_${Random().nextInt(1 << 32)}';
    try {
      final lock = await File(p.join(all.path, '$name.lock'))
          .open(mode: FileMode.write);
      _lock = await lock.lock(FileLock.exclusive);
    } on FileSystemException {
      // Without locks a second window could delete this folder, which only
      // makes a merge there fail.
    }
    return Directory(p.join(all.path, name)).create();
  }

  Future<void> _deleteLeftovers(Directory all) async {
    try {
      await for (final entry in all.list()) {
        if (entry is! Directory) continue;
        final lockFile = File('${entry.path}.lock');
        if (lockFile.existsSync() && !await _isFree(lockFile)) continue;
        await deleteQuietly(entry);
        await deleteQuietly(lockFile);
      }
      // What versions up to 0.4.2 left, and copies made for sharing. An hour
      // old, so nothing is taken from under another program using it.
      final hourAgo = DateTime.now().subtract(const Duration(hours: 1));
      await for (final entry in _temp.list(followLinks: false)) {
        final name = p.basename(entry.path);
        final ours = switch (entry) {
          Directory() => RegExp(r'^jwfusion_(explore_)?\d+$').hasMatch(name) ||
              (Platform.isAndroid && name == 'share'),
          File() => RegExp(r'^JWFusion_merged_[\d-]+\.jwlibrary$')
              .hasMatch(name),
          _ => false,
        };
        if (ours && (await entry.stat()).modified.isBefore(hourAgo)) {
          await deleteQuietly(entry);
        }
      }
    } on FileSystemException {
      // Leftovers must never keep the app from working.
    }
  }

  static Future<bool> _isFree(File lockFile) async {
    try {
      final file = await lockFile.open(mode: FileMode.append);
      try {
        await file.lock(FileLock.exclusive);
        return true;
      } finally {
        await file.close();
      }
    } on FileSystemException {
      return false;
    }
  }

  /// Gives up the lock, as closing the app does.
  @visibleForTesting
  Future<void> close() async => _lock?.close();
}

/// Deletes [entry] if it is there and nothing holds on to it.
Future<void> deleteQuietly(FileSystemEntity entry) async {
  try {
    if (await entry.exists()) await entry.delete(recursive: true);
  } on FileSystemException {
    // The next start tries again.
  }
}
