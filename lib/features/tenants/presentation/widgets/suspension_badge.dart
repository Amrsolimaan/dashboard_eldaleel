import 'package:flutter/material.dart';

/// A small pill badge such as «موقوف». Used by the suspension section and the
/// limits dialog's item lists.
class SuspensionBadge extends StatelessWidget {
  const SuspensionBadge({super.key, required this.label, this.color});

  final String label;

  /// Defaults to red.
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final tone = color ?? Colors.red.shade700;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: tone.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(99),
        border: Border.all(color: tone.withValues(alpha: 0.4)),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 11,
          color: tone,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}
