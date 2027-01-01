import '../constants/entitlement_keys.dart';

/// A minimal read of one `tenants` row — the fields P7's entitlement
/// editor, P23's revocation-settings action, and G4-2's limits editor need
/// (id/name/status, the entitlement block, the revocation trio, and the
/// device/branch limits). NOT a general tenant model: ownership and the
/// rest of the row stay out (P8/P22 cover provisioning/device override
/// separately).
class TenantModel {
  final String id;
  final String name;
  final String status;
  final Map<String, dynamic>? entitlements;

  /// Raw `entitlements` JSON field preserved verbatim from the server response
  /// (including non-Map corrupt values) so [entitlementsClassification] never
  /// silently turns a malformed explicit block into a missing legacy row.
  final Object? rawEntitlementsBlock;
  final int entitlementsVersion;
  final DateTime? entitlementsUpdatedAt;
  final String? revocationMode;
  final String? revocationMessage;
  final String? supportContact;
  final int maxDevices;
  final int maxBranches;

  /// plan_kds_license_limit.md (0168): KDS screens the tenant may pair, and
  /// how many are paired now (all roles, all branches). NULLABLE on purpose:
  /// a gateway older than 0168 does not send them, and the Dashboard then
  /// hides the chip instead of showing a made-up number.
  final int? maxKdsScreens;
  final int? kdsScreensUsed;

  /// GULF-02 Phase 1 (0241): authoritative tenant-level IANA timezone and
  /// optimistic-concurrency version. Defaults preserve backward compatibility
  /// with older gateway responses.
  final String timezone;
  final int timezoneVersion;
  final bool timezoneActivationEnabled;

  const TenantModel({
    required this.id,
    required this.name,
    required this.status,
    this.entitlements,
    Object? rawEntitlementsBlock,
    this.entitlementsVersion = 0,
    this.entitlementsUpdatedAt,
    this.revocationMode,
    this.revocationMessage,
    this.supportContact,
    this.maxDevices = 1,
    this.maxBranches = 1,
    this.maxKdsScreens,
    this.kdsScreensUsed,
    this.timezone = 'Africa/Cairo',
    this.timezoneVersion = 1,
    this.timezoneActivationEnabled = false,
  }) : rawEntitlementsBlock = rawEntitlementsBlock ?? entitlements;

  factory TenantModel.fromJson(Map<String, dynamic> json) {
    final rawEntitlements = json['entitlements'];
    return TenantModel(
      id: json['id'] as String,
      name: json['name'] as String? ?? '',
      status: json['status'] as String? ?? 'ACTIVE',
      entitlements: rawEntitlements is Map
          ? Map<String, dynamic>.from(rawEntitlements)
          : null,
      rawEntitlementsBlock: rawEntitlements,
      entitlementsVersion: (json['entitlements_version'] as num?)?.toInt() ?? 0,
      entitlementsUpdatedAt: json['entitlements_updated_at'] != null
          ? DateTime.parse(json['entitlements_updated_at'] as String)
          : null,
      revocationMode: json['revocation_mode'] as String?,
      revocationMessage: json['revocation_message'] as String?,
      supportContact: json['support_contact'] as String?,
      maxDevices: (json['max_devices'] as num?)?.toInt() ?? 1,
      maxBranches: (json['max_branches'] as num?)?.toInt() ?? 1,
      maxKdsScreens: (json['max_kds_screens'] as num?)?.toInt(),
      kdsScreensUsed: (json['kds_screens_used'] as num?)?.toInt(),
      timezone: (json['timezone'] as String?)?.trim().isNotEmpty == true
          ? (json['timezone'] as String).trim()
          : 'Africa/Cairo',
      timezoneVersion: (json['timezone_version'] as num?)?.toInt() ?? 1,
      timezoneActivationEnabled:
          json['timezone_activation_enabled'] as bool? ?? false,
    );
  }

  /// Strict 5-state structural classification of this tenant's entitlements block.
  StoredEntitlementClassification get entitlementsClassification =>
      classifyStoredEntitlementBlock(rawEntitlementsBlock, entitlementsVersion);

  /// The stored catalog `schema_version` (historical absence defaults to `1`).
  int get storedSchemaVersion => entitlementsClassification.storedSchemaVersion;

  /// Effective granted keys (open-by-default rules applied for valid legacy
  /// blocks; empty for explicit empty or malformed blocks).
  List<String> get grantedKeys => entitlementsClassification.effectiveKeys;

  /// True strictly for an eligible legacy row (`version == 0` without a
  /// corrupt explicit block). Never true for malformed explicit blocks.
  bool get isOpenByDefault =>
      entitlementsClassification.isEligibleLegacyMissing;

  /// True when this tenant's stored block is corrupt / malformed (fail-closed).
  bool get isMalformedEntitlements => entitlementsClassification.isMalformed;
}
