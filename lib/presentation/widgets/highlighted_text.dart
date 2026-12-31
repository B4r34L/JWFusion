import 'package:flutter/material.dart';

import '../../domain/explore/note_search.dart';

/// Renders [text] with every range in [matches] visually called out - the
/// same "your search term, highlighted inline" treatment used by browser
/// find-in-page and most real search UIs. Falls back to a plain [Text] when
/// there's nothing to highlight, so it's cheap to use unconditionally.
class HighlightedText extends StatelessWidget {
  const HighlightedText(
    this.text, {
    super.key,
    required this.matches,
    this.style,
    this.maxLines,
  });

  final String text;
  final List<TextMatch> matches;
  final TextStyle? style;
  final int? maxLines;

  @override
  Widget build(BuildContext context) {
    // Without a number of lines, an ellipsis would cut after the first one.
    final overflow = maxLines == null ? null : TextOverflow.ellipsis;
    if (matches.isEmpty) {
      return Text(text, style: style, maxLines: maxLines, overflow: overflow);
    }

    final dark = Theme.of(context).brightness == Brightness.dark;
    final highlightStyle = (style ?? const TextStyle()).copyWith(
      fontWeight: FontWeight.w700,
      backgroundColor:
          dark ? Colors.amber.shade700.withValues(alpha: 0.55) : Colors.amber.shade200,
    );

    final spans = <TextSpan>[];
    var cursor = 0;
    for (final m in matches) {
      if (m.start > cursor) {
        spans.add(TextSpan(text: text.substring(cursor, m.start), style: style));
      }
      spans.add(TextSpan(text: text.substring(m.start, m.end), style: highlightStyle));
      cursor = m.end;
    }
    if (cursor < text.length) {
      spans.add(TextSpan(text: text.substring(cursor), style: style));
    }

    return Text.rich(
      TextSpan(children: spans),
      maxLines: maxLines,
      overflow: overflow,
    );
  }
}
