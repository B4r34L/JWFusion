import 'package:flutter/material.dart';

import '../../infrastructure/platform/windows_update.dart';

/// "Update available" message at the top of the main screen (Windows only).
///
/// After Download it stays and says what to do next, because the rest happens
/// in the browser and Windows, where the app can't help.
class UpdateCard extends StatefulWidget {
  const UpdateCard({
    super.key,
    required this.version,
    required this.onDismiss,
    this.openDownload = openWindowsUpdate,
  });

  final String version;
  final VoidCallback onDismiss;
  final Future<bool> Function() openDownload;

  @override
  State<UpdateCard> createState() => _UpdateCardState();
}

class _UpdateCardState extends State<UpdateCard> {
  /// Null until Download is pressed, then whether the browser opened.
  bool? _opened;

  Future<void> _download() async {
    final opened = await widget.openDownload();
    if (mounted) setState(() => _opened = opened);
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final message = switch (_opened) {
      null => 'JW Fusion ${widget.version} is ready to download. '
          'It is free, and your backups stay as they are.',
      true => 'The download is opening in your web browser. When it finishes, '
          'open the downloaded file and follow the steps.\n\n'
          'If Windows says "Windows protected your PC", choose "More info", '
          'then "Run anyway".',
      false => 'Your web browser did not open. To get the update, open your '
          'browser and go to jwfusion.org.',
    };
    return Semantics(
      container: true,
      liveRegion: true,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: scheme.primaryContainer,
          borderRadius: BorderRadius.circular(20),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.system_update_alt,
                    size: 28, color: scheme.onPrimaryContainer),
                const SizedBox(width: 12),
                Expanded(
                  child: Text('Update available',
                      style: text.titleLarge?.copyWith(
                          color: scheme.onPrimaryContainer,
                          fontWeight: FontWeight.w700)),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(message,
                style: text.bodyLarge
                    ?.copyWith(color: scheme.onPrimaryContainer)),
            const SizedBox(height: 16),
            Wrap(
              spacing: 12,
              runSpacing: 8,
              children: [
                FilledButton.icon(
                  onPressed: _download,
                  icon: const Icon(Icons.download),
                  label: Text(
                      _opened == null ? 'Download update' : 'Try again',
                      style: const TextStyle(fontSize: 18)),
                  style: FilledButton.styleFrom(
                      minimumSize: const Size(0, 52)),
                ),
                TextButton(
                  onPressed: widget.onDismiss,
                  style: TextButton.styleFrom(
                      foregroundColor: scheme.onPrimaryContainer,
                      minimumSize: const Size(0, 52)),
                  child: Text(_opened == null ? 'Not now' : 'Close',
                      style: const TextStyle(fontSize: 18)),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
