import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

@visibleForTesting
const MethodChannel receivedChannel =
    MethodChannel('com.b4r34l.jwfusion/received_backups');

/// Backups that another Android app shared with JW Fusion. [onReceived] gets
/// them now, if sharing is what opened the app, and whenever more arrive.
Future<void> listenForReceivedBackups(
    void Function(List<String> paths) onReceived) async {
  Future<void> take() async {
    final paths = await receivedChannel.invokeListMethod<String>('take');
    if (paths != null && paths.isNotEmpty) onReceived(paths);
  }

  receivedChannel.setMethodCallHandler((call) => take());
  try {
    await take();
  } on MissingPluginException {
    // Not Android.
  }
}
