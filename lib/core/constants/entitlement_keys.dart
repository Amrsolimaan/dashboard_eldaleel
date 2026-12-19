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
/// 3 (D-P3): adds [attendanceEntitlementKey].
const int entitlementSchemaVersion = 3;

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

/// The Employee Attendance & Fingerprint feature flag (D-P3).
///
/// OPEN BY DEFAULT for non-empty blocks stored before catalog 3
/// (`schema_version < 3`). Only a block written with catalog 3+ can switch it
/// off by omitting it. Empty blocks (`granted_keys: []`) stay empty.
/// Controls attendance and fingerprint independently without closing the
/// Employees tab, Payroll, or historical reports.
const String attendanceEntitlementKey = 'employees.attendance';

/// The catalog version that introduced [attendanceEntitlementKey].
const int attendanceSinceSchemaVersion = 3;

/// Server error code returned on HTTP 409 when a writer attempts to save with
/// an older entitlement schema than what is already stored (`§2.2`).
const String schemaDowngradeErrorCode = 'SCHEMA_DOWNGRADE_REJECTED';

/// Default Arabic message for [SchemaDowngradeRejectedException] matching `§2.2`.
const String schemaDowngradeFallbackMessageAr =
    'تم رفض حفظ الصلاحيات: إصدار لوحة التحكم المرسل أقدم من إصدار الصلاحيات المخزّن. حدّث لوحة التحكم ثم أعد المحاولة.';

/// Default English message for [SchemaDowngradeRejectedException] matching `§2.2`.
const String schemaDowngradeFallbackMessageEn =
    'Entitlement update rejected: the dashboard entitlement schema is older than the stored schema. Update the dashboard and retry.';

/// Raised when `admin-gateway` rejects a write with HTTP 409
/// `SCHEMA_DOWNGRADE_REJECTED` (`writerSchema < storedSchema`).
/// Callers MUST NOT auto-retry the write; they should surface [messageAr] and
/// offer a manual row refresh.
class SchemaDowngradeRejectedException implements Exception {
  final int? storedSchemaVersion;
  final int? writerSchemaVersion;
  final String messageAr;
  final String messageEn;

  const SchemaDowngradeRejectedException({
    this.storedSchemaVersion,
    this.writerSchemaVersion,
    this.messageAr = schemaDowngradeFallbackMessageAr,
    this.messageEn = schemaDowngradeFallbackMessageEn,
  });

  /// Builds from a decoded `admin-gateway` 409 response body, falling back to
  /// the canonical `§2.2` Arabic/English messages when absent.
  factory SchemaDowngradeRejectedException.fromResponseBody(
    Map<String, dynamic>? body,
  ) {
    final stored = body?['stored_schema_version'];
    final writer = body?['writer_schema_version'];
    final msgAr = body?['message_ar'];
    final msgEn = body?['message_en'];
    return SchemaDowngradeRejectedException(
      storedSchemaVersion: stored is int
          ? stored
          : (stored is num ? stored.toInt() : null),
      writerSchemaVersion: writer is int
          ? writer
          : (writer is num ? writer.toInt() : null),
      messageAr: (msgAr is String && msgAr.trim().isNotEmpty)
          ? msgAr.trim()
          : schemaDowngradeFallbackMessageAr,
      messageEn: (msgEn is String && msgEn.trim().isNotEmpty)
          ? msgEn.trim()
          : schemaDowngradeFallbackMessageEn,
    );
  }

  @override
  String toString() => messageAr;
}

/// Structural classification of a stored entitlement block (`§1.3` & `§2.5.2`).
enum StoredEntitlementBlockKind {
  /// Eligible legacy row with no explicit block (`version == 0` and either
  /// `null` or structurally valid block) -> opens all 24 keys.
  eligibleLegacyMissingBlock,

  /// Corrupt or invalid explicit block (e.g. `version > 0` with `null` block,
  /// non-Map, invalid `granted_keys`, invalid `schema_version`, or unknown
  /// keys) -> MUST fail closed (never treated as FullGrant).
  malformedExplicitBlock,

  /// Valid non-empty block stored under an older schema (`< 3`), including
  /// `version > 0` -> shows open-by-default keys checked and pins schema 3 on
  /// save.
  validLegacySchemaBlock,

  /// Valid non-empty block stored under the current schema (`== 3`) -> keys
  /// are explicit (absence means explicit denial).
  validCurrentSchemaBlock,

  /// Valid explicit empty block (`granted_keys: []`, `version > 0`) -> full
  /// denial (never gains default keys).
  validExplicitEmptyBlock,
}

