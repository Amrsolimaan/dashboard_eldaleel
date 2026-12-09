import 'package:flutter/material.dart';

import '../../../../core/constants/entitlement_keys.dart';
import 'entitlement_picker.dart';

/// Which row kind this editor instance is editing. Drives the ONLY visual
/// differences between the two — see [EntitlementEditorDialog]'s own doc
/// comment for why this exists (plan_online_migration.md P7, C-11).
enum EntitlementEditorKind { legacyLicense, tenant }

/// Editor dialog for an entitlement set — reused as-is (plan_online_migration.md
/// P7) for BOTH a legacy `licenses` row and an ONLINE `tenants` row. The
/// underlying logic (pre-fill rule, version-increment display, the
/// `EntitlementPicker` widget, the parent/child `unreachableChildKeys`
/// warning) is identical for both — only [kind]-driven cosmetics differ:
///
/// - **Title text and icon** (a license vs. a tenant).
/// - **Accent color** used for the icon, the version line, and the Save
///   button (the pre-existing primary theme color for [legacyLicense],
///   unchanged from before this phase; a new indigo for [tenant], a color
///   never previously used anywhere in this dialog).
/// - **A persistent "🌐 مستأجر أونلاين" banner**, shown ONLY for [tenant],
///   with no equivalent removed from the legacy path — the legacy dialog's
///   own visual output is byte-for-byte unchanged from before this phase.
///
/// Per **C-11**'s explicit warning: these two must be impossible for Amr to
/// confuse. Making them the SAME widget class (not two near-duplicate
/// dialogs) also means a future bugfix to the picker/version logic can
/// never accidentally apply to only one of the two paths.
///
/// Callers pass primitives, not a `LicenseModel`/tenant model — this is
/// what makes the widget reusable across both call sites without either
/// depending on the other's data type.
///
/// Pops with the selected `Set<String>` on save, or null on cancel.
class EntitlementEditorDialog extends StatefulWidget {
  final EntitlementEditorKind kind;

  /// The row's current `permissions_version` / `entitlements_version`.
  /// `<= 0` (or unset) is treated as "legacy/fully-open" — the same rule
  /// `entitlement_keys.dart`'s `isLegacyPermissions()` encodes, re-derived
  /// here from the version alone since callers already resolve
  /// [currentGrantedKeys] to an empty list when there is no explicit block.
  final int currentVersion;

  /// The row's currently granted keys (empty if [currentVersion] `<= 0`).
  final List<String> currentGrantedKeys;

  const EntitlementEditorDialog({
    super.key,
    required this.kind,
    required this.currentVersion,
    required this.currentGrantedKeys,
  });

  @override
  State<EntitlementEditorDialog> createState() =>
      _EntitlementEditorDialogState();
}

class _EntitlementEditorDialogState extends State<EntitlementEditorDialog> {
  late Set<String> _selected;

  bool get _isOpenByDefault => widget.currentVersion <= 0;
  bool get _isTenant => widget.kind == EntitlementEditorKind.tenant;

  @override
  void initState() {
    super.initState();
    _selected = _isOpenByDefault
        ? allEntitlementKeys.toSet()
        : widget.currentGrantedKeys.toSet();
  }

  @override
  Widget build(BuildContext context) {
    final accent = _isTenant ? Colors.indigo : Theme.of(context).colorScheme.primary;
    final nextVersion = computeNextPermissionsVersion(widget.currentVersion);

    return AlertDialog(
      title: Row(
        children: [
          Icon(
            _isTenant ? Icons.cloud_rounded : Icons.vpn_key_rounded,
            color: accent,
            size: 20,
          ),
          const SizedBox(width: 8),
          Text(_isTenant ? 'تعديل صلاحيات المستأجر' : 'تعديل الصلاحيات'),
        ],
      ),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (_isTenant) ...[
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: Colors.indigo.shade50,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: Colors.indigo.shade200),
                ),
                child: Row(
                  children: [
                    Icon(
                      Icons.cloud_rounded,
                      size: 14,
                      color: Colors.indigo.shade700,
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        'مستأجر أونلاين (Tenant) — هذا ليس ترخيصاً قديماً. '
                        'الصلاحيات هنا تُطبَّق على كل أجهزة هذا المستأجر.',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: Colors.indigo.shade800,
                          height: 1.4,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
            ],
            if (_isOpenByDefault) ...[
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: Colors.red.shade50,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: Colors.red.shade300),
                ),
                child: Text(
                  _isTenant
                      ? 'هذا المستأجر بدون صلاحيات صريحة بعد (مفتوح بالكامل). '
                          'أول حفظ هنا يجعل الصلاحيات صريحة ويقفل أي ميزة غير محددة بعد الآن.'
                      : 'هذا ترخيص قديم بصلاحيات كاملة. أول حفظ هنا يجعل الصلاحيات '
                          'صريحة ويقفل أي ميزة غير محددة بعد الآن.',
                  style: const TextStyle(
                    fontSize: 11,
                    color: Colors.red,
                    height: 1.4,
                  ),
                ),
              ),
              const SizedBox(height: 12),
            ],
            Text(
              'النسخة الحالية: ${widget.currentVersion}'
              ' ← ستُكتب: $nextVersion',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: accent,
              ),
            ),
            const SizedBox(height: 12),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: Colors.blue.shade50,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: Colors.blue.shade200),
              ),
              child: Row(
                children: [
                  Icon(
                    Icons.info_outline,
                    size: 14,
                    color: Colors.blue.shade700,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      'الهالك مرتبط بالمخزون — تفعيل/إلغاء المخزون يفعّل/يقفل الهالك تلقائياً',
                      style: TextStyle(
                        fontSize: 11,
                        color: Colors.blue.shade800,
                        height: 1.4,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 8),
            EntitlementPicker(
              selectedKeys: _selected,
              onChanged: (keys) => setState(() => _selected = keys),
            ),
            const SizedBox(height: 12),
            Text(
              _isTenant
                  ? 'التغيير يُطبَّق على أول فحص أونلاين لأي جهاز تابع لهذا المستأجر، '
                      'وليس فورياً.'
                  : 'التغيير يُطبق على أول فحص أونلاين للعميل '
                      '(أو من إعدادات > النظام > ترقية)، وليس فورياً.',
              style: TextStyle(fontSize: 11, color: Colors.grey.shade500),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('إلغاء'),
        ),
        ElevatedButton(
          style: _isTenant
              ? ElevatedButton.styleFrom(backgroundColor: Colors.indigo)
              : null,
          onPressed: () => Navigator.pop(context, _selected),
          child: const Text('حفظ'),
        ),
      ],
    );
  }
}
