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
/// 4 (S4): adds 14 sub-feature / report / inventory / offers / shift keys
///         (closed 38-key catalog).
const int entitlementSchemaVersion = 4;

/// The Kitchen Display System feature flag (plan_kds.md D-19b).
///
/// OPEN BY DEFAULT - a stored non-empty block written before this key existed
/// (`schema_version` below [kdsSinceSchemaVersion]) counts it as granted, on
/// the server (when it signs the block) and in the app (cached blocks). Only a
/// block this Dashboard writes with catalog 2+ can switch it off, by leaving
/// the key out. No stored row is rewritten. [effectiveGrantedKeys] applies the
/// same rule here, so the editor shows the switch ON for such a row.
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

/// The catalog version that introduced the 14 Schema v4 keys (positions 25–38).
const int v4SinceSchemaVersion = 4;

/// Schema v4 report sub-tab keys (positions 25–31; open by default for
/// non-empty blocks with `storedSchema < 4`).
const String reportsSalesEntitlementKey = 'reports.sales';
const String reportsInventoryEntitlementKey = 'reports.inventory';
const String reportsCustomersEntitlementKey = 'reports.customers';
const String reportsFinancialCenterEntitlementKey = 'reports.financial_center';
const String reportsSuppliersEntitlementKey = 'reports.suppliers';
const String reportsKitchenEntitlementKey = 'reports.kitchen';
const String reportsMenuEntitlementKey = 'reports.menu';

/// Schema v4 sub-feature keys (positions 32–38; open by default for non-empty
/// blocks with `storedSchema < 4`).
const String employeesLeavesAdvancesEntitlementKey =
    'employees.leaves_advances';
const String offersAnalyticsEntitlementKey = 'offers.analytics';
const String offersCompetitionsEntitlementKey = 'offers.competitions';
const String inventoryPurchaseOrdersEntitlementKey =
    'inventory.purchase_orders';
const String inventoryStocktakeEntitlementKey = 'inventory.stocktake';
const String inventoryTransfersEntitlementKey = 'inventory.transfers';
const String shiftsHistoryEntitlementKey = 'shifts.history';

/// Server error code returned on HTTP 400 when `granted_keys` contains unknown
/// keys or has an invalid shape (`R03`).
const String invalidEntitlementKeysErrorCode = 'INVALID_ENTITLEMENT_KEYS';
const String invalidEntitlementKeysFallbackMessageAr =
    'تم رفض حفظ الصلاحيات: قائمة المفاتيح غير صالحة.';
const String invalidEntitlementKeysFallbackMessageEn =
    'Entitlement update rejected: the entitlement key list is invalid.';

/// Server error code returned on HTTP 400 when one or more known keys require a
/// schema version newer than the writer's schema (`R03`).
const String unsupportedKeysForSchemaErrorCode = 'UNSUPPORTED_KEYS_FOR_SCHEMA';
const String unsupportedKeysForSchemaFallbackMessageAr =
    'تم رفض حفظ الصلاحيات: المفاتيح المرسلة أحدث من إصدار لوحة التحكم. حدّث لوحة التحكم ثم أعد المحاولة.';
const String unsupportedKeysForSchemaFallbackMessageEn =
    'Entitlement update rejected: one or more entitlement keys are newer than the dashboard entitlement schema. Update the dashboard and retry.';

/// Server error code returned on HTTP 409 when explicit denial of a v4 key is
/// attempted while `V4_EXPLICIT_DENIALS_ENABLED` is locked (`B01`).
const String clientCoverageGateLockedErrorCode = 'CLIENT_COVERAGE_GATE_LOCKED';
const String clientCoverageGateLockedFallbackMessageAr =
    'تم رفض حفظ الصلاحيات: لا يمكن إغلاق أي مفتاح من مفاتيح v4 صراحةً قبل إثبات تغطية كل الأجهزة بـ POS v4 وتفعيل بوابة تغطية العملاء على الخادم.';
const String clientCoverageGateLockedFallbackMessageEn =
    'Entitlement update rejected: explicit denial of schema v4 keys is locked until every device is proven to run POS v4 and the server client-coverage gate is enabled.';

