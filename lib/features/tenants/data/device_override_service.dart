import '../../../core/models/device_model.dart';
import '../../../core/services/admin_gateway_service.dart';

/// plan_online_migration.md P22 — owner-override device deactivation/
/// replacement, via `admin-gateway`'s `devices.*` actions. **Not**
/// `device-register`/`device-deactivate` (P19) over HTTP — those verify
/// an OWNER'S bearer token via `verifyOwnerCaller`, which Amr's own
/// platform-admin token can never satisfy (he isn't any tenant's claimed
/// owner). See `admin-gateway/index.ts`'s own P22 header note for the
/// full reasoning. Lives under `tenants/data/` alongside
/// `tenant_entitlements_service.dart`/`tenant_provision_service.dart` —
/// same "look up by tenant, act via the gateway" shape, not a new
/// top-level feature for one small screen.
class DeviceOverrideService {
  DeviceOverrideService._();

  static final instance = DeviceOverrideService._();

  Future<List<DeviceModel>> listForTenant(String tenantId) async {
    final response = await AdminGatewayService.instance.call(
      'devices.listForTenant',
      {'tenantId': tenantId},
    );
    final data = response['data'] as List;
    return data
        .map((row) => DeviceModel.fromJson(row as Map<String, dynamic>))
        .toList();
  }

  /// Force-deactivates [deviceId] immediately, bypassing nothing (P19's
  /// cooldown/replacement-cap rules only ever gate RE-registration, never
  /// deactivation itself — see `admin-gateway/index.ts`'s own P22 note).
  /// [reason] is mandatory (§4.6) — validated non-empty here AND
  /// server-side; never sent empty.
  Future<void> forceDeactivate({
    required String tenantId,
    required String deviceId,
    required String reason,
  }) async {
    final trimmedReason = reason.trim();
    if (trimmedReason.isEmpty) {
      throw ArgumentError('reason is required');
    }
    await AdminGatewayService.instance.call('devices.forceDeactivate', {
      'tenantId': tenantId,
      'deviceId': deviceId,
      'reason': trimmedReason,
    });
  }

  /// Force-reactivates a DEACTIVATED [deviceId] immediately, bypassing
  /// its `cooldown_until` and `tenant_device_replacement_counter`
  /// entirely (the two checks §4.6 explicitly asks this path to bypass) —
  /// but NOT the tenant's `max_devices` capacity, which is re-checked
  /// server-side exactly as the self-service path does. [reason] is
  /// mandatory, same as [forceDeactivate].
  Future<void> forceReplace({
    required String tenantId,
    required String deviceId,
    required String reason,
  }) async {
    final trimmedReason = reason.trim();
    if (trimmedReason.isEmpty) {
      throw ArgumentError('reason is required');
    }
    await AdminGatewayService.instance.call('devices.forceReplace', {
      'tenantId': tenantId,
      'deviceId': deviceId,
      'reason': trimmedReason,
    });
  }
}
