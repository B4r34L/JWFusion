/// The Google Play review card: requested once ever, only on Android, and
/// only after a good merge has been saved.
library;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jw_fusion/domain/merge/merge_report.dart';
import 'package:jw_fusion/domain/settings/app_settings.dart';
import 'package:jw_fusion/infrastructure/platform/play_review.dart';
import 'package:jw_fusion/presentation/screens/dashboard_screen.dart';
import 'package:jw_fusion/presentation/state/merge_controller.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  final messenger =
      TestWidgetsFlutterBinding.ensureInitialized().defaultBinaryMessenger;
  late List<String> calls;

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    AppSettings.instance.hasShownRatePrompt = false;
    calls = <String>[];
    messenger.setMockMethodCallHandler(playReviewChannel, (call) async {
      calls.add(call.method);
      return null;
    });
  });

  tearDown(() {
    messenger.setMockMethodCallHandler(playReviewChannel, null);
    AppSettings.instance.hasShownRatePrompt = false;
  });

  group('maybeRequestPlayReview', () {
    test('asks once, then never again', () async {
      await maybeRequestPlayReview(isAndroid: true);
      await maybeRequestPlayReview(isAndroid: true);

      expect(calls, <String>['requestReview']);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getBool('hasShownRatePrompt'), isTrue);
    });

    test('does nothing for someone who saw the old rate dialog', () async {
      AppSettings.instance.hasShownRatePrompt = true;
      await maybeRequestPlayReview(isAndroid: true);
      expect(calls, isEmpty);
    });

    test('does nothing outside Android, and keeps the one chance', () async {
      await maybeRequestPlayReview(isAndroid: false);
      expect(calls, isEmpty);
      expect(AppSettings.instance.hasShownRatePrompt, isFalse);
    });

    test('a failure on the Android side is silent', () async {
      messenger.setMockMethodCallHandler(playReviewChannel,
          (call) async => throw PlatformException(code: 'boom'));
      await maybeRequestPlayReview(isAndroid: true);
    });
  });

  testWidgets('dashboard asks after the save, not when the merge finishes',
      (tester) async {
    final controller = MergeController();
    var requests = 0;
    await tester.pumpWidget(MaterialApp(
      home: DashboardScreen(
        controller: controller,
        requestReview: () async => requests++,
      ),
    ));

    // A merge that failed its integrity check also lands on this phase.
    controller
      ..phase = MergePhase.success
      ..report = (MergeReport()..integrityOk = false)
      ..notifyListeners();
    await tester.pump();
    expect(requests, 0);

    controller
      ..report = (MergeReport()..integrityOk = true)
      ..notifyListeners();
    await tester.pump();
    expect(requests, 0);

    controller
      ..savedPath = 'merged.jwlibrary'
      ..notifyListeners();
    await tester.pump();
    expect(requests, 1);
    // No dialog of ours in front of Google's card.
    expect(find.byType(Dialog), findsNothing);
  });
}
