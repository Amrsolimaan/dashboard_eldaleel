import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_hooks/flutter_hooks.dart';

import '../../../../core/services/admin_gateway_service.dart';
import '../../data/tenant_limits_service.dart';
import '../../data/tenant_suspension_service.dart';
import 'tenant_limits_close_section.dart';

/// Shows the limits editor seeded with the tenant's current values and
/// SAVES from inside the dialog (plan_kds_license_limit.md Phase 4/5, section
/// 8): lowering a limit below its active count needs the owner to choose the
/// items to close, and a stale list (or any server refusal) must be handled
/// without losing the dialog. Returns `true` once the limits were saved,
/// `null` when dismissed; the caller then reloads the tenant.
Future<bool?> showTenantLimitsDialog(
  BuildContext context, {
  required String tenantId,
  required int currentMaxDevices,
  required int currentMaxBranches,
  required int currentMaxKdsScreens,
}) {
  return showDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (_) => TenantLimitsDialog(
      tenantId: tenantId,
      currentMaxDevices: currentMaxDevices,
      currentMaxBranches: currentMaxBranches,
      currentMaxKdsScreens: currentMaxKdsScreens,
    ),
  );
}

enum _ItemsLoad { loading, ready, failed }

const String _genericSaveError = 'تعذر حفظ الحدود. حاول مرة أخرى.';
const String _listChangedNote =
    'تغيّرت القائمة وتم تحديثها. أعد الاختيار ثم احفظ.';

/// Arabic-labelled editor for `max_devices`/`max_branches`/`max_kds_screens`.
/// All fields are always shown; only the values that changed are sent, in ONE
/// `tenants.updateLimits` call together with `closeItems` for every limit
/// lowered below its active count.
class TenantLimitsDialog extends HookWidget {
  const TenantLimitsDialog({
    super.key,
    required this.tenantId,
    required this.currentMaxDevices,
    required this.currentMaxBranches,
    required this.currentMaxKdsScreens,
  });

  final String tenantId;
  final int currentMaxDevices;
  final int currentMaxBranches;
  final int currentMaxKdsScreens;