/// Formats structured entitlement-gate server errors (`400 INVALID_ENTITLEMENT_KEYS`,
/// `400 UNSUPPORTED_KEYS_FOR_SCHEMA`, `409 CLIENT_COVERAGE_GATE_LOCKED`) into an
/// Arabic message for the admin UI, preserving server-supplied `message_ar` and
/// key details (`missing_v4_keys` / `unsupported_keys` / `invalid_keys`).
/// Returns `null` when [errorCode] / [body] is not one of these three codes.
String? formatEntitlementGatewayErrorAr(
  String? errorCode,
  Map<String, dynamic>? body,
) {
  final bodyErrorCode = body?['error_code'];
  final effectiveCode = (bodyErrorCode is String && bodyErrorCode.isNotEmpty)
      ? bodyErrorCode
      : errorCode;

  String resolveAr(String fallback) {
    final msg = body?['message_ar'];
    return (msg is String && msg.trim().isNotEmpty) ? msg.trim() : fallback;
  }

  List<String> stringListField(String key) {
    final raw = body?[key];
    if (raw is! List) return const [];
    return raw.whereType<String>().where((s) => s.isNotEmpty).toList();
  }

  switch (effectiveCode) {
    case clientCoverageGateLockedErrorCode:
      final base = resolveAr(clientCoverageGateLockedFallbackMessageAr);
      final missing = stringListField('missing_v4_keys');
      if (missing.isEmpty) {
        return '$base ($clientCoverageGateLockedErrorCode)';
      }
      return '$base\nالمفاتيح غير المفعّلة (${missing.length}): '
          '${missing.join('، ')} ($clientCoverageGateLockedErrorCode)';
    case unsupportedKeysForSchemaErrorCode:
      final base = resolveAr(unsupportedKeysForSchemaFallbackMessageAr);
      final unsupported = stringListField('unsupported_keys');
      if (unsupported.isEmpty) return base;
      return '$base\nالمفاتيح غير المدعومة: ${unsupported.join('، ')}';
    case invalidEntitlementKeysErrorCode:
      final base = resolveAr(invalidEntitlementKeysFallbackMessageAr);
      final invalid = stringListField('invalid_keys');
      if (invalid.isEmpty) return base;
      return '$base\nالمفاتيح غير المعروفة: ${invalid.join('، ')}';
    default:
      return null;
  }
}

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
  /// `null` or structurally valid block) -> opens all 38 keys.
  eligibleLegacyMissingBlock,

  /// Corrupt or invalid explicit block (e.g. `version > 0` with `null` block,
  /// non-Map, invalid `granted_keys`, invalid `schema_version`, or unknown
  /// keys) -> MUST fail closed (never treated as FullGrant).
  malformedExplicitBlock,

  /// Valid non-empty block stored under an older schema (`< 4`), including
  /// `version > 0` -> shows open-by-default keys checked and pins schema 4 on
  /// save.
  validLegacySchemaBlock,

  /// Valid non-empty block stored under the current schema (`== 4`) -> keys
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

/// The complete closed catalog of entitlement keys (38 keys in schema v4).
///
/// Order is strictly deterministic and byte-identical to POS and Server:
/// keys 1–24 preserve the pre-v4 order verbatim; keys 25–38 are appended in
/// S4 §1.2 order. Display groups (11/9/9/9) NEVER reorder this constant.
///
/// Explicitly NOT in catalog: `reports.attendance`, `settings.notifications`,
/// `reports.financial`.
const List<String> allEntitlementKeys = [
  // 1–11: Main pages (schema 1)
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
  // 12–20: Settings sub-tabs (schema 1)
  'settings.restaurant',
  'settings.employees',
  'settings.financial',
  'settings.permissions',
  'settings.system',
  'settings.inventory',
  'settings.suppliers',
  'settings.fingerprint',
  'settings.branches',
  // 21–22: Legacy Reports sub-tabs (schema 1)
  'reports.employee',
  'reports.expenses',
  // 23–24: Legacy feature keys (schema 2 & 3)
  kdsEntitlementKey,
  attendanceEntitlementKey,
  // 25–31: Schema v4 Reports sub-tabs (schema 4)
  reportsSalesEntitlementKey,
  reportsInventoryEntitlementKey,
  reportsCustomersEntitlementKey,
  reportsFinancialCenterEntitlementKey,
  reportsSuppliersEntitlementKey,
  reportsKitchenEntitlementKey,
  reportsMenuEntitlementKey,
  // 32–38: Schema v4 sub-features (schema 4)
  employeesLeavesAdvancesEntitlementKey,
  offersAnalyticsEntitlementKey,
  offersCompetitionsEntitlementKey,
  inventoryPurchaseOrdersEntitlementKey,
  inventoryStocktakeEntitlementKey,
  inventoryTransfersEntitlementKey,
  shiftsHistoryEntitlementKey,
];

