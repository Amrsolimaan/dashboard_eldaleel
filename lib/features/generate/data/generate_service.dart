import '../../../core/constants/api_constants.dart';
import '../../../core/constants/entitlement_keys.dart';
import '../../../core/services/admin_gateway_service.dart';
import '../../licenses/data/licenses_service.dart';

/// Returns `true` strictly when [rawPermissions] + [permissionsVersion]
/// confirm an explicit stored entitlement block matching [expectedKeys] at the
/// current [entitlementSchemaVersion] with `permissions_version >= 1`.
///
/// Rejects `null`, non-Map values, mismatched `schema_version`, non-string
/// elements, mismatched `version` (when present), and any missing/extra key.
bool matchesExpectedPermissionsBlock({
  required Object? rawPermissions,
  required int? permissionsVersion,
  required List<String> expectedKeys,
}) {
  if (permissionsVersion == null || permissionsVersion < 1) {
    return false;
  }
  if (rawPermissions is! Map) {
    return false;
  }
  final rawSchema = rawPermissions['schema_version'];
  if (rawSchema is! int || rawSchema != entitlementSchemaVersion) {
    return false;
  }
  if (rawPermissions.containsKey('version') &&
      rawPermissions['version'] != null) {
    final rawBlockVersion = rawPermissions['version'];
    if (rawBlockVersion is! int || rawBlockVersion != permissionsVersion) {
      return false;
    }
  }
  final rawGranted = rawPermissions['granted_keys'];
  if (rawGranted is! List || !rawGranted.every((k) => k is String)) {
    return false;
  }
  final actualSorted = dedupeAndSortEntitlementKeys(rawGranted.cast<String>());
  final expectedSorted = dedupeAndSortEntitlementKeys(expectedKeys);
  if (actualSorted.length != expectedSorted.length) {
    return false;
  }
  for (var i = 0; i < actualSorted.length; i++) {
    if (actualSorted[i] != expectedSorted[i]) {
      return false;
    }
  }
  return true;
}

class GenerateKeyResult {
  final bool success;
  final String? key;
  final DateTime? expiresAt;
  final String? licenseId;
  final Map<String, dynamic>? permissions;

  /// Raw `permissions` field preserved verbatim from `generate_key` so
  /// fail-closed validation rejects corrupt non-Map payloads.
  final Object? rawPermissions;
  final int? permissionsVersion;
  final int? maxKdsScreens;
  final String? error;

  /// Full decoded error body when the server rejected `generate_key` (e.g.
  /// `400 UNSUPPORTED_KEYS_FOR_SCHEMA` or `409 CLIENT_COVERAGE_GATE_LOCKED`).
  final Map<String, dynamic>? errorBody;

  /// Non-blocking `warnings` codes the server returns for a replacement
  /// request (e.g. `CUSTOMER_NAME_DIFFERS`); empty otherwise.
  final List<String> warnings;

  const GenerateKeyResult._({
    required this.success,
    this.key,
    this.expiresAt,
    this.licenseId,
    this.permissions,
    this.rawPermissions,
    this.permissionsVersion,
    this.maxKdsScreens,
    this.error,
    this.errorBody,
    this.warnings = const [],
  });

  factory GenerateKeyResult.success(
    String key,
    DateTime? expiresAt, {
    String? licenseId,
    Map<String, dynamic>? permissions,
    Object? rawPermissions,
    int? permissionsVersion,
    int? maxKdsScreens,
    List<String> warnings = const [],
  }) {
    return GenerateKeyResult._(
      success: true,
      key: key,
      expiresAt: expiresAt,
      licenseId: licenseId,
      permissions: permissions,
      rawPermissions: rawPermissions ?? permissions,
      permissionsVersion: permissionsVersion,
      maxKdsScreens: maxKdsScreens,
      warnings: warnings,
    );
  }