  @override
  Widget build(BuildContext context) {
    final devicesCtrl = useTextEditingController(text: '$currentMaxDevices');
    final branchesCtrl = useTextEditingController(text: '$currentMaxBranches');
    final kdsCtrl = useTextEditingController(text: '$currentMaxKdsScreens');
    // Rebuild on every keystroke: the lists below depend on the entered limits.
    useListenable(Listenable.merge([devicesCtrl, branchesCtrl, kdsCtrl]));
    final error = useState<String?>(null);
    final saving = useState(false);
    final load = useState(_ItemsLoad.loading);
    final items = useState<TenantActiveItems?>(null);
    final selectedKds = useState<Set<String>>(<String>{});
    final selectedDevices = useState<Set<String>>(<String>{});
    final selectedBranches = useState<Set<String>>(<String>{});
    final suspendedIds = useState<Set<String>>(<String>{});

    // Loads (or reloads) the active items. The first load starts from the
    // initial `loading` state; a retry sets it before calling.
    Future<void> loadItems() async {
      try {
        final loaded = await TenantLimitsService.instance.fetchActiveItems(
          tenantId,
        );
        if (!context.mounted) return;
        items.value = loaded;
        load.value = _ItemsLoad.ready;
      } on AdminGatewayUnauthorizedException {
        // Session already force-signed-out by AdminGatewayService.
      } catch (_) {
        if (!context.mounted) return;
        load.value = _ItemsLoad.failed;
      }
    }

    // plan_force_suspension.md Phase 3: one extra read when the dialog opens
    // gives the ids of the suspended items for the «موقوف» marker. Best
    // effort: a failure only means no marker (nothing else depends on it).
    Future<void> loadSuspended() async {
      try {
        final loadedItems = await TenantSuspensionService.instance.fetchItems(
          tenantId,
        );
        if (!context.mounted) return;
        suspendedIds.value = loadedItems.suspendedIds;
      } catch (_) {
        // No marker; see the comment above.
      }
    }

    useEffect(() {
      loadItems();
      loadSuspended();
      return null;
    }, const []);

    // ── what each limit asks for ──────────────────────────────────────────
    final devicesValue = int.tryParse(devicesCtrl.text.trim());
    final branchesValue = int.tryParse(branchesCtrl.text.trim());
    final kdsValue = int.tryParse(kdsCtrl.text.trim());
    final devicesValid = devicesValue != null && devicesValue >= 1;
    final branchesValid = branchesValue != null && branchesValue >= 1;
    final kdsValid = kdsValue != null && kdsValue >= 0;

    final loaded = items.value;
    final ready = load.value == _ItemsLoad.ready && loaded != null;

    // Items to close for a type: only when its limit CHANGED and the new
    // value is below the active count (an untouched limit never asks for a
    // selection, even when the tenant is already over it).
    int requiredFor(bool valid, int? value, int current, int? active) {
      if (!ready || !valid || value == null || active == null) return 0;
      if (value == current || value >= active) return 0;
      return active - value;
    }

    final requiredKds = requiredFor(
      kdsValid,
      kdsValue,
      currentMaxKdsScreens,
      loaded?.kdsScreenCount,
    );
    final requiredDevices = requiredFor(
      devicesValid,
      devicesValue,
      currentMaxDevices,
      loaded?.deviceCount,
    );
    final requiredBranches = requiredFor(
      branchesValid,
      branchesValue,
      currentMaxBranches,
      loaded?.branchCount,
    );

    // Without the items nothing may be lowered: the active count is unknown.
    final loweredWithoutItems =
        load.value == _ItemsLoad.failed &&
        ((devicesValid && devicesValue < currentMaxDevices) ||
            (branchesValid && branchesValue < currentMaxBranches) ||
            (kdsValid && kdsValue < currentMaxKdsScreens));

    bool selectionMatches(int required, Set<String> selected) =>
        required == 0 || selected.length == required;

    final canSave =
        !saving.value &&
        (ready
            ? selectionMatches(requiredKds, selectedKds.value) &&
                  selectionMatches(requiredDevices, selectedDevices.value) &&
                  selectionMatches(requiredBranches, selectedBranches.value)
            : load.value == _ItemsLoad.failed && !loweredWithoutItems);

    void toggle(
      ValueNotifier<Set<String>> selection,
      String id,
      bool value,
    ) {
      final next = {...selection.value};
      if (value) {
        next.add(id);
      } else {
        next.remove(id);
      }
      selection.value = next;
    }

    Future<void> reloadAndClearSelection() async {
      selectedKds.value = <String>{};
      selectedDevices.value = <String>{};
      selectedBranches.value = <String>{};
      await loadItems();
    }

    Future<void> save() async {
      if (devicesValue == null || devicesValue < 1) {
        error.value = 'حد الأجهزة يجب أن يكون عدداً صحيحاً أكبر من صفر';
        return;
      }
      if (branchesValue == null || branchesValue < 1) {
        error.value = 'حد الفروع يجب أن يكون عدداً صحيحاً أكبر من صفر';
        return;
      }
      if (kdsValue == null || kdsValue < 0) {
        error.value = 'حد شاشات المطبخ يجب أن يكون عدداً صحيحاً صفراً أو أكثر';
        return;
      }
      final devicesChanged = devicesValue != currentMaxDevices;
      final branchesChanged = branchesValue != currentMaxBranches;
      final kdsChanged = kdsValue != currentMaxKdsScreens;
      if (!devicesChanged && !branchesChanged && !kdsChanged) {
        error.value = 'لا توجد تغييرات على الحدود';
        return;
      }
      if (!canSave) return;

      // Only the lowered types send their selection.
      final close = TenantCloseItems(
        kdsScreens: requiredKds > 0 ? selectedKds.value.toList() : const [],
        devices: requiredDevices > 0
            ? selectedDevices.value.toList()
            : const [],
        branches: requiredBranches > 0
            ? selectedBranches.value.toList()
            : const [],
      );
      if (!close.isEmpty) {
        final confirmed = await _confirmClose(
          context,
          screens: [
            for (final s in loaded!.kdsScreens)
              if (close.kdsScreens.contains(s.id)) _screenTitle(s),
          ],
          devices: [
            for (final d in loaded.devices)
              if (close.devices.contains(d.id)) _deviceTitle(d),
          ],
          branches: [
            for (final b in loaded.branches)
              if (close.branches.contains(b.id)) b.name,
          ],
        );
        if (confirmed != true || !context.mounted) return;
      }

      saving.value = true;
      error.value = null;
      try {
        await TenantLimitsService.instance.updateLimits(
          tenantId: tenantId,
          maxDevices: devicesChanged ? devicesValue : null,
          maxBranches: branchesChanged ? branchesValue : null,
          maxKdsScreens: kdsChanged ? kdsValue : null,
          closeItems: close,
        );
        if (context.mounted) Navigator.pop(context, true);
      } on AdminGatewayUnauthorizedException {
        // Session already force-signed-out by AdminGatewayService.
        if (context.mounted) Navigator.pop(context);
      } on AdminGatewayForbiddenException {
        error.value = 'حسابك غير مُفعَّل كمسؤول منصة بعد (is_platform_admin).';
      } on AdminGatewayException catch (e) {
        final message = tenantLimitsErrorMessage(e);
        if (tenantLimitsErrorStalesList(e.message)) {
          // The server's state changed while the dialog was open: show the
          // fresh list and make the owner choose again.
          error.value = '$message $_listChangedNote';
          await reloadAndClearSelection();
        } else {
          error.value = message;
        }
      } catch (_) {
        error.value = _genericSaveError;
      } finally {
        if (context.mounted) saving.value = false;
      }
    }

    // ── items sections ────────────────────────────────────────────────────
    final sections = <Widget>[];
    if (loaded != null && requiredKds > 0) {
      sections.add(
        TenantLimitsCloseSection(
          title: 'شاشات المطبخ المراد إغلاقها',
          required: requiredKds,
          selected: selectedKds.value,
          enabled: !saving.value,
          onToggle: (id, value) => toggle(selectedKds, id, value),
          options: [
            for (final s in loaded.kdsScreens)
              TenantCloseOption(
                id: s.id,
                title: _screenTitle(s),
                details:
                    '${_roleLabel(s.role)} — ${_branchLabel(s.branchName)} — '
                    '${_lastSeen(s.lastSeenAt)}',
                suspended: suspendedIds.value.contains(s.id),
              ),
          ],
        ),
      );
    }
    if (loaded != null && requiredDevices > 0) {
      sections.add(
        TenantLimitsCloseSection(
          title: 'أجهزة الكاشير المراد إغلاقها',
          required: requiredDevices,
          selected: selectedDevices.value,
          enabled: !saving.value,
          onToggle: (id, value) => toggle(selectedDevices, id, value),
          options: [
            for (final d in loaded.devices)
              TenantCloseOption(
                id: d.id,
                title: _deviceTitle(d),
                details:
                    '${_branchLabel(d.branchName)} — ${_lastSeen(d.lastSeenAt)}',
                suspended: suspendedIds.value.contains(d.id),
              ),
          ],
        ),
      );
    }
    if (loaded != null && requiredBranches > 0) {
      sections.add(
        TenantLimitsCloseSection(
          title: 'الفروع المراد إغلاقها',
          required: requiredBranches,
          selected: selectedBranches.value,
          enabled: !saving.value,
          onToggle: (id, value) => toggle(selectedBranches, id, value),
          options: [
            for (final b in loaded.branches)
              TenantCloseOption(
                id: b.id,
                title: b.name.isEmpty ? 'فرع بدون اسم' : b.name,
                details: 'أجهزة كاشير نشطة: ${b.activeDeviceCount}',
                suspended: suspendedIds.value.contains(b.id),
                disabledReason: b.selectable
                    ? null
                    : 'لا يمكن إغلاقه: ${_branchBlockReason(b.blockReason, b.activeDeviceCount, b.activeEmployeeCount)}',
              ),
          ],
        ),
      );
    }

    return AlertDialog(
      scrollable: true,
      title: const Row(
        children: [
          Icon(Icons.tune_rounded, color: Colors.indigo),
          SizedBox(width: 8),
          Expanded(child: Text('تعديل حدود المستأجر')),
        ],
      ),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 520),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'لا يمكن أن يقل أي حد عن العدد النشط من نوعه. عند خفض حد '
              'الأجهزة أو الفروع أو شاشات المطبخ إلى أقل من العدد النشط '
              'تختار بنفسك العناصر التي تُغلق عند الحفظ، والعدد المختار '
              'يجب أن يساوي المطلوب بالضبط.',
              style: TextStyle(
                fontSize: 12,
                color: Colors.grey.shade700,
                height: 1.4,
              ),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: devicesCtrl,
              enabled: !saving.value,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              decoration: InputDecoration(
                labelText: 'الحد الأقصى للأجهزة',
                helperText: loaded == null
                    ? null
                    : 'النشط حالياً: ${loaded.deviceCount}',
                prefixIcon: const Icon(Icons.devices_rounded),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: branchesCtrl,
              enabled: !saving.value,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              decoration: InputDecoration(
                labelText: 'الحد الأقصى للفروع',
                helperText: loaded == null
                    ? null
                    : 'النشط حالياً: ${loaded.branchCount}',
                prefixIcon: const Icon(Icons.account_tree_rounded),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: kdsCtrl,
              enabled: !saving.value,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              decoration: InputDecoration(
                labelText: 'الحد الأقصى لشاشات المطبخ',
                helperText: loaded == null
                    ? '0 = بدون شاشات مطبخ'
                    : '0 = بدون شاشات مطبخ — النشط حالياً: ${loaded.kdsScreenCount}',
                prefixIcon: const Icon(Icons.kitchen_outlined),
              ),
            ),
            if (load.value == _ItemsLoad.loading) ...[
              const SizedBox(height: 12),
              Row(
                children: [
                  const SizedBox(
                    width: 14,
                    height: 14,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'جارٍ تحميل العناصر النشطة…',
                      style: TextStyle(
                        fontSize: 12,
                        color: Colors.grey.shade700,
                      ),
                    ),
                  ),
                ],
              ),
            ],
            if (load.value == _ItemsLoad.failed) ...[
              const SizedBox(height: 12),
              Text(
                'تعذر تحميل العناصر النشطة، لذلك لا يمكن خفض أي حد إلى أقل '
                'من قيمته الحالية الآن.',
                style: TextStyle(fontSize: 12, color: Colors.orange.shade900),
              ),
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: TextButton.icon(
                  onPressed: saving.value
                      ? null
                      : () {
                          load.value = _ItemsLoad.loading;
                          loadItems();
                        },
                  icon: const Icon(Icons.refresh_rounded, size: 18),
                  label: const Text('إعادة المحاولة'),
                ),
              ),
            ],
            for (final section in sections) ...[
              const SizedBox(height: 12),
              section,
            ],
            if (error.value != null) ...[
              const SizedBox(height: 12),
              Text(error.value!, style: const TextStyle(color: Colors.red)),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: saving.value ? null : () => Navigator.pop(context),
          child: const Text('إلغاء'),
        ),
        ElevatedButton(
          style: ElevatedButton.styleFrom(backgroundColor: Colors.indigo),
          onPressed: canSave ? save : null,
          child: saving.value
              ? const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: Colors.white,
                  ),
                )
              : const Text('حفظ'),
        ),
      ],
    );
  }
}

