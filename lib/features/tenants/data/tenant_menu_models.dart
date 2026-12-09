// plan_electronic_menu.md §9.7 / Phase 7b — read models of the `menu.*`
// admin-gateway actions (handed over by Phase 7a). Parsing is tolerant: a
// missing or odd field becomes an empty value, never an exception.

String _text(Object? raw) => (raw as String?)?.trim() ?? '';

int _int(Object? raw) {
  if (raw is num) return raw.toInt();
  if (raw is String) return num.tryParse(raw)?.toInt() ?? 0;
  return 0;
}

double _double(Object? raw) {
  if (raw is num) return raw.toDouble();
  if (raw is String) return double.tryParse(raw) ?? 0;
  return 0;
}

DateTime? _when(Object? raw) =>
    raw is String ? DateTime.tryParse(raw)?.toLocal() : null;

Map<String, dynamic> _map(Object? raw) =>
    raw is Map ? Map<String, dynamic>.from(raw) : <String, dynamic>{};

List<Map<String, dynamic>> _rows(Object? raw) {
  if (raw is! List) return const [];
  return raw.whereType<Map>().map((r) => Map<String, dynamic>.from(r)).toList();
}

/// The effective states of `menu_effective_state` (0172).
abstract class MenuServiceState {
  static const String none = 'NONE';
  static const String scheduled = 'SCHEDULED';
  static const String active = 'ACTIVE';
  static const String grace = 'GRACE';
  static const String expired = 'EXPIRED';
  static const String suspended = 'SUSPENDED';
  static const String stopped = 'STOPPED';
}

/// The public-menu template ids (plan_menu_web.md §2.6, migration 0188), in
/// the server's canonical order. `restaurant` is the default entitlement.
abstract class MenuTemplateId {
  static const String restaurant = 'restaurant';
  static const String universal = 'universal';
  static const String retail = 'retail';
  static const String boutique = 'boutique';

  static const List<String> all = [restaurant, universal, retail, boutique];
  static const List<String> defaults = [restaurant];
}

/// `theme_entitlements.templates` of a state / snapshot / audit block; a
/// missing or empty list reads as the server default (restaurant only).
List<String> _templates(Object? raw) {
  final list = _map(raw)['templates'];
  if (list is! List) return MenuTemplateId.defaults;
  final ids = MenuTemplateId.all.where(list.contains).toList();
  return ids.isEmpty ? MenuTemplateId.defaults : ids;
}

List<String> _occasions(Object? raw) {
  final list = _map(raw)['occasions'];
  if (list is! List) return const [];
  return list.whereType<String>().toList();
}

/// The statuses of a custom domain (0180 / 0181).
abstract class MenuDomainStatus {
  static const String requested = 'REQUESTED';
  static const String approved = 'APPROVED';
  static const String pendingValidation = 'PENDING_VALIDATION';
  static const String active = 'ACTIVE';
  static const String failed = 'FAILED';
  static const String rejected = 'REJECTED';
  static const String removed = 'REMOVED';
}

/// One tenant row of `menu.list`.
class MenuTenantRow {
  const MenuTenantRow({
    required this.tenantId,
    required this.tenantName,
    required this.state,
    this.expiresAt,
    this.graceUntil,
    this.graceDays = 0,
    this.menusCount = 0,
    this.liveMenus = 0,
    this.lastPublishAt,
    this.publishErrors7d = 0,
    this.imageMb = 0,
    this.visits7d = 0,
    this.visits30d = 0,
    this.pendingDomains = 0,
    this.customDomainsAllowed = false,
  });

  factory MenuTenantRow.fromJson(Map<String, dynamic> json) {
    return MenuTenantRow(
      tenantId: _text(json['tenant_id']),
      tenantName: _text(json['tenant_name']),
      state: _text(json['state']),
      expiresAt: _when(json['expires_at']),
      graceUntil: _when(json['grace_until']),
      graceDays: _int(json['grace_days']),
      menusCount: _int(json['menus_count']),
      liveMenus: _int(json['live_menus']),
      lastPublishAt: _when(json['last_publish_at']),
      publishErrors7d: _int(json['publish_errors_7d']),
      imageMb: _double(json['image_mb']),
      visits7d: _int(json['visits_7d']),
      visits30d: _int(json['visits_30d']),
      pendingDomains: _int(json['pending_domains']),
      customDomainsAllowed: json['custom_domains_allowed'] == true,
    );
  }

  final String tenantId;
  final String tenantName;
  final String state;
  final DateTime? expiresAt;
  final DateTime? graceUntil;
  final int graceDays;
  final int menusCount;
  final int liveMenus;
  final DateTime? lastPublishAt;
  final int publishErrors7d;
  final double imageMb;
  final int visits7d;
  final int visits30d;
  final int pendingDomains;
  final bool customDomainsAllowed;

