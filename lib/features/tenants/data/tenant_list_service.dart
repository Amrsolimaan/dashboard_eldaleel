import '../../../core/models/tenant_summary_model.dart';
import '../../../core/services/admin_gateway_service.dart';

/// plan_online_migration.md — Phase 33: the real tenant browse/list
/// screen P7's own entry (`finished_online_migration.md`, Phase 19 §10)
/// explicitly flagged as unbuilt and unclaimed by any phase. A separate,
/// narrow service — not folded into `TenantEntitlementsService` — mirroring
/// this feature folder's own established one-service-per-concern
/// convention (`tenant_entitlements_service.dart`, `tenant_revocation_service.dart`,
/// `device_override_service.dart` are each similarly narrow).
class TenantListService {
  TenantListService._();

  static final instance = TenantListService._();

  /// Loads up to [limit] tenants (server default/cap: 50/200), most
  /// recent first. [query] is accepted for a future server-side search
  /// caller but the current screen does NOT pass it — it loads the full
  /// list once and filters client-side, mirroring `LicensesCubit`'s own
  /// LIVE behaviour (`finished_online_migration.md` Phase 18 §1: the
  /// server-side `licenses.search` action exists but is dead code; the
  /// actual shipped UI filters the already-loaded list locally).
  Future<List<TenantSummaryModel>> listTenants({
    String? query,
    int limit = 200,
  }) async {
    final response = await AdminGatewayService.instance.call('tenants.list', {
      if (query != null && query.trim().isNotEmpty) 'query': query.trim(),
      'limit': limit,
    });
    final rows = response['data'] as List<dynamic>? ?? const [];
    return rows
        .map((row) => TenantSummaryModel.fromJson(row as Map<String, dynamic>))
        .toList();
  }
}
