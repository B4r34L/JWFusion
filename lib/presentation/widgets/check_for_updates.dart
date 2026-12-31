import 'package:flutter/material.dart';

import '../../infrastructure/platform/play_page.dart';
import '../../infrastructure/platform/windows_update.dart';
import '../../l10n/l10n.dart';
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
    final l10n = context.l10n;
    return ListTile(
      leading: Icon(
          _check == _Check.latest
              ? Icons.check_circle_outline
              : Icons.system_update_alt,
          color: Theme.of(context).colorScheme.primary),
      title: Text(l10n.checkUpdates),
      subtitle: Semantics(
        liveRegion: true,
        child: Text(switch (_check) {
          _Check.notAsked => l10n.checkUpdatesHint,
          _Check.checking => l10n.checking,
          _Check.latest => l10n.upToDate,
          _Check.failed => l10n.checkFailed,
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
    final l10n = context.l10n;
    return ListTile(
      leading: Icon(Icons.system_update_alt,
          color: Theme.of(context).colorScheme.primary),
      title: Text(l10n.checkPlay),
      subtitle: Text(l10n.checkPlayHint),
      onTap: () async {
        final messenger = ScaffoldMessenger.of(context);
        if (await openPage()) return;
        messenger
          ..hideCurrentSnackBar()
          ..showSnackBar(SnackBar(content: Text(l10n.playFailed)));
      },
    );
  }
}
