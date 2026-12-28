import 'dart:io';

import 'package:flutter/material.dart';

import 'numbered_steps.dart';

/// "Can't find your backup?" link that opens a short how-to. Sits under the
/// button that opens the file picker.
class FindBackupHelp extends StatelessWidget {
  const FindBackupHelp({super.key, @visibleForTesting this.isMobile});

  final bool? isMobile;

  @override
  Widget build(BuildContext context) {
    return TextButton.icon(
      onPressed: () => showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        useSafeArea: true,
        showDragHandle: true,
        builder: (_) => _HelpSheet(
            isMobile: isMobile ?? (Platform.isAndroid || Platform.isIOS)),
      ),
      icon: const Icon(Icons.help_outline),
      label: const Text("Can't find your backup?",
          style: TextStyle(fontSize: 16)),
      style: TextButton.styleFrom(minimumSize: const Size(0, 48)),
    );
  }
}

class _HelpSheet extends StatelessWidget {
  const _HelpSheet({required this.isMobile});

  final bool isMobile;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Find your backup',
              style: text.headlineSmall?.copyWith(fontWeight: FontWeight.w700)),
          const SizedBox(height: 8),
          Text('Backup file names end in .jwlibrary.', style: text.bodyLarge),
          const SizedBox(height: 8),
          NumberedSteps(isMobile
              ? const [
                  'Close this and tap the button to add or select a backup. '
                      'Your files open.',
                  'Tap the *magnifying glass* near the top and type '
                      '*jwlibrary*.',
                  'Nothing there? Tap the *three lines* in the top corner to '
                      'look somewhere else, such as *Downloads* or your '
                      "phone's name.",
                ]
              : const [
                  'Close this and click the button to add or select a backup. '
                      'Your files open.',
                  'Choose *Downloads* on the left side.',
                  'Nothing there? Choose *This PC* on the left, then type '
                      '*jwlibrary* in the search box at the top right. This '
                      'can take a few minutes.',
                ]),
          const SizedBox(height: 16),
          Text('Still not there?',
              style: text.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
          const SizedBox(height: 4),
          const NumberedSteps([
            'Open JW Library and choose *Personal Study*, then *Backup and '
                'Restore*, then *Create a Backup*. Save it in Downloads.',
            'Is the backup on another device? Send it to this one first. '
                'Emailing it to yourself is an easy way.',
          ]),
          const SizedBox(height: 16),
          SizedBox(
            width: double.infinity,
            height: 52,
            child: FilledButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('OK', style: TextStyle(fontSize: 18)),
            ),
          ),
        ],
      ),
    );
  }
}
