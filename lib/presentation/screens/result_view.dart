import 'dart:io';

import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;

import '../../domain/merge/merge_report.dart';
import '../../infrastructure/platform/share_backup.dart';
import '../../l10n/l10n.dart';
import '../state/merge_controller.dart';
import '../widgets/big_button.dart';
import '../widgets/details_toggle.dart';
import '../widgets/numbered_steps.dart';

/// The finished merge: what it did, saving it, and what to do with it.
class ResultView extends StatelessWidget {
  const ResultView({super.key, required this.controller});

  final MergeController controller;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final report = controller.report ?? MergeReport();
    final good = report.integrityOk;
    final saved = controller.savedPath;
    final notices = report.noticeCounts;
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final color = good ? Colors.green : scheme.error;
    return Center(
      child: SingleChildScrollView(
        child: Column(
          children: [
            Container(
              width: 96,
              height: 96,
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.12),
                shape: BoxShape.circle,
              ),
              child: Icon(good ? Icons.check_rounded : Icons.error_rounded,
                  size: 64, color: color),
            ),
            const SizedBox(height: 20),
            Text(good ? l10n.readyTitle : l10n.damagedTitle,
                textAlign: TextAlign.center,
                style: text.headlineSmall
                    ?.copyWith(fontWeight: FontWeight.w700)),
            const SizedBox(height: 8),
            Text(good ? _summary(l10n, report) : l10n.damagedText,
                textAlign: TextAlign.center, style: text.bodyLarge),
            const SizedBox(height: 20),
            if (saved != null) ...[
              Icon(Icons.task_alt, color: Colors.green.shade700),
              const SizedBox(height: 6),
              Text(_savedLocation(l10n, saved),
                  textAlign: TextAlign.center, style: text.bodyMedium),
              const SizedBox(height: 20),
              NextSteps(
                onShare: Platform.isAndroid ? controller.shareResult : null,
                onShowInFolder:
                    Platform.isWindows ? () => showInFolder(saved) : null,
              ),
            ] else if (good) ...[
              if (controller.saveFailed)
                Padding(
                  padding: const EdgeInsets.only(bottom: 16),
                  child: Semantics(
                    liveRegion: true,
                    child: Text(l10n.saveFailed,
                        textAlign: TextAlign.center,
                        style: text.bodyLarge?.copyWith(
                            color: scheme.error, fontWeight: FontWeight.w600)),
                  ),
                ),
              BigButton(
                icon: Icons.save_alt,
                label: l10n.chooseWhereToSave,
                onPressed: () => controller.saveResult(title: l10n.dialogSave),
              ),
            ],
            if (good) ...[
              if (notices.isNotEmpty)
                _Notices([
                  for (final MapEntry(key: kind, value: count)
                      in notices.entries)
                    _noticeText(l10n, kind, count),
                ]),
              _Changes(report.categorySummaries()),
            ],
            if (report.warnings.isNotEmpty) DetailsToggle(report.warnings),
            const SizedBox(height: 12),
            TextButton(
              onPressed: controller.reset,
              style: TextButton.styleFrom(minimumSize: const Size(0, 48)),
              child: Text(l10n.startNewMerge,
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 16)),
            ),
          ],
        ),
      ),
    );
  }
}

String _summary(AppLocalizations l10n, MergeReport report) => [
      report.categorySummaries().isEmpty ? l10n.nothingNew : l10n.combined,
      l10n.itHolds(l10n.noteCount(report.totalNotes),
          l10n.highlightCount(report.totalHighlights)),
    ].join(' ');

String _categoryName(AppLocalizations l10n, MergeCategory category) =>
    switch (category) {
      MergeCategory.notes => l10n.catNotes,
      MergeCategory.highlights => l10n.catHighlights,
      MergeCategory.bookmarks => l10n.catBookmarks,
      MergeCategory.typedAnswers => l10n.catAnswers,
      MergeCategory.tags => l10n.catTags,
      MergeCategory.taggedItems => l10n.catTagged,
      MergeCategory.playlists => l10n.catPlaylists,
      MergeCategory.playlistItems => l10n.catPlaylistItems,
      MergeCategory.photosAndFiles => l10n.catMedia,
    };

