/// What happens around a merge: the private copies it leaves, a failed save,
/// cancelling, and backups that arrive from another app.
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:jw_fusion/infrastructure/platform/backup_io.dart';
import 'package:jw_fusion/infrastructure/platform/work_folder.dart';
import 'package:jw_fusion/l10n/app_localizations_en.dart';
import 'package:jw_fusion/presentation/state/merge_controller.dart';
import 'package:path/path.dart' as p;

import 'support/backup_fixture.dart';

class _Io extends BackupIo {
  _Io(this.temp);

  final Directory temp;
  final List<String> discarded = <String>[];
  Future<String?> Function(String path) save = (path) async => 'saved';

  @override
  Future<Directory> workDirectory() => temp.createTemp('work_');

  @override
  Future<void> discardCopy(String path) async => discarded.add(path);

  @override
  Future<String?> saveMergedFile(String path, String name, String title) =>
      save(path);
}

void main() {
  late Directory backups, temp;
  late _Io io;
  late MergeController controller;
  final l10n = AppLocalizationsEn();

  setUp(() async {
    backups = await Directory.systemTemp.createTemp('jwf_backups_');
    temp = await Directory.systemTemp.createTemp('jwf_temp_');
    io = _Io(temp);
    controller = MergeController(io: io);
  });

  tearDown(() async {
    controller.dispose();
    await backups.delete(recursive: true);
    await temp.delete(recursive: true);
  });

  Future<List<String>> twoBackups() async => [
        for (final name in ['a', 'b'])
          (await BackupFixture(backups, name,
                      lastModified: '2026-01-01T00:00:00Z').build((db) => insert(
                  db, 'Note', <String, Object?>{'NoteId': 1, 'Guid': name})))
              .path,
      ];

  /// Deleting happens after the screen has moved on.
  Future<void> expectNothingLeft() async {
    for (var i = 0; i < 100 && temp.listSync().isNotEmpty; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 20));
    }
    expect(temp.listSync(), isEmpty);
  }

  test('a failed save says so and keeps the merged backup', () async {
    await controller.addDroppedPaths(await twoBackups());
    await controller.startMerge();
    expect(controller.phase, MergePhase.success);
    expect(controller.report!.totalNotes, 2);

    io.save = (_) async => throw const FileSystemException('disk full');
    await controller.saveResult();
    expect(controller.saveFailed, isTrue);
    expect(controller.savedPath, isNull);
    expect(controller.phase, MergePhase.success);

    var size = 0;
    io.save = (path) async {
      size = File(path).lengthSync();
      return 'saved';
    };
    await controller.saveResult();
    expect(controller.saveFailed, isFalse);
    expect(controller.savedPath, 'saved');
    expect(size, greaterThan(0));
  });

  test('a new merge deletes the merged file and the picked copies', () async {
    final paths = await twoBackups();
    await controller.addDroppedPaths(paths);
    await controller.startMerge();
    expect(temp.listSync(recursive: true).whereType<File>(), hasLength(1),
        reason: 'only the merged file, nothing unpacked');
    controller.reset();
    await expectNothingLeft();
    expect(io.discarded, paths);
  });

  test('cancel returns to the list at once and leaves nothing', () async {
    final paths = await twoBackups();
    await controller.addDroppedPaths(paths);
    var cancelled = false;
    controller.addListener(() {
      if (!cancelled && controller.progress > 0) {
        cancelled = true;
        controller.cancelMerge();
        expect(controller.phase, MergePhase.idle);
      }
    });
    await controller.startMerge();
    expect(cancelled, isTrue);
    expect(controller.phase, MergePhase.idle);
    expect(controller.selectedFiles, paths);
    await expectNothingLeft();

    // And it can be started again.
    await controller.startMerge();
    expect(controller.phase, MergePhase.success);
  });

  test('a damaged backup is named, and nothing is left', () async {
    final bad = File(p.join(backups.path, 'broken.jwlibrary'))
      ..writeAsBytesSync([0x50, 0x4B, 3, 4, 0, 0]);
    await controller
        .addDroppedPaths([(await twoBackups()).first, bad.path]);
    await controller.startMerge();
    expect(controller.phase, MergePhase.failure);
    expect(controller.errorMessage!(l10n),
        l10n.errorBadBackup('broken.jwlibrary'));
    expect(controller.errorDetail, isNot(contains(backups.path)));
    controller.retryAfterFailure();
    await expectNothingLeft();
    expect(controller.selectedFiles, hasLength(2));
  });

  test('says which files were not added', () async {
    final paths = await twoBackups();
    final photo = File(p.join(backups.path, 'photo.jpg'))
      ..writeAsStringSync('x');
    final text = File(p.join(backups.path, 'text.jwlibrary'))
      ..writeAsStringSync('hello');
    await controller
        .addDroppedPaths([paths.first, paths.first, photo.path, text.path]);
    expect(controller.takeNotices().map((notice) => notice(l10n)), [
      l10n.skippedType(1),
      l10n.skippedSame(1),
      l10n.skippedInvalid(1),
    ]);
    expect(controller.takeNotices(), isEmpty);
    expect(controller.selectedFiles, [paths.first]);
  });

  test('a shared backup never pushes out a result that is not saved',
      () async {
    final paths = await twoBackups();
    // Whatever the other app called it.
    final renamed = await File(paths[1])
        .copy(p.join(backups.path, 'attachment'));
    await controller.receive([paths[0]]);
    await controller.receive([renamed.path]);
    expect(controller.selectedFiles, [paths[0], renamed.path]);

    await controller.startMerge();
    await controller.receive([paths[1]]);
    expect(controller.phase, MergePhase.success);
    expect(controller.takeNotices().single(l10n), l10n.receivedBusy);
    expect(io.discarded, [paths[1]]);

    await controller.saveResult();
    await controller.receive([paths[1]]);
    expect(controller.phase, MergePhase.idle);
    expect(controller.selectedFiles, [paths[1]]);
  });

  test('the next start deletes leftovers, but nothing in use', () async {
    final crashed = Directory(p.join(temp.path, 'jw_fusion', '1_2'))
      ..createSync(recursive: true);
    File(p.join(crashed.path, 'userData.db')).writeAsStringSync('x');
    File('${crashed.path}.lock').createSync();
    final old = DateTime.now().subtract(const Duration(hours: 2));
    final before = File(p.join(temp.path, 'JWFusion_merged_2026-01-01.jwlibrary'))
      ..writeAsStringSync('x')
      ..setLastModifiedSync(old);
    final recent =
        File(p.join(temp.path, 'JWFusion_merged_2026-01-02.jwlibrary'))
          ..writeAsStringSync('x');
    final other = File(p.join(temp.path, 'other.txt'))
      ..writeAsStringSync('x')
      ..setLastModifiedSync(old);
    // A second window of the app holds this lock.
    final open = Directory(p.join(temp.path, 'jw_fusion', '3_4'))
      ..createSync();
    final holder = await Process.start('python3', [
      '-c',
      'import fcntl,sys\n'
          'f=open(sys.argv[1],"w")\n'
          'fcntl.lockf(f,fcntl.LOCK_EX)\n'
          'print("locked",flush=True)\n'
          'sys.stdin.read()',
      '${open.path}.lock',
    ]);
    addTearDown(holder.kill);
    await holder.stdout.first;

    final folder = WorkFolder(temp);
    addTearDown(folder.close);
    final mine = await folder.open();
    expect(mine.existsSync(), isTrue);
    expect(crashed.existsSync(), isFalse);
    expect(File('${crashed.path}.lock').existsSync(), isFalse);
    expect(before.existsSync(), isFalse);
    expect(recent.existsSync(), isTrue);
    expect(other.existsSync(), isTrue);
    expect(open.existsSync(), isTrue);
    expect((await folder.open()).path, mine.path);
  }, testOn: 'linux');
}