  factory GenerateKeyResult.error(
    String? error, {
    Map<String, dynamic>? errorBody,
  }) {
    return GenerateKeyResult._(
      success: false,
      error: error,
      errorBody: errorBody,
    );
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
    int? maxKdsScreens,
    String? replacesLicenseId,
  }) async {
    final payload = {
      'customer_name': customerName,
      'customer_email': customerEmail,
      'customer_phone': customerPhone,
      'expires_days': expiresDays,
      if (maxKdsScreens != null) 'max_kds_screens': maxKdsScreens,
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
      final rawPermissions = data['permissions'];
      final permissionsMap = rawPermissions is Map
          ? Map<String, dynamic>.from(rawPermissions)
          : null;
      final rawVersion = data['permissions_version'];
      final permissionsVersion = rawVersion is int
          ? rawVersion
          : (rawVersion is num && rawVersion == rawVersion.toInt()
              ? rawVersion.toInt()
              : null);
      return GenerateKeyResult.success(
        data['key'] as String,
        data['expires_at'] != null
            ? DateTime.parse(data['expires_at'] as String)
            : null,
        licenseId: data['license_id'] as String?,
        permissions: permissionsMap,
        rawPermissions: rawPermissions,
        permissionsVersion: permissionsVersion,
        maxKdsScreens: (data['max_kds_screens'] as num?)?.toInt(),
        warnings: (data['warnings'] as List?)?.whereType<String>().toList() ??
            const [],
      );
    } on AdminGatewayUnauthorizedException {
      return GenerateKeyResult.error('SESSION_EXPIRED');
    } on AdminGatewayForbiddenException {
      return GenerateKeyResult.error('FORBIDDEN');
    } on AdminGatewayException catch (e) {
      return GenerateKeyResult.error(e.message, errorBody: e.body);
    } catch (_) {
      return GenerateKeyResult.error('CONNECTION_ERROR');
    }
  }

  /// Compatibility fallback for D-G3-R1B when `generate_key` did not confirm
  /// the atomic entitlement block directly.
  ///
  /// Calls `licenses.ensurePermissionsStored` and then strictly verifies the
  /// final stored block matches [expectedKeys] at [entitlementSchemaVersion]
  /// with `permissions_version >= 1` — either from the gateway response (if it
  /// includes `permissions`) or by re-reading the license row via
  /// [LicensesService.getLicenses]. Never trusts HTTP 200 or `stored == true`
  /// alone.
  Future<bool> ensureAndVerifyPermissionsStored({
    required String licenseId,
    required List<String> expectedKeys,
  }) async {
    final normalizedExpected = dedupeAndSortEntitlementKeys(expectedKeys);
    final Map<String, dynamic> response;
    try {
      response = await AdminGatewayService.instance.call(
        'licenses.ensurePermissionsStored',
        {
          'licenseId': licenseId,
          'grantedKeys': normalizedExpected,
          'schemaVersion': entitlementSchemaVersion,
        },
      );
    } on SchemaDowngradeRejectedException {
      rethrow;
    } on AdminGatewayException catch (e) {
      if (e.message == schemaDowngradeErrorCode ||
          e.body?['error_code'] == schemaDowngradeErrorCode) {
        throw SchemaDowngradeRejectedException.fromResponseBody(e.body);
      }
      // Fail-closed: preserve 400 validation errors and 409
      // CLIENT_COVERAGE_GATE_LOCKED verbatim with zero retry.
      if (e.message == invalidEntitlementKeysErrorCode ||
          e.message == unsupportedKeysForSchemaErrorCode ||
          e.message == clientCoverageGateLockedErrorCode ||
          e.body?['error_code'] == invalidEntitlementKeysErrorCode ||
          e.body?['error_code'] == unsupportedKeysForSchemaErrorCode ||
          e.body?['error_code'] == clientCoverageGateLockedErrorCode) {
        rethrow;
      }
      if (e.message == 'PERMISSIONS_CONFLICT') {
        throw const PermissionsConcurrencyException(
          'Permissions for this license were modified concurrently; '
          'the entitlement update was not applied. Please retry.',
        );
      }
      rethrow;
    }

    final data = response['data'];
    if (data is Map) {
      if (data.containsKey('stored') && data['stored'] != true) {
        return false;
      }
      if (data.containsKey('permissions')) {
        final rawVersion =
            data['permissionsVersion'] ?? data['permissions_version'];
        final version = rawVersion is int
            ? rawVersion
            : (rawVersion is num && rawVersion == rawVersion.toInt()
                ? rawVersion.toInt()
                : null);
        return matchesExpectedPermissionsBlock(
          rawPermissions: data['permissions'],
          permissionsVersion: version,
          expectedKeys: normalizedExpected,
        );
      }
    }

    // Gateway did not return the stored `permissions` block (e.g. current
    // admin-gateway shape `{ stored, changed, permissionsVersion }`) — re-read
    // the row to verify what is actually persisted.
    final licenses = await LicensesService.instance.getLicenses();
    for (final license in licenses) {
      if (license.id == licenseId) {
        return matchesExpectedPermissionsBlock(
          rawPermissions: license.rawPermissionsBlock,
          permissionsVersion: license.permissionsVersion,
          expectedKeys: normalizedExpected,
        );
      }
    }
    return false;
  }
}
