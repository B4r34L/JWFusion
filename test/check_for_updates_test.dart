/// The "Check for updates" button in Settings, and its Google Play version.
library;

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jw_fusion/infrastructure/platform/play_page.dart';
import 'package:jw_fusion/presentation/widgets/check_for_updates.dart';

void main() {
  Future<void> show(WidgetTester tester, Widget tile) =>
      tester.pumpWidget(MaterialApp(home: Scaffold(body: tile)));

  group('Check for updates (Windows)', () {
    Future<void> check(
        WidgetTester tester, Future<String?> Function() find_) async {
      await show(tester,
          CheckForUpdates(findUpdate: find_, openDownload: () async => true));
      await tester.tap(find.text('Check for updates'));
      await tester.pump();
    }

    testWidgets('does not go online until it is pressed', (tester) async {
      var checks = 0;
      await show(tester, CheckForUpdates(findUpdate: () async {
        checks++;
        return null;
      }));
      expect(checks, 0);
    });

    testWidgets('says when this is the latest version', (tester) async {
      final answer = Completer<String?>();
      var checks = 0;
      await check(tester, () {
        checks++;
        return answer.future;
      });
      expect(find.text('Checking...'), findsOneWidget);
      await tester.tap(find.text('Check for updates'));
      expect(checks, 1, reason: 'one check at a time');

      answer.complete(null);
      await tester.pump();
      expect(find.text("You're on the latest version."), findsOneWidget);
    });

    testWidgets('offers a newer version, and "Not now" brings the button back',
        (tester) async {
      await check(tester, () async => '0.4.4');
      await tester.pump();
      expect(find.textContaining('JW Fusion 0.4.4'), findsOneWidget);
      expect(find.text('Download update'), findsOneWidget);

      await tester.tap(find.text('Not now'));
      await tester.pump();
      expect(find.text('Check for updates'), findsOneWidget);
      expect(find.text("You're on the latest version."), findsNothing);
    });

    testWidgets('never says "latest" when it could not check', (tester) async {
      var online = false;
      await check(tester, () async => online ? null : throw 'offline');
      await tester.pump();
      expect(find.textContaining("Couldn't check"), findsOneWidget);
      expect(find.textContaining('latest'), findsNothing);

      online = true;
      await tester.tap(find.text('Check for updates'));
      await tester.pump();
      await tester.pump();
      expect(find.text("You're on the latest version."), findsOneWidget);
    });

    testWidgets('leaving Settings during a check is harmless', (tester) async {
      final answer = Completer<String?>();
      await check(tester, () => answer.future);
      await show(tester, const SizedBox());
      answer.complete('0.4.4');
      await tester.pump();
    });
  });

  group('Check on Google Play (Android)', () {
    void playAnswers(WidgetTester tester, Future<Object?> Function() answer,
        List<String> calls) {
      final messenger = tester.binding.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(playPageChannel, (call) {
        calls.add(call.method);
        return answer();
      });
      addTearDown(
          () => messenger.setMockMethodCallHandler(playPageChannel, null));
    }

    testWidgets('opens the Play page', (tester) async {
      final calls = <String>[];
      playAnswers(tester, () async => null, calls);
      await show(tester, const CheckOnGooglePlay());
      expect(calls, isEmpty);
      await tester.tap(find.text('Check on Google Play'));
      await tester.pump();
      expect(calls, ['openPlayPage']);
      expect(find.byType(SnackBar), findsNothing);
    });

    testWidgets('says what to do if nothing opened', (tester) async {
      playAnswers(
          tester, () => throw PlatformException(code: 'open_failed'), []);
      await show(tester, const CheckOnGooglePlay());
      await tester.tap(find.text('Check on Google Play'));
      await tester.pump();
      expect(find.textContaining('search for JW Fusion'), findsOneWidget);
    });
  });
}
