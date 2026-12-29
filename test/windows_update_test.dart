/// The Windows "Update available" message: shown only when the website lists
/// a newer version, and silent whenever the check can't be made.
library;

import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jw_fusion/infrastructure/platform/windows_update.dart';
import 'package:jw_fusion/presentation/screens/dashboard_screen.dart';
import 'package:jw_fusion/presentation/state/merge_controller.dart';
import 'package:jw_fusion/presentation/widgets/update_card.dart';

void main() {
  test('versions are compared number by number', () {
    bool newer(String a, String b) => isNewerVersion(a, than: b);
    expect(newer('0.4.3', '0.4.2'), isTrue);
    expect(newer('0.10.0', '0.9.9'), isTrue);
    expect(newer('1.0', '0.9.9'), isTrue);
    expect(newer('0.4.2', '0.4.2'), isFalse);
    expect(newer('0.4.2.0', '0.4.2'), isFalse);
    expect(newer('0.4.1', '0.4.2'), isFalse);
    for (final bad in ['', '5', 'v0.5.0', '0.5.0-beta', '0.5.0\n', ' 0.5.0']) {
      expect(newer(bad, '0.4.2'), isFalse, reason: bad);
      expect(newer('0.5.0', bad), isFalse, reason: bad);
    }
  });

  group('checkForWindowsUpdate', () {
    late HttpServer server;
    late Uri url;
    late List<HttpRequest> requests;
    late FutureOr<void> Function(HttpResponse) answer;

    setUp(() async {
      requests = [];
      server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      url = Uri.parse('http://127.0.0.1:${server.port}/v.json');
      server.listen((request) async {
        requests.add(request);
        await answer(request.response);
        await request.response.close();
      });
    });
    tearDown(() => server.close(force: true));

    Future<String?> check({
      bool isWindows = true,
      String? installed = '0.4.2',
      Duration timeout = const Duration(seconds: 10),
    }) =>
        // flutter_test blocks real requests; this one goes to our own server.
        HttpOverrides.runZoned(
          () => checkForWindowsUpdate(
            isWindows: isWindows,
            installedVersion: installed,
            url: url,
            timeout: timeout,
          ),
          createHttpClient: (context) =>
              _RealHttpOverrides().createHttpClient(context),
        );

    test('returns the newer version', () async {
      answer = (r) => r.write('{"version": "0.4.3"}');
      expect(await check(), '0.4.3');
    });

    test('is silent when this version is current or newer', () async {
      answer = (r) => r.write('{"version": "0.4.2"}');
      expect(await check(), isNull);
      expect(await check(installed: '0.5.0'), isNull);
      expect(requests, hasLength(2));
    });

    test('sends nothing about the user or the installed version', () async {
      answer = (r) => r.write('{"version": "0.4.3"}');
      await check();
      final request = requests.single;
      expect(request.method, 'GET');
      expect(request.uri.toString(), '/v.json');
      final names = <String>[];
      request.headers.forEach((name, _) => names.add(name));
      expect(names, unorderedEquals(
          ['user-agent', 'accept-encoding', 'host']));
      expect(request.headers.value('user-agent'), 'JWFusion-Windows');
    });

    test('never goes online outside Windows', () async {
      answer = (r) => r.write('{"version": "0.4.3"}');
      expect(await check(isWindows: false), isNull);
      expect(requests, isEmpty);
    });

    test('is silent about answers that are not the version file', () async {
      final answers = <String, void Function(HttpResponse)>{
        'missing file': (r) => r
          ..statusCode = 404
          ..write('{"version": "9.0.0"}'),
        'redirect, e.g. a Wi-Fi sign-in page': (r) => r
          ..statusCode = 302
          ..headers.set('location', 'http://127.0.0.1:${server.port}/x'),
        'web page': (r) => r.write('<!DOCTYPE html><title>Sign in</title>'),
        'other JSON': (r) => r.write('{"version": 9}'),
        'a list': (r) => r.write('["9.0.0"]'),
        'not a version': (r) => r.write('{"version": "9.0.0 click here"}'),
        'empty': (r) {},
        'far too long': (r) =>
            r.write('{"version": "9.0.0", "x": "${'x' * 5000}"}'),
      };
      for (final MapEntry(:key, :value) in answers.entries) {
        answer = value;
        expect(await check(), isNull, reason: key);
      }
      expect(requests, hasLength(answers.length));
    });

    test('is silent without a connection', () async {
      await server.close(force: true);
      expect(await check(), isNull);
    });

    test('when asked, a failed check is an error and not "up to date"',
        () async {
      Future<String?> ask({String? installed = '0.4.2'}) =>
          HttpOverrides.runZoned(
            () => findWindowsUpdate(url: url, installedVersion: installed),
            createHttpClient: (context) =>
                _RealHttpOverrides().createHttpClient(context),
          );
      answer = (r) => r.write('{"version": "0.4.2"}');
      expect(await ask(), isNull);
      await expectLater(ask(installed: null), throwsFormatException);
      answer = (r) => r.write('{"version": "0.4.3"}');
      expect(await ask(), '0.4.3');
      answer = (r) => r.write('{"version": "9.0.0 click here"}');
      await expectLater(ask(), throwsFormatException);
      answer = (r) => r.statusCode = 404;
      await expectLater(ask(), throwsA(isA<HttpException>()));
      await server.close(force: true);
      await expectLater(ask(), throwsA(isA<SocketException>()));
    });

    test('gives up on a server that never answers', () async {
      final never = Completer<void>();
      answer = (_) => never.future;
      expect(await check(timeout: const Duration(milliseconds: 200)), isNull);
      never.complete();
    });
  });

  group('on the main screen', () {
    Future<MergeController> open(WidgetTester tester, String? version) async {
      final controller = MergeController();
      await tester.pumpWidget(MaterialApp(
        home: DashboardScreen(
          controller: controller,
          checkForUpdate: () async => version,
        ),
      ));
      await tester.pump();
      return controller;
    }

    testWidgets('no message when there is no update', (tester) async {
      await open(tester, null);
      expect(find.text('Update available'), findsNothing);
    });

    testWidgets('shows the new version, and "Not now" hides it',
        (tester) async {
      await open(tester, '0.4.3');
      expect(find.text('Update available'), findsOneWidget);
      expect(find.textContaining('JW Fusion 0.4.3'), findsOneWidget);

      await tester.tap(find.text('Not now'));
      await tester.pump();
      expect(find.text('Update available'), findsNothing);
    });

    testWidgets('stays out of the way of a merge', (tester) async {
      final controller = await open(tester, '0.4.3');
      controller
        ..phase = MergePhase.processing
        ..notifyListeners();
      await tester.pump();
      expect(find.text('Update available'), findsNothing);
    });
  });

  group('Download', () {
    Future<void> press(WidgetTester tester, {required bool opens}) async {
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: UpdateCard(
            version: '0.4.3',
            onDismiss: () {},
            openDownload: () async => opens,
          ),
        ),
      ));
      await tester.tap(find.text('Download update'));
      await tester.pump();
    }

    testWidgets('says what to do next', (tester) async {
      await press(tester, opens: true);
      expect(find.textContaining('open the downloaded file'), findsOneWidget);
    });

    testWidgets('gives the address if the browser did not open',
        (tester) async {
      await press(tester, opens: false);
      expect(find.textContaining('go to jwfusion.org'), findsOneWidget);
    });
  });
}

class _RealHttpOverrides extends HttpOverrides {}
