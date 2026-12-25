import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../core/constants/entitlement_keys.dart';
import 'entitlement_picker.dart';

/// Result popped by [EntitlementEditorDialog] when [returnLegacyResult] is true.
class LegacyEntitlementEditResult {
  final Set<String> grantedKeys;
  final int maxKdsScreens;

  const LegacyEntitlementEditResult({
    required this.grantedKeys,
    required this.maxKdsScreens,
  });
}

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

  /// Optional strict 5-state classification from `LicenseModel` /
  /// `TenantModel`. When provided, drives pre-fill, banners, schema
  /// transition display, and fail-closed locking for malformed explicit blocks.
  final StoredEntitlementClassification? classification;

  /// Phase 2 (SEC-OFF-03): initial `max_kds_screens` for [EntitlementEditorKind.legacyLicense].
  final int? initialMaxKdsScreens;

  /// When `true`, Save pops a [LegacyEntitlementEditResult] containing both
  /// the selected keys and resolved `maxKdsScreens` (`0` when `kds` is off).
  final bool returnLegacyResult;

  const EntitlementEditorDialog({
    super.key,
    required this.kind,
    required this.currentVersion,
    required this.currentGrantedKeys,
    this.classification,
    this.initialMaxKdsScreens,
    this.returnLegacyResult = false,
  });

  @override
  State<EntitlementEditorDialog> createState() =>
      _EntitlementEditorDialogState();
}

class _EntitlementEditorDialogState extends State<EntitlementEditorDialog> {
  late final StoredEntitlementClassification _classification;
  late Set<String> _selected;
  late final List<String> _initialSortedKeys;
  late final int _initialEffectiveMaxKds;
  late final TextEditingController _maxKdsCtrl;

  bool get _isTenant => widget.kind == EntitlementEditorKind.tenant;

  bool get _showLegacyKdsField =>
      !_isTenant && _selected.contains(kdsEntitlementKey);

  int? get _parsedMaxKds => int.tryParse(_maxKdsCtrl.text.trim());

  bool get _kdsLimitValid {
    if (!_showLegacyKdsField) return true;
    final parsed = _parsedMaxKds;
    return parsed != null && parsed >= 1;
  }

  int get _resolvedMaxKds =>
      _selected.contains(kdsEntitlementKey) ? (_parsedMaxKds ?? 1) : 0;

  bool get _isLegacySchemaUpgrade =>
      _classification.kind ==
          StoredEntitlementBlockKind.eligibleLegacyMissingBlock ||
      _classification.kind ==
          StoredEntitlementBlockKind.validLegacySchemaBlock;

  bool get _keysChanged {
    final nextSorted = dedupeAndSortEntitlementKeys(_selected.toList());
    if (_initialSortedKeys.length != nextSorted.length) return true;
    for (var i = 0; i < _initialSortedKeys.length; i++) {
      if (_initialSortedKeys[i] != nextSorted[i]) return true;
    }
    return false;
  }

  bool get _kdsLimitChanged =>
      !_isTenant && _resolvedMaxKds != _initialEffectiveMaxKds;

  bool get _canSave {
    if (_classification.isMalformed) return false;
    if (findInvalidEntitlementKeys(_selected).isNotEmpty) return false;
    if (!_kdsLimitValid) return false;
    if (widget.returnLegacyResult &&
        !_isLegacySchemaUpgrade &&
        !_keysChanged &&
        !_kdsLimitChanged) {
      return false;
    }
    return true;
  }

  @override
  void initState() {
    super.initState();
    final seedMax =
        (widget.initialMaxKdsScreens != null && widget.initialMaxKdsScreens! >= 1)
            ? widget.initialMaxKdsScreens!
            : 1;
    _maxKdsCtrl = TextEditingController(text: '$seedMax');
    _classification = widget.classification ??
        (widget.currentVersion <= 0
            ? classifyStoredEntitlementBlock(null, widget.currentVersion)
            : classifyStoredEntitlementBlock(
                {
                  'schema_version': entitlementSchemaVersion,
                  'granted_keys': widget.currentGrantedKeys,
                },
                widget.currentVersion,
              ));

    switch (_classification.kind) {
      case StoredEntitlementBlockKind.eligibleLegacyMissingBlock:
        _selected = allEntitlementKeys.toSet();
      case StoredEntitlementBlockKind.malformedExplicitBlock:
        // Fail-closed: NEVER prefill FullGrant on a malformed block.
        _selected = <String>{};
      case StoredEntitlementBlockKind.validExplicitEmptyBlock:
        _selected = <String>{};
      case StoredEntitlementBlockKind.validLegacySchemaBlock:
      case StoredEntitlementBlockKind.validCurrentSchemaBlock:
        _selected = _classification.effectiveKeys.toSet();
    }
    _initialSortedKeys = dedupeAndSortEntitlementKeys(_selected.toList());
    _initialEffectiveMaxKds =
        _selected.contains(kdsEntitlementKey) ? seedMax : 0;
  }

  @override
  void dispose() {
    _maxKdsCtrl.dispose();
    super.dispose();
  }

