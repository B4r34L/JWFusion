import 'package:flutter/material.dart';

import '../../l10n/l10n.dart';

/// "Show details": technical reasons in English, hidden until asked for.
/// Useful in a message to support, and noise to everyone else.
class DetailsToggle extends StatefulWidget {
  const DetailsToggle(this.details, {super.key});

  final List<String> details;

  @override
  State<DetailsToggle> createState() => _DetailsToggleState();
}

class _DetailsToggleState extends State<DetailsToggle> {
  bool _open = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      children: [
        TextButton.icon(
          onPressed: () => setState(() => _open = !_open),
          icon: Icon(_open ? Icons.expand_less : Icons.expand_more),
          label:
              Text(_open ? context.l10n.hideDetails : context.l10n.showDetails),
          style: TextButton.styleFrom(minimumSize: const Size(0, 48)),
        ),
        if (_open)
          SelectableText(
            widget.details.join('\n\n'),
            style: theme.textTheme.bodySmall
                ?.copyWith(color: theme.colorScheme.onSurfaceVariant),
          ),
      ],
    );
  }
}
