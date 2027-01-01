/// A row from `admin-gateway`'s `tenants.list` action (Phase 33) — just
/// enough to render a browse/search list and hand off a tenant id into
/// the EXISTING single-tenant screens (`TenantEntitlementsScreen` P7,
/// `DeviceOverrideScreen` P22). Deliberately separate from `TenantModel`
/// (which stays exactly as narrow as its own doc comment states — the
/// entitlement/revocation fields `tenants.get` reads) rather than growing
/// that class to also carry list-only fields it has no other use for.
class TenantSummaryModel {
  final String id;
  final String name;
  final String status;
  final String? subscriptionTier;
  final DateTime createdAt;
  final DateTime? expiresAt;
  final int entitlementsVersion;
  final int maxDevices;
  final String? ownerUserId;
  final String timezone;
  final int timezoneVersion;

  const TenantSummaryModel({
    required this.id,
    required this.name,
    required this.status,
    this.subscriptionTier,
    required this.createdAt,
    this.expiresAt,
    this.entitlementsVersion = 0,
    this.maxDevices = 1,
    this.ownerUserId,
    this.timezone = 'Africa/Cairo',
    this.timezoneVersion = 1,
  });

  factory TenantSummaryModel.fromJson(Map<String, dynamic> json) {
    return TenantSummaryModel(
      id: json['id'] as String,
      name: json['name'] as String? ?? '',
      status: json['status'] as String? ?? 'ACTIVE',
      subscriptionTier: json['subscription_tier'] as String?,
      createdAt: DateTime.parse(json['created_at'] as String),
      expiresAt: json['expires_at'] != null
          ? DateTime.parse(json['expires_at'] as String)
          : null,
      entitlementsVersion: (json['entitlements_version'] as num?)?.toInt() ?? 0,
      maxDevices: (json['max_devices'] as num?)?.toInt() ?? 1,
      ownerUserId: json['owner_user_id'] as String?,
      timezone: (json['timezone'] as String?)?.trim().isNotEmpty == true
          ? (json['timezone'] as String).trim()
          : 'Africa/Cairo',
      timezoneVersion: (json['timezone_version'] as num?)?.toInt() ?? 1,
    );
  }

  bool get isClaimed => ownerUserId != null;

  bool get isOpenByDefault => entitlementsVersion <= 0;
}
