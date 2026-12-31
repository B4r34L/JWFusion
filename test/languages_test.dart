/// Every screen in every language, on a small phone with the largest text.
/// A layout that doesn't fit fails its test.
library;

import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jw_fusion/domain/explore/note_entry.dart';
import 'package:jw_fusion/domain/merge/merge_report.dart';
import 'package:jw_fusion/domain/settings/app_settings.dart';
import 'package:jw_fusion/l10n/l10n.dart';
import 'package:jw_fusion/main.dart';
import 'package:jw_fusion/presentation/screens/dashboard_screen.dart';
import 'package:jw_fusion/presentation/screens/explore_screen.dart';
import 'package:jw_fusion/presentation/screens/how_it_works_screen.dart';
import 'package:jw_fusion/presentation/screens/settings_screen.dart';
import 'package:jw_fusion/presentation/state/explore_controller.dart';
import 'package:jw_fusion/presentation/state/merge_controller.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('every text is translated, with the same blanks', () {
    Map<String, dynamic> texts(String code) =>
        json.decode(File('lib/l10n/app_$code.arb').readAsStringSync())
            as Map<String, dynamic>;
    // The parts around plurals differ, so compare only the names.
    Set<String> blanks(String text) =>
        {for (final m in RegExp(r'\{(\w+)[,}]').allMatches(text)) m[1]!};
    final english = texts('en')..removeWhere((key, _) => key.startsWith('@'));
    for (final code in ['es', 'pt']) {
      final translated = texts(code)..remove('@@locale');
      expect(translated.keys, unorderedEquals(english.keys));
      for (final MapEntry(:key, :value) in english.entries) {
        final text = translated[key] as String;
        expect(text, isNotEmpty, reason: '$code $key');
        expect(blanks(text), blanks(value as String), reason: '$code $key');
        expect('*'.allMatches(text).length, '*'.allMatches(value).length,
            reason: 'bold marks, $code $key');
      }
    }
  });

  testWidgets('the language follows the device, until one is chosen',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    tester.platformDispatcher.localesTestValue = const [Locale('es', 'MX')];
    addTearDown(tester.platformDispatcher.clearLocalesTestValue);
    addTearDown(() => AppSettings.instance.language = null);
    await tester.pumpWidget(const JwFusionApp());
    await tester.pumpAndSettle();
    expect(find.text('Agrega 2 más para combinar'), findsOneWidget);

    await tester.tap(find.byIcon(Icons.settings_outlined));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('Português'), 200);
    await tester.ensureVisible(find.text('Português'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Português'));
    await tester.pumpAndSettle();
    expect(find.text('Configurações'), findsOneWidget);
    expect((await SharedPreferences.getInstance()).getString('language'), 'pt');
  });

  for (final locale in AppLocalizations.supportedLocales) {
    testWidgets('large text fits in ${locale.languageCode}', (tester) async {
      tester.view
        ..physicalSize = const Size(320, 568)
        ..devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

      Future<void> show(Widget screen) async {
        await tester.pumpWidget(MaterialApp(
          key: UniqueKey(),
          locale: locale,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: screen,
        ));
        await tester.pump();
        // Walk to the end, so that lazy lists build everything.
        final scroll = find.byType(Scrollable).last;
        await tester.drag(scroll, const Offset(0, -4000),
            warnIfMissed: false);
        await tester.pump();
      }

      final report = MergeReport()
        ..integrityOk = true
        ..totalNotes = 1234
        ..totalHighlights = 5678
        ..warnings.add('detail');
      for (final category in MergeCategory.values) {
        for (final table in category.tables) {
          report.counts(table)
            ..added = 1200
            ..updated = 34;
        }
      }
      for (final kind in MergeNotice.values) {
        report
          ..notice(kind, 'a')
          ..notice(kind, 'b');
      }
      final states = <MergeController Function()>[
        MergeController.new,
        () => MergeController()
          ..selectedFiles.addAll(['one.jwlibrary', 'two.jwlibrary']),
        () => MergeController()
          ..phase = MergePhase.processing
          ..progress = 1,
        () => MergeController()
          ..phase = MergePhase.failure
          ..errorDetail = 'detail'
          ..errorMessage = (l10n) => l10n.errorNewer('one.jwlibrary'),
        () => MergeController()
          ..phase = MergePhase.success
          ..saveFailed = true
          ..report = report,
        () => MergeController()
          ..phase = MergePhase.success
          ..savedPath = 'merged.jwlibrary'
          ..report = report,
      ];
      for (final state in states) {
        await show(DashboardScreen(
            controller: state(), requestReview: () async {}));
      }
      await show(const SettingsScreen());
      await show(const HowItWorksScreen());
      await show(const ExploreScreen());
      await show(ExploreScreen(
          controller: ExploreController()
            ..phase = ExplorePhase.loaded
            ..sourceFileName = 'one.jwlibrary'
            ..allNotes = [
              NoteEntry(
                  title: 'Title',
                  content: 'words ' * 60,
                  tags: const ['Faith'],
                  reference: '1 John 4'),
            ]));
    });
  }
}
