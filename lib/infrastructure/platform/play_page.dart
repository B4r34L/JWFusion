import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

@visibleForTesting
const MethodChannel playPageChannel =
    MethodChannel('com.b4r34l.jwfusion/play_page');

/// Opens JW Fusion's page on Google Play, which has an Update button when
/// there is a newer version. False if it couldn't be opened. Android only.
///
/// The app itself has no internet permission, so it can't check on its own.
Future<bool> openPlayPage() async {
  try {
    await playPageChannel.invokeMethod<void>('openPlayPage');
    return true;
  } on Object {
    return false;
  }
}
