import 'dart:io';

import 'package:flutter/material.dart';

import '../../l10n/l10n.dart';
import 'big_button.dart';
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
      label: Text(context.l10n.findLink,
          style: const TextStyle(fontSize: 16)),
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
    final l10n = context.l10n;
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(l10n.findTitle,
              style: text.headlineSmall?.copyWith(fontWeight: FontWeight.w700)),
          const SizedBox(height: 8),
          Text(l10n.findEnding, style: text.bodyLarge),
          const SizedBox(height: 8),
          NumberedSteps(isMobile
              ? [l10n.findMobile1, l10n.findMobile2, l10n.findMobile3]
              : [l10n.findPc1, l10n.findPc2, l10n.findPc3]),
          const SizedBox(height: 16),
          Text(l10n.findStill,
              style: text.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
          const SizedBox(height: 4),
          NumberedSteps([l10n.findStill1, l10n.findStill2]),
          const SizedBox(height: 16),
          BigButton(
            label: l10n.ok,
            onPressed: () => Navigator.of(context).pop(),
          ),
        ],
      ),
    );
  }
}
