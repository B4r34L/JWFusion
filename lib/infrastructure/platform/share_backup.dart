import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:url_launcher_platform_interface/url_launcher_platform_interface.dart';

@visibleForTesting
const MethodChannel shareChannel =
    MethodChannel('com.b4r34l.jwfusion/share_file');

/// Opens Android's share sheet for the merged backup at [path]. False if it
/// couldn't be opened.
Future<bool> shareBackup(String path) async {
  try {
    await shareChannel.invokeMethod<void>('shareFile', {'path': path});
    return true;
  } on Object {
    return false;
  }
}

/// Opens the folder holding [path] in File Explorer, with the file selected.
/// Windows only.
Future<void> showInFolder(
  String path, {
  @visibleForTesting
  Future<Object?> Function(String, List<String>) start = Process.start,
}) async {
  try {
    // Explorer splits its arguments at commas unless they are quoted, and
    // Dart only quotes one that contains a space. For the rare path with a
    // comma and no space, open the folder without selecting the file.
    if (path.contains(',') && !path.contains(' ')) {
      await UrlLauncherPlatform.instance.launchUrl(
          Uri.directory(p.windows.dirname(path), windows: true).toString(),
          const LaunchOptions());
    } else {
      await start('explorer.exe', ['/select,', path]);
    }
  } on Object {
    // The saved location is on screen either way.
  }
}
