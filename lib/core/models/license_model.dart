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
  final int permissionsVersion;
  final DateTime? permissionsUpdatedAt;
  final String? revocationMode;
  final String? revocationMessage;
  final String? supportContact;

  /// The (REVOKED) license this row replaces, or null. Set only through
  /// `generate_key`'s `replacesLicenseId` / `admin-gateway`
  /// `licenses.linkReplacement` (server migration 0067).
  final String? replacesLicenseId;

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
    this.permissionsVersion = 0,
    this.permissionsUpdatedAt,
    this.revocationMode,
    this.revocationMessage,
    this.supportContact,
    this.replacesLicenseId,
  });

  factory LicenseModel.fromJson(Map<String, dynamic> json) {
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
      permissions: json['permissions'] is Map
          ? Map<String, dynamic>.from(json['permissions'] as Map)
          : null,
      permissionsVersion:
          (json['permissions_version'] as num?)?.toInt() ?? 0,
      permissionsUpdatedAt: json['permissions_updated_at'] != null
          ? DateTime.parse(json['permissions_updated_at'] as String)
          : null,
      revocationMode: json['revocation_mode'] as String?,
      revocationMessage: json['revocation_message'] as String?,
      supportContact: json['support_contact'] as String?,
      replacesLicenseId: json['replaces_license_id'] as String?,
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

  /// The granted entitlement keys stored on this license row (unsorted as
  /// stored); empty when the row carries no permissions block.
  ///
  /// Includes the open-by-default `kds` key for a block written before the
  /// key existed (plan_kds.md DA-6 — see [effectiveGrantedKeys]).
  List<String> get grantedKeys => effectiveGrantedKeys(permissions);

  /// True when this row predates the permission system and is therefore
  /// treated as "fully open" by the client.
  bool get isLegacyPermissions =>
      permissionsVersion <= 0 || permissions == null;

  /// True when this row carries an explicit entitlement block.
  bool get hasExplicitPermissions => !isLegacyPermissions;
}
