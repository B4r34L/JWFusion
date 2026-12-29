import 'package:flutter/material.dart';

import '../../infrastructure/platform/play_page.dart';
import '../../infrastructure/platform/windows_update.dart';
import 'update_card.dart';

enum _Check { notAsked, checking, latest, failed }

/// "Check for updates" in Settings (Windows). Unlike the check when the app
/// opens, it always answers: the update, "latest version", or that it
/// couldn't check.
class CheckForUpdates extends StatefulWidget {
  const CheckForUpdates({
    super.key,
    this.findUpdate = findWindowsUpdate,
    this.openDownload = openWindowsUpdate,
  });

  final Future<String?> Function() findUpdate;
  final Future<bool> Function() openDownload;

  @override
  State<CheckForUpdates> createState() => _CheckForUpdatesState();
}

class _CheckForUpdatesState extends State<CheckForUpdates> {
  _Check _check = _Check.notAsked;
  String? _newVersion;

  Future<void> _run() async {
    if (_check == _Check.checking) return;
    setState(() => _check = _Check.checking);
    String? version;
    var result = _Check.latest;
    try {
      version = await widget.findUpdate();
    } on Object {
      result = _Check.failed;
    }
    if (!mounted) return;
    setState(() {
      _newVersion = version;
      _check = version == null ? result : _Check.notAsked;
    });
  }

  @override
  Widget build(BuildContext context) {
    if (_newVersion case final version?) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
        child: UpdateCard(
          version: version,
          onDismiss: () => setState(() => _newVersion = null),
          openDownload: widget.openDownload,
        ),
      );
    }
    return ListTile(
      leading: Icon(
          _check == _Check.latest
              ? Icons.check_circle_outline
              : Icons.system_update_alt,
          color: Theme.of(context).colorScheme.primary),
      title: const Text('Check for updates'),
      subtitle: Semantics(
        liveRegion: true,
        child: Text(switch (_check) {
          _Check.notAsked => 'See if you have the latest version.',
          _Check.checking => 'Checking...',
          _Check.latest => "You're on the latest version.",
          _Check.failed => "Couldn't check. Make sure you're connected to the "
              'internet, then try again.',
        }),
      ),
      onTap: _run,
    );
  }
}

/// The Android version of the same button. The app never goes online, so
/// Google Play gives the answer.
class CheckOnGooglePlay extends StatelessWidget {
  const CheckOnGooglePlay({super.key, this.openPage = openPlayPage});

  final Future<bool> Function() openPage;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      leading: Icon(Icons.system_update_alt,
          color: Theme.of(context).colorScheme.primary),
      title: const Text('Check on Google Play'),
      subtitle: const Text(
          'If you see an Update button there, a newer version is ready.'),
      onTap: () async {
        final messenger = ScaffoldMessenger.of(context);
        if (await openPage()) return;
        messenger
          ..hideCurrentSnackBar()
          ..showSnackBar(const SnackBar(
              content: Text("Google Play didn't open. Open the Play Store app "
                  'and search for JW Fusion.')));
      },
    );
  }
}