/// Schema version that introduced each catalog key (matching POS & Server).
const Map<String, int> entitlementSinceSchemaVersion = {
  'pos': 1,
  'products': 1,
  'inventory': 1,
  'suppliers': 1,
  'shifts': 1,
  'employees': 1,
  'payroll': 1,
  'customers': 1,
  'offers': 1,
  'reports': 1,
  'settings': 1,
  'settings.restaurant': 1,
  'settings.employees': 1,
  'settings.financial': 1,
  'settings.permissions': 1,
  'settings.system': 1,
  'settings.inventory': 1,
  'settings.suppliers': 1,
  'settings.fingerprint': 1,
  'settings.branches': 1,
  'reports.employee': 1,
  'reports.expenses': 1,
  kdsEntitlementKey: kdsSinceSchemaVersion,
  attendanceEntitlementKey: attendanceSinceSchemaVersion,
  reportsSalesEntitlementKey: v4SinceSchemaVersion,
  reportsInventoryEntitlementKey: v4SinceSchemaVersion,
  reportsCustomersEntitlementKey: v4SinceSchemaVersion,
  reportsFinancialCenterEntitlementKey: v4SinceSchemaVersion,
  reportsSuppliersEntitlementKey: v4SinceSchemaVersion,
  reportsKitchenEntitlementKey: v4SinceSchemaVersion,
  reportsMenuEntitlementKey: v4SinceSchemaVersion,
  employeesLeavesAdvancesEntitlementKey: v4SinceSchemaVersion,
  offersAnalyticsEntitlementKey: v4SinceSchemaVersion,
  offersCompetitionsEntitlementKey: v4SinceSchemaVersion,
  inventoryPurchaseOrdersEntitlementKey: v4SinceSchemaVersion,
  inventoryStocktakeEntitlementKey: v4SinceSchemaVersion,
  inventoryTransfersEntitlementKey: v4SinceSchemaVersion,
  shiftsHistoryEntitlementKey: v4SinceSchemaVersion,
};

/// Returns the schema version that introduced [key], or `null` if unknown.
int? sinceSchemaVersion(String key) => entitlementSinceSchemaVersion[key];

/// Main page keys (tabs) — 11 keys, display group 1 of 11/9/9/9.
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

/// Settings sub-tab keys — 9 keys, display group 2 of 11/9/9/9.
/// Require the parent `settings` key to be reachable.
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

/// Reports sub-tab keys — 9 keys, display group 3 of 11/9/9/9.
/// Require the parent `reports` key to be reachable.
const List<String> reportsEntitlementKeys = [
  'reports.employee',
  'reports.expenses',
  reportsSalesEntitlementKey,
  reportsInventoryEntitlementKey,
  reportsCustomersEntitlementKey,
  reportsFinancialCenterEntitlementKey,
  reportsSuppliersEntitlementKey,
  reportsKitchenEntitlementKey,
  reportsMenuEntitlementKey,
];

/// Extra feature & sub-tab keys — 9 keys, display group 4 of 11/9/9/9.
const List<String> featureEntitlementKeys = [
  kdsEntitlementKey,
  attendanceEntitlementKey,
  employeesLeavesAdvancesEntitlementKey,
  offersAnalyticsEntitlementKey,
  offersCompetitionsEntitlementKey,
  inventoryPurchaseOrdersEntitlementKey,
  inventoryStocktakeEntitlementKey,
  inventoryTransfersEntitlementKey,
  shiftsHistoryEntitlementKey,
];