// ── confirmation step ──────────────────────────────────────────────────────

/// Names every item that will be closed and says what closing does (the
/// exact confirmation text of plan section 8.2, plus the waiting period of a
/// closed POS device). Returns `true` on confirm.
Future<bool?> _confirmClose(
  BuildContext context, {
  required List<String> screens,
  required List<String> devices,
  required List<String> branches,
}) {
  Widget group(String title, List<String> names, {String? note}) {
    if (names.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
          ),
          for (final name in names)
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Text('• $name', style: const TextStyle(fontSize: 13)),
            ),
          if (note != null)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                note,
                style: TextStyle(fontSize: 11, color: Colors.grey.shade700),
              ),
            ),
        ],
      ),
    );
  }

  return showDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      scrollable: true,
      title: const Row(
        children: [
          Icon(Icons.warning_amber_rounded, color: Colors.orange),
          SizedBox(width: 8),
          Expanded(child: Text('تأكيد إغلاق العناصر')),
        ],
      ),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 520),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'سيتم حفظ الحدود الجديدة وإغلاق العناصر التالية فورًا. شاشة '
              'المطبخ تتوقف فورًا وتُلغى إقرانها، وجهاز الكاشير يُوقَف '
              'ويُمنع من العمل، والفرع يُعطَّل. لا يمكن التراجع عن الإغلاق '
              'تلقائيًا.',
              style: TextStyle(fontSize: 13, height: 1.4),
            ),
            group('شاشات المطبخ', screens),
            group(
              'أجهزة الكاشير',
              devices,
              note:
                  'يدخل جهاز الكاشير المُغلَق فترة انتظار قبل أن يمكن '
                  'تسجيله من جديد.',
            ),
            group('الفروع', branches),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialogContext, false),
          child: const Text('رجوع'),
        ),
        ElevatedButton(
          style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
          onPressed: () => Navigator.pop(dialogContext, true),
          child: const Text('تأكيد الحفظ والإغلاق'),
        ),
      ],
    ),
  );
}

