import 'package:flutter/material.dart';

import '../../domain/explore/note_entry.dart';
import '../state/explore_controller.dart';
import '../widgets/find_backup_help.dart';
import '../widgets/highlighted_text.dart';

/// Read-only companion to the dashboard's merge flow: load one backup,
/// search its notes, export the currently-filtered list. Mirrors
/// jwfusion.org's `/explore/` page. Owns its own [ExploreController] and
/// never touches [MergeController] or the merge engine.
class ExploreScreen extends StatefulWidget {
  const ExploreScreen({super.key});

  @override
  State<ExploreScreen> createState() => _ExploreScreenState();
}

class _ExploreScreenState extends State<ExploreScreen> {
  final ExploreController controller = ExploreController();
  final Set<String> _collapsedGroups = <String>{};

  @override
  void initState() {
    super.initState();
    controller.addListener(_onChanged);
  }

  void _onChanged() {
    final saved = controller.exportedPath;
    if (saved != null) {
      controller.clearExportedPath();
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text('Saved to $saved')));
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
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      backgroundColor: scheme.surface,
      appBar: AppBar(title: const Text('Explore Notes')),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 720),
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: switch (controller.phase) {
                ExplorePhase.idle => _IdleView(controller: controller),
                ExplorePhase.loading => const _LoadingView(),
                ExplorePhase.error => _ErrorView(controller: controller),
                ExplorePhase.loaded => _LoadedView(
                    controller: controller,
                    collapsedGroups: _collapsedGroups,
                    onToggleGroup: (key) => setState(() {
                      if (!_collapsedGroups.add(key)) {
                        _collapsedGroups.remove(key);
                      }
                    }),
                    onExpandAll: () => setState(_collapsedGroups.clear),
                    onCollapseAll: () => setState(() {
                      _collapsedGroups
                        ..clear()
                        ..addAll(controller.sortedGroupKeys);
                    }),
                  ),
              },
            ),
          ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Idle
// ---------------------------------------------------------------------------

class _IdleView extends StatelessWidget {
  const _IdleView({required this.controller});