/// Description for the Kitchen Display entitlement tooltip.
const String entitlementKeyDescriptionKds =
    'شاشات المطبخ (KDS) — ميزة إضافية غير مفعّلة افتراضيًا للرخص الجديدة؛ '
    'عند تفعيلها يُحدَّد الحد الأقصى لعدد شاشات المطبخ (افتراضيًا 1)، وعند '
    'تعطيلها تُحفظ القيمة 0. تظهر فقط للمطاعم والنشاط العام.';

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

/// Description for `employees.leaves_advances` tooltip (S4 §8.2).
const String entitlementKeyDescriptionLeavesAdvances =
    'لا يمنع الرواتب من قراءة الإجازات والسلف التاريخية أو حسابها';

/// Description for `inventory.stocktake` tooltip (S4 §8.2).
const String entitlementKeyDescriptionStocktake =
    'لا يؤثر على المخزون الأساسي ولا المبيعات ولا الوصفات ولا الهالك ولا '
    'stock_ledger ولا ديون الموردين';

/// Description for `inventory.purchase_orders` tooltip (S4 §8.2).
const String entitlementKeyDescriptionPurchaseOrders =
    'لا يؤثر على ديون الموردين ومدفوعاتهم';

/// Description for `offers.competitions` tooltip (S4 §8.2).
const String entitlementKeyDescriptionCompetitions =
    'تبقى العروض العادية والمسابقات التاريخية سليمة';

/// Description for `shifts.history` tooltip (S4 §8.2).
const String entitlementKeyDescriptionShiftsHistory =
    'لا يؤثر على الوردية الحالية';

/// Parent key for settings sub-tabs.
const String settingsParentKey = 'settings';

/// Parent key for reports sub-tabs.
const String reportsParentKey = 'reports';

/// Description for the bundled inventory/waste entitlement tooltip.
const String entitlementKeyDescriptionInventory =
    'المخزون يشمل الهالك — يشاركان نفس الترخيص';

/// Arabic display labels for every catalog key (38 keys).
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
  reportsSalesEntitlementKey: 'تقارير المبيعات',
  reportsInventoryEntitlementKey: 'تقارير المخزون',
  reportsCustomersEntitlementKey: 'تقارير العملاء',
  reportsFinancialCenterEntitlementKey: 'تقارير المركز المالي',
  reportsSuppliersEntitlementKey: 'تقارير الموردين',
  reportsKitchenEntitlementKey: '📺 أداء المطبخ (تقارير)',
  reportsMenuEntitlementKey: 'تقارير المنيو',
  employeesLeavesAdvancesEntitlementKey: 'الإجازات والسلف (Leaves & Advances)',
  offersAnalyticsEntitlementKey: 'تحليلات العروض (Offers Analytics)',
  offersCompetitionsEntitlementKey: '🏆 المسابقات (Offers Competitions)',
  inventoryPurchaseOrdersEntitlementKey: 'أوامر الشراء (Purchase Orders)',
  inventoryStocktakeEntitlementKey: 'الجرد (Stocktake)',
  inventoryTransfersEntitlementKey: 'التحويلات بين الفروع (Transfers)',
  shiftsHistoryEntitlementKey: 'سجل الورديات (Shift History)',
};

/// Generalized S4 / D-P3 / DA-6 read-time rule, identical to
/// `_shared/entitlement_signing.ts`:
/// - Empty [rawKeys] stays empty (explicit denial — never open-default).
/// - Deduplicates [rawKeys] preserving their original order.
/// - Iterates [allEntitlementKeys] in deterministic order 1→38: appends every
///   key whose [sinceSchemaVersion] > [storedSchema] if not already present.
///   * storedSchema = 1 -> appends keys 23→38
///   * storedSchema = 2 -> appends keys 24→38
///   * storedSchema = 3 -> appends keys 25→38
///   * storedSchema >= 4 -> no additions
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
  for (final key in allEntitlementKeys) {
    final since = entitlementSinceSchemaVersion[key] ?? 1;
    if (storedSchema < since && seen.add(key)) {
      out.add(key);
    }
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
