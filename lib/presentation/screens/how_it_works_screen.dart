import 'package:flutter/material.dart';

import '../../l10n/l10n.dart';
import '../widgets/numbered_steps.dart';

/// The three steps and what a merge keeps. Opened from Settings; the main
/// screen explains itself, so nobody has to read this first.
class HowItWorksScreen extends StatelessWidget {
  const HowItWorksScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final text = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(title: Text(l10n.howItWorks)),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 720),
            child: ListView(
              padding: const EdgeInsets.all(24),
              children: [
                NumberedSteps([l10n.how1, l10n.how2, l10n.how3]),
                const SizedBox(height: 24),
                Text(l10n.howKept,
                    style: text.titleLarge
                        ?.copyWith(fontWeight: FontWeight.w700)),
                const SizedBox(height: 8),
                Text(l10n.howKeptText, style: text.bodyLarge),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