String _noticeText(AppLocalizations l10n, MergeNotice kind, int count) =>
    switch (kind) {
      MergeNotice.notesDiffer => l10n.noticeNotesDiffer(count),
      MergeNotice.answersDiffer => l10n.noticeAnswersDiffer(count),
      MergeNotice.highlightsCombined => l10n.noticeHighlightsCombined(count),
      MergeNotice.bookmarksFull => l10n.noticeBookmarksFull(count),
      MergeNotice.highlightsSkipped => l10n.noticeHighlightsSkipped(count),
      MergeNotice.notesDetached => l10n.noticeNotesDetached(count),
      MergeNotice.playlistsSkipped => l10n.noticePlaylistsSkipped(count),
      MergeNotice.mediaMissing => l10n.noticeMediaMissing(count),
      MergeNotice.dataLeftOut => l10n.noticeDataLeftOut,
    };

/// The full path on a computer. Phones hand back an address that means
/// nothing to people, so there it is only the file's name, if it has one.
String _savedLocation(AppLocalizations l10n, String savedPath) {
  if (!Platform.isAndroid && !Platform.isIOS) return l10n.savedTo(savedPath);
  final name = p.basename(savedPath);
  return name.isEmpty || name.contains(RegExp('[%:]'))
      ? l10n.savedOnDevice
      : l10n.savedAs(name);
}

/// How much the older backups added.
class _Changes extends StatelessWidget {
  const _Changes(this.changes);

  final List<CategorySummary> changes;

  @override
  Widget build(BuildContext context) {
    if (changes.isEmpty) return const SizedBox.shrink();
    final l10n = context.l10n;
    final scheme = Theme.of(context).colorScheme;
    final style = Theme.of(context).textTheme.bodyLarge;
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(top: 16),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest.withValues(alpha: 0.5),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        children: [
          for (final change in changes)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Row(
                children: [
                  Expanded(
                      child: Text(_categoryName(l10n, change.category),
                          style: style)),
                  const SizedBox(width: 12),
                  Flexible(
                    child: Text(
                      [
                        if (change.added > 0) l10n.added(change.added),
                        if (change.updated > 0) l10n.updated(change.updated),
                      ].join(', '),
                      textAlign: TextAlign.end,
                      style: style?.copyWith(
                          color: scheme.onSurfaceVariant,
                          fontWeight: FontWeight.w600),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

/// Choices the merge made that people may want to look at.
class _Notices extends StatelessWidget {
  const _Notices(this.notices);

  final List<String> notices;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(top: 16),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: scheme.tertiaryContainer.withValues(alpha: 0.4),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(context.l10n.goodToKnow,
              style: text.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
          for (final notice in notices)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(notice, style: text.bodyLarge),
            ),
        ],
      ),
    );
  }
}

/// What to do with the merged backup once it is saved.
@visibleForTesting
class NextSteps extends StatelessWidget {
  const NextSteps({super.key, this.onShare, this.onShowInFolder});

  /// Sends the backup to another device. Null hides the button.
  final Future<bool> Function()? onShare;

  /// Shows the saved file in its folder. Null hides the button.
  final VoidCallback? onShowInFolder;

  Future<void> _share(BuildContext context) async {
    final messenger = ScaffoldMessenger.of(context);
    final failed = context.l10n.shareFailed;
    if (await onShare!()) return;
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(failed)));
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final l10n = context.l10n;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: scheme.primaryContainer.withValues(alpha: 0.35),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(l10n.nextTitle,
              style: text.titleLarge?.copyWith(fontWeight: FontWeight.w700)),
          const SizedBox(height: 8),
          NumberedSteps([l10n.next1, l10n.next2, l10n.next3, l10n.next4]),
          const SizedBox(height: 8),
          Text(
            l10n.nextWarning,
            style: text.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
          ),
          if (onShare != null) ...[
            const SizedBox(height: 16),
            BigButton(
              icon: Icons.share,
              label: l10n.sendToDevice,
              onPressed: () => _share(context),
            ),
          ],
          if (onShowInFolder != null) ...[
            const SizedBox(height: 16),
            BigButton(
              icon: Icons.folder_open,
              label: l10n.showInFolder,
              onPressed: onShowInFolder,
            ),
          ],
        ],
      ),
    );
  }
}
