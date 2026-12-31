import 'package:flutter/material.dart';

/// The one obvious button of a screen: full width, and it grows with its
/// text, so that nothing is cut off at the largest text sizes.
class BigButton extends StatelessWidget {
  const BigButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
  });

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    return FilledButton(
      onPressed: onPressed,
      style: FilledButton.styleFrom(
        minimumSize: const Size.fromHeight(60),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 28),
            const SizedBox(width: 10),
          ],
          Flexible(
            child: Text(label,
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 20)),
          ),
        ],
      ),
    );
  }
}