  /// Still serving (ACTIVE) and ending within [days] days.
  bool expiresWithin(int days, DateTime now) {
    final end = expiresAt;
    if (end == null || state != MenuServiceState.active) return false;
    return end.isAfter(now) && end.difference(now) <= Duration(days: days);
  }
}

/// The effective state block (`menu_effective_state`).
class MenuStateInfo {
  const MenuStateInfo({
    required this.state,
    this.startsAt,
    this.expiresAt,
    this.graceDays = 0,
    this.graceUntil,
    this.customDomainsAllowed = false,
    this.maxMenus,
    this.allowedTemplates = MenuTemplateId.defaults,
    this.allowedOccasions = const [],
  });

  factory MenuStateInfo.fromJson(Map<String, dynamic> json) {
    return MenuStateInfo(
      state: _text(json['state']).isEmpty
          ? MenuServiceState.none
          : _text(json['state']),
      startsAt: _when(json['starts_at']),
      expiresAt: _when(json['expires_at']),
      graceDays: _int(json['grace_days']),
      graceUntil: _when(json['grace_until']),
      customDomainsAllowed: json['custom_domains_allowed'] == true,
      maxMenus: json['max_menus'] == null ? null : _int(json['max_menus']),
      allowedTemplates: _templates(json['theme_entitlements']),
      allowedOccasions: _occasions(json['theme_entitlements']),
    );
  }

  final String state;
  final DateTime? startsAt;
  final DateTime? expiresAt;
  final int graceDays;
  final DateTime? graceUntil;
  final bool customDomainsAllowed;
  final int? maxMenus;

  /// Templates the customer may pick (0188 `theme_entitlements.templates`).
  final List<String> allowedTemplates;

  /// Kept as-is on save (no occasion control yet, P-OCC).
  final List<String> allowedOccasions;
}

/// One menu of the tenant (`menu.get` → `menus`).
class MenuInfo {
  const MenuInfo({
    required this.id,
    required this.kind,
    required this.slug,
    required this.title,
    required this.publishMode,
    required this.isEnabled,
    required this.liveVersion,
    this.deleted = false,
    this.lastPublishStatus = '',
    this.lastPublishError = '',
    this.lastPublishAt,
  });

  factory MenuInfo.fromJson(Map<String, dynamic> json) {
    final last = _map(json['last_publish']);
    return MenuInfo(
      id: _text(json['id']),
      kind: _text(json['kind']),
      slug: _text(json['slug']),
      title: _text(json['title']),
      publishMode: _text(json['publish_mode']),
      isEnabled: json['is_enabled'] == true,
      liveVersion: _int(json['live_version']),
      deleted: json['deleted_at'] != null,
      lastPublishStatus: _text(last['status']),
      lastPublishError: _text(last['error_code']),
      lastPublishAt: _when(last['committed_at'] ?? last['started_at']),
    );
  }

  final String id;
  final String kind;
  final String slug;
  final String title;
  final String publishMode;
  final bool isEnabled;
  final int liveVersion;
  final bool deleted;
  final String lastPublishStatus;
  final String lastPublishError;
  final DateTime? lastPublishAt;

  String get label => title.isEmpty ? slug : '$title ($slug)';
}

/// One publish row (`menu.get` → `publishes`, newest first, max 50).
class MenuPublishInfo {
  const MenuPublishInfo({
    required this.id,
    required this.menuId,
    required this.status,
    required this.kind,
    this.version,
    this.errorCode = '',
    this.errorDetail = '',
    this.startedAt,
    this.committedAt,
  });

  factory MenuPublishInfo.fromJson(Map<String, dynamic> json) {
    return MenuPublishInfo(
      id: _text(json['id']),
      menuId: _text(json['menu_id']),
      status: _text(json['status']),
      kind: _text(json['kind']),
      version: json['version'] == null ? null : _int(json['version']),
      errorCode: _text(json['error_code']),
      errorDetail: _text(json['error_detail']),
      startedAt: _when(json['started_at']),
      committedAt: _when(json['committed_at']),
    );
  }

  final String id;
  final String menuId;
  final String status;
  final String kind;
  final int? version;
  final String errorCode;
  final String errorDetail;
  final DateTime? startedAt;
  final DateTime? committedAt;

  bool get failed => status == 'FAILED';

  /// A source a support re-point may use.
  bool get repointable =>
      kind == 'LIVE' && status == 'COMMITTED' && version != null;
}

/// One custom domain (`menu.get` → `domains`).
class MenuDomain {
  const MenuDomain({
    required this.id,
    required this.menuId,
    required this.hostname,
    required this.status,
    this.reason = '',
    this.cfStatus = '',
    this.sslStatus = '',
    this.verificationErrors = const [],
    this.requestedAt,
    this.decidedAt,
  });

