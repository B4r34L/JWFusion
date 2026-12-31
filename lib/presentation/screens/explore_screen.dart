import 'package:flutter/material.dart';

import '../../domain/explore/note_entry.dart';
import '../../domain/explore/note_search.dart';
import '../../l10n/l10n.dart';
import '../state/explore_controller.dart';
import '../widgets/big_button.dart';
import '../widgets/details_toggle.dart';
import '../widgets/find_backup_help.dart';
import '../widgets/highlighted_text.dart';

/// Reads the notes in one backup: browse, search, and save them to a file.
/// Never changes the backup. Works like Explore on jwfusion.org.
class ExploreScreen extends StatefulWidget {
  const ExploreScreen({super.key, @visibleForTesting this.controller});

  final ExploreController? controller;

  @override
  State<ExploreScreen> createState() => _ExploreScreenState();
}

class _ExploreScreenState extends State<ExploreScreen> {
  late final ExploreController controller =
      widget.controller ?? ExploreController();

  @override
  void initState() {
    super.initState();
    controller.addListener(_onChanged);
  }

  void _onChanged() {
    if (controller.takeNotice() case final notice?) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(notice(context.l10n))));
    }
    setState(() {});
  }

  @override
  void dispose() {
    controller.removeListener(_onChanged);
    controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(context.l10n.exploreTitle)),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 720),
            child: switch (controller.phase) {
              ExplorePhase.idle => _IdleView(controller: controller),
              ExplorePhase.loading => const _LoadingView(),
              ExplorePhase.error => _ErrorView(controller: controller),
              ExplorePhase.loaded => _NotesView(controller: controller),
            },
          ),
        ),
      ),
    );
  }
}

class _IdleView extends StatelessWidget {
  const _IdleView({required this.controller});

  final ExploreController controller;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          children: [
            Text(l10n.exploreHeading,
                textAlign: TextAlign.center,
                style: text.headlineSmall
                    ?.copyWith(fontWeight: FontWeight.w700)),
            const SizedBox(height: 4),
            Text(l10n.exploreIntro,
                textAlign: TextAlign.center,
                style:
                    text.bodyLarge?.copyWith(color: scheme.onSurfaceVariant)),
            const SizedBox(height: 24),
            Material(
              color: scheme.primaryContainer.withValues(alpha: 0.35),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(20),
                side: BorderSide(
                    color: scheme.primary.withValues(alpha: 0.45), width: 2),
              ),
              child: Semantics(
                button: true,
                child: InkWell(
                  borderRadius: BorderRadius.circular(20),
                  onTap: () => controller.pickAndLoadBackup(
                    title: l10n.chooseBackup,
                    monthName:
                        MaterialLocalizations.of(context).formatMonthYear,
                  ),
                  child: Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(
                        horizontal: 16, vertical: 40),
                    child: Column(
                      children: [
                        Icon(Icons.search, size: 56, color: scheme.primary),
                        const SizedBox(height: 12),
                        Text(l10n.chooseBackup,
                            textAlign: TextAlign.center,
                            style: text.titleLarge
                                ?.copyWith(fontWeight: FontWeight.w600)),
                        const SizedBox(height: 4),
                        Text(l10n.jwlibraryFiles,
                            style: text.bodyMedium
                                ?.copyWith(color: scheme.onSurfaceVariant)),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 8),
            const FindBackupHelp(),
          ],
        ),
      ),
    );
  }
}

class _LoadingView extends StatelessWidget {
  const _LoadingView();

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const CircularProgressIndicator(),
          const SizedBox(height: 16),
          Text(context.l10n.readingBackup),
        ],
      ),
    );
  }
}

class _ErrorView extends StatelessWidget {
  const _ErrorView({required this.controller});

  final ExploreController controller;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          children: [
            Icon(Icons.error_outline,
                size: 56, color: Theme.of(context).colorScheme.error),
            const SizedBox(height: 12),
            Text((controller.errorMessage ?? (l) => l.wentWrong)(l10n),
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodyLarge),
            if (controller.errorDetail case final detail?)
              DetailsToggle([detail]),
            const SizedBox(height: 20),
            BigButton(label: l10n.tryAgain, onPressed: controller.reset),
          ],
        ),
      ),
    );
  }
}

/// The notes, grouped by where they belong. Everything scrolls together, so
/// the notes keep the whole screen on a phone or with large text.
class _NotesView extends StatefulWidget {
  const _NotesView({required this.controller});

  final ExploreController controller;

  @override
  State<_NotesView> createState() => _NotesViewState();
}

class _NotesViewState extends State<_NotesView> {
  final TextEditingController _searchText = TextEditingController();
  final Set<String?> _collapsed = <String?>{};

  /// Long notes opened with "Show more".
  final Set<NoteEntry> _expanded = <NoteEntry>{};

