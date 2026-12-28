import 'dart:async';
import 'dart:io';

import 'package:desktop_drop/desktop_drop.dart';
import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;

import '../../domain/merge/merge_report.dart';
import '../../infrastructure/platform/play_review.dart';
import '../../infrastructure/platform/share_backup.dart';
import '../../infrastructure/platform/windows_update.dart';
import '../state/merge_controller.dart';
import '../widgets/find_backup_help.dart';
import '../widgets/numbered_steps.dart';
import '../widgets/update_card.dart';
import 'explore_screen.dart';
import 'settings_screen.dart';

const _monthAbbrev = [
  'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
  'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
];

/// e.g. "Jul 28, 2026". No `intl` dependency needed for one format.
String _friendlyDate(DateTime date) =>
    '${_monthAbbrev[date.month - 1]} ${date.day}, ${date.year}';

/// Turns whatever [BackupIo.saveMergedFile] returned into something worth
/// showing on the success screen. On desktop it's a real filesystem path,
/// so the full path stays useful. On Android/iOS it's a raw SAF content URI
/// (e.g. `/document/raw:/storage/emulated/0/Download/...`) - QA correctly
/// flagged that showing that verbatim looks broken. There's no reliable way
/// to turn an arbitrary content URI back into a friendly folder name across
/// every Android vendor/version, so rather than guess and risk showing
/// something *wrong*, mobile just confirms the file name it's confident
/// about.
String _friendlySavedLocation(String savedPath) {
  if (Platform.isAndroid || Platform.isIOS) {
    final name = p.basename(savedPath);
    // A real filename won't contain URI-encoding leftovers; if it does,
    // this wasn't a clean path segment and isn't worth showing at all.
    final looksLikeAFileName =
        name.isNotEmpty && !name.contains('%') && !name.contains(':');
    return looksLikeAFileName
        ? 'Saved as $name'
        : 'Saved to your device.';
  }
  return 'Saved to:\n$savedPath';
}

/// Best-effort last-modified time for a selected file. Returns null rather
/// than throwing if the file was moved/deleted after being picked.
DateTime? _modifiedTimeOrNull(String path) {
  try {
    return File(path).statSync().modified;
  } on Object {
    return null;
  }
}

/// The single dashboard screen. Three states:
/// * Idle       - add files, review the list, press Merge.
/// * Processing - spinner + percentage + current stage.
/// * Success    - big checkmark + "Save merged file" prompt.
/// Deliberately minimal: one obvious action at every moment, large targets
/// and large text so it works for any age.
class DashboardScreen extends StatefulWidget {
  const DashboardScreen({
    super.key,
    @visibleForTesting this.controller,
    @visibleForTesting this.requestReview = maybeRequestPlayReview,
    @visibleForTesting this.checkForUpdate = checkForWindowsUpdate,
  });

  final MergeController? controller;
  final Future<void> Function() requestReview;
  final Future<String?> Function() checkForUpdate;

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  late final MergeController controller =
      widget.controller ?? MergeController();
  bool _dragging = false;

  /// Newer version to offer, or null. "Not now" clears it until the app is
  /// next opened.
  String? _updateVersion;

  @override
  void initState() {
    super.initState();
    controller.addListener(_onChanged);
    unawaited(_checkForUpdate());
  }

  Future<void> _checkForUpdate() async {
    final version = await widget.checkForUpdate();
    if (mounted && version != null) setState(() => _updateVersion = version);
  }

