/// Finding, telling apart and passing on backups: the details shown for each
/// file, the "Can't find your backup?" help and the steps after saving.
library;

import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jw_fusion/domain/merge/merge_report.dart';
import 'package:jw_fusion/infrastructure/archive/backup_details.dart';
import 'package:jw_fusion/infrastructure/platform/share_backup.dart';
import 'package:jw_fusion/presentation/screens/dashboard_screen.dart';
import 'package:jw_fusion/presentation/screens/explore_screen.dart';
import 'package:jw_fusion/presentation/screens/result_view.dart';
import 'package:jw_fusion/presentation/state/merge_controller.dart';
import 'package:jw_fusion/presentation/widgets/find_backup_help.dart';
import 'package:path/path.dart' as p;
import 'package:url_launcher_platform_interface/link.dart';
import 'package:url_launcher_platform_interface/url_launcher_platform_interface.dart';

Uint8List _zip(String name, String content) {
  final bytes = utf8.encode(content);
  return Uint8List.fromList(ZipEncoder()
      .encode(Archive()..addFile(ArchiveFile(name, bytes.length, bytes))));
}

Uint8List _backup(String date, String device) => _zip(
    'manifest.json',
    json.encode({
      'userDataBackup': {'lastModifiedDate': date, 'deviceName': device}
    }));

class _FakeLauncher extends UrlLauncherPlatform {
  final List<String> opened = <String>[];

  @override
  LinkDelegate? get linkDelegate => null;

  @override
  Future<bool> launchUrl(String url, LaunchOptions options) async {
    opened.add(url);
    return true;
  }
}