  Widget _buildClassificationBanner() {
    switch (_classification.kind) {
      case StoredEntitlementBlockKind.eligibleLegacyMissingBlock:
        return Container(
          width: double.infinity,
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: Colors.red.shade50,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: Colors.red.shade300),
          ),
          child: Text(
            _isTenant
                ? 'هذا المستأجر بدون صلاحيات صريحة بعد — ترخيص قديم مفتوح بالكامل. '
                    'أول حفظ هنا يثبّت schema $entitlementSchemaVersion ويقفل أي ميزة غير محددة.'
                : 'ترخيص قديم مفتوح بالكامل. أول حفظ هنا يثبّت '
                    'schema $entitlementSchemaVersion ويقفل أي ميزة غير محددة.',
            style: const TextStyle(
              fontSize: 11,
              color: Colors.red,
              height: 1.4,
            ),
          ),
        );
      case StoredEntitlementBlockKind.malformedExplicitBlock:
        final reason = _classification.reason ?? 'UNKNOWN';
        final invalid = _classification.invalidKeys;
        final invalidLine = invalid.isNotEmpty
            ? '\nمفاتيح غير معروفة: ${invalid.join('، ')}'
            : '';
        return Container(
          width: double.infinity,
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: Colors.red.shade50,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: Colors.red.shade400),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(Icons.error_outline, size: 16, color: Colors.red.shade800),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  'تعذر قراءة كتلة الصلاحيات المخزّنة (بيانات غير صالحة: $reason). '
                  'تم تعطيل التحرير والحفظ حمايةً للبيانات — لن يتم فتح الصلاحيات افتراضياً.$invalidLine',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: Colors.red.shade900,
                    height: 1.4,
                  ),
                ),
              ),
            ],
          ),
        );
      case StoredEntitlementBlockKind.validLegacySchemaBlock:
        return Container(
          width: double.infinity,
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: Colors.amber.shade50,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: Colors.amber.shade400),
          ),
          child: Text(
            'سيتم تثبيت schema $entitlementSchemaVersion عند الحفظ؛ '
            'المفاتيح الجديدة تظهر محددة لأنها مفتوحة افتراضيًا '
            '(الإصدار المخزّن حالياً: schema ${_classification.storedSchemaVersion}).',
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: Colors.amber.shade900,
              height: 1.4,
            ),
          ),
        );
      case StoredEntitlementBlockKind.validExplicitEmptyBlock:
        return Container(
          width: double.infinity,
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: Colors.orange.shade50,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: Colors.orange.shade300),
          ),
          child: Text(
            'رفض كامل — لن يُفتح أي مفتاح لهذا الصف (granted_keys فارغة صراحةً).',
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: Colors.orange.shade900,
              height: 1.4,
            ),
          ),
        );
      case StoredEntitlementBlockKind.validCurrentSchemaBlock:
        return const SizedBox.shrink();
    }
  }

  @override
  Widget build(BuildContext context) {
    final accent =
        _isTenant ? Colors.indigo : Theme.of(context).colorScheme.primary;
    final nextVersion = computeNextPermissionsVersion(widget.currentVersion);
    final unknownSelected = findInvalidEntitlementKeys(_selected);
    final banner = _buildClassificationBanner();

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
            if (banner is! SizedBox) ...[
              banner,
              const SizedBox(height: 12),
            ],
            Text(
              _classification.isMalformed
                  ? 'schema: غير صالحة • version: ${widget.currentVersion}'
                  : 'schema: ${_classification.storedSchemaVersion} → '
                        '$entitlementSchemaVersion  •  '
                        'version: ${widget.currentVersion} → $nextVersion',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: _classification.isMalformed ? Colors.red : accent,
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
            if (unknownSelected.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(
                'لا يمكن الحفظ لوجود مفاتيح غير معروفة: ${unknownSelected.join('، ')}',
                style: const TextStyle(fontSize: 11, color: Colors.red),
              ),
            ],
            const SizedBox(height: 8),
            EntitlementPicker(
              selectedKeys: _selected,
              enabled: !_classification.isMalformed,
              onChanged: (keys) => setState(() => _selected = keys),
            ),
            if (_showLegacyKdsField) ...[
              const SizedBox(height: 12),
              TextField(
                controller: _maxKdsCtrl,
                enabled: !_classification.isMalformed,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                onChanged: (_) => setState(() {}),
                decoration: InputDecoration(
                  labelText: 'الحد الأقصى لشاشات المطبخ',
                  helperText: 'عدد صحيح 1 على الأقل عند تفعيل KDS',
                  errorText: _kdsLimitValid
                      ? null
                      : 'يجب إدخال عدد صحيح 1 على الأقل',
                  prefixIcon: const Icon(Icons.kitchen_outlined),
                ),
              ),
            ],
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
          onPressed: _canSave
              ? () => Navigator.pop(
                    context,
                    widget.returnLegacyResult
                        ? LegacyEntitlementEditResult(
                            grantedKeys: _selected,
                            maxKdsScreens: _resolvedMaxKds,
                          )
                        : _selected,
                  )
              : null,
          child: const Text('حفظ'),
        ),
      ],
    );
  }
}
