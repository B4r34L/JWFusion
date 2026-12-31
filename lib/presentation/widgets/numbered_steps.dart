import 'package:flutter/material.dart';

/// Short how-to list with large numbers. In each step, text between `*`
/// marks is bold: the words to look for on screen.
class NumberedSteps extends StatelessWidget {
  const NumberedSteps(this.steps, {super.key});

  final List<String> steps;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final style = Theme.of(context).textTheme.bodyLarge;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final (index, step) in steps.indexed)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: MediaQuery.textScalerOf(context).scale(28),
                  child: Text('${index + 1}.',
                      style: style?.copyWith(
                          color: scheme.primary, fontWeight: FontWeight.w700)),
                ),
                Expanded(
                  child: Text.rich(
                    TextSpan(children: [
                      for (final (part, text) in step.split('*').indexed)
                        TextSpan(
                          text: text,
                          style: part.isOdd
                              ? const TextStyle(fontWeight: FontWeight.w700)
                              : null,
                        ),
                    ]),
                    style: style,
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}
