import 'package:flutter/material.dart';

import '../tenant_suspension_texts.dart';
import 'suspension_badge.dart';

/// One row of [TenantLimitsCloseSection]: an active item the owner may pick
/// to close. [disabledReason] (not null) makes the row not selectable and is
/// shown under it. [suspended] adds a «موقوف» marker (a suspended item still
/// counts and can still be selected).
class TenantCloseOption {
  const TenantCloseOption({
    required this.id,
    required this.title,
    required this.details,
    this.disabledReason,
    this.suspended = false,
  });

  final String id;
  final String title;
  final String details;
  final String? disabledReason;
  final bool suspended;
}

/// plan_kds_license_limit.md Phase 4/5 (section 8): the list of ACTIVE items
/// of one type with checkboxes and the counter «تم اختيار X من Y», shown when
/// a limit is lowered below the active count. Y ([required]) is the exact
/// number the server wants closed; the dialog keeps Save disabled until the
/// selection matches it.
///
/// Responsive: the rows wrap their text (long Arabic names take two lines at
/// most for the title) and the list scrolls inside a bounded height, so many
/// items never push the dialog's buttons away.
class TenantLimitsCloseSection extends StatelessWidget {
  const TenantLimitsCloseSection({
    super.key,
    required this.title,
    required this.options,
    required this.selected,
    required this.required,
    required this.enabled,
    required this.onToggle,
  });

  final String title;
  final List<TenantCloseOption> options;
  final Set<String> selected;
  final int required;
  final bool enabled;
  final void Function(String id, bool value) onToggle;

  static const double _maxListHeight = 220;

  @override
  Widget build(BuildContext context) {
    final count = selected.length;
    final counterColor = count == required
        ? Colors.green.shade700
        : count > required
        ? Colors.red
        : Colors.grey.shade700;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: Colors.indigo.shade50.withValues(alpha: 0.5),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: Colors.indigo.shade100),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            title,
            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 4),
          Text(
            'تم اختيار $count من $required',
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: counterColor,
            ),
          ),
          const SizedBox(height: 6),
          ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: _maxListHeight),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (final option in options)
                    CheckboxListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      controlAffinity: ListTileControlAffinity.leading,
                      value: option.disabledReason == null &&
                          selected.contains(option.id),
                      onChanged: enabled && option.disabledReason == null
                          ? (value) => onToggle(option.id, value ?? false)
                          : null,
                      title: Row(
                        children: [
                          Flexible(
                            child: Text(
                              option.title,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontSize: 13),
                            ),
                          ),
                          if (option.suspended) ...[
                            const SizedBox(width: 8),
                            const SuspensionBadge(label: suspendedBadge),
                          ],
                        ],
                      ),
                      subtitle: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            option.details,
                            style: TextStyle(
                              fontSize: 11,
                              color: Colors.grey.shade700,
                              height: 1.3,
                            ),
                          ),
                          if (option.disabledReason != null)
                            Text(
                              option.disabledReason!,
                              style: TextStyle(
                                fontSize: 11,
                                color: Colors.orange.shade900,
                                height: 1.3,
                              ),
                            ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
