import 'package:flutter/material.dart';

import '../tenant_suspension_texts.dart';
import 'suspension_badge.dart';

/// Below this width a row wraps: the buttons go under the text.
const double kSuspensionRowWrapWidth = 560;

/// The action button of a row.
class SuspensionRowAction {
  const SuspensionRowAction({
    required this.label,
    required this.restore,
    required this.onPressed,
  });

  final String label;

  /// True for «استعادة» (green), false for «إيقاف» (red).
  final bool restore;

  /// `null` disables the button.
  final VoidCallback? onPressed;
}

/// One row of the suspension section (a branch, a POS device or a kitchen
/// screen): icon, name, badge, type, suspension time and reason, an optional
/// hint and one action. Responsive: from [kSuspensionRowWrapWidth] up the
/// action sits beside the text, below it the action drops under the text.
class SuspensionRow extends StatelessWidget {
  const SuspensionRow({
    super.key,
    required this.icon,
    required this.title,
    required this.typeLabel,
    this.badge,
    this.badgeColor,
    this.suspendedAt,
    this.reason = '',
    this.hint,
    this.action,
    this.leading,
  });

  final IconData icon;
  final String title;
  final String typeLabel;
  final String? badge;
  final Color? badgeColor;
  final DateTime? suspendedAt;
  final String reason;
  final String? hint;
  final SuspensionRowAction? action;

  /// Optional widget before the icon (the expand toggle of a branch).
  final Widget? leading;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final wide = constraints.maxWidth >= kSuspensionRowWrapWidth;
        final info = _info();
        final button = action == null ? null : _button(action!);
        if (wide) {
          return Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              if (leading != null) leading!,
              Expanded(child: info),
              if (button != null) ...[const SizedBox(width: 12), button],
            ],
          );
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (leading != null) leading!,
                Expanded(child: info),
              ],
            ),
            if (button != null)
              Padding(padding: const EdgeInsets.only(top: 6), child: button),
          ],
        );
      },
    );
  }

  Widget _info() {
    final detail = _detail();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 4,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Icon(icon, size: 18, color: Colors.indigo.shade400),
            Text(
              title,
              style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
            ),
            if (badge != null)
              SuspensionBadge(label: badge!, color: badgeColor),
          ],
        ),
        Padding(
          padding: const EdgeInsets.only(top: 2),
          child: Text(
            typeLabel,
            style: TextStyle(fontSize: 11, color: Colors.grey.shade600),
          ),
        ),
        if (detail != null)
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Text(
              detail,
              style: TextStyle(
                fontSize: 12,
                color: Colors.grey.shade800,
                height: 1.4,
              ),
            ),
          ),
        if (hint != null)
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Text(
              hint!,
              style: TextStyle(fontSize: 11, color: Colors.orange.shade900),
            ),
          ),
      ],
    );
  }

  /// «وقت الإيقاف: {time} — السبب: {reason}», each part only when the data has it.
  String? _detail() {
    final parts = <String>[
      if (suspendedAt != null)
        'وقت الإيقاف: ${formatSuspensionTime(suspendedAt!)}',
      if (reason.isNotEmpty) 'السبب: $reason',
    ];
    return parts.isEmpty ? null : parts.join(' — ');
  }

  Widget _button(SuspensionRowAction action) {
    final color = action.restore ? Colors.green.shade700 : Colors.red.shade700;
    return OutlinedButton(
      onPressed: action.onPressed,
      style: OutlinedButton.styleFrom(
        foregroundColor: color,
        side: BorderSide(color: color.withValues(alpha: 0.6)),
      ),
      child: Text(action.label),
    );
  }
}
