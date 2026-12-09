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

  const TenantModel({
    required this.id,
    required this.name,
    required this.status,
    this.entitlements,
    this.entitlementsVersion = 0,
    this.entitlementsUpdatedAt,
    this.revocationMode,
    this.revocationMessage,
    this.supportContact,
    this.maxDevices = 1,
    this.maxBranches = 1,
    this.maxKdsScreens,
    this.kdsScreensUsed,
  });

  factory TenantModel.fromJson(Map<String, dynamic> json) {
    return TenantModel(
      id: json['id'] as String,
      name: json['name'] as String? ?? '',
      status: json['status'] as String? ?? 'ACTIVE',
      entitlements: json['entitlements'] is Map
          ? Map<String, dynamic>.from(json['entitlements'] as Map)
          : null,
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
    );
  }

  /// Same rule as `LicenseModel.grantedKeys` / `isLegacyPermissions` —
  /// `entitlement_keys.dart`'s free functions encode this identically.
  ///
  /// Includes the open-by-default `kds` key for a block written before the
  /// key existed (plan_kds.md DA-6 — see [effectiveGrantedKeys]).
  List<String> get grantedKeys => effectiveGrantedKeys(entitlements);

  bool get isOpenByDefault => entitlementsVersion <= 0 || entitlements == null;
}
