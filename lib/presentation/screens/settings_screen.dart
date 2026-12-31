import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../domain/settings/app_settings.dart';
import '../../l10n/l10n.dart';
import '../widgets/check_for_updates.dart';
import 'how_it_works_screen.dart';

/// Version, updates, how the app works, look and language.
class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final primary = theme.colorScheme.primary;
    final settings = AppSettings.instance;
    return Scaffold(
      appBar: AppBar(title: Text(l10n.settings)),
      body: ListenableBuilder(
        listenable: settings,
        builder: (context, _) => ListView(
          children: [
            ListTile(
              leading: Icon(Icons.info_outline, color: primary),
              title: Text(l10n.version(appBuildName ?? '?')),
              subtitle: Text(l10n.buildCopy(appBuildNumber ?? '?')),
              onTap: () => _copyVersion(context),
            ),
            if (Platform.isWindows)
              const CheckForUpdates()
            else if (Platform.isAndroid)
              const CheckOnGooglePlay(),
            ListTile(
              leading: Icon(Icons.help_outline, color: primary),
              title: Text(l10n.howItWorks),
              subtitle: Text(l10n.howItWorksHint),
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                    builder: (_) => const HowItWorksScreen()),
              ),
            ),
            const Divider(height: 32),
            _Choices<ThemeMode>(
              title: l10n.appearance,
              value: settings.themeMode,
              onChanged: settings.setThemeMode,
              choices: {
                ThemeMode.system: l10n.matchDevice,
                ThemeMode.light: l10n.light,
                ThemeMode.dark: l10n.dark,
              },
            ),
            const Divider(height: 32),
            _Choices<String>(
              title: l10n.language,
              value: settings.language ?? '',
              onChanged: (code) =>
                  settings.setLanguage(code.isEmpty ? null : code),
              // Each language under its own name, for people who can't read
              // the current one.
              choices: {
                '': l10n.matchDevice,
                'en': 'English',
                'es': 'Espa\u00f1ol',
                'pt': 'Portugu\u00eas',
              },
            ),
            const Divider(height: 32),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
              child: Text(
                [
                  l10n.legal,
                  if (Platform.isWindows) l10n.legalWindows,
                ].join('\n\n'),
                style: theme.textTheme.bodySmall
                    ?.copyWith(color: theme.colorScheme.onSurfaceVariant),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _copyVersion(BuildContext context) async {
    final messenger = ScaffoldMessenger.of(context);
    final copied = context.l10n.versionCopied;
    await Clipboard.setData(const ClipboardData(
        text: 'JW Fusion ${appBuildName ?? 'unknown'} '
            '(build ${appBuildNumber ?? 'unknown'})'));
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(copied)));
  }
}

/// A titled list where one choice is on.
class _Choices<T> extends StatelessWidget {
  const _Choices({
    required this.title,
    required this.value,
    required this.choices,
    required this.onChanged,
  });

  final String title;
  final T value;
  final Map<T, String> choices;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return RadioGroup<T>(
      groupValue: value,
      onChanged: (choice) {
        if (choice != null) onChanged(choice);
      },
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 4),
            child: Text(title,
                style: theme.textTheme.labelLarge?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                    fontWeight: FontWeight.w600)),
          ),
          for (final MapEntry(key: choice, value: name) in choices.entries)
            RadioListTile<T>(title: Text(name), value: choice),
        ],
      ),
    );
  }
}