  void _onChanged() {
    final rejection = controller.dropRejectionMessage;
    if (rejection != null) {
      controller.clearDropRejection();
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(rejection)));
    }
    // Only once a good merge has been saved: asking earlier would cover the
    // save button, and a merge that failed its integrity check can't be
    // saved at all. No-op after the first time and on every platform except
    // Android (guarded inside maybeRequestPlayReview).
    if (controller.savedPath != null) {
      unawaited(widget.requestReview());
    }
    if (mounted) setState(() {});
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
    return PopScope(
      // Dashboard is always the root/home route, so a system Back press
      // here would otherwise exit the app outright - fine from Idle, but
      // QA correctly flagged that a single Back from the merge-ready
      // (success) screen closing the whole app is jarring right after a
      // merge just finished. Only intercept in that one state; every other
      // phase keeps the normal system Back behaviour.
      canPop: controller.phase != MergePhase.success,
      onPopInvokedWithResult: (didPop, result) {
        if (didPop) return;
        if (controller.phase == MergePhase.success) {
          controller.reset();
        }
      },
      child: Scaffold(
        backgroundColor: scheme.surface,
        appBar: AppBar(
          title: const Text('JW Fusion'),
          centerTitle: false,
          actions: [
            // Filled-tonal, not a bare ghost icon: the plain IconButton this
            // used to be blended into the app bar and was easy to miss
            // entirely - the colored pill makes it read as a real,
            // findable action instead of decoration.
            Padding(
              padding: const EdgeInsets.only(right: 4),
              child: IconButton.filledTonal(
                tooltip: 'Explore Notes',
                icon: const Icon(Icons.search),
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => const ExploreScreen(),
                  ),
                ),
              ),
            ),
            IconButton(
              tooltip: 'Settings',
              icon: const Icon(Icons.settings_outlined),
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => const SettingsScreen(),
                ),
              ),
            ),
          ],
        ),
        body: DropTarget(
          onDragDone: (details) async {
            setState(() => _dragging = false);
            await controller.addDroppedPaths(
                details.files.map((f) => f.path).toList());
          },
          onDragEntered: (_) => setState(() => _dragging = true),
          onDragExited: (_) => setState(() => _dragging = false),
          child: Stack(
            children: [
              SafeArea(
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 720),
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: switch (controller.phase) {
                        MergePhase.idle => _IdleView(
                            controller: controller,
                            updateVersion: _updateVersion,
                            onDismissUpdate: () =>
                                setState(() => _updateVersion = null),
                          ),
                        MergePhase.processing =>
                          _ProcessingView(controller: controller),
                        MergePhase.success =>
                          _SuccessView(controller: controller),
                        MergePhase.failure =>
                          _FailureView(controller: controller),
                      },
                    ),
                  ),
                ),
              ),
              if (_dragging)
                IgnorePointer(
                  child: Container(
                    color: scheme.primary.withValues(alpha: 0.10),
                    child: Center(
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 28, vertical: 18),
                        decoration: BoxDecoration(
                          color: scheme.surface,
                          borderRadius: BorderRadius.circular(16),
                          border:
                              Border.all(color: scheme.primary, width: 2),
                        ),
                        child: Text(
                          'Drop .jwlibrary backups anywhere',
                          style: Theme.of(context)
                              .textTheme
                              .titleMedium
                              ?.copyWith(fontWeight: FontWeight.w600),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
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
  const _IdleView({
    required this.controller,
    required this.updateVersion,
    required this.onDismissUpdate,
  });

  final MergeController controller;
  final String? updateVersion;
  final VoidCallback onDismissUpdate;

  /// When the backup at [path] was last changed. The date inside the backup
  /// comes first, as in the merge engine. The file's own date only stands in
  /// for it on desktop: on phones it is the moment the file was picked.
  DateTime? _dateOf(String path) =>
      controller.detailsOf(path).date?.toLocal() ??
      (_pathIsUsefulHere ? _modifiedTimeOrNull(path) : null);

  /// Path of the selected file with the latest date, or null if there aren't
  /// at least two files or any date is unknown, because then the newest one
  /// can't be told for sure. The merge engine keeps whichever record is newest across all
  /// selected backups, so surfacing which *file* is newest here removes
  /// the guesswork of an otherwise invisible rule.
  String? _newestPath() {
    String? newestPath;
    DateTime? newestTime;
    for (final path in controller.selectedFiles) {
      final modified = _dateOf(path);
      if (modified == null) return null;
      if (newestTime == null || modified.isAfter(newestTime)) {
        newestTime = modified;
        newestPath = path;
      }
    }
    return controller.selectedFiles.length > 1 ? newestPath : null;
  }

  /// file_picker only returns a real, meaningful folder on desktop. On
  /// Android/iOS the path it hands back always points into this app's own
  /// SAF cache copy of the picked document (`/data/user/0/...`) - showing
  /// that under a file's name doesn't help anyone confirm which backup
  /// they picked, it just looks like a bug. Desktop paths are real
  /// filesystem locations and stay worth showing.
  bool get _pathIsUsefulHere => !(Platform.isAndroid || Platform.isIOS);

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final newestPath = _newestPath();
    final isMobile = Platform.isAndroid || Platform.isIOS;
    final hasFiles = controller.selectedFiles.isNotEmpty;

    // Everything above the Merge button scrolls, so all of it stays reachable
    // in a short window or on a phone held sideways. The button itself stays
    // in view: below the edge, adding files looks as if nothing happened.
    return Column(
      children: [
        Flexible(
          child: SingleChildScrollView(
            child: Column(
              children: [
                if (updateVersion case final version?) ...[
                  UpdateCard(version: version, onDismiss: onDismissUpdate),
                  const SizedBox(height: 16),
                ],
                const SizedBox(height: 8),
                Text('JW Fusion',
                    style: Theme.of(context)
                        .textTheme
                        .headlineMedium
                        ?.copyWith(fontWeight: FontWeight.w700)),
                const SizedBox(height: 4),
                Text('Combine your backups into one.',
                    style: Theme.of(context)
                        .textTheme
                        .bodyLarge
                        ?.copyWith(color: scheme.onSurfaceVariant)),
                const SizedBox(height: 24),
                // Big, obvious selection card.
                Material(
                  color: scheme.primaryContainer.withValues(alpha: 0.35),
                  borderRadius: BorderRadius.circular(20),
                  child: Semantics(
                    button: true,
                    child: InkWell(
                      borderRadius: BorderRadius.circular(20),
                      onTap: controller.addFiles,
                      child: Container(
                        width: double.infinity,
                        padding: EdgeInsets.symmetric(
                            horizontal: 16, vertical: hasFiles ? 14 : 40),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(
                              color: scheme.primary.withValues(alpha: 0.45),
                              width: 2),
                        ),
                        // Small once files are added, to leave the room to
                        // the list below.
                        child: hasFiles
                            ? Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Icon(Icons.add_circle_outline,
                                      size: 28, color: scheme.primary),
                                  const SizedBox(width: 12),
                                  Flexible(
                                    child: Text('Add more backup files',
                                        style: Theme.of(context)
                                            .textTheme
                                            .titleMedium
                                            ?.copyWith(
                                                fontWeight: FontWeight.w600)),
                                  ),
                                ],
                              )
                            : Column(
                                children: [
                                  Icon(Icons.add_circle_outline,
                                      size: 56, color: scheme.primary),
                                  const SizedBox(height: 12),
                                  Text(
                                      isMobile
                                          ? 'Tap to add your backup files'
                                          : 'Click to add your backup files',
                                      textAlign: TextAlign.center,
                                      style: Theme.of(context)
                                          .textTheme
                                          .titleLarge
                                          ?.copyWith(
                                              fontWeight: FontWeight.w600)),
                                  const SizedBox(height: 4),
                                  Text('.jwlibrary files',
                                      style: Theme.of(context)
                                          .textTheme
                                          .bodyMedium
                                          ?.copyWith(
                                              color: scheme.onSurfaceVariant)),
                                ],
                              ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                const FindBackupHelp(),
                const SizedBox(height: 8),
                // Selected files list - sized to its own content (not Expanded)
                // since the outer SingleChildScrollView owns scrolling now.
                if (controller.selectedFiles.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 24),
                    child: Text(
                      'Add two or more backups to get started.',
                      textAlign: TextAlign.center,
                      style: Theme.of(context)
                          .textTheme
                          .bodyLarge
                          ?.copyWith(color: scheme.onSurfaceVariant),
                    ),
                  )
                else
                  ListView.separated(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    itemCount: controller.selectedFiles.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 8),
                    itemBuilder: (context, index) {
                      final path = controller.selectedFiles[index];
                      final details = [
                        if (_dateOf(path) case final date?) _friendlyDate(date),
                        ?controller.detailsOf(path).deviceName,
                      ].join(' \u00b7 ');
                      final isNewest = path == newestPath;
                      return Card(
                        elevation: 0,
                        color: scheme.primaryContainer.withValues(alpha: 0.18),
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14)),
                        child: ListTile(
                          leading:
                              Icon(Icons.inventory_2, color: scheme.primary),
                          title: Row(
                            children: [
                              Flexible(
                                child: Text(p.basename(path),
                                    overflow: TextOverflow.ellipsis),
                              ),
                              if (isNewest) ...[
                                const SizedBox(width: 8),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 8, vertical: 2),
                                  decoration: BoxDecoration(
                                    color: scheme.primary,
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  child: Text('Newest',
                                      style: TextStyle(
                                          color: scheme.onPrimary,
                                          fontSize: 11,
                                          fontWeight: FontWeight.w600)),
                                ),
                              ],
                            ],
                          ),
                          subtitle: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              if (details.isNotEmpty)
                                Text(details,
                                    maxLines: 1, overflow: TextOverflow.ellipsis),
                              if (_pathIsUsefulHere)
                                Text(p.dirname(path),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: Theme.of(context)
                                        .textTheme
                                        .bodySmall
                                        ?.copyWith(
                                            color: scheme.onSurfaceVariant)),
                            ],
                          ),
                          trailing: IconButton(
                            tooltip: 'Remove',
                            icon: const Icon(Icons.close),
                            onPressed: () => controller.removeFile(path),
                          ),
                        ),
                      );
                    },
                  ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),
        // Big merge action.
        SizedBox(
          width: double.infinity,
          height: 64,
          child: FilledButton.icon(
            onPressed: controller.canMerge ? controller.startMerge : null,
            icon: const Icon(Icons.merge_type, size: 28),
            label: Text(
              controller.selectedFiles.length < 2
                  ? 'Merge Backups (add ${2 - controller.selectedFiles.length} more)'
                  : 'Merge ${controller.selectedFiles.length} Backups',
              style: const TextStyle(fontSize: 20),
            ),
            style: FilledButton.styleFrom(
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16)),
            ),
          ),
        ),
        const SizedBox(height: 8),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// Processing
// ---------------------------------------------------------------------------

class _ProcessingView extends StatelessWidget {
  const _ProcessingView({required this.controller});

  final MergeController controller;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final percent = (controller.progress * 100).round();
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        SizedBox(
          width: 120,
          height: 120,
          child: Stack(
            fit: StackFit.expand,
            alignment: Alignment.center,
            children: [
              CircularProgressIndicator(
                value: controller.progress <= 0 ? null : controller.progress,
                strokeWidth: 8,
              ),
              Center(
                child: Text('$percent%',
                    style: Theme.of(context)
                        .textTheme
                        .headlineSmall
                        ?.copyWith(fontWeight: FontWeight.w700)),
              ),
            ],
          ),
        ),
        const SizedBox(height: 28),
        Text('Merging your backups...',
            style: Theme.of(context)
                .textTheme
                .titleLarge
                ?.copyWith(fontWeight: FontWeight.w600)),
        const SizedBox(height: 8),
        Text(controller.progressMessage,
            style: Theme.of(context)
                .textTheme
                .bodyLarge
                ?.copyWith(color: scheme.onSurfaceVariant)),
        const SizedBox(height: 8),
        Text('This usually takes a few seconds.',
            style: Theme.of(context)
                .textTheme
                .bodyMedium
                ?.copyWith(color: scheme.onSurfaceVariant)),
        const SizedBox(height: 24),
        TextButton.icon(
          onPressed: controller.cancelMerge,
          icon: const Icon(Icons.close),
          label: const Text('Cancel'),
        ),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// Success
// ---------------------------------------------------------------------------

class _SuccessView extends StatelessWidget {
  const _SuccessView({required this.controller});

  final MergeController controller;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final report = controller.report;
    final integrityOk = report?.integrityOk ?? true;
    final saved = controller.savedPath;
    final warnings = report?.warnings ?? const <String>[];
    final categories = report?.categorySummaries() ?? const <CategorySummary>[];

    var added = 0;
    var updated = 0;
    for (final category in categories) {
      added += category.added;
      updated += category.updated;
    }

    return Center(
      child: SingleChildScrollView(
        child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 110,
          height: 110,
          decoration: BoxDecoration(
            color: (integrityOk ? Colors.green : scheme.error)
                .withValues(alpha: 0.12),
            shape: BoxShape.circle,
          ),
          child: Icon(
              integrityOk ? Icons.check_rounded : Icons.error_rounded,
              size: 72,
              color: integrityOk ? Colors.green : scheme.error),
        ),
        const SizedBox(height: 24),
        Text(
            integrityOk
                ? 'Your merged backup is ready!'
                : 'The merged backup failed its integrity check',
            textAlign: TextAlign.center,
            style: Theme.of(context)
                .textTheme
                .headlineSmall
                ?.copyWith(fontWeight: FontWeight.w700)),
        const SizedBox(height: 8),
        Text(
          integrityOk
              ? '$added records were added and $updated were refreshed '
                  'from your older backups. Everything else was already '
                  'up to date.'
              : 'The merged file did not pass its database integrity '
                  'check, so it cannot be saved. Your original backups '
                  'were not changed. Please try merging again, or use '
                  'different backup files.',
          textAlign: TextAlign.center,
          style: Theme.of(context)
              .textTheme
              .bodyLarge
              ?.copyWith(color: scheme.onSurfaceVariant),
        ),
        if (categories.isNotEmpty) ...[
          const SizedBox(height: 16),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            decoration: BoxDecoration(
              color: scheme.surfaceContainerHighest.withValues(alpha: 0.5),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Column(
              children: [
                for (final category in categories)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(category.label,
                              style: Theme.of(context).textTheme.bodyMedium),
                        ),
                        Text(
                          [
                            if (category.added > 0) '${category.added} added',
                            if (category.updated > 0)
                              '${category.updated} updated',
                          ].join(', '),
                          style: Theme.of(context)
                              .textTheme
                              .bodyMedium
                              ?.copyWith(
                                  color: scheme.onSurfaceVariant,
                                  fontWeight: FontWeight.w600),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ],
        if (warnings.isNotEmpty) ...[
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: scheme.tertiaryContainer.withValues(alpha: 0.4),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final warning in warnings)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 2),
                    child: Text('- $warning',
                        style: Theme.of(context).textTheme.bodySmall),
                  ),
              ],
            ),
          ),
        ],
        const SizedBox(height: 28),
        if (!integrityOk)
          const SizedBox.shrink()
        else if (saved == null)
          SizedBox(
            width: double.infinity,
            height: 64,
            child: FilledButton.icon(
              onPressed: controller.saveResult,
              icon: const Icon(Icons.save_alt, size: 28),
              label: const Text('Choose where to save it',
                  style: TextStyle(fontSize: 20)),
              style: FilledButton.styleFrom(
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16)),
              ),
            ),
          )
        else ...[
          Icon(Icons.task_alt, color: Colors.green.shade700),
          const SizedBox(height: 6),
          Text(_friendlySavedLocation(saved),
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodyMedium),
          const SizedBox(height: 20),
          NextSteps(
            onShare: Platform.isAndroid ? controller.shareResult : null,
            onShowInFolder:
                Platform.isWindows ? () => showInFolder(saved) : null,
          ),
        ],
        const SizedBox(height: 12),
        TextButton(
          onPressed: controller.reset,
          child: const Text('Start a new merge', style: TextStyle(fontSize: 16)),
        ),
      ],
        ),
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
    if (await onShare!()) return;
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(const SnackBar(
          content: Text("Sharing didn't open. Your backup is still saved on "
              'this device.')));
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final buttonStyle = FilledButton.styleFrom(
        minimumSize: const Size.fromHeight(56),
        shape:
            RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)));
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
          Text('What to do next',
              style: text.titleLarge?.copyWith(fontWeight: FontWeight.w700)),
          const SizedBox(height: 8),
          const NumberedSteps([
            'Open *JW Library* on this device.',
            'Choose *Personal Study*, then *Backup and Restore*.',
            'Choose *Restore a Backup* and pick the file you just saved.',
            'Send the same file to your other devices and restore it there '
                'too. Then they all match.',
          ]),
          const SizedBox(height: 8),
          Text(
            'Restoring replaces what is in JW Library now. If you added '
            'anything since you made your backups, make a new backup and '
            'merge again first.',
            style: text.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
          ),
          if (onShare != null) ...[
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: () => _share(context),
              icon: const Icon(Icons.share),
              label: const Text('Send to another device',
                  style: TextStyle(fontSize: 18)),
              style: buttonStyle,
            ),
          ],
          if (onShowInFolder != null) ...[
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: onShowInFolder,
              icon: const Icon(Icons.folder_open),
              label: const Text('Show the file in its folder',
                  style: TextStyle(fontSize: 18)),
              style: buttonStyle,
            ),
          ],
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Failure
// ---------------------------------------------------------------------------