void main() {
  final messenger =
      TestWidgetsFlutterBinding.ensureInitialized().defaultBinaryMessenger;

  group('BackupDetails', () {
    test('reads the date and device inside the backup', () {
      final details =
          BackupDetails.read(_backup('2026-03-18T18:13:44+00:00', ' Tablet '));
      expect(details.date, DateTime.utc(2026, 3, 18, 18, 13, 44));
      expect(details.deviceName, 'Tablet');
    });

    test('leaves out what is missing or damaged, without throwing', () {
      for (final bytes in [
        Uint8List.fromList([0x50, 0x4B, 3, 4]),
        _zip('userData.db', 'x'),
        _zip('manifest.json', 'not json'),
        _zip('manifest.json', '[]'),
        _zip('manifest.json', '{"userDataBackup": 1}'),
        _backup('yesterday', ' '),
      ]) {
        final details = BackupDetails.read(bytes);
        expect(details.date, isNull);
        expect(details.deviceName, isNull);
      }
    });
  });

  testWidgets('the list goes by the date inside each backup, not the file',
      (tester) async {
    final controller = MergeController();
    await tester.runAsync(() async {
      final dir = await Directory.systemTemp.createTemp('jwf_details');
      addTearDown(() => dir.deleteSync(recursive: true));
      final phone = File(p.join(dir.path, 'phone.jwlibrary'))
        ..writeAsBytesSync(_backup('2026-06-15T12:00:00Z', 'My Phone'));
      final tablet = File(p.join(dir.path, 'tablet.jwlibrary'))
        ..writeAsBytesSync(_backup('2026-02-10T12:00:00Z', 'My Tablet'));
      // The older backup is the file written last, like a fresh picker copy.
      phone.setLastModifiedSync(DateTime(2026, 7));
      tablet.setLastModifiedSync(DateTime(2026, 8));
      await controller.addDroppedPaths([tablet.path, phone.path]);
    });
    await tester
        .pumpWidget(MaterialApp(home: DashboardScreen(controller: controller)));

    expect(find.text('Jun 15, 2026 \u00b7 My Phone'), findsOneWidget);
    expect(find.text('Feb 10, 2026 \u00b7 My Tablet'), findsOneWidget);
    final newest = find.ancestor(
        of: find.text('Newest'), matching: find.byType(ListTile));
    expect(find.descendant(of: newest, matching: find.text('phone.jwlibrary')),
        findsOneWidget);
  });

  testWidgets('the help opens, fits a small phone with large text, and closes',
      (tester) async {
    tester.view
      ..physicalSize = const Size(320, 568)
      ..devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpWidget(const MaterialApp(
        home: Scaffold(body: FindBackupHelp(isMobile: true))));

    await tester.tap(find.text("Can't find your backup?"));
    await tester.pumpAndSettle();
    expect(find.text('Find your backup'), findsOneWidget);
    await tester.ensureVisible(find.text('OK'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    expect(find.text('Find your backup'), findsNothing);
  });

  testWidgets('Merge stays in view with files added', (tester) async {
    addTearDown(tester.view.reset);
    tester.view.devicePixelRatio = 1;
    // The Windows app's starting size, where two backups show in full, then
    // a phone held sideways.
    for (final size in const [Size(1264, 681), Size(740, 340)]) {
      tester.view.physicalSize = size;
      final controller = MergeController();
      controller.selectedFiles
          .addAll(['a.jwlibrary', 'b.jwlibrary', 'c.jwlibrary']);
      await tester.pumpWidget(MaterialApp(
          home: DashboardScreen(key: UniqueKey(), controller: controller)));
      expect(find.text('Merge 3 backups').hitTestable(), findsOneWidget);
      if (size.height > 600) {
        expect(find.text('b.jwlibrary').hitTestable(), findsOneWidget);
      }
      await tester.ensureVisible(find.text('c.jwlibrary'));
      await tester.pumpAndSettle();
      expect(find.text('c.jwlibrary').hitTestable(), findsOneWidget);
    }
  });

  testWidgets('the add card shrinks once there are files, and still adds more',
      (tester) async {
    final controller = MergeController();
    await tester
        .pumpWidget(MaterialApp(home: DashboardScreen(controller: controller)));
    final card = find.ancestor(
        of: find.byIcon(Icons.add_circle_outline),
        matching: find.byType(InkWell));
    final full = tester.getSize(card).height;

    controller
      ..selectedFiles.add('a.jwlibrary')
      ..notifyListeners();
    await tester.pump();
    expect(find.text('Add more backup files'), findsOneWidget);
    expect(tester.getSize(card).height, lessThan(full / 2));
    expect(tester.widget<InkWell>(card).onTap, isNotNull);

    controller.removeFile('a.jwlibrary');
    await tester.pump();
    expect(tester.getSize(card).height, full);
  });

  testWidgets('screen readers hear the big file cards as buttons',
      (tester) async {
    final semantics = tester.ensureSemantics();
    await tester.pumpWidget(const MaterialApp(home: DashboardScreen()));
    expect(tester.getSemantics(find.text('.jwlibrary files')),
        isSemantics(isButton: true, hasTapAction: true));
    await tester.pumpWidget(const MaterialApp(home: ExploreScreen()));
    expect(tester.getSemantics(find.text('.jwlibrary files')),
        isSemantics(isButton: true, hasTapAction: true));
    semantics.dispose();
  });

  testWidgets('Explore still fits a phone held sideways', (tester) async {
    tester.view
      ..physicalSize = const Size(640, 320)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const MaterialApp(home: ExploreScreen()));
    await tester.ensureVisible(find.text("Can't find your backup?"));
  });

  testWidgets('the next steps show only once the backup is saved',
      (tester) async {
    final controller = MergeController();
    await tester.pumpWidget(MaterialApp(
      home: DashboardScreen(controller: controller, requestReview: () async {}),
    ));
    controller
      ..phase = MergePhase.success
      ..report = (MergeReport()..integrityOk = true)
      ..notifyListeners();
    await tester.pump();
    expect(find.text('What to do next'), findsNothing);

    controller
      ..savedPath = 'merged.jwlibrary'
      ..notifyListeners();
    await tester.pump();
    expect(find.text('What to do next'), findsOneWidget);
  });

  testWidgets('says so when sharing does not open', (tester) async {
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(body: NextSteps(onShare: () async => false)),
    ));
    await tester.tap(find.text('Send to another device'));
    await tester.pump();
    expect(find.textContaining("Sharing didn't open"), findsOneWidget);
  });

  test('sharing hands over the path, and reports a failure', () async {
    addTearDown(() => messenger.setMockMethodCallHandler(shareChannel, null));
    MethodCall? received;
    messenger.setMockMethodCallHandler(shareChannel, (call) async {
      received = call;
      return null;
    });
    expect(await shareBackup('/x/merged.jwlibrary'), isTrue);
    expect(received!.method, 'shareFile');
    expect(received!.arguments, {'path': '/x/merged.jwlibrary'});

    messenger.setMockMethodCallHandler(
        shareChannel, (call) async => throw PlatformException(code: 'boom'));
    expect(await shareBackup('/x/merged.jwlibrary'), isFalse);
  });

  test('a comma without a space never reaches Explorer, which misreads it',
      () async {
    final original = UrlLauncherPlatform.instance;
    addTearDown(() => UrlLauncherPlatform.instance = original);
    final launcher = _FakeLauncher();
    UrlLauncherPlatform.instance = launcher;
    final started = <List<String>>[];
    Future<void> show(String path) => showInFolder(path,
        start: (executable, arguments) async => started.add(arguments));

    await show(r'C:\Test, backups\merged.jwlibrary');
    expect(started, [
      ['/select,', r'C:\Test, backups\merged.jwlibrary']
    ]);
    expect(launcher.opened, isEmpty);

    await show(r'C:\comma,only\merged.jwlibrary');
    expect(started, hasLength(1));
    expect(launcher.opened, ['file:///C:/comma,only/']);
  });
}
