/// Entitlement key catalog for the License Entitlement Control system.
///
/// THIS CATALOG MUST BE BYTE-IDENTICAL to:
///  - the Flutter client's `entitlement_keys.dart`
///  - `supabase/functions/check/index.ts` (`ALL_ENTITLEMENT_KEYS`)
///
/// The client is deny-by-default: any granted key not in this catalog is
/// never reachable, and any key enforced by the client but missing here
/// permanently locks that feature for new licenses.
///
/// `schema_version` is bumped ONLY when the key set itself changes
/// (add/remove/rename), and the new value must land simultaneously in the
/// Dashboard, `check`, and the Flutter client on its next release.
library;

/// The current shape version of the key catalog.
///
/// 2 (plan_kds.md KDS-3, DA-6): adds [kdsEntitlementKey].
const int entitlementSchemaVersion = 2;

/// The Kitchen Display System feature flag (plan_kds.md D-19b).
///
/// OPEN BY DEFAULT - the one exception to deny-by-default: a stored block
/// written before this key existed (`schema_version` below
/// [kdsSinceSchemaVersion]) counts it as granted, on the server (when it signs
/// the block) and in the app (cached blocks). Only a block this Dashboard
/// writes with catalog 2+ can switch it off, by leaving the key out. No stored
/// row is rewritten. [effectiveGrantedKeys] applies the same rule here, so the
/// editor shows the switch ON for such a row.
const String kdsEntitlementKey = 'kds';

/// The catalog version that introduced [kdsEntitlementKey].
const int kdsSinceSchemaVersion = 2;

/// Raised when an entitlement write (a `licenses` row or, since P7, a
/// `tenants` row) cannot be applied because the row's version moved
/// between the read and the conditional write (optimistic-concurrency
/// conflict). Never a silent loss: the caller is expected to surface this
/// to the administrator. Lives here, not in `licenses_service.dart`,
/// because it is genuinely shared between the legacy `licenses` editor and
/// the P7 `tenants` editor, both of which reuse this same catalog module.
class PermissionsConcurrencyException implements Exception {
  final String message;

  const PermissionsConcurrencyException(this.message);

  @override
  String toString() => message;
}

/// The complete catalog of entitlement keys (23 keys).
const List<String> allEntitlementKeys = [
  // Main pages
  'pos',
  'products',
  'inventory',
  'suppliers',
  'shifts',
  'employees',
  'payroll',
  'customers',
  'offers',
  'reports',
  'settings',
  // Settings sub-tabs
  'settings.restaurant',
  'settings.employees',
  'settings.financial',
  'settings.permissions',
  'settings.system',
  'settings.inventory',
  'settings.suppliers',
  'settings.fingerprint',
  'settings.branches',
  // Reports sub-tabs
  'reports.employee',
  'reports.expenses',
  // Extra features
  kdsEntitlementKey,
];

/// Main page keys (tabs) — granted individually.
const List<String> mainEntitlementKeys = [
  'pos',
  'products',
  'inventory',
  'suppliers',
  'shifts',
  'employees',
  'payroll',
  'customers',
  'offers',
  'reports',
  'settings',
];

/// Settings sub-tab keys — require the parent `settings` key to be reachable.
const List<String> settingsEntitlementKeys = [
  'settings.restaurant',
  'settings.employees',
  'settings.financial',
  'settings.permissions',
  'settings.system',
  'settings.inventory',
  'settings.suppliers',
  'settings.fingerprint',
  'settings.branches',
];

/// Reports sub-tab keys — require the parent `reports` key to be reachable.
const List<String> reportsEntitlementKeys = [
  'reports.employee',
  'reports.expenses',
];

/// Extra feature keys — not a page; each switches one feature on or off.
const List<String> featureEntitlementKeys = [kdsEntitlementKey];

/// Description for the Kitchen Display entitlement tooltip.
const String entitlementKeyDescriptionKds =
    'شاشات المطبخ (KDS) — مفتوحة افتراضيًا لكل الباقات؛ أزل التحديد لإيقافها '
    'عن هذا العميل. تظهر فقط للمطاعم والنشاط العام.';

/// Parent key for settings sub-tabs.
const String settingsParentKey = 'settings';

/// Parent key for reports sub-tabs.
const String reportsParentKey = 'reports';

/// Description for the bundled inventory/waste entitlement tooltip.
const String entitlementKeyDescriptionInventory =
    'المخزون يشمل الهالك — يشاركان نفس الترخيص';