  factory MenuDomain.fromJson(Map<String, dynamic> json) {
    final v = _map(json['validation']);
    final errors = v['verification_errors'];
    return MenuDomain(
      id: _text(json['id']),
      menuId: _text(json['menu_id']),
      hostname: _text(json['hostname']),
      status: _text(json['status']),
      reason: _text(json['reason']),
      cfStatus: _text(v['cf_status']),
      sslStatus: _text(v['ssl_status']),
      verificationErrors: errors is List
          ? errors.map((e) => e.toString()).toList()
          : const [],
      requestedAt: _when(json['requested_at']),
      decidedAt: _when(json['decided_at']),
    );
  }

  final String id;
  final String menuId;
  final String hostname;
  final String status;
  final String reason;
  final String cfStatus;
  final String sslStatus;
  final List<String> verificationErrors;
  final DateTime? requestedAt;
  final DateTime? decidedAt;

  bool get finished =>
      status == MenuDomainStatus.rejected || status == MenuDomainStatus.removed;
}

/// Image usage of the tenant (`menu.get` → `images`).
class MenuImagesInfo {
  const MenuImagesInfo({
    this.committedCount = 0,
    this.committedMb = 0,
    this.pendingCount = 0,
    this.orphanCount = 0,
  });

  factory MenuImagesInfo.fromJson(Map<String, dynamic> json) {
    return MenuImagesInfo(
      committedCount: _int(json['committed_count']),
      committedMb: _double(json['committed_mb']),
      pendingCount: _int(json['pending_count']),
      orphanCount: _int(json['orphan_count']),
    );
  }

  final int committedCount;
  final double committedMb;
  final int pendingCount;
  final int orphanCount;
}

/// The answer of `menu.get`.
class MenuDetail {
  const MenuDetail({
    required this.tenantId,
    required this.tenantName,
    required this.state,
    required this.menus,
    required this.domains,
    required this.publishes,
    required this.images,
    this.suspendedReason = '',
    this.notes = '',
    this.appliedState = '',
    this.appliedAt,
    this.visits7d = 0,
    this.visits30d = 0,
  });

  factory MenuDetail.fromJson(Map<String, dynamic> json) {
    final sub = _map(json['subscription']);
    return MenuDetail(
      tenantId: _text(json['tenant_id']),
      tenantName: _text(json['tenant_name']),
      state: MenuStateInfo.fromJson(_map(json['state'])),
      menus: _rows(json['menus']).map(MenuInfo.fromJson).toList(),
      domains: _rows(json['domains']).map(MenuDomain.fromJson).toList(),
      publishes: _rows(json['publishes']).map(MenuPublishInfo.fromJson).toList(),
      images: MenuImagesInfo.fromJson(_map(json['images'])),
      suspendedReason: _text(sub['suspended_reason']),
      notes: _text(sub['notes']),
      appliedState: _text(sub['applied_state']),
      appliedAt: _when(sub['applied_at']),
      visits7d: _int(json['visits_7d']),
      visits30d: _int(json['visits_30d']),
    );
  }

  final String tenantId;
  final String tenantName;
  final MenuStateInfo state;
  final List<MenuInfo> menus;
  final List<MenuDomain> domains;
  final List<MenuPublishInfo> publishes;
  final MenuImagesInfo images;
  final String suspendedReason;
  final String notes;
  final String appliedState;
  final DateTime? appliedAt;
  final int visits7d;
  final int visits30d;

  bool get hasService => state.state != MenuServiceState.none;
  bool get suspended => state.state == MenuServiceState.suspended;

  Iterable<MenuPublishInfo> get failedPublishes => publishes.where((p) => p.failed);
}

/// One audit row (`menu.history`).
class MenuAuditEvent {
  const MenuAuditEvent({
    required this.action,
    this.reason = '',
    this.actedAt,
    this.actedBy = '',
    this.templatesBefore = const [],
    this.templatesAfter = const [],
  });

  factory MenuAuditEvent.fromJson(Map<String, dynamic> json) {
    final before = _map(json['before']);
    final after = _map(json['after']);
    return MenuAuditEvent(
      action: _text(json['action']),
      reason: _text(json['reason']),
      actedAt: _when(json['acted_at']),
      actedBy: _text(json['acted_by']),
      templatesBefore: before.containsKey('theme_entitlements')
          ? _templates(before['theme_entitlements'])
          : const [],
      templatesAfter: after.containsKey('theme_entitlements')
          ? _templates(after['theme_entitlements'])
          : const [],
    );
  }

  final String action;
  final String reason;
  final DateTime? actedAt;
  final String actedBy;

  /// Allowed templates before / after this change (empty = not recorded:
  /// rows older than 0188, or a first activation without a previous row).
  final List<String> templatesBefore;
  final List<String> templatesAfter;

  /// The allowed templates changed in this row.
  bool get templatesChanged =>
      templatesAfter.isNotEmpty &&
      templatesBefore.join(',') != templatesAfter.join(',');
}
