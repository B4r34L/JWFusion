import 'dart:async';
import 'dart:io';

import 'package:desktop_drop/desktop_drop.dart';
import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;

import '../../infrastructure/platform/play_review.dart';
import '../../infrastructure/platform/received_backups.dart';
import '../../infrastructure/platform/windows_update.dart';
import '../../l10n/l10n.dart';
import '../state/merge_controller.dart';
import '../widgets/big_button.dart';
import '../widgets/details_toggle.dart';
import '../widgets/find_backup_help.dart';
import '../widgets/update_card.dart';
import 'explore_screen.dart';
import 'result_view.dart';
import 'settings_screen.dart';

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
    unawaited(listenForReceivedBackups(_receive));
  }

  Future<void> _checkForUpdate() async {
    final version = await widget.checkForUpdate();
    if (mounted && version != null) setState(() => _updateVersion = version);
  }

  /// Shows the file list, where backups shared from another app arrive, even
  /// if Settings or Explore was open.
  void _receive(List<String> paths) {
    if (!mounted) return;
    Navigator.of(context).popUntil((route) => route.isFirst);
    unawaited(controller.receive(paths));
  }

  void _onChanged() {
    if (!mounted) return;
    final notices = controller.takeNotices();
    if (notices.isNotEmpty) {
      final text = notices.map((notice) => notice(context.l10n)).join(' ');
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(text)));
    }
    // Only once a good merge has been saved: asking earlier would cover the
    // save button, and a merge that failed its integrity check can't be
    // saved at all. No-op after the first time and on every platform except
    // Android (guarded inside maybeRequestPlayReview).
    if (controller.savedPath != null) {
      unawaited(widget.requestReview());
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
    final l10n = context.l10n;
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
                tooltip: l10n.exploreTitle,
                icon: const Icon(Icons.search),
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => const ExploreScreen(),
                  ),
                ),
              ),
            ),
            IconButton(
              tooltip: l10n.settings,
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
                          ResultView(controller: controller),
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
                          l10n.dropHere,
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
    final l10n = context.l10n;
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
                Text(l10n.tagline,
                    textAlign: TextAlign.center,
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
                      onTap: () =>
                          controller.addFiles(title: l10n.dialogPickMany),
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
                                    child: Text(l10n.addMoreFiles,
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
                                          ? l10n.tapToAdd
                                          : l10n.clickToAdd,
                                      textAlign: TextAlign.center,
                                      style: Theme.of(context)
                                          .textTheme
                                          .titleLarge
                                          ?.copyWith(
                                              fontWeight: FontWeight.w600)),
                                  const SizedBox(height: 4),
                                  Text(l10n.jwlibraryFiles,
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
                      l10n.addTwoToStart,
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
                        if (_dateOf(path) case final date?)
                          MaterialLocalizations.of(context)
                              .formatShortDate(date),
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
                          title: Wrap(
                            crossAxisAlignment: WrapCrossAlignment.center,
                            spacing: 8,
                            children: [
                              Text(p.basename(path),
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis),
                              if (isNewest)
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 8, vertical: 2),
                                  decoration: BoxDecoration(
                                    color: scheme.primary,
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  child: Text(l10n.newest,
                                      style: TextStyle(
                                          color: scheme.onPrimary,
                                          fontSize: 12,
                                          fontWeight: FontWeight.w600)),
                                ),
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
                            tooltip: l10n.remove,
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
        BigButton(
          icon: Icons.merge_type,
          label: switch (controller.selectedFiles.length) {
            < 2 && final count => l10n.mergeAddMore(2 - count),
            final count => l10n.mergeBackups(count),
          },
          onPressed: controller.canMerge ? controller.startMerge : null,
        ),
        const SizedBox(height: 8),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// Processing and failure
// ---------------------------------------------------------------------------

class _ProcessingView extends StatelessWidget {
  const _ProcessingView({required this.controller});

  final MergeController controller;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final text = Theme.of(context).textTheme;
    final quiet = TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant);
    return Center(
      child: SingleChildScrollView(
        child: Column(
          children: [
            SizedBox(
              width: 120,
              height: 120,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  CircularProgressIndicator(
                    value: controller.progress <= 0 ? null : controller.progress,
                    strokeWidth: 8,
                  ),
                  Padding(
                    padding: const EdgeInsets.all(16),
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text('${(controller.progress * 100).round()}%',
                          style: text.headlineSmall
                              ?.copyWith(fontWeight: FontWeight.w700)),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 28),
            Text(l10n.merging,
                textAlign: TextAlign.center,
                style:
                    text.titleLarge?.copyWith(fontWeight: FontWeight.w600)),
            const SizedBox(height: 8),
            Text(controller.progressMessage(l10n),
                textAlign: TextAlign.center,
                style: text.bodyLarge?.merge(quiet)),
            const SizedBox(height: 8),
            Text(l10n.fewSeconds,
                textAlign: TextAlign.center,
                style: text.bodyMedium?.merge(quiet)),
            const SizedBox(height: 24),
            TextButton.icon(
              onPressed: controller.cancelMerge,
              icon: const Icon(Icons.close),
              label: Text(l10n.cancel, style: const TextStyle(fontSize: 16)),
              style: TextButton.styleFrom(minimumSize: const Size(0, 48)),
            ),
          ],
        ),
      ),
    );
  }
}

class _FailureView extends StatelessWidget {
  const _FailureView({required this.controller});

  final MergeController controller;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    return Center(
      child: SingleChildScrollView(
        child: Column(
          children: [
            Icon(Icons.error_outline, size: 72, color: scheme.error),
            const SizedBox(height: 16),
            Text(l10n.wentWrong,
                textAlign: TextAlign.center,
                style: text.headlineSmall
                    ?.copyWith(fontWeight: FontWeight.w700)),
            const SizedBox(height: 8),
            Text((controller.errorMessage ?? (l) => l.errorMerge)(l10n),
                textAlign: TextAlign.center, style: text.bodyLarge),
            const SizedBox(height: 8),
            Text(l10n.originalsSafe,
                textAlign: TextAlign.center,
                style: text.bodyMedium
                    ?.copyWith(color: scheme.onSurfaceVariant)),
            if (controller.errorDetail case final detail?)
              DetailsToggle([detail]),
            const SizedBox(height: 24),
            BigButton(
              icon: Icons.refresh,
              label: l10n.tryAgain,
              onPressed: controller.retryAfterFailure,
            ),
          ],
        ),
      ),
    );
  }
}
