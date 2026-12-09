import '../../../core/services/admin_gateway_service.dart';

/// plan_online_migration.md P23 — tenant-level revocation control, via
/// `admin-gateway`'s `tenants.setRevocation` action. A separate file from
/// `tenant_entitlements_service.dart` (though both operate on the same
/// `TenantModel`/tenant lookup) since entitlement edits and revocation
/// configuration are genuinely independent concerns — confirmed by
/// checking `admin-gateway/index.ts`'s own two actions before writing
/// this: `entitlements.update` never touches the revocation trio and
/// `tenants.setRevocation` never touches entitlements.
class TenantRevocationService {
  TenantRevocationService._();

  static final instance = TenantRevocationService._();

  /// No optimistic concurrency — see `admin-gateway/index.ts`'s own P23
  /// header note for why this is a deliberate choice, not an omission:
  /// there is no version column scoped to the revocation trio, and this
  /// is an inherently rare, single-actor (Amr only) action.
  Future<void> setRevocation({
    required String tenantId,
    required String mode,
    String? message,
    String? supportContact,
  }) async {
    await AdminGatewayService.instance.call('tenants.setRevocation', {
      'tenantId': tenantId,
      'revocationMode': mode,
      'revocationMessage': message,
      'supportContact': supportContact,
    });
  }
}