  @override
  void dispose() {
    _searchText.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final controller = widget.controller;
    final search = controller.search;
    final notes = controller.filteredNotes;
    final groups = <String?, List<NoteEntry>>{};
    for (final note in notes) {
      (groups[note.reference] ??= <NoteEntry>[]).add(note);
    }
    final names = groups.keys.toList()..sort(compareReferences);
    // One row per group name and per open note, so that only the rows on
    // screen are built.
    final rows = <Object?>[
      for (final name in names) ...[
        (group: name),
        if (!_collapsed.contains(name)) ...groups[name]!,
      ],
    ];
    return CustomScrollView(
      slivers: [
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(24, 16, 24, 8),
          sliver: SliverToBoxAdapter(child: _header(context, notes, names)),
        ),
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
          sliver: SliverList.builder(
            itemCount: rows.length,
            itemBuilder: (context, index) => switch (rows[index]) {
              final NoteEntry note => _NoteTile(
                  note: note,
                  search: search,
                  expanded: _expanded.contains(note),
                  onToggle: () => setState(() {
                    if (!_expanded.remove(note)) _expanded.add(note);
                  }),
                ),
              (group: final String? name) => _groupTile(context, name, search),
              _ => null,
            },
          ),
        ),
      ],
    );
  }

  Widget _header(
      BuildContext context, List<NoteEntry> notes, List<String?> names) {
    final l10n = context.l10n;
    final controller = widget.controller;
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final quiet = text.bodyMedium?.copyWith(color: scheme.onSurfaceVariant);
    final total = l10n.noteCount(controller.allNotes.length);
    if (controller.allNotes.isEmpty) {
      return Column(
        children: [
          const SizedBox(height: 24),
          Text(l10n.exploreEmpty,
              textAlign: TextAlign.center, style: text.bodyLarge),
          const SizedBox(height: 20),
          BigButton(label: l10n.changeFile, onPressed: controller.reset),
        ],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 8,
          children: [
            Text(controller.sourceFileName,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: text.titleMedium
                    ?.copyWith(fontWeight: FontWeight.w600)),
            TextButton(
                onPressed: controller.reset, child: Text(l10n.changeFile)),
          ],
        ),
        const SizedBox(height: 8),
        SearchBar(
          controller: _searchText,
          hintText: l10n.searchNotes,
          leading: const Icon(Icons.search),
          trailing: [
            if (_searchText.text.isNotEmpty)
              IconButton(
                tooltip: l10n.clearSearch,
                icon: const Icon(Icons.clear),
                onPressed: () {
                  _searchText.clear();
                  controller.setFilter('');
                },
              ),
          ],
          onChanged: controller.setFilter,
        ),
        const SizedBox(height: 8),
        Text(
            controller.search.isEmpty
                ? total
                : l10n.matchCount(notes.length, total),
            style: quiet),
        if (notes.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 24),
            child: Text(l10n.noMatches, style: text.bodyLarge),
          )
        else ...[
          const SizedBox(height: 12),
          Text(l10n.exportHint, style: quiet),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final (format, label) in [
                (ExportFormat.md, l10n.exportMarkdown),
                (ExportFormat.csv, l10n.exportCsv),
                (ExportFormat.json, l10n.exportJson),
              ])
                OutlinedButton.icon(
                  onPressed: () => controller.exportAs(format,
                      title: l10n.dialogSaveNotes),
                  icon: const Icon(Icons.download_outlined),
                  label: Text(label),
                ),
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            children: [
              TextButton(
                  onPressed: () => setState(_collapsed.clear),
                  child: Text(l10n.expandAll)),
              TextButton(
                  onPressed: () => setState(() => _collapsed.addAll(names)),
                  child: Text(l10n.collapseAll)),
            ],
          ),
        ],
      ],
    );
  }

  Widget _groupTile(BuildContext context, String? name, NoteSearch search) {
    final collapsed = _collapsed.contains(name);
    return Card(
      elevation: 0,
      color: Theme.of(context)
          .colorScheme
          .primaryContainer
          .withValues(alpha: 0.3),
      margin: const EdgeInsets.only(top: 8),
      child: ListTile(
        title: HighlightedText(
          name ?? context.l10n.noPlace,
          matches: name == null ? const [] : search.matchesIn(name),
          style: const TextStyle(fontWeight: FontWeight.w600),
        ),
        trailing: Icon(collapsed ? Icons.expand_more : Icons.expand_less,
            semanticLabel: collapsed
                ? context.l10n.showMore
                : context.l10n.showLess),
        onTap: () => setState(() {
          if (!_collapsed.remove(name)) _collapsed.add(name);
        }),
      ),
    );
  }
}

class _NoteTile extends StatelessWidget {
  const _NoteTile({
    required this.note,
    required this.search,
    required this.expanded,
    required this.onToggle,
  });

  static const _shortLines = 3;

  final NoteEntry note;
  final NoteSearch search;
  final bool expanded;
  final VoidCallback onToggle;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final tags = note.tags.join(', ');
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (note.title.isNotEmpty)
            HighlightedText(
              note.title,
              matches: search.matchesIn(note.title),
              style: text.bodyLarge?.copyWith(fontWeight: FontWeight.w600),
            ),
          if (note.content.isNotEmpty)
            LayoutBuilder(builder: (context, constraints) {
              final style = text.bodyMedium;
              // A search shows whole notes: the word it found may be far down.
              final long = search.isEmpty &&
                  _isLong(context, style, constraints.maxWidth);
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  HighlightedText(
                    note.content,
                    matches: search.matchesIn(note.content),
                    style: style,
                    maxLines: long && !expanded ? _shortLines : null,
                  ),
                  if (long)
                    TextButton(
                      onPressed: onToggle,
                      style: TextButton.styleFrom(
                          minimumSize: const Size(48, 48),
                          padding: EdgeInsets.zero),
                      child: Text(expanded ? l10n.showLess : l10n.showMore),
                    ),
                ],
              );
            }),
          if (tags.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: HighlightedText(
                tags,
                matches: search.matchesIn(tags),
                style: text.bodySmall
                    ?.copyWith(color: scheme.onSurfaceVariant),
              ),
            ),
        ],
      ),
    );
  }

  bool _isLong(BuildContext context, TextStyle? style, double width) {
    final painter = TextPainter(
      text: TextSpan(text: note.content, style: style),
      maxLines: _shortLines,
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
    )..layout(maxWidth: width);
    final long = painter.didExceedMaxLines;
    painter.dispose();
    return long;
  }
}