  final ExploreController controller;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Center(
      child: SingleChildScrollView(
        child: Column(
      children: [
        Text('Browse a backup without merging it',
            textAlign: TextAlign.center,
            style: Theme.of(context)
                .textTheme
                .headlineSmall
                ?.copyWith(fontWeight: FontWeight.w700)),
        const SizedBox(height: 4),
        Text(
          'Load one .jwlibrary file to search its notes and export them - '
          'nothing is changed or uploaded.',
          textAlign: TextAlign.center,
          style: Theme.of(context)
              .textTheme
              .bodyLarge
              ?.copyWith(color: scheme.onSurfaceVariant),
        ),
        const SizedBox(height: 24),
        Material(
          color: scheme.primaryContainer.withValues(alpha: 0.35),
          borderRadius: BorderRadius.circular(20),
          child: Semantics(
            button: true,
            child: InkWell(
              borderRadius: BorderRadius.circular(20),
              onTap: controller.pickAndLoadBackup,
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(vertical: 40),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(
                      color: scheme.primary.withValues(alpha: 0.45), width: 2),
                ),
                child: Column(
                  children: [
                    Icon(Icons.search, size: 56, color: scheme.primary),
                    const SizedBox(height: 12),
                    Text('Select Backup File',
                        style: Theme.of(context)
                            .textTheme
                            .titleLarge
                            ?.copyWith(fontWeight: FontWeight.w600)),
                    const SizedBox(height: 4),
                    Text('.jwlibrary files',
                        style: Theme.of(context)
                            .textTheme
                            .bodyMedium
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

// ---------------------------------------------------------------------------
// Loading
// ---------------------------------------------------------------------------

class _LoadingView extends StatelessWidget {
  const _LoadingView();

  @override
  Widget build(BuildContext context) {
    return const Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          CircularProgressIndicator(),
          SizedBox(height: 16),
          Text('Reading backup...'),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Error
// ---------------------------------------------------------------------------

class _ErrorView extends StatelessWidget {
  const _ErrorView({required this.controller});

  final ExploreController controller;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.error_outline, size: 56, color: scheme.error),
          const SizedBox(height: 12),
          Text(
            controller.errorMessage ?? 'Something went wrong.',
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodyLarge,
          ),
          if (controller.errorDetail != null) ...[
            const SizedBox(height: 8),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24),
              child: SelectableText(
                controller.errorDetail!,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
              ),
            ),
          ],
          const SizedBox(height: 20),
          FilledButton(
            onPressed: controller.reset,
            child: const Text('Try Again'),
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Loaded - stateful so the search field keeps its own TextEditingController
// across the rebuilds ExploreController's notifyListeners() triggers.
// ---------------------------------------------------------------------------

class _LoadedView extends StatefulWidget {
  const _LoadedView({
    required this.controller,
    required this.collapsedGroups,
    required this.onToggleGroup,
    required this.onExpandAll,
    required this.onCollapseAll,
  });

  final ExploreController controller;
  final Set<String> collapsedGroups;
  final void Function(String groupKey) onToggleGroup;
  final VoidCallback onExpandAll;
  final VoidCallback onCollapseAll;

  @override
  State<_LoadedView> createState() => _LoadedViewState();
}

class _LoadedViewState extends State<_LoadedView> {
  late final TextEditingController _searchText =
      TextEditingController(text: widget.controller.filterText);

  @override
  void dispose() {
    _searchText.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final controller = widget.controller;
    final search = controller.search;
    final filtered = controller.filteredNotes;
    final byGroup = <String, List<NoteEntry>>{};
    for (final n in filtered) {
      byGroup.putIfAbsent(n.groupKey, () => <NoteEntry>[]).add(n);
    }
    final groupKeys = byGroup.keys.toList()..sort();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                controller.sourceFileName,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context)
                    .textTheme
                    .titleMedium
                    ?.copyWith(fontWeight: FontWeight.w600),
              ),
            ),
            TextButton(
              onPressed: controller.reset,
              child: const Text('Change file'),
            ),
          ],
        ),
        const SizedBox(height: 12),
        // Material 3's own search field: elevated pill shape, proper
        // leading/trailing icon slots, correct theming for light and dark -
        // the "real search window" look, not a plain bordered text box.
        SearchBar(
          controller: _searchText,
          autoFocus: true,
          hintText: 'Filter notes by keyword...',
          leading: const Icon(Icons.search),
          trailing: [
            if (_searchText.text.isNotEmpty)
              IconButton(
                tooltip: 'Clear search',
                icon: const Icon(Icons.clear),
                onPressed: () {
                  _searchText.clear();
                  controller.setFilter('');
                  setState(() {});
                },
              ),
          ],
          onChanged: (value) {
            controller.setFilter(value);
            setState(() {}); // refresh the trailing clear-button visibility
          },
        ),
        const SizedBox(height: 6),
        Text(
          search.isEmpty
              ? '${controller.allNotes.length} note'
                  '${controller.allNotes.length == 1 ? '' : 's'}'
              : '${filtered.length} of ${controller.allNotes.length} notes match',
          style: Theme.of(context)
              .textTheme
              .bodySmall
              ?.copyWith(color: scheme.onSurfaceVariant),
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            TextButton(
                onPressed: widget.onExpandAll,
                child: const Text('Expand all')),
            TextButton(
                onPressed: widget.onCollapseAll,
                child: const Text('Collapse all')),
          ],
        ),
        const SizedBox(height: 4),
        Expanded(
          child: filtered.isEmpty
              ? Center(
                  child: Text(
                    'No notes match that filter.',
                    style: Theme.of(context)
                        .textTheme
                        .bodyLarge
                        ?.copyWith(color: scheme.onSurfaceVariant),
                  ),
                )
              : ListView.builder(
                  itemCount: groupKeys.length,
                  itemBuilder: (context, index) {
                    final key = groupKeys[index];
                    final notes = byGroup[key]!;
                    final collapsed = widget.collapsedGroups.contains(key);
                    return Card(
                      elevation: 0,
                      color: scheme.primaryContainer.withValues(alpha: 0.14),
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14)),
                      margin: const EdgeInsets.only(bottom: 8),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          ListTile(
                            title: HighlightedText(
                              key,
                              matches: search.matchesIn(key),
                              style: const TextStyle(
                                  fontWeight: FontWeight.w600),
                            ),
                            trailing: Icon(collapsed
                                ? Icons.expand_more
                                : Icons.expand_less),
                            onTap: () => widget.onToggleGroup(key),
                          ),
                          if (!collapsed)
                            ...notes.map((n) => Padding(
                                  padding: const EdgeInsets.fromLTRB(
                                      16, 0, 16, 12),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      if (n.title.isNotEmpty)
                                        HighlightedText(
                                          n.title,
                                          matches: search.matchesIn(n.title),
                                          style: const TextStyle(
                                              fontWeight: FontWeight.w500),
                                        ),
                                      if (n.content.isNotEmpty)
                                        HighlightedText(
                                          n.content,
                                          matches:
                                              search.matchesIn(n.content),
                                          maxLines: 3,
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      if (n.tags.isNotEmpty)
                                        Padding(
                                          padding:
                                              const EdgeInsets.only(top: 4),
                                          child: HighlightedText(
                                            n.tags.join(', '),
                                            matches: search
                                                .matchesIn(n.tags.join(', ')),
                                            style: Theme.of(context)
                                                .textTheme
                                                .bodySmall
                                                ?.copyWith(
                                                    color: scheme
                                                        .onSurfaceVariant),
                                          ),
                                        ),
                                    ],
                                  ),
                                )),
                        ],
                      ),
                    );
                  },
                ),
        ),
        const SizedBox(height: 8),
        Text(
          "Exports whatever's currently shown above - filter first to "
          'export just a subset.',
          style: Theme.of(context)
              .textTheme
              .bodySmall
              ?.copyWith(color: scheme.onSurfaceVariant),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            OutlinedButton.icon(
              onPressed: controller.hasResults
                  ? () => controller.exportAs(ExportFormat.markdown)
                  : null,
              icon: const Icon(Icons.download_outlined),
              label: const Text('Export Markdown'),
            ),
            OutlinedButton.icon(
              onPressed: controller.hasResults
                  ? () => controller.exportAs(ExportFormat.csv)
                  : null,
              icon: const Icon(Icons.download_outlined),
              label: const Text('Export CSV'),
            ),
            OutlinedButton.icon(
              onPressed: controller.hasResults
                  ? () => controller.exportAs(ExportFormat.json)
                  : null,
              icon: const Icon(Icons.download_outlined),
              label: const Text('Export JSON'),
            ),
          ],
        ),
      ],
    );
  }
}
