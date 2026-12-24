import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../../domain/settings/app_settings.dart';

@visibleForTesting
const MethodChannel playReviewChannel =
    MethodChannel('com.b4r34l.jwfusion/review');

/// Asks Google Play to show its own review card, once ever.
///
/// Call after a merged backup has been saved. Play's rules shape this: the
/// card is shown as-is, with no question or dialog of ours in front of it,
/// and no button may trigger it because Play's quota can silently suppress
/// it. Play never reports whether the card appeared or what the user did.
///
/// Android-only: a no-op everywhere else, so callers don't need to check.
Future<void> maybeRequestPlayReview({@visibleForTesting bool? isAndroid}) async {
  if (!(isAndroid ?? Platform.isAndroid)) return;
  if (AppSettings.instance.hasShownRatePrompt) return;
  try {
    // Marked before asking, so it can never repeat.
    await AppSettings.instance.markRatePromptShown();
    await playReviewChannel.invokeMethod<void>('requestReview');
  } on Object {
    // Best-effort: a missing review card must never affect the merge.
  }
}
