import 'package:flutter/material.dart';

/// Read-only display of the limits returned by `tenants.get`.
/// `Wrap` (not `Row`) so the chips reflow instead of overflowing on a
/// narrow desktop window.
class TenantLimitsSummary extends StatelessWidget {
  const TenantLimitsSummary({
    super.key,
    required this.maxDevices,
    required this.maxBranches,
    this.maxKdsScreens,
    this.kdsScreensUsed,
  });

  final int maxDevices;
  final int maxBranches;

  /// plan_kds_license_limit.md (0168): the KDS chip shows only when the
  /// gateway sent BOTH numbers (an older gateway sends neither).
  final int? maxKdsScreens;
  final int? kdsScreensUsed;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 12,
      runSpacing: 8,
      children: [
        _LimitChip(
          icon: Icons.devices_rounded,
          label: 'حد الأجهزة',
          value: maxDevices,
        ),
        _LimitChip(
          icon: Icons.account_tree_rounded,
          label: 'حد الفروع',
          value: maxBranches,
        ),
        if (maxKdsScreens != null && kdsScreensUsed != null)
          _kdsChip(maxKdsScreens!, kdsScreensUsed!),
      ],
    );
  }

  /// «شاشات المطبخ: N من M»; red and «— تجاوز الحد» when N > M (a lowered
  /// limit never disconnects a paired screen, it only blocks new pairings).
  Widget _kdsChip(int limit, int used) {
    final over = used > limit;
    return _LimitChip(
      icon: Icons.kitchen_outlined,
      label: 'شاشات المطبخ',
      value: used,
      text: over
          ? 'شاشات المطبخ: $used من $limit — تجاوز الحد'
          : 'شاشات المطبخ: $used من $limit',
      danger: over,
    );
  }
}

class _LimitChip extends StatelessWidget {
  const _LimitChip({
    required this.icon,
    required this.label,
    required this.value,
    this.text,
    this.danger = false,
  });

  final IconData icon;
  final String label;
  final int value;

  /// Replaces the default «label: value» text.
  final String? text;

  /// Red styling (over a limit).
  final bool danger;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: danger ? Colors.red.shade50 : Colors.indigo.shade50,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            icon,
            size: 16,
            color: danger ? Colors.red.shade700 : Colors.indigo.shade700,
          ),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              text ?? '$label: $value',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 12,
                color: danger ? Colors.red.shade800 : Colors.indigo.shade800,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