/// Output of [classifyStoredEntitlementBlock].
class StoredEntitlementClassification {
  final StoredEntitlementBlockKind kind;
  final int storedSchemaVersion;
  final int currentVersion;
  final List<String> effectiveKeys;
  final List<String> invalidKeys;
  final String? reason;

  const StoredEntitlementClassification({
    required this.kind,
    required this.storedSchemaVersion,
    required this.currentVersion,
    required this.effectiveKeys,
    this.invalidKeys = const [],
    this.reason,
  });

  bool get isEligibleLegacyMissing =>
      kind == StoredEntitlementBlockKind.eligibleLegacyMissingBlock;
  bool get isMalformed =>
      kind == StoredEntitlementBlockKind.malformedExplicitBlock;
  bool get isValidLegacySchema =>
      kind == StoredEntitlementBlockKind.validLegacySchemaBlock;
  bool get isValidCurrentSchema =>
      kind == StoredEntitlementBlockKind.validCurrentSchemaBlock;
  bool get isValidExplicitEmpty =>
      kind == StoredEntitlementBlockKind.validExplicitEmptyBlock;
}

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

/// The complete catalog of entitlement keys (24 keys in schema v3).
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
  attendanceEntitlementKey,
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
const List<String> featureEntitlementKeys = [
  kdsEntitlementKey,
  attendanceEntitlementKey,
];

/// Description for the Kitchen Display entitlement tooltip.
const String entitlementKeyDescriptionKds =
    'شاشات المطبخ (KDS) — مفتوحة افتراضيًا لكل الباقات؛ أزل التحديد لإيقافها '
    'عن هذا العميل. تظهر فقط للمطاعم والنشاط العام.';

/// Description for the Employee Attendance entitlement tooltip (Arabic).
const String entitlementKeyDescriptionAttendance =
    'الحضور والبصمة (employees.attendance) — يتحكم بتسجيل الحضور والانصراف '
    'والبصمة بشكل مستقل دون إغلاق تبويب الموظفين أو الرواتب أو التقارير '
    'التاريخية. مفتوح افتراضيًا للكتل غير الفارغة الأقدم من schema 3.';

/// Description for the Employee Attendance entitlement (English).
const String entitlementKeyDescriptionAttendanceEn =
    'Attendance & Fingerprint (employees.attendance) — independently controls '
    'attendance actions and fingerprint sync without closing the Employees tab, '
    'Payroll, or historical reports. Open by default for non-empty blocks older '
    'than schema 3.';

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
  attendanceEntitlementKey: '🕒 حضور الموظفين والبصمة',
};

/// D-P3 / DA-6 read-time rule, identical to `_shared/entitlement_signing.ts`:
/// - Empty [rawKeys] stays empty (explicit denial — never open-default).
/// - Non-empty with [storedSchema] < 2 -> appends `kds` if absent.
/// - Non-empty with [storedSchema] < 3 -> appends `employees.attendance` if absent.
/// - [storedSchema] >= 3 -> no additions.
/// Deterministic order (`kds` then `employees.attendance`) with deduplication.
List<String> effectiveGrantedKeysForSchema(
  int storedSchema,
  Iterable<String> rawKeys,
) {
  final seen = <String>{};
  final out = <String>[];
  for (final k in rawKeys) {
    if (seen.add(k)) {
      out.add(k);
    }
  }
  if (out.isEmpty) return const [];
  if (storedSchema < kdsSinceSchemaVersion && seen.add(kdsEntitlementKey)) {
    out.add(kdsEntitlementKey);
  }
  if (storedSchema < attendanceSinceSchemaVersion &&
      seen.add(attendanceEntitlementKey)) {
    out.add(attendanceEntitlementKey);
  }
  return out;
}

