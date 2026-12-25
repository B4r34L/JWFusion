import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jw_fusion/presentation/screens/settings_screen.dart';

void main() {
  final pubspecVersion = RegExp(r'^version:\s*([\d.]+)\+(\d+)', multiLine: true)
      .firstMatch(File('pubspec.yaml').readAsStringSync())!;

  // The app reads its version from the build, but Inno Setup's is typed in.
  test('Windows installer version matches pubspec.yaml', () {
    final script =
        File('windows/installer/jwfusion_installer.iss').readAsStringSync();
    expect(script,
        contains('#define MyAppVersion "${pubspecVersion.group(1)}"'));
  });

  testWidgets('Settings shows the version and copies it on tap',
      (tester) async {
    String? copied;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') {
        copied = (call.arguments as Map)['text'] as String?;
      }
      return null;
    });
    addTearDown(() => tester.binding.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, null));

    await tester.pumpWidget(const MaterialApp(home: SettingsScreen()));
    await tester.tap(find.text('Version ${pubspecVersion.group(1)}'));
    await tester.pump();

    expect(
        copied,
        'JW Fusion ${pubspecVersion.group(1)} '
        '(build ${pubspecVersion.group(2)})');
    expect(find.text('Version copied'), findsOneWidget);
  });
}