// ── labels ──────────────────────────────────────────────────────────────────

String _screenTitle(TenantActiveKdsScreen screen) =>
    screen.name.isEmpty ? 'شاشة مطبخ' : screen.name;

String _deviceTitle(TenantActiveDevice device) {
  if (device.name.isNotEmpty) return device.name;
  final shortId = device.id.length >= 8 ? device.id.substring(0, 8) : device.id;
  return 'جهاز كاشير $shortId';
}

String _branchLabel(String name) => name.isEmpty ? 'بدون فرع' : name;

String _roleLabel(String role) => switch (role) {
  'PREP_STATION' => 'شاشة المطبخ',
  'EXPO' => 'شاشة التجميع',
  'CUSTOMER_BOARD' => 'شاشة جاهزية الطلبات',
  _ => 'شاشة',
};

String _lastSeen(DateTime? at) {
  if (at == null) return 'آخر ظهور: لم يظهر بعد';
  String two(int n) => n.toString().padLeft(2, '0');
  return 'آخر ظهور: ${at.day}/${at.month}/${at.year} ${two(at.hour)}:${two(at.minute)}';
}

String _branchBlockReason(String? reason, int devices, int employees) =>
    switch (reason) {
      'BRANCH_HAS_DEVICES' => 'ما زالت عليه أجهزة كاشير نشطة ($devices)',
      'BRANCH_HAS_EMPLOYEES' => 'ما زال عليه موظفون نشطون ($employees)',
      'BRANCH_LAST_ACTIVE' => 'هو آخر فرع نشط',
      _ => 'لا تسمح قواعد النظام بإغلاقه الآن',
    };

