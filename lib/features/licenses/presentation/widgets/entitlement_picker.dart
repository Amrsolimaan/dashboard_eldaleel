import 'package:flutter/material.dart';

import '../../../../core/constants/entitlement_keys.dart';

/// Grouped entitlement key picker for the activation (Generate) flow and the
/// license entitlement editor.
///
/// Controlled widget: the parent owns the selected-key set and receives every
/// change via [onChanged]. Exposes "select all / clear all", grouped keys,
/// deny-by-default copy, and a parent/child consistency warning (warn, not
/// block).
class EntitlementPicker extends StatelessWidget {
  final Set<String> selectedKeys;
  final ValueChanged<Set<String>> onChanged;
  final bool enabled;

  const EntitlementPicker({
    super.key,
    required this.selectedKeys,
    required this.onChanged,
    this.enabled = true,
  });

  void _toggle(String key) {
    if (!enabled) return;
    final next = Set<String>.from(selectedKeys);
    if (!next.add(key)) next.remove(key);
    onChanged(next);
  }

  @override
  Widget build(BuildContext context) {
    final primary = Theme.of(context).colorScheme.primary;
    final unreachable = unreachableChildKeys(selectedKeys);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                'الصلاحيات الممنوحة (${selectedKeys.length}/${allEntitlementKeys.length})',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: Colors.grey.shade700,
                ),
              ),
            ),
            TextButton.icon(
              onPressed: !enabled ||
                      selectedKeys.length == allEntitlementKeys.length
                  ? null
                  : () => onChanged(allEntitlementKeys.toSet()),
              icon: const Icon(Icons.select_all_rounded, size: 16),
              label: const Text('تحديد الكل'),
              style: TextButton.styleFrom(
                foregroundColor: primary,
                visualDensity: VisualDensity.compact,
              ),
            ),
            TextButton.icon(
              onPressed: !enabled || selectedKeys.isEmpty
                  ? null
                  : () => onChanged(<String>{}),
              icon: const Icon(Icons.deselect_rounded, size: 16),
              label: const Text('إلغاء الكل'),
              style: TextButton.styleFrom(
                foregroundColor: Colors.grey.shade600,
                visualDensity: VisualDensity.compact,
              ),
            ),
          ],
        ),
        const SizedBox(height: 4),
        Text(
          'كل ما لم يُحدد = محجوب على العميل (رفض افتراضي).',
          style: TextStyle(fontSize: 11, color: Colors.grey.shade500),
        ),
        if (unreachable.isNotEmpty) ...[
          const SizedBox(height: 8),
          _WarningBanner(unreachable: unreachable),
        ],
        const SizedBox(height: 8),
        _GroupSection(
          title: 'الشاشات الرئيسية',
          keys: mainEntitlementKeys,
          selectedKeys: selectedKeys,
          onToggle: _toggle,
          enabled: enabled,
        ),
        _GroupSection(
          title: 'الإعدادات — تبويبات فرعية',
          keys: settingsEntitlementKeys,
          selectedKeys: selectedKeys,
          onToggle: _toggle,
          enabled: enabled,
        ),
        _GroupSection(
          title: 'التقارير — تبويبات فرعية',
          keys: reportsEntitlementKeys,
          selectedKeys: selectedKeys,
          onToggle: _toggle,
          enabled: enabled,
        ),
        _GroupSection(
          title: 'مزايا إضافية — مفعّلة افتراضيًا',
          keys: featureEntitlementKeys,
          selectedKeys: selectedKeys,
          onToggle: _toggle,
          enabled: enabled,
        ),
      ],
    );
  }
}

class _GroupSection extends StatelessWidget {
  final String title;
  final List<String> keys;
  final Set<String> selectedKeys;
  final void Function(String key) onToggle;
  final bool enabled;

  const _GroupSection({
    required this.title,
    required this.keys,
    required this.selectedKeys,
    required this.onToggle,
    required this.enabled,
  });

  String? _tooltipFor(String key) {
    switch (key) {
      case 'inventory':
        return entitlementKeyDescriptionInventory;
      case kdsEntitlementKey:
        return entitlementKeyDescriptionKds;
      case attendanceEntitlementKey:
        return entitlementKeyDescriptionAttendance;
      case employeesLeavesAdvancesEntitlementKey:
        return entitlementKeyDescriptionLeavesAdvances;
      case inventoryStocktakeEntitlementKey:
        return entitlementKeyDescriptionStocktake;
      case inventoryPurchaseOrdersEntitlementKey:
        return entitlementKeyDescriptionPurchaseOrders;
      case offersCompetitionsEntitlementKey:
        return entitlementKeyDescriptionCompetitions;
      case shiftsHistoryEntitlementKey:
        return entitlementKeyDescriptionShiftsHistory;
      default:
        return null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final primary = Theme.of(context).colorScheme.primary;

    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: Colors.grey.shade600,
            ),
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final key in keys)
                if (_tooltipFor(key) case final tooltip?)
                  Tooltip(
                    message: tooltip,
                    child: FilterChip(
                      label: Text(entitlementKeyLabel(key)),
                      selected: selectedKeys.contains(key),
                      onSelected: enabled ? (_) => onToggle(key) : null,
                      selectedColor: primary.withValues(alpha: 0.15),
                      checkmarkColor: primary,
                      labelStyle: TextStyle(
                        fontSize: 12,
                        color: selectedKeys.contains(key)
                            ? primary
                            : Colors.grey.shade700,
                      ),
                      visualDensity: VisualDensity.compact,
                    ),
                  )
                else
                  FilterChip(
                    label: Text(entitlementKeyLabel(key)),
                    selected: selectedKeys.contains(key),
                    onSelected: enabled ? (_) => onToggle(key) : null,
                    selectedColor: primary.withValues(alpha: 0.15),
                    checkmarkColor: primary,
                    labelStyle: TextStyle(
                      fontSize: 12,
                      color: selectedKeys.contains(key)
                          ? primary
                          : Colors.grey.shade700,
                    ),
                    visualDensity: VisualDensity.compact,
                  ),
            ],
          ),
        ],
      ),
    );
  }
}

class _WarningBanner extends StatelessWidget {
  final List<String> unreachable;

  const _WarningBanner({required this.unreachable});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: Colors.amber.shade50,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: Colors.amber.shade300),
      ),
      child: Text(
        'تنبيه: هذه الصلاحيات غير قابلة للوصول لأن تبويبها الرئيسي غير ممنوح: '
        '${unreachable.map(entitlementKeyLabel).join('، ')}',
        style: TextStyle(
          fontSize: 11,
          color: Colors.amber.shade800,
          height: 1.4,
        ),
      ),
    );
  }
}
