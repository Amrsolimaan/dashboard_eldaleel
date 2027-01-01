import 'package:flutter/material.dart';
import 'package:flutter_hooks/flutter_hooks.dart';

import '../../data/tenant_timezone_service.dart';

/// Priority order for pinned/recommended zones when search input is empty.
const List<String> _pinnedTimezones = [
  'Africa/Cairo',
  'Asia/Riyadh',
  'Asia/Dubai',
  'Asia/Kuwait',
  'Asia/Qatar',
  'Asia/Bahrain',
  'Asia/Muscat',
  'Asia/Amman',
  'Europe/London',
  'Europe/Berlin',
  'Etc/UTC',
];

/// Reusable searchable IANA timezone selector used in both tenant provisioning
/// and tenant management dialogs.
///
/// Displays the human-friendly city/region label, canonical IANA identifier,
/// and current UTC offset (display only). Also renders the mandatory
/// forward-only warning and explicit Phase 1 disabled-activation status.
class TimezonePickerField extends StatelessWidget {
  const TimezonePickerField({
    super.key,
    required this.selectedTimezone,
    required this.options,
    required this.isLoading,
    required this.activationEnabled,
    required this.onSelected,
    this.loadError,
    this.onRetryLoad,
    this.showForwardOnlyWarning = true,
    this.enabled = true,
  });

  final String selectedTimezone;
  final List<TimezoneOption> options;
  final bool isLoading;
  final bool activationEnabled;
  final ValueChanged<String> onSelected;
  final String? loadError;
  final VoidCallback? onRetryLoad;
  final bool showForwardOnlyWarning;
  final bool enabled;

  TimezoneOption? get _selectedOption {
    for (final opt in options) {
      if (opt.name == selectedTimezone) return opt;
    }
    return null;
  }

  Future<void> _openPicker(BuildContext context) async {
    if (!enabled || isLoading || options.isEmpty) return;
    final picked = await showDialog<String>(
      context: context,
      builder: (_) => _TimezoneSearchDialog(
        options: options,
        selectedTimezone: selectedTimezone,
        activationEnabled: activationEnabled,
      ),
    );
    if (picked != null && picked != selectedTimezone) {
      onSelected(picked);
    }
  }