/// Strictly classifies a stored raw entitlement block + DB version column
/// according to `§1.3` & `§2.5.2` (matching `_shared/entitlement_signing.ts`).
///
/// Never converts a malformed explicit block into FullGrant.
StoredEntitlementClassification classifyStoredEntitlementBlock(
  Object? rawBlock,
  int currentVersion,
) {
  if (currentVersion < 0) {
    return StoredEntitlementClassification(
      kind: StoredEntitlementBlockKind.malformedExplicitBlock,
      storedSchemaVersion: 1,
      currentVersion: currentVersion,
      effectiveKeys: const [],
      reason: 'INVALID_DB_VERSION',
    );
  }

  if (rawBlock == null) {
    if (currentVersion == 0) {
      return StoredEntitlementClassification(
        kind: StoredEntitlementBlockKind.eligibleLegacyMissingBlock,
        storedSchemaVersion: 1,
        currentVersion: 0,
        effectiveKeys: List<String>.unmodifiable(allEntitlementKeys),
      );
    }
    return StoredEntitlementClassification(
      kind: StoredEntitlementBlockKind.malformedExplicitBlock,
      storedSchemaVersion: 1,
      currentVersion: currentVersion,
      effectiveKeys: const [],
      reason: 'VERSION_POSITIVE_NULL_BLOCK',
    );
  }

  if (rawBlock is! Map) {
    return StoredEntitlementClassification(
      kind: StoredEntitlementBlockKind.malformedExplicitBlock,
      storedSchemaVersion: 1,
      currentVersion: currentVersion,
      effectiveKeys: const [],
      reason: 'BLOCK_NOT_OBJECT',
    );
  }

  final rawGranted = rawBlock['granted_keys'];
  if (rawGranted is! List || !rawGranted.every((k) => k is String)) {
    return StoredEntitlementClassification(
      kind: StoredEntitlementBlockKind.malformedExplicitBlock,
      storedSchemaVersion: 1,
      currentVersion: currentVersion,
      effectiveKeys: const [],
      reason: 'INVALID_GRANTED_KEYS',
    );
  }
  final rawKeys = rawGranted.cast<String>().toList();

  int storedSchema = 1;
  if (rawBlock.containsKey('schema_version')) {
    final rawSchema = rawBlock['schema_version'];
    if (rawSchema is! int ||
        rawSchema < 1 ||
        rawSchema > entitlementSchemaVersion) {
      return StoredEntitlementClassification(
        kind: StoredEntitlementBlockKind.malformedExplicitBlock,
        storedSchemaVersion: rawSchema is int ? rawSchema : 1,
        currentVersion: currentVersion,
        effectiveKeys: const [],
        reason: 'INVALID_SCHEMA_VERSION',
      );
    }
    storedSchema = rawSchema;
  }

  final invalidKeys = findInvalidEntitlementKeys(rawKeys);
  if (invalidKeys.isNotEmpty) {
    return StoredEntitlementClassification(
      kind: StoredEntitlementBlockKind.malformedExplicitBlock,
      storedSchemaVersion: storedSchema,
      currentVersion: currentVersion,
      effectiveKeys: const [],
      invalidKeys: invalidKeys,
      reason: 'UNKNOWN_ENTITLEMENT_KEYS',
    );
  }

  if (currentVersion == 0) {
    return StoredEntitlementClassification(
      kind: StoredEntitlementBlockKind.eligibleLegacyMissingBlock,
      storedSchemaVersion: storedSchema,
      currentVersion: 0,
      effectiveKeys: List<String>.unmodifiable(allEntitlementKeys),
    );
  }

  if (rawKeys.isEmpty) {
    return StoredEntitlementClassification(
      kind: StoredEntitlementBlockKind.validExplicitEmptyBlock,
      storedSchemaVersion: storedSchema,
      currentVersion: currentVersion,
      effectiveKeys: const [],
    );
  }

  final effective = effectiveGrantedKeysForSchema(storedSchema, rawKeys);
  if (storedSchema < entitlementSchemaVersion) {
    return StoredEntitlementClassification(
      kind: StoredEntitlementBlockKind.validLegacySchemaBlock,
      storedSchemaVersion: storedSchema,
      currentVersion: currentVersion,
      effectiveKeys: effective,
    );
  }

  return StoredEntitlementClassification(
    kind: StoredEntitlementBlockKind.validCurrentSchemaBlock,
    storedSchemaVersion: storedSchema,
    currentVersion: currentVersion,
    effectiveKeys: effective,
  );
}

/// The keys a stored block grants, applying [effectiveGrantedKeysForSchema].
/// Returns an empty list for null or structurally invalid blocks (never
/// synthesizes FullGrant).
List<String> effectiveGrantedKeys(Map<String, dynamic>? block) {
  if (block == null) return const [];
  final raw = block['granted_keys'];
  if (raw is! List || !raw.every((k) => k is String)) return const [];
  final keys = raw.cast<String>().toList();
  if (block.containsKey('schema_version')) {
    final schema = block['schema_version'];
    if (schema is! int || schema < 1 || schema > entitlementSchemaVersion) {
      return const [];
    }
    return effectiveGrantedKeysForSchema(schema, keys);
  }
  return effectiveGrantedKeysForSchema(1, keys);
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

/// True when a row is an eligible legacy row without an explicit block
/// (version == 0 with null or structurally valid block).
/// A row with `version > 0` and a `null` or corrupt block is NOT legacy — it
/// is malformed and MUST fail closed (see [classifyStoredEntitlementBlock]).
bool isLegacyPermissions(
  Object? permissions,
  int permissionsVersion,
) {
  return classifyStoredEntitlementBlock(permissions, permissionsVersion)
      .isEligibleLegacyMissing;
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