class _FailureView extends StatelessWidget {
  const _FailureView({required this.controller});

  final MergeController controller;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Container(
          width: 110,
          height: 110,
          decoration: BoxDecoration(
            color: scheme.errorContainer.withValues(alpha: 0.5),
            shape: BoxShape.circle,
          ),
          child: Icon(Icons.error_outline, size: 64, color: scheme.error),
        ),
        const SizedBox(height: 24),
        Text('Something went wrong',
            style: Theme.of(context)
                .textTheme
                .headlineSmall
                ?.copyWith(fontWeight: FontWeight.w700)),
        const SizedBox(height: 8),
        Text(
          controller.errorMessage ?? 'Unknown error.',
          textAlign: TextAlign.center,
          style: Theme.of(context)
              .textTheme
              .bodyLarge
              ?.copyWith(color: scheme.onSurfaceVariant),
        ),
        const SizedBox(height: 6),
        Text('Your original backup files were not changed.',
            style: Theme.of(context)
                .textTheme
                .bodyMedium
                ?.copyWith(color: scheme.onSurfaceVariant)),
        const SizedBox(height: 28),
        SizedBox(
          height: 56,
          child: FilledButton.icon(
            // Keeps the selected file list intact (QA: rebuilding the
            // whole list after one bad file was frustrating) - only the
            // failed attempt's state clears. Distinct from the success
            // screen's "Start a new merge", which should still clear
            // everything.
            onPressed: controller.retryAfterFailure,
            icon: const Icon(Icons.refresh),
            label: const Text('Try again', style: TextStyle(fontSize: 18)),
          ),
        ),
      ],
    );
  }
}