  @override
  Widget build(BuildContext context) {
    final selectedOpt = _selectedOption;
    final label = formatTimezoneFriendlyLabel(selectedTimezone);
    final offsetText = selectedOpt?.utcOffsetDisplay;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        InkWell(
          key: const Key('timezone_picker_trigger'),
          onTap: enabled && !isLoading && options.isNotEmpty
              ? () => _openPicker(context)
              : null,
          borderRadius: BorderRadius.circular(10),
          child: InputDecorator(
            decoration: InputDecoration(
              labelText: 'المنطقة الزمنية (Time Zone)',
              prefixIcon: const Icon(Icons.public_rounded),
              suffixIcon: isLoading
                  ? const Padding(
                      padding: EdgeInsets.all(12),
                      child: SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                    )
                  : const Icon(Icons.arrow_drop_down_rounded),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(10),
              ),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        label,
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Wrap(
                        spacing: 8,
                        runSpacing: 4,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Directionality(
                            textDirection: TextDirection.ltr,
                            child: Text(
                              selectedTimezone,
                              style: TextStyle(
                                fontSize: 12,
                                fontFamily: 'monospace',
                                color: Colors.grey.shade700,
                              ),
                            ),
                          ),
                          if (offsetText != null)
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 6,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: Colors.indigo.shade50,
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Directionality(
                                textDirection: TextDirection.ltr,
                                child: Text(
                                  '$offsetText (للعرض فقط)',
                                  style: TextStyle(
                                    fontSize: 10,
                                    fontWeight: FontWeight.w600,
                                    color: Colors.indigo.shade800,
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        if (loadError != null) ...[
          const SizedBox(height: 8),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: Colors.red.shade50,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: Colors.red.shade200),
            ),
            child: Row(
              children: [
                Icon(Icons.error_outline, size: 16, color: Colors.red.shade700),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    loadError!,
                    style: TextStyle(fontSize: 12, color: Colors.red.shade800),
                  ),
                ),
                if (onRetryLoad != null)
                  TextButton(
                    onPressed: onRetryLoad,
                    child: const Text('إعادة المحاولة'),
                  ),
              ],
            ),
          ),
        ],
        if (showForwardOnlyWarning) ...[
          const SizedBox(height: 8),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: Colors.blue.shade50,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: Colors.blue.shade200),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  Icons.info_outline_rounded,
                  size: 16,
                  color: Colors.blue.shade800,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    kTimezoneForwardOnlyWarningAr,
                    style: TextStyle(
                      fontSize: 12,
                      color: Colors.blue.shade900,
                      height: 1.4,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
        if (!activationEnabled) ...[
          const SizedBox(height: 8),
          Container(
            key: const Key('timezone_activation_disabled_banner'),
            width: double.infinity,
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: Colors.amber.shade50,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: Colors.amber.shade300),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  Icons.lock_clock_rounded,
                  size: 16,
                  color: Colors.amber.shade900,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    kTimezoneActivationDisabledNoticeAr,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: Colors.amber.shade900,
                      height: 1.4,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}

class _TimezoneSearchDialog extends HookWidget {
  const _TimezoneSearchDialog({
    required this.options,
    required this.selectedTimezone,
    required this.activationEnabled,
  });

  final List<TimezoneOption> options;
  final String selectedTimezone;
  final bool activationEnabled;

  @override
  Widget build(BuildContext context) {
    final searchCtrl = useTextEditingController();
    final query = useState('');

    final filtered = useMemoized(() {
      final q = query.value.trim().toLowerCase();
      if (q.isEmpty) {
        final byName = {for (final o in options) o.name: o};
        final pinned = <TimezoneOption>[
          for (final name in _pinnedTimezones)
            if (byName.containsKey(name)) byName[name]!,
        ];
        final pinnedSet = pinned.map((e) => e.name).toSet();
        final rest = options.where((o) => !pinnedSet.contains(o.name)).toList();
        return [...pinned, ...rest];
      }
      return options.where((o) => o.searchText.contains(q)).toList();
    }, [options, query.value]);

    return AlertDialog(
      title: const Row(
        children: [
          Icon(Icons.public_rounded, color: Colors.indigo),
          SizedBox(width: 8),
          Expanded(child: Text('اختيار المنطقة الزمنية (IANA)')),
        ],
      ),
      content: SizedBox(
        width: 440,
        height: 420,
        child: Column(
          children: [
            TextField(
              key: const Key('timezone_search_input'),
              controller: searchCtrl,
              autofocus: true,
              onChanged: (v) => query.value = v,
              decoration: InputDecoration(
                hintText: 'ابحث بالمدينة أو الدولة أو IANA (مثال: Riyadh, دبي)...',
                prefixIcon: const Icon(Icons.search_rounded),
                suffixIcon: query.value.isNotEmpty
                    ? IconButton(
                        icon: const Icon(Icons.clear_rounded),
                        onPressed: () {
                          searchCtrl.clear();
                          query.value = '';
                        },
                      )
                    : null,
              ),
            ),
            const SizedBox(height: 8),
            Expanded(
              child: filtered.isEmpty
                  ? Center(
                      child: Text(
                        'لا توجد منطقة زمنية مطابقة للبحث',
                        style: TextStyle(color: Colors.grey.shade600),
                      ),
                    )
                  : ListView.separated(
                      itemCount: filtered.length,
                      separatorBuilder: (_, __) => const Divider(height: 1),
                      itemBuilder: (context, index) {
                        final opt = filtered[index];
                        final isSelected = opt.name == selectedTimezone;
                        final isLockedNonCairo = !activationEnabled &&
                            opt.name != kDefaultTenantTimezone;
                        return ListTile(
                          dense: true,
                          selected: isSelected,
                          selectedTileColor: Colors.indigo.shade50,
                          leading: Icon(
                            isSelected
                                ? Icons.check_circle_rounded
                                : Icons.schedule_rounded,
                            size: 18,
                            color: isSelected
                                ? Colors.indigo
                                : Colors.grey.shade600,
                          ),
                          title: Text(
                            opt.displayLabel,
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: isSelected
                                  ? FontWeight.w700
                                  : FontWeight.w600,
                            ),
                          ),
                          subtitle: Directionality(
                            textDirection: TextDirection.ltr,
                            child: Text(
                              '${opt.name} • ${opt.utcOffsetDisplay}',
                              textAlign: TextAlign.right,
                              style: TextStyle(
                                fontSize: 11,
                                fontFamily: 'monospace',
                                color: Colors.grey.shade700,
                              ),
                            ),
                          ),
                          trailing: isLockedNonCairo
                              ? Tooltip(
                                  message: 'غير مفعّل للمستأجرين التشغيليين حالياً',
                                  child: Icon(
                                    Icons.lock_outline_rounded,
                                    size: 16,
                                    color: Colors.amber.shade800,
                                  ),
                                )
                              : null,
                          onTap: () => Navigator.pop(context, opt.name),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('إغلاق'),
        ),
      ],
    );
  }
}
