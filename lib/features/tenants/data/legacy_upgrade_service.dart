import 'package:flutter/foundation.dart';

import '../../../core/constants/api_constants.dart';
import '../../../core/services/admin_gateway_service.dart';

/// Result of a successful `upgrade-legacy-license` call — mirrors the
/// Edge Function's own success response shape 1:1.
class LegacyUpgradeResult {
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
  final int entitlementsVersion;
  final String deviceId;
  final String hwFingerprint;
  final String sourceLicenseId;

  const LegacyUpgradeResult({
    required this.tenantId,
    required this.activationCode,
    required this.name,
    required this.maxBranches,
    required this.maxDevices,
    this.maxKdsScreens,
    required this.deviceCooldownDays,
    required this.deviceReplacementsPerMonth,
    required this.entitlementsVersion,
    required this.deviceId,
    required this.hwFingerprint,
    required this.sourceLicenseId,
  });

  factory LegacyUpgradeResult.fromJson(Map<String, dynamic> json) {
    return LegacyUpgradeResult(
      tenantId: json['tenant_id'] as String,
      activationCode: json['activation_code'] as String,
      name: json['name'] as String,
      maxBranches: (json['max_branches'] as num).toInt(),
      maxDevices: (json['max_devices'] as num).toInt(),
      maxKdsScreens: (json['max_kds_screens'] as num?)?.toInt(),
      deviceCooldownDays: (json['device_cooldown_days'] as num).toInt(),
      deviceReplacementsPerMonth:
          (json['device_replacements_per_month'] as num).toInt(),
      entitlementsVersion: (json['entitlements_version'] as num).toInt(),
      deviceId: json['device_id'] as String,
      hwFingerprint: json['hw_fingerprint'] as String,
      sourceLicenseId: json['source_license_id'] as String,
    );
  }
}

/// plan_online_migration.md P25 — **PART A ONLY**: steps 1-2 of the
/// per-customer sequence (§6/P25) — provisions a `tenants` row + a
/// `devices` row (same `hw_fingerprint` already on the source license) +
/// an upgrade `activation_codes` row, via the standalone
/// `upgrade-legacy-license` Edge Function. **Does NOT touch the source
/// license row in any way** (confirmed server-side: that function's own
/// only `licenses` access is a read). Part B (the customer entering the
/// code, POS-side, AppMode flip) and Part C (nulling the shadow license's
/// `expires_at`, Q10) are both separate, future work — not this class,
/// not this session.
class LegacyUpgradeService {
  LegacyUpgradeService._();

  static final instance = LegacyUpgradeService._();

  Future<LegacyUpgradeResult> upgrade({
    required String licenseId,
    String? subscriptionTier,
    int? maxBranches,
    int? maxDevices,
    int? maxKdsScreens,
    int? deviceCooldownDays,
    int? deviceReplacementsPerMonth,
    String? platform,
  }) async {
    const tag = '[UPGRADE_FLOW][LegacyUpgradeService]';
    final startedAt = DateTime.now();
    final payload = {
      'licenseId': licenseId,
      if (subscriptionTier != null && subscriptionTier.isNotEmpty)
        'subscriptionTier': subscriptionTier,
      if (maxBranches != null) 'maxBranches': maxBranches,
      if (maxDevices != null) 'maxDevices': maxDevices,
      if (maxKdsScreens != null) 'maxKdsScreens': maxKdsScreens,
      if (deviceCooldownDays != null)
        'deviceCooldownDays': deviceCooldownDays,
      if (deviceReplacementsPerMonth != null)
        'deviceReplacementsPerMonth': deviceReplacementsPerMonth,
      if (platform != null && platform.isNotEmpty) 'platform': platform,
    };
    debugPrint(
      '$tag ──▶ upgrade() called\n'
      '$tag   licenseId=$licenseId\n'
      '$tag   env=${ApiConstants.environment} url=${ApiConstants.upgradeLegacyLicenseUrl}\n'
      '$tag   payload=$payload',
    );
    try {
      final response = await AdminGatewayService.instance.callFunction(
        ApiConstants.upgradeLegacyLicenseUrl,
        payload,
      );
      debugPrint(
        '$tag ◀── Edge Function returned success in '
        '${DateTime.now().difference(startedAt).inMilliseconds}ms\n'
        '$tag   keys=${response.keys.toList()}\n'
        '$tag   tenant_id=${response['tenant_id']}\n'
        '$tag   activation_code=${response['activation_code']}\n'
        '$tag   name=${response['name']}\n'
        '$tag   device_id=${response['device_id']}\n'
        '$tag   hw_fingerprint=${response['hw_fingerprint']}\n'
        '$tag   source_license_id=${response['source_license_id']}\n'
        '$tag   max_branches=${response['max_branches']} '
        'max_devices=${response['max_devices']} '
        'max_kds_screens=${response['max_kds_screens']} '
        'cooldown=${response['device_cooldown_days']} '
        'repl/month=${response['device_replacements_per_month']} '
        'entVersion=${response['entitlements_version']}',
      );
      final parsed = LegacyUpgradeResult.fromJson(response);
      debugPrint('$tag ✔ parsed OK → tenantId=${parsed.tenantId}');
      return parsed;
    } catch (e, stack) {
      debugPrint(
        '$tag ✖ upgrade() FAILED after '
        '${DateTime.now().difference(startedAt).inMilliseconds}ms\n'
        '$tag   licenseId=$licenseId payload=$payload\n'
        '$tag   exceptionType=${e.runtimeType} error=$e',
      );
      if (e is AdminGatewayException) {
        debugPrint(
          '$tag   serverErrorCode=${e.message}\n'
          '$tag   serverBody=${e.body}\n'
          '$tag   ── تفسير: HW_FINGERPRINT_ALREADY_UPGRADED تعني أن بصمة '
          'الجهاز (hw_fingerprint) الخاصة بهذا الترخيص سبق استخدامها في '
          'إنشاء مستأجر/جهاز أونلاين من قبل — أي أن الترقية تمت سابقاً '
          '(ربما لترخيص آخر يحمل نفس البصمة)، والسيرفر رفض إنشاء ازدواج.',
        );
      }
      debugPrint('$tag   stack: $stack');
      rethrow;
    }
  }
}
