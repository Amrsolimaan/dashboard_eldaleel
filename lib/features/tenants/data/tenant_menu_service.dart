import '../../../core/services/admin_gateway_service.dart';
import 'tenant_menu_models.dart';

/// plan_electronic_menu.md §9.7 / Phase 7b — the `menu.*` admin-gateway
/// actions handed over by Phase 7a, as its own narrow service (like
/// [TenantSuspensionService]). Every call is `{action, payload}` ->
/// `{success, ...}`; a failure is thrown by [AdminGatewayService] as
/// [AdminGatewayException] (its `message` is the server's error code) /
/// Unauthorized / Forbidden.
class TenantMenuService {
  TenantMenuService._();

  static final instance = TenantMenuService._();

  AdminGatewayService get _gateway => AdminGatewayService.instance;

  // ── reads ──────────────────────────────────────────────────────────────────

  /// All tenants with a menu subscription (the cross-tenant tab).
  Future<List<MenuTenantRow>> list() async {
    final response = await _gateway.call('menu.list');
    final raw = response['tenants'];
    if (raw is! List) return const [];
    return [
      for (final row in raw.whereType<Map>())
        MenuTenantRow.fromJson(Map<String, dynamic>.from(row)),
    ];
  }

  /// One tenant: subscription state, menus, images, domains, publishes.
  Future<MenuDetail> get(String tenantId) async {
    final response = await _gateway.call('menu.get', {'tenantId': tenantId});
    return MenuDetail.fromJson(response);
  }

  /// The audit rows, newest first (server default limit 100).
  Future<List<MenuAuditEvent>> history(String tenantId) async {
    final response = await _gateway.call('menu.history', {'tenantId': tenantId});
    final raw = response['events'];
    if (raw is! List) return const [];
    return [
      for (final row in raw.whereType<Map>())
        MenuAuditEvent.fromJson(Map<String, dynamic>.from(row)),
    ];
  }

  // ── subscription ───────────────────────────────────────────────────────────

  /// Creates / re-activates the service. Either [months] or [expiresAt]
  /// (a date-only text means the END of that Cairo day).
  Future<Map<String, dynamic>> activate({
    required String tenantId,
    int? months,
    String? expiresAt,
    String? startsAt,
    int? graceDays,
    bool? customDomainsAllowed,
    int? maxMenus,
    String? notes,
    String? reason,
    List<String>? allowedTemplates,
    List<String> allowedOccasions = const [],
  }) {
    return _gateway.call('menu.activate', {
      'tenantId': tenantId,
      'months': ?months,
      'expiresAt': ?expiresAt,
      'startsAt': ?startsAt,
      'graceDays': ?graceDays,
      'customDomainsAllowed': ?customDomainsAllowed,
      'maxMenus': ?maxMenus,
      'notes': ?notes,
      'reason': ?reason,
      if (allowedTemplates != null)
        'themeEntitlements': _themeEntitlements(allowedTemplates, allowedOccasions),
    });
  }

  /// The `themeEntitlements` payload (0188): templates + the kept occasions.
  static Map<String, Object> _themeEntitlements(
    List<String> templates,
    List<String> occasions,
  ) =>
      {'templates': templates, 'occasions': occasions};

  /// `expires_at = max(now, expires_at) + months`, or an exact date.
  Future<Map<String, dynamic>> renew({
    required String tenantId,
    int? months,
    String? expiresAt,
    required String reason,
  }) {
    return _gateway.call('menu.renew', {
      'tenantId': tenantId,
      'months': ?months,
      'expiresAt': ?expiresAt,
      'reason': reason,
    });
  }

  Future<Map<String, dynamic>> setExpiry({
    required String tenantId,
    required String expiresAt,
    required String reason,
  }) {
    return _gateway.call('menu.setExpiry', {
      'tenantId': tenantId,
      'expiresAt': expiresAt,
      'reason': reason,
    });
  }

  Future<Map<String, dynamic>> setGrace({
    required String tenantId,
    required int graceDays,
  }) {
    return _gateway.call('menu.setGrace', {
      'tenantId': tenantId,
      'graceDays': graceDays,
    });
  }

  /// Options. [maxMenus] is sent only when [changeMaxMenus] is true; a null
  /// [maxMenus] then clears the limit (the server reads an explicit `null`).
  /// [allowedTemplates] (null = keep) is validated by the server (0188).
  Future<Map<String, dynamic>> setOptions({
    required String tenantId,
    required bool customDomainsAllowed,
    required String notes,
    int? graceDays,
    bool changeMaxMenus = false,
    int? maxMenus,
    List<String>? allowedTemplates,
    List<String> allowedOccasions = const [],
  }) {
    return _gateway.call('menu.setOptions', {
      'tenantId': tenantId,
      'customDomainsAllowed': customDomainsAllowed,
      'notes': notes,
      'graceDays': ?graceDays,
      if (changeMaxMenus) 'maxMenus': maxMenus,
      if (allowedTemplates != null)
        'themeEntitlements': _themeEntitlements(allowedTemplates, allowedOccasions),
    });
  }

  Future<Map<String, dynamic>> suspend({
    required String tenantId,
    required String reason,
  }) {
    return _gateway.call('menu.suspend', {
      'tenantId': tenantId,
      'reason': reason,
    });
  }

  Future<Map<String, dynamic>> restore({
    required String tenantId,
    required String reason,
  }) {
    return _gateway.call('menu.restore', {
      'tenantId': tenantId,
      'reason': reason,
    });
  }

  /// Re-runs the hard stop / restore of the tenant's pointers right now.
  Future<Map<String, dynamic>> applyState(String tenantId) {
    return _gateway.call('menu.applyState', {'tenantId': tenantId});
  }

  // ── support tools ──────────────────────────────────────────────────────────

  Future<Map<String, dynamic>> repoint({
    required String tenantId,
    required String menuId,
    required String publishId,
    required String reason,
  }) {
    return _gateway.call('menu.repoint', {
      'tenantId': tenantId,
      'menuId': menuId,
      'publishId': publishId,
      'reason': reason,
    });
  }

  Future<Map<String, dynamic>> slugRelease({
    required String tenantId,
    required String slug,
    required String reason,
  }) {
    return _gateway.call('menu.slugRelease', {
      'tenantId': tenantId,
      'slug': slug,
      'reason': reason,
    });
  }

  // ── custom domains ─────────────────────────────────────────────────────────

  Future<Map<String, dynamic>> domainApprove(String tenantId, String domainId) {
    return _gateway.call('menu.domainApprove', {
      'tenantId': tenantId,
      'domainId': domainId,
    });
  }

  Future<Map<String, dynamic>> domainCheck(String tenantId, String domainId) {
    return _gateway.call('menu.domainCheck', {
      'tenantId': tenantId,
      'domainId': domainId,
    });
  }

  Future<Map<String, dynamic>> domainReject({
    required String tenantId,
    required String domainId,
    required String reason,
  }) {
    return _gateway.call('menu.domainReject', {
      'tenantId': tenantId,
      'domainId': domainId,
      'reason': reason,
    });
  }

  Future<Map<String, dynamic>> domainRemove({
    required String tenantId,
    required String domainId,
    required String reason,
  }) {
    return _gateway.call('menu.domainRemove', {
      'tenantId': tenantId,
      'domainId': domainId,
      'reason': reason,
    });
  }
}
