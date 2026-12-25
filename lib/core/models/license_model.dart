import '../constants/entitlement_keys.dart';

enum LicenseStatus { unused, active, revoked }

class LicenseModel {
  final String id;
  final String keyHash;
  final LicenseStatus status;
  final String? hwFingerprint;
  final String? customerName;
  final String? customerEmail;
  final String? customerPhone;
  final DateTime? activatedAt;
  final DateTime? expiresAt;
  final String? productVersion;
  final int activationAttempts;
  final DateTime createdAt;
  final Map<String, dynamic>? permissions;

  /// Raw `permissions` JSON field preserved verbatim from the server response
  /// (including non-Map corrupt values) so [classification] never silently
  /// turns a malformed explicit block into a missing legacy row.
  final Object? rawPermissionsBlock;
  final int permissionsVersion;
  final DateTime? permissionsUpdatedAt;
  final String? revocationMode;
  final String? revocationMessage;
  final String? supportContact;

  /// The (REVOKED) license this row replaces, or null. Set only through
  /// `generate_key`'s `replacesLicenseId` / `admin-gateway`
  /// `licenses.linkReplacement` (server migration 0067).
  final String? replacesLicenseId;

  /// Phase 2 (SEC-OFF-03): per-license KDS screen limit for OFFLINE_LEGACY
  /// LAN mode (migration 0214). `null` on answers predating 0214.
  final int? maxKdsScreens;

  const LicenseModel({
    required this.id,
    required this.keyHash,
    required this.status,
    this.hwFingerprint,
    this.customerName,
    this.customerEmail,
    this.customerPhone,
    this.activatedAt,
    this.expiresAt,
    this.productVersion,
    required this.activationAttempts,
    required this.createdAt,
    this.permissions,
    Object? rawPermissionsBlock,
    this.permissionsVersion = 0,
    this.permissionsUpdatedAt,
    this.revocationMode,
    this.revocationMessage,
    this.supportContact,
    this.replacesLicenseId,
    this.maxKdsScreens,
  }) : rawPermissionsBlock = rawPermissionsBlock ?? permissions;

  factory LicenseModel.fromJson(Map<String, dynamic> json) {
    final rawPermissions = json['permissions'];
    return LicenseModel(
      id: json['id'] as String,
      keyHash: json['key_hash'] as String,
      status: _statusFromString(json['status'] as String?),
      hwFingerprint: json['hw_fingerprint'] as String?,
      customerName: json['customer_name'] as String?,
      customerEmail: json['customer_email'] as String?,
      customerPhone: json['customer_phone'] as String?,
      activatedAt: json['activated_at'] != null
          ? DateTime.parse(json['activated_at'] as String)
          : null,
      expiresAt: json['expires_at'] != null
          ? DateTime.parse(json['expires_at'] as String)
          : null,
      productVersion: json['product_version'] as String?,
      activationAttempts: (json['activation_attempts'] as num?)?.toInt() ?? 0,
      createdAt: DateTime.parse(json['created_at'] as String),
      permissions: rawPermissions is Map
          ? Map<String, dynamic>.from(rawPermissions)
          : null,
      rawPermissionsBlock: rawPermissions,
      permissionsVersion:
          (json['permissions_version'] as num?)?.toInt() ?? 0,
      permissionsUpdatedAt: json['permissions_updated_at'] != null
          ? DateTime.parse(json['permissions_updated_at'] as String)
          : null,
      revocationMode: json['revocation_mode'] as String?,
      revocationMessage: json['revocation_message'] as String?,
      supportContact: json['support_contact'] as String?,
      replacesLicenseId: json['replaces_license_id'] as String?,
      maxKdsScreens: (json['max_kds_screens'] as num?)?.toInt(),
    );
  }

  static LicenseStatus _statusFromString(String? value) {
    switch (value) {
      case 'ACTIVE':
        return LicenseStatus.active;
      case 'REVOKED':
        return LicenseStatus.revoked;
      case 'UNUSED':
      default:
        return LicenseStatus.unused;
    }
  }

  bool get isActive => status == LicenseStatus.active;
  bool get isUnused => status == LicenseStatus.unused;
  bool get isRevoked => status == LicenseStatus.revoked;

  String get statusLabel {
    switch (status) {
      case LicenseStatus.active:
        return 'مفعّل';
      case LicenseStatus.unused:
        return 'لم يُفعَّل';
      case LicenseStatus.revoked:
        return 'ملغي';
    }
  }

  bool get isExpired =>
      expiresAt != null && DateTime.now().isAfter(expiresAt!);

  bool get isExpiringSoon {
    if (expiresAt == null) return false;
    final daysLeft = expiresAt!.difference(DateTime.now()).inDays;
    return daysLeft <= 7 && daysLeft >= 0 && !isExpired;
  }

  bool get isExpiringTomorrow {
    if (expiresAt == null) return false;
    final daysLeft = expiresAt!.difference(DateTime.now()).inDays;
    return daysLeft <= 1 && daysLeft >= 0 && !isExpired;
  }

  int get daysUntilExpiry {
    if (expiresAt == null) return -1;
    return expiresAt!.difference(DateTime.now()).inDays;
  }

  /// Strict 5-state structural classification of this row's permissions block.
  StoredEntitlementClassification get permissionsClassification =>
      classifyStoredEntitlementBlock(rawPermissionsBlock, permissionsVersion);

  /// The stored catalog `schema_version` (historical absence defaults to `1`).
  int get storedSchemaVersion => permissionsClassification.storedSchemaVersion;

  /// The effective granted entitlement keys (open-by-default rules applied
  /// for valid legacy blocks; empty for explicit empty or malformed blocks).
  List<String> get grantedKeys => permissionsClassification.effectiveKeys;

  /// True strictly for an eligible legacy row (`version == 0` without a
  /// corrupt explicit block). Never true for malformed explicit blocks.
  bool get isLegacyPermissions =>
      permissionsClassification.isEligibleLegacyMissing;

  /// True when this row's stored block is corrupt / malformed (fail-closed).
  bool get isMalformedPermissions => permissionsClassification.isMalformed;

  /// True when this row carries an explicit valid entitlement block.
  bool get hasExplicitPermissions =>
      !isLegacyPermissions && !isMalformedPermissions;

  /// True when this license grants the Kitchen Display System (`kds`).
  bool get hasKdsEntitlement => grantedKeys.contains(kdsEntitlementKey);

  /// Effective KDS screen limit (`0` when `kds` is disabled, else stored value
  /// or default `1`).
  int get effectiveMaxKdsScreens =>
      hasKdsEntitlement ? (maxKdsScreens ?? 1) : 0;
}