/// Arabic display labels for every catalog key.
const Map<String, String> entitlementKeyLabels = {
  'pos': 'نقطة البيع (POS)',
  'products': 'الأصناف (Products)',
  // Waste (الهالك, Phase 7) reuses the inventory key — no dedicated 'waste' key exists.
  'inventory': 'المخزون (Inventory) — يشمل الهالك',
  'suppliers': 'الموردون (Suppliers)',
  'shifts': 'الورديات (Shifts)',
  'employees': 'الموظفون (Employees)',
  'payroll': 'الرواتب (Payroll)',
  'customers': 'العملاء (Customers)',
  'offers': 'العروض (Offers)',
  'reports': 'التقارير (Reports)',
  'settings': 'الإعدادات (Settings)',
  'settings.restaurant': '🏪 معلومات المنشأة',
  'settings.employees': '👥 الموظفون',
  'settings.financial': '🏦 المالية',
  'settings.permissions': '🔐 الصلاحيات',
  'settings.system': '⚙️ النظام',
  'settings.inventory': '📦 المخزون',
  'settings.suppliers': '🚚 الموردون',
  'settings.fingerprint': '👆 البصمة',
  'settings.branches': '🏢 الفروع',
  'reports.employee': 'تقارير الموظفين',
  'reports.expenses': 'تقارير المصروفات',
  kdsEntitlementKey: '📺 شاشات المطبخ (KDS)',
};

/// The keys a stored block grants, with the open-by-default rule of
/// [kdsEntitlementKey]: a non-empty block written before catalog
/// [kdsSinceSchemaVersion] counts `kds` as granted. Identical to the server's
/// `effectiveGrantedKeys` and the app's `LicensePermissions.has`.
List<String> effectiveGrantedKeys(Map<String, dynamic>? block) {
  final raw = block?['granted_keys'];
  if (raw is! List) return const [];
  final keys = raw.whereType<String>().toList();
  final schema = block?['schema_version'];
  final storedSchema = schema is num ? schema.toInt() : 1;
  if (storedSchema >= kdsSinceSchemaVersion ||
      keys.isEmpty ||
      keys.contains(kdsEntitlementKey)) {
    return keys;
  }
  return [...keys, kdsEntitlementKey];
}

/// Returns the display label for [key], falling back to the raw key.
String entitlementKeyLabel(String key) =>
    entitlementKeyLabels[key] ?? key;

/// Keys in [keys] that are NOT part of the catalog, de-duplicated.
///
/// The client is deny-by-default: an unknown granted key silently locks
/// that feature, so callers must reject/flag these before writing a block.
List<String> findInvalidEntitlementKeys(Iterable<String> keys) {
  final known = allEntitlementKeys.toSet();
  final seen = <String>{};
  final invalid = <String>[];
  for (final key in keys) {
    if (!known.contains(key) && seen.add(key)) invalid.add(key);
  }
  return invalid;
}

/// De-duplicates and sorts [keys] alphabetically (the canonical order used
/// for consistency and diff-ability; the client re-sorts on its side).
List<String> dedupeAndSortEntitlementKeys(Iterable<String> keys) {
  final result = keys.toSet().toList()..sort();
  return result;
}

/// Computes the next `permissions_version`.
///
/// `0` is the legacy sentinel; the first explicit block is always `1` and
/// every edit is `previous + 1`. Never returns `0` for an explicit block.
int computeNextPermissionsVersion(int currentVersion) {
  return currentVersion <= 0 ? 1 : currentVersion + 1;
}

/// Builds the stored `permissions` JSONB block:
/// `{ schema_version, version, granted_keys }` where `version` equals the
/// `permissions_version` column value written alongside it.
Map<String, dynamic> buildPermissionsBlock({
  required Iterable<String> grantedKeys,
  required int currentVersion,
}) {
  return {
    'schema_version': entitlementSchemaVersion,
    'version': computeNextPermissionsVersion(currentVersion),
    'granted_keys': dedupeAndSortEntitlementKeys(grantedKeys),
  };
}

/// True when a row predates the permission system (legacy = fully open).
bool isLegacyPermissions(
  Map<String, dynamic>? permissions,
  int permissionsVersion,
) {
  return permissionsVersion <= 0 || permissions == null;
}

/// Sub-tab keys selected without their parent key. Those grants are
/// unreachable because the client hides the whole parent tab without the
/// parent key. Warn (do not block) on this combination.
List<String> unreachableChildKeys(Set<String> selectedKeys) {
  final result = <String>[];
  for (final child in settingsEntitlementKeys) {
    if (selectedKeys.contains(child) &&
        !selectedKeys.contains(settingsParentKey)) {
      result.add(child);
    }
  }
  for (final child in reportsEntitlementKeys) {
    if (selectedKeys.contains(child) &&
        !selectedKeys.contains(reportsParentKey)) {
      result.add(child);
    }
  }
  return result;
}

/// True when any selected sub-tab key is granted without its parent.
bool hasUnreachableChildKeys(Set<String> selectedKeys) {
  return unreachableChildKeys(selectedKeys).isNotEmpty;
}
