import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../domain/settings/app_settings.dart';
import '../widgets/check_for_updates.dart';
import 'walkthrough_screen.dart';

/// Simple settings screen. Exposes the app's user-facing preferences:
/// conflict-resolution behavior (future feature, saved for later) and the
/// theme (system / light / dark). Shows the installed version at the top, so
/// nobody has to scroll or dig through system settings to find it.
class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  final AppSettings _settings = AppSettings.instance;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: ListView(
        children: [
          ListTile(
            leading: Icon(Icons.info_outline,
                color: Theme.of(context).colorScheme.primary),
            title: const Text('Version ${appBuildName ?? 'unknown'}'),
            subtitle: const Text('Build ${appBuildNumber ?? 'unknown'}. Tap to copy.'),
            onTap: _copyVersion,
          ),
          if (Platform.isWindows)
            const CheckForUpdates()
          else if (Platform.isAndroid)
            const CheckOnGooglePlay(),
          const Divider(height: 32),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 4),
            child: Text('Appearance',
                style: Theme.of(context).textTheme.labelLarge?.copyWith(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                      fontWeight: FontWeight.w600,
                    )),
          ),
          RadioGroup<ThemeMode>(
            groupValue: _settings.themeMode,
            onChanged: _setTheme,
            child: const Column(
              children: [
                RadioListTile<ThemeMode>(
                  title: Text('Match my device'),
                  value: ThemeMode.system,
                ),
                RadioListTile<ThemeMode>(
                  title: Text('Light'),
                  value: ThemeMode.light,
                ),
                RadioListTile<ThemeMode>(
                  title: Text('Dark'),
                  value: ThemeMode.dark,
                ),
              ],
            ),
          ),
          const Divider(height: 32),
          // Disabled, not removed: QA correctly flagged that this could be
          // switched on even though it does nothing yet (merges always use
          // "most recently changed" regardless). Keeping it visible-but-
          // disabled previews the feature without implying it's live.
          // AppSettings.askUserOnConflict itself is untouched - it still
          // exists for when this ships for real.
          SwitchListTile(
            title: const Text('Ask me before resolving conflicts'),
            subtitle: const Text(
              'Coming in a future update. For now, merges always keep '
              'whichever record was changed most recently.',
            ),
            value: _settings.askUserOnConflict,
            onChanged: null,
          ),
          const Divider(height: 32),
          ListTile(
            leading: Icon(Icons.replay_outlined,
                color: Theme.of(context).colorScheme.primary),
            title: const Text('Show the tutorial again'),
            subtitle: const Text('The 3-screen intro from first launch.'),
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => WalkthroughScreen(
                  onDone: () => Navigator.of(context).pop(),
                ),
              ),
            ),
          ),
          const Divider(height: 32),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
            child: Text(
              'JW Fusion is an independent, unofficial tool and is not '
              'affiliated with or endorsed by the Watch Tower Bible and '
              'Tract Society of Pennsylvania. "JW Library" is their '
              'trademark. All merging happens locally on this device - '
              'nothing is uploaded.'
              '${Platform.isWindows ? '\n\nWhen it opens, and when you choose '
                  '"Check for updates", JW Fusion asks jwfusion.org for the '
                  'newest version. Nothing about you or your backups is '
                  'sent.' : ''}',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _copyVersion() async {
    final messenger = ScaffoldMessenger.of(context);
    await Clipboard.setData(const ClipboardData(
        text: 'JW Fusion ${appBuildName ?? 'unknown'} '
            '(build ${appBuildNumber ?? 'unknown'})'));
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(const SnackBar(content: Text('Version copied')));
  }

  void _setTheme(ThemeMode? mode) {
    if (mode == null) return;
    setState(() {});
    _settings.setThemeMode(mode);
  }
}
