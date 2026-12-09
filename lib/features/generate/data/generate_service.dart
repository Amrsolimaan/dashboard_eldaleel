import '../../../core/constants/api_constants.dart';
import '../../../core/constants/entitlement_keys.dart';
import '../../../core/services/admin_gateway_service.dart';

class GenerateKeyResult {
  final bool success;
  final String? key;
  final DateTime? expiresAt;
  final String? licenseId;
  final String? error;

  /// Non-blocking `warnings` codes the server returns for a replacement
  /// request (e.g. `CUSTOMER_NAME_DIFFERS`); empty otherwise.
  final List<String> warnings;

  const GenerateKeyResult._({
    required this.success,
    this.key,
    this.expiresAt,
    this.licenseId,
    this.error,
    this.warnings = const [],
  });

  factory GenerateKeyResult.success(
    String key,
    DateTime? expiresAt, {
    String? licenseId,
    List<String> warnings = const [],
  }) {
    return GenerateKeyResult._(
      success: true,
      key: key,
      expiresAt: expiresAt,
      licenseId: licenseId,
      warnings: warnings,
    );
  }

  factory GenerateKeyResult.error(String? error) {
    return GenerateKeyResult._(success: false, error: error);
  }
}

class GenerateService {
  GenerateService._();

  static final instance = GenerateService._();

  Future<GenerateKeyResult> generateKey({
    String? customerName,
    String? customerEmail,
    String? customerPhone,
    int? expiresDays,
    List<String>? grantedKeys,
    String? replacesLicenseId,
  }) async {
    final payload = {
      'customer_name': customerName,
      'customer_email': customerEmail,
      'customer_phone': customerPhone,
      'expires_days': expiresDays,
      if (grantedKeys != null)
        'permissions': {
          'schema_version': entitlementSchemaVersion,
          'granted_keys': dedupeAndSortEntitlementKeys(grantedKeys),
        },
      // Only present when Amr picked a license to replace; omitted otherwise
      // so the request body is unchanged.
      if (replacesLicenseId != null) 'replacesLicenseId': replacesLicenseId,
    };

    try {
      // Phase 8S: authenticated with the signed-in platform admin's own
      // session token (the shared admin secret is no longer sent or stored in
      // this app). `callFunction` throws on any non-success answer with the
      // server's error code in the exception message.
      final data = await AdminGatewayService.instance.callFunction(
        ApiConstants.generateKeyUrl,
        payload,
      );
      return GenerateKeyResult.success(
        data['key'] as String,
        data['expires_at'] != null
            ? DateTime.parse(data['expires_at'] as String)
            : null,
        licenseId: data['license_id'] as String?,
        warnings: (data['warnings'] as List?)?.whereType<String>().toList() ??
            const [],
      );
    } on AdminGatewayUnauthorizedException {
      return GenerateKeyResult.error('SESSION_EXPIRED');
    } on AdminGatewayForbiddenException {
      return GenerateKeyResult.error('FORBIDDEN');
    } on AdminGatewayException catch (e) {
      return GenerateKeyResult.error(e.message);
    } catch (_) {
      return GenerateKeyResult.error('CONNECTION_ERROR');
    }
  }
}
