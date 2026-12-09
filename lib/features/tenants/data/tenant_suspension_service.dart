import '../../../core/services/admin_gateway_service.dart';
import 'tenant_suspension_models.dart';

/// plan_force_suspension.md Phase 3 — the four `admin-gateway` suspension
/// actions (0170): `tenants.suspensionItems`, `tenants.suspensionHistory`,
/// `tenants.suspend`, `tenants.restore`. Kept as its own narrow service like
/// the other tenant services. Failures are thrown by [AdminGatewayService]
/// as [AdminGatewayException] / Unauthorized / Forbidden.
class TenantSuspensionService {
  TenantSuspensionService._();

  static final instance = TenantSuspensionService._();

  /// The tenant's branches with their POS devices and kitchen screens, each
  /// with its own suspension and effective state. Read-only.
  Future<TenantSuspensionItems> fetchItems(String tenantId) async {
    final response = await AdminGatewayService.instance.call(
      'tenants.suspensionItems',
      {'tenantId': tenantId},
    );
    return TenantSuspensionItems.fromJson(response);
  }

  /// The audit rows, newest first. No `limit` is sent: the action's own
  /// default (100) applies.
  Future<List<TenantSuspensionEvent>> fetchHistory(String tenantId) async {
    final response = await AdminGatewayService.instance.call(
      'tenants.suspensionHistory',
      {'tenantId': tenantId},
    );
    final raw = response['events'];
    final events = raw is List
        ? [
            for (final row in raw.whereType<Map>())
              TenantSuspensionEvent.fromJson(Map<String, dynamic>.from(row)),
          ]
        : <TenantSuspensionEvent>[];
    events.sort((a, b) {
      final left = a.at;
      final right = b.at;
      if (left == null && right == null) return 0;
      if (left == null) return 1;
      if (right == null) return -1;
      return right.compareTo(left);
    });
    return events;
  }

  /// Suspends one branch / POS device / kitchen screen. [reason] is the
  /// admin's required text (the server trims it and checks 3..500).
  Future<TenantSuspensionActionResult> suspend({
    required String tenantId,
    required String objectType,
    required String objectId,
    required String reason,
  }) {
    return _act('tenants.suspend', tenantId, objectType, objectId, reason);
  }

  /// Clears an object's OWN suspension.
  Future<TenantSuspensionActionResult> restore({
    required String tenantId,
    required String objectType,
    required String objectId,
    required String reason,
  }) {
    return _act('tenants.restore', tenantId, objectType, objectId, reason);
  }

  Future<TenantSuspensionActionResult> _act(
    String action,
    String tenantId,
    String objectType,
    String objectId,
    String reason,
  ) async {
    final response = await AdminGatewayService.instance.call(action, {
      'tenantId': tenantId,
      'objectType': objectType,
      'objectId': objectId,
      'reason': reason,
    });
    return TenantSuspensionActionResult(changed: response['changed'] != false);
  }
}
