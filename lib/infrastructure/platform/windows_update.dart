import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher_platform_interface/url_launcher_platform_interface.dart';

/// Small file on the website holding the newest Windows version, e.g.
/// `{"version": "0.4.2"}`. Update it whenever a new installer goes live.
///
/// The override is for trying the alert against a local file:
/// `flutter run -d windows --dart-define=JWF_UPDATE_CHECK_URL=http://localhost:8000/windows-version.json`
const _checkUrl = String.fromEnvironment('JWF_UPDATE_CHECK_URL',
    defaultValue: 'https://jwfusion.org/windows-version.json');

/// Redirects to the current installer. Fixed here rather than read from the
/// version file, so nothing downloaded can choose what the button opens.
const windowsUpdateUrl = 'https://jwfusion.org/windows-update';

/// Far more than the version file needs; anything longer is not that file.
const _maxResponseBytes = 1024;

final _versionPattern = RegExp(r'^\d{1,6}(\.\d{1,6}){1,3}$');

/// Returns the newer version's number, or null if this one is current.
///
/// Windows-only: Android gets updates through Google Play, and has no
/// internet permission. Also null when there is no internet or the answer
/// makes no sense: a failed check must never get in the way of the app.
///
/// The request carries nothing about the user, their backups or the version
/// they have. The comparison happens here.
Future<String?> checkForWindowsUpdate({
  @visibleForTesting bool? isWindows,
  @visibleForTesting Uri? url,
  @visibleForTesting String? installedVersion = appBuildName,
  @visibleForTesting Duration timeout = const Duration(seconds: 10),
}) async {
  if (!(isWindows ?? Platform.isWindows)) return null;
  try {
    return await findWindowsUpdate(
        url: url, installedVersion: installedVersion, timeout: timeout);
  } on Object {
    return null;
  }
}

/// The same check for someone who asked for it: throws when there is no
/// answer, so that is never mistaken for "you have the latest version".
Future<String?> findWindowsUpdate({
  @visibleForTesting Uri? url,
  @visibleForTesting String? installedVersion = appBuildName,
  @visibleForTesting Duration timeout = const Duration(seconds: 10),
}) async {
  final client = HttpClient()..userAgent = 'JWFusion-Windows';
  try {
    final latest = await _fetchLatestVersion(client, url ?? Uri.parse(_checkUrl))
        .timeout(timeout);
    if (installedVersion == null ||
        !_versionPattern.hasMatch(installedVersion) ||
        !_versionPattern.hasMatch(latest)) {
      throw FormatException('Cannot compare versions', latest);
    }
    return isNewerVersion(latest, than: installedVersion) ? latest : null;
  } finally {
    client.close(force: true);
  }
}

Future<String> _fetchLatestVersion(HttpClient client, Uri url) async {
  final request = await client.getUrl(url);
  request.followRedirects = false;
  final response = await request.close();
  if (response.statusCode != HttpStatus.ok) {
    throw HttpException('Status ${response.statusCode}', uri: url);
  }
  final bytes = <int>[];
  await for (final chunk in response) {
    bytes.addAll(chunk);
    if (bytes.length > _maxResponseBytes) {
      throw HttpException('Unexpectedly long answer', uri: url);
    }
  }
  return (jsonDecode(utf8.decode(bytes)) as Map<String, dynamic>)['version']
      as String;
}

/// Compares number by number, so 0.10.0 is newer than 0.9.0. False if either
/// one is not a plain version number.
bool isNewerVersion(String candidate, {required String than}) {
  if (!_versionPattern.hasMatch(candidate) || !_versionPattern.hasMatch(than)) {
    return false;
  }
  final a = candidate.split('.').map(int.parse).toList();
  final b = than.split('.').map(int.parse).toList();
  for (var i = 0; i < a.length || i < b.length; i++) {
    final difference =
        (i < a.length ? a[i] : 0) - (i < b.length ? b[i] : 0);
    if (difference != 0) return difference > 0;
  }
  return false;
}

/// Opens the installer download in the default browser. False if it couldn't.
Future<bool> openWindowsUpdate() async {
  try {
    return await UrlLauncherPlatform.instance
        .launchUrl(windowsUpdateUrl, const LaunchOptions());
  } on Object {
    return false;
  }
}
