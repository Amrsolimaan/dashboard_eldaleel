import '../../../core/constants/entitlement_keys.dart';
import '../../../core/models/tenant_model.dart';
import '../../../core/services/admin_gateway_service.dart';

/// plan_online_migration.md P7 — entitlement editing for an ONLINE
/// `tenants` row, via `admin-gateway`'s `tenants.get`/`entitlements.update`
/// actions. Deliberately narrow: no tenant listing/search, no revocation or
/// ownership edits here (those live in their own services). G4-2 reads the
/// limit fields through the same `tenants.get` row for display; writes go
/// through [TenantLimitsService], not this class.
class TenantEntitlementsService {
  TenantEntitlementsService._();

  static final instance = TenantEntitlementsService._();

  Future<TenantModel> fetchTenant(String tenantId) async {
    final response = await AdminGatewayService.instance.call('tenants.get', {
      'tenantId': tenantId,
    });
    return TenantModel.fromJson(response['data'] as Map<String, dynamic>);
  }

  /// Writes the entitlement block for [tenantId] and bumps
  /// `entitlements_version` exactly once (previous + 1, or 1 for an
  /// unset/legacy row at 0) — reusing `entitlement_keys.dart`'s exact
  /// catalog-validation and version-increment rules, unchanged, per P7's
  /// own instruction to reuse this logic as-is rather than redesign it.
  ///
  /// Mirrors `licenses_service.dart`'s `updatePermissions()` EXACT
  /// semantics: up to 3 attempts, monotonic version, throws
  /// [PermissionsConcurrencyException] if every attempt loses the race —
  /// never a silent overwrite. The MECHANICS differ slightly from that
  /// method on purpose: `admin-gateway`'s `entitlements.update` action
  /// (P7) already returns the row's actual current version inside its own
  /// `409 VERSION_CONFLICT` response body, so a retry here needs no
  /// separate re-read call the way the legacy client-side loop's own
  /// SELECT-then-UPDATE does — see `admin-gateway/index.ts`'s own header
  /// note for why this is a strictly better shape with the identical
  /// externally-observable behaviour (same attempt count, same guarantee).
  ///
  /// Returns the new `entitlements_version`.
  Future<int> updateEntitlements({
    required String tenantId,
    required List<String> grantedKeys,
    required int startingVersion,
  }) async {
    final invalid = findInvalidEntitlementKeys(grantedKeys);
    if (invalid.isNotEmpty) {
      throw ArgumentError(
        'Keys not in entitlement catalog: ${invalid.join(', ')}',
      );
    }

    const maxAttempts = 3;
    var expectedVersion = startingVersion;

    for (var attempt = 0; attempt < maxAttempts; attempt++) {
      try {
        final response = await AdminGatewayService.instance
            .call('entitlements.update', {
              'tenantId': tenantId,
              'grantedKeys': grantedKeys,
              'expectedVersion': expectedVersion,
              // plan_kds.md DA-6: the catalog these keys were picked from; the
              // server stores it as the block's `schema_version`.
              'schemaVersion': entitlementSchemaVersion,
            });
        return (response['entitlements_version'] as num).toInt();
      } on SchemaDowngradeRejectedException {
        // Never retry a schema downgrade rejection inside the CAS loop.
        rethrow;
      } on AdminGatewayException catch (e) {
        final errCode = e.body?['error_code'] as String?;
        if (e.message == schemaDowngradeErrorCode ||
            errCode == schemaDowngradeErrorCode) {
          throw SchemaDowngradeRejectedException.fromResponseBody(e.body);
        }
        // Fail-closed with ZERO retry on 400 validation errors and 409
        // CLIENT_COVERAGE_GATE_LOCKED. Only `VERSION_CONFLICT` retries.
        if (e.message == invalidEntitlementKeysErrorCode ||
            e.message == unsupportedKeysForSchemaErrorCode ||
            e.message == clientCoverageGateLockedErrorCode ||
            errCode == invalidEntitlementKeysErrorCode ||
            errCode == unsupportedKeysForSchemaErrorCode ||
            errCode == clientCoverageGateLockedErrorCode) {
          rethrow;
        }
        if (e.message != 'VERSION_CONFLICT') rethrow;
        final currentVersion = (e.body?['current_version'] as num?)?.toInt();
        if (currentVersion == null) {
          // Malformed conflict response — fail closed rather than retry
          // blind with a guessed version.
          rethrow;
        }
        expectedVersion = currentVersion;
        // Loop — next attempt retries with the row's actual current
        // version, exactly like the legacy loop re-reading before each
        // retry.
      }
    }

    throw const PermissionsConcurrencyException(
      'Entitlements for this tenant were modified concurrently; '
      'the update was not applied. Please retry.',
    );
  }

