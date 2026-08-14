import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../domain/settings/app_settings.dart';

const String _playStoreUrl =
    'https://play.google.com/store/apps/details?id=com.b4r34l.jwfusion';

/// Shows the one-time "rate JW Fusion" prompt if it hasn't been shown
/// before, and marks it shown regardless of how the user responds (rated,
/// dismissed, or tapped outside) - it's a single nudge, never a repeat nag.
///
/// Android-only: there's no Play Store listing to send anyone to on
/// Windows. Callers should still be free to call this unconditionally after
/// a successful merge - it's a no-op everywhere else.
Future<void> maybeShowRatePrompt(BuildContext context) async {
  if (!Platform.isAndroid) return;
  if (AppSettings.instance.hasShownRatePrompt) return;

  // Marked shown up front (not after the button press) so the prompt can
  // never reappear even if the app is backgrounded or closed while the
  // dialog is still on screen.
  await AppSettings.instance.markRatePromptShown();
  if (!context.mounted) return;

  await showDialog<void>(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text('Enjoying JW Fusion?'),
      content: const Text(
        "If it's been useful, a quick rating on the Play Store helps a "
        "lot - it's the easiest way for other JW Library users to find "
        'this app.',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Not now'),
        ),
        FilledButton(
          onPressed: () {
            Navigator.of(context).pop();
            unawaited(_openPlayStoreListing());
          },
          child: const Text('Rate JW Fusion'),
        ),
      ],
    ),
  );
}

Future<void> _openPlayStoreListing() async {
  final uri = Uri.parse(_playStoreUrl);
  try {
    // Play Store's own app registers itself as the handler for its own
    // https listing links on any real device, so this alone opens natively
    // in the Play Store app rather than a browser tab when it's installed -
    // no need for a separate market:// deep link.
    await launchUrl(uri, mode: LaunchMode.externalApplication);
  } on Object {
    // Best-effort: an inability to open a link here should never crash the
    // app, it just means the user doesn't get sent to the listing.
  }
}
