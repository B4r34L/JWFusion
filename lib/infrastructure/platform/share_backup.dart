import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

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
Future<void> showInFolder(String path) async {
  try {
    await Process.start('explorer.exe', ['/select,', path]);
  } on Object {
    // The saved location is on screen either way.
  }
}