  /// plan_online_migration.md — the reverse direction of
  /// `LicensesService.findLinkedTenant` (the shadow-row identification
  /// follow-up Phase 25/P25-Part-C documented and left unattempted):
  /// resolves whether [tenantId] was created by upgrading a legacy
  /// license, and which one. `null` is the common case (most tenants are
  /// provisioned fresh, never upgraded) — checked directly, not assumed:
  /// `tenant-provision/index.ts` (an ordinary fresh tenant) also leaves
  /// `owner_user_id` NULL at creation, so that field alone can never
  /// distinguish "upgraded" from "freshly provisioned, not yet claimed" —
  /// only the actual join result can.
  ///
  /// Deliberately called automatically whenever a tenant loads (see this
  /// service's own caller, `TenantEntitlementsScreen`) — unlike the
  /// license-side lookup, exactly ONE tenant is ever being viewed at a
  /// time here, so there is no list-scale cost to firing this
  /// automatically.
  Future<SourceLicenseResult> findSourceLicense(String tenantId) async {
    final response = await AdminGatewayService.instance.call(
      'tenants.findSourceLicense',
      {'tenantId': tenantId},
    );
    final rawCandidates = response['candidates'];
    final candidates = rawCandidates is List
        ? rawCandidates
              .whereType<Map>()
              .map(
                (row) => SourceLicenseCandidate(
                  licenseId: row['license_id'] as String? ?? '',
                  customerName: row['customer_name'] as String?,
                  hwFingerprint: row['hw_fingerprint'] as String?,
                ),
              )
              .where((candidate) => candidate.licenseId.isNotEmpty)
              .toList()
        : const <SourceLicenseCandidate>[];
    return SourceLicenseResult(
      licenseId: response['license_id'] as String?,
      customerName: response['customer_name'] as String?,
      ambiguous: response['ambiguous'] == true,
      candidates: candidates,
    );
  }
}

/// Result of [TenantEntitlementsService.findSourceLicense] — [licenseId]
/// is `null` when this tenant was never upgraded from a legacy license
/// (the common case), a real license UUID when it was. [ambiguous] means
/// more than one legacy license shares this tenant's ACTIVE device
/// fingerprint(s): the server deliberately returns null legacy fields plus
/// [candidates] instead of picking one.
class SourceLicenseResult {
  const SourceLicenseResult({
    required this.licenseId,
    this.customerName,
    this.ambiguous = false,
    this.candidates = const [],
  });

  final String? licenseId;
  final String? customerName;
  final bool ambiguous;
  final List<SourceLicenseCandidate> candidates;

  bool get wasUpgraded => licenseId != null;
}

/// One `candidates[]` entry from `tenants.findSourceLicense` — the matched
/// legacy license plus the `hw_fingerprint` that produced the match.
class SourceLicenseCandidate {
  const SourceLicenseCandidate({
    required this.licenseId,
    this.customerName,
    this.hwFingerprint,
  });

  final String licenseId;
  final String? customerName;
  final String? hwFingerprint;
}
