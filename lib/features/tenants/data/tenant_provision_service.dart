import '../../../core/constants/api_constants.dart';
import '../../../core/constants/entitlement_keys.dart';
import '../../../core/services/admin_gateway_service.dart';

/// Result of a successful `tenant-provision` call — mirrors the Edge
/// Function's own success response shape 1:1, plus nothing derived.
class TenantProvisionResult {
  final String tenantId;
  final String activationCode;
  final String name;
  final int maxBranches;
  final int maxDevices;

  /// plan_kds_license_limit.md (0168): null when the server answer predates
  /// the field.
  final int? maxKdsScreens;
  final int deviceCooldownDays;
  final int deviceReplacementsPerMonth;
  final DateTime? expiresAt;
  final int entitlementsVersion;
  final String timezone;
  final int timezoneVersion;

  const TenantProvisionResult({
    required this.tenantId,
    required this.activationCode,
    required this.name,
    required this.maxBranches,
    required this.maxDevices,
    this.maxKdsScreens,
    required this.deviceCooldownDays,
    required this.deviceReplacementsPerMonth,
    this.expiresAt,
    required this.entitlementsVersion,
    this.timezone = 'Africa/Cairo',
    this.timezoneVersion = 1,
  });

  factory TenantProvisionResult.fromJson(Map<String, dynamic> json) {
    return TenantProvisionResult(
      tenantId: json['tenant_id'] as String,
      activationCode: json['activation_code'] as String,
      name: json['name'] as String,
      maxBranches: (json['max_branches'] as num).toInt(),
      maxDevices: (json['max_devices'] as num).toInt(),
      maxKdsScreens: (json['max_kds_screens'] as num?)?.toInt(),
      deviceCooldownDays: (json['device_cooldown_days'] as num).toInt(),
      deviceReplacementsPerMonth:
          (json['device_replacements_per_month'] as num).toInt(),
      expiresAt: json['expires_at'] != null
          ? DateTime.parse(json['expires_at'] as String)
          : null,
      entitlementsVersion: (json['entitlements_version'] as num).toInt(),
      timezone: (json['timezone'] as String?)?.trim().isNotEmpty == true
          ? (json['timezone'] as String).trim()
          : 'Africa/Cairo',
      timezoneVersion: (json['timezone_version'] as num?)?.toInt() ?? 1,
    );
  }
}

/// plan_online_migration.md P8 — the Dashboard's SECOND issuance path
/// (C-6/C-11): provisions a brand-new ONLINE tenant + its first
/// activation code, via the standalone `tenant-provision` Edge Function
/// (NOT an `admin-gateway` action — see `AdminGatewayService.callFunction`'s
/// own doc comment for why this needed a small addition to that client
/// rather than reusing `.call()` unchanged).
///
/// **Zero dependency on `GenerateService`/`generate_key`** — this class
/// does not import, call, or read anything from that file or its
/// `licenses` table. The legacy path stays exactly as it is (C-11).
class TenantProvisionService {
  TenantProvisionService._();

  static final instance = TenantProvisionService._();

  Future<TenantProvisionResult> provision({
    required String name,
    String? subscriptionTier,
    required int maxBranches,
    required int maxDevices,
    required int maxKdsScreens,
    required int deviceCooldownDays,
    required int deviceReplacementsPerMonth,
    DateTime? expiresAt,
    required List<String> grantedKeys,
    String timezone = 'Africa/Cairo',
  }) async {
    final response = await AdminGatewayService.instance.callFunction(
      ApiConstants.tenantProvisionUrl,
      {
        'name': name,
        if (subscriptionTier != null && subscriptionTier.isNotEmpty)
          'subscription_tier': subscriptionTier,
        'max_branches': maxBranches,
        'max_devices': maxDevices,
        // plan_kds_license_limit.md (0168): >= 0, 0 = no KDS screens.
        'max_kds_screens': maxKdsScreens,
        'device_cooldown_days': deviceCooldownDays,
        'device_replacements_per_month': deviceReplacementsPerMonth,
        'expires_at': expiresAt?.toUtc().toIso8601String(),
        'granted_keys': grantedKeys,
        // plan_kds.md DA-6: the catalog these keys were picked from; the
        // server stores it as the block's `schema_version`.
        'schema_version': entitlementSchemaVersion,
        // GULF-02 Phase 1 (0241): authoritative IANA timezone (default Cairo).
        'timezone': timezone,
      },
    );
    return TenantProvisionResult.fromJson(response);
  }
}