/// The type named by a server `field`, or null for an unknown field.
String? _fieldLabel(Object? field) => switch (field) {
  'max_kds_screens' => 'شاشات المطبخ',
  'max_devices' => 'أجهزة الكاشير',
  'max_branches' => 'الفروع',
  _ => null,
};

int? _intOf(Object? raw) => raw is num ? raw.toInt() : null;

/// True for the refusals that mean the server's state changed since the list
/// was loaded: the dialog then reloads the list and clears the selection.
bool tenantLimitsErrorStalesList(String code) =>
    code == 'CLOSE_COUNT_MISMATCH' ||
    code == 'CLOSE_ITEM_NOT_FOUND' ||
    code == 'LIMIT_BELOW_CURRENT_COUNT' ||
    code == 'INVALID_CLOSE_ITEMS';

/// Arabic messages for `tenants.updateLimits` failures (plan section 8.2).
/// Never returns a raw code, exception text or the server's `detail`: any
/// code not listed, or a body missing what a message needs, gives the one
/// generic message.
String tenantLimitsErrorMessage(AdminGatewayException e) {
  final body = e.body;
  switch (e.message) {
    case 'INVALID_INPUT':
      return 'قيم الحدود غير صالحة — أدخل أعداداً صحيحة أكبر من صفر';
    case 'INVALID_MAX_DEVICES':
      return 'حد الأجهزة غير صالح — يجب أن يكون عدداً صحيحاً أكبر من صفر';
    case 'INVALID_MAX_BRANCHES':
      return 'حد الفروع غير صالح — يجب أن يكون عدداً صحيحاً أكبر من صفر';
    case 'INVALID_MAX_KDS_SCREENS':
      return 'حد شاشات المطبخ غير صالح — يجب أن يكون عدداً صحيحاً صفراً أو أكثر';
    case 'TENANT_NOT_FOUND':
      return 'لا يوجد مستأجر بهذا المعرّف';
    case 'CONNECTION_ERROR':
      return 'تعذر الاتصال — تحقق من الإنترنت';
    case 'LIMIT_BELOW_CURRENT_COUNT':
      {
        final label = _fieldLabel(body?['field']);
        final newLimit = _intOf(body?['new_limit']);
        final current = _intOf(body?['current_count']);
        final required = _intOf(body?['required_count']);
        if (label == null ||
            newLimit == null ||
            current == null ||
            required == null) {
          return _genericSaveError;
        }
        return 'الحد الجديد ($newLimit) أقل من العدد النشط ($current). '
            'اختر $required من $label لإغلاقها، أو أدخل حدًّا لا يقل عن '
            '$current.';
      }
    case 'CLOSE_COUNT_MISMATCH':
      {
        final label = _fieldLabel(body?['field']);
        final required = _intOf(body?['required_count']);
        final selected = _intOf(body?['selected_count']);
        if (label == null || required == null || selected == null) {
          return _genericSaveError;
        }
        return 'يجب اختيار $required بالضبط من $label لإغلاقها، واخترت '
            '$selected. عدّل الاختيار ثم احفظ.';
      }
    case 'CLOSE_ITEM_NOT_FOUND':
      return 'بعض العناصر المختارة لم تعد موجودة أو لم تعد نشطة. حدّث '
          'القائمة واختر من جديد.';
    case 'CLOSE_ITEM_BLOCKED':
      {
        final raw = body?['items'];
        final lines = <String>[];
        if (raw is List) {
          for (final item in raw.whereType<Map>()) {
            final name = item['name'];
            if (name is! String || name.isEmpty) continue;
            final reason = _branchBlockReason(
              item['reason'] as String?,
              _intOf(item['device_count']) ?? 0,
              _intOf(item['employee_count']) ?? 0,
            );
            lines.add('لا يمكن إغلاق الفرع «$name»: $reason.');
          }
        }
        return lines.isEmpty ? _genericSaveError : lines.join('\n');
      }
    case 'INVALID_CLOSE_ITEMS':
      return 'بيانات الاختيار غير صالحة. حدّث القائمة واختر من جديد.';
    default:
      return _genericSaveError;
  }
}
