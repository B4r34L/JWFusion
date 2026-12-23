/// Archive-extraction safety tests (Phase 0).
///
/// `.jwlibrary` files are plain ZIPs and may come from another person, so
/// extraction must never write outside the target directory (zip-slip).
/// These tests pin the flattening behaviour of
/// `lib/infrastructure/archive/jwlibrary_archive.dart`: directory
/// components are stripped to the basename and the result is checked with
/// `p.isWithin` before writing.
library;

import 'dart:io';

import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jw_fusion/infrastructure/archive/jwlibrary_archive.dart';
import 'package:path/path.dart' as p;

void main() {
  late Directory tempDir;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('jwfusion_archive_test_');
  });

  tearDown(() async {
    if (tempDir.existsSync()) {
      await tempDir.delete(recursive: true);
    }
  });

  /// Builds a ZIP with the given entry names/contents and writes it to
  /// `tempDir/crafted.jwlibrary`.
  Future<File> craftedArchive(Map<String, String> entries) async {
    final archive = Archive();
    entries.forEach((name, content) {
      final bytes = content.codeUnits;
      archive.addFile(ArchiveFile(name, bytes.length, bytes));
    });
    final encoded = ZipEncoder().encode(archive);
    expect(encoded, isNotNull);
    final file = File(p.join(tempDir.path, 'crafted.jwlibrary'));
    await file.writeAsBytes(encoded!, flush: true);
    return file;
  }

  test('zip-slip entries are flattened into the target directory', () async {
    final archiveFile = await craftedArchive({
      '../../evil.txt': 'traversal',
      '../sibling.txt': 'parent',
      'sub/dir/nested.txt': 'nested',
      r'..\..\windows.txt': 'backslash traversal',
      'manifest.json': '{}',
    });
    final target = Directory(p.join(tempDir.path, 'extract'));

    final extracted =
        await const JwLibraryArchive().extract(archiveFile, target);

    // Every extracted path stays inside the target directory.
    final root = p.canonicalize(target.path);
    for (final path in extracted) {
      expect(p.isWithin(root, path), isTrue, reason: path);
    }
    expect(
      extracted.map(p.basename).toList()..sort(),
      ['evil.txt', 'manifest.json', 'nested.txt', 'sibling.txt', 'windows.txt'],
    );
    // Nothing was written outside the target directory.
    expect(File(p.join(tempDir.path, 'evil.txt')).existsSync(), isFalse);
    expect(File(p.join(tempDir.path, 'sibling.txt')).existsSync(), isFalse);
    expect(File(p.join(tempDir.path, 'windows.txt')).existsSync(), isFalse);
    expect(
      Directory(p.join(target.path, 'sub')).existsSync(),
      isFalse,
      reason: 'directory components are flattened, not recreated',
    );
    // Contents survive flattening.
    expect(
      await File(p.join(target.path, 'evil.txt')).readAsString(),
      'traversal',
    );
  });

  test('duplicate entry names are rejected (audit M1)', () async {
    final archive = Archive();
    for (final name in <String>['userData.db', 'sub/userData.db']) {
      final bytes = 'x'.codeUnits;
      archive.addFile(ArchiveFile(name, bytes.length, bytes));
    }
    final file = File(p.join(tempDir.path, 'dup.jwlibrary'));
    await file.writeAsBytes(ZipEncoder().encode(archive)!, flush: true);

    await expectLater(
      const JwLibraryArchive()
          .extract(file, Directory(p.join(tempDir.path, 'dup_out'))),
      throwsA(isA<FormatException>()),
    );
  });

  test('entry count and size limits are enforced (audit M1)', () async {
    final many = await craftedArchive(
        <String, String>{'a.txt': 'a', 'b.txt': 'b', 'c.txt': 'c'});
    await expectLater(
      const JwLibraryArchive(maxEntries: 2)
          .extract(many, Directory(p.join(tempDir.path, 'many_out'))),
      throwsA(isA<FormatException>()),
    );

    final big = await craftedArchive(
        <String, String>{'big.bin': 'x' * 100});
    await expectLater(
      const JwLibraryArchive(maxEntryBytes: 10)
          .extract(big, Directory(p.join(tempDir.path, 'big_out'))),
      throwsA(isA<FormatException>()),
    );
    await expectLater(
      const JwLibraryArchive(maxTotalBytes: 10)
          .extract(big, Directory(p.join(tempDir.path, 'total_out'))),
      throwsA(isA<FormatException>()),
    );
  });

  test('archive with no files is rejected', () async {
    final archiveFile = await craftedArchive({});
    final target = Directory(p.join(tempDir.path, 'extract_empty'));

    await expectLater(
      const JwLibraryArchive().extract(archiveFile, target),
      throwsA(isA<FormatException>()),
    );
  });
}
