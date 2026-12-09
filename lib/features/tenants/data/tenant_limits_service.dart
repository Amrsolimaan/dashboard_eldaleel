import '../../../core/services/admin_gateway_service.dart';

/// G4-2 — writes a tenant's `max_devices`/`max_branches` through
/// `admin-gateway`'s `tenants.updateLimits` action (G4-1). Kept as its own
/// narrow service, matching this feature's one-service-per-concern layout
/// (`tenant_entitlements_service`, `tenant_revocation_service`,
/// `tenant_list_service`).
class TenantLimitsService {
  TenantLimitsService._();

  static final instance = TenantLimitsService._();

  /// Sends only the supplied limits; the server validates, enforces the
  /// current ACTIVE counts, writes an audit row per changed field, and
  /// returns the stored pair plus `changed`. Omitting an unchanged field
  /// avoids a pre-existing invalid value on that other field blocking an
  /// otherwise-valid edit.
  Future<TenantLimitsUpdateResult> updateLimits({
    required String tenantId,
    int? maxDevices,
    int? maxBranches,
    int? maxKdsScreens,
    TenantCloseItems? closeItems,
  }) async {
    if (maxDevices == null && maxBranches == null && maxKdsScreens == null) {
      throw ArgumentError('At least one limit must be supplied');
    }
    final response = await AdminGatewayService.instance
        .call('tenants.updateLimits', {
          'tenantId': tenantId,
          if (maxDevices != null) 'maxDevices': maxDevices,
          if (maxBranches != null) 'maxBranches': maxBranches,
          // plan_kds_license_limit.md (0168): >= 0, may be below the paired
          // count (the server never disconnects a paired screen).
          if (maxKdsScreens != null) 'maxKdsScreens': maxKdsScreens,
          // plan_kds_license_limit.md Phase 4 (0169): the exact items to close
          // for every limit lowered below its active count, saved in the
          // same call.
          if (closeItems != null && !closeItems.isEmpty)
            'closeItems': closeItems.toJson(),
        });
    final changed = response['changed'];
    return TenantLimitsUpdateResult(
      maxDevices: (response['max_devices'] as num?)?.toInt() ?? maxDevices ?? 0,
      maxBranches:
          (response['max_branches'] as num?)?.toInt() ?? maxBranches ?? 0,
      maxKdsScreens:
          (response['max_kds_screens'] as num?)?.toInt() ?? maxKdsScreens,
      changedFields: changed is List
          ? changed
                .whereType<Map>()
                .map((row) => row['field'] as String? ?? '')
                .where((field) => field.isNotEmpty)
                .toList()
          : const [],
    );
  }

  /// plan_kds_license_limit.md Phase 4 (0169): the ACTIVE kitchen screens,
  /// POS devices and branches of a tenant (`tenants.activeItems`), for
  /// choosing what a limit reduction closes. Read-only.
  Future<TenantActiveItems> fetchActiveItems(String tenantId) async {
    final response = await AdminGatewayService.instance.call(
      'tenants.activeItems',
      {'tenantId': tenantId},
    );
    return TenantActiveItems.fromJson(response);
  }
}

/// The ids chosen to close, per type, sent as `closeItems`.
class TenantCloseItems {
  const TenantCloseItems({
    this.kdsScreens = const [],
    this.devices = const [],
    this.branches = const [],
  });

  final List<String> kdsScreens;
  final List<String> devices;
  final List<String> branches;

  bool get isEmpty =>
      kdsScreens.isEmpty && devices.isEmpty && branches.isEmpty;

  /// Only the types that have a selection.
  Map<String, dynamic> toJson() => {
    if (kdsScreens.isNotEmpty) 'kdsScreens': kdsScreens,
    if (devices.isNotEmpty) 'devices': devices,
    if (branches.isNotEmpty) 'branches': branches,
  };
}

/// An ACTIVE kitchen screen (a slot of the kitchen-screen limit).
class TenantActiveKdsScreen {
  const TenantActiveKdsScreen({
    required this.id,
    required this.name,
    required this.role,
    required this.branchName,
    this.lastSeenAt,
  });

  final String id;
  final String name;
  final String role;
  final String branchName;
  final DateTime? lastSeenAt;
}

/// An ACTIVE POS device. [lastSeenAt] is the device login's last sign-in
/// (the server has no other last-seen signal for POS devices).
class TenantActiveDevice {
  const TenantActiveDevice({
    required this.id,
    required this.name,
    required this.branchName,
    this.lastSeenAt,
  });

  final String id;
  final String name;
  final String branchName;
  final DateTime? lastSeenAt;
}

/// An active branch. [selectable] is false when the existing branch rules
/// forbid closing it now; [blockReason] says why (`BRANCH_HAS_DEVICES`,
/// `BRANCH_HAS_EMPLOYEES`).
class TenantActiveBranch {
  const TenantActiveBranch({
    required this.id,
    required this.name,
    required this.activeDeviceCount,
    required this.activeEmployeeCount,
    required this.selectable,
    this.blockReason,
  });

  final String id;
  final String name;
  final int activeDeviceCount;
  final int activeEmployeeCount;
  final bool selectable;
  final String? blockReason;
}

/// `tenants.activeItems` — the active counts and items of the three types.
/// The counts are the server's own (they are what the exact-selection rule
/// is checked against).
class TenantActiveItems {
  const TenantActiveItems({
    required this.kdsScreenCount,
    required this.deviceCount,
    required this.branchCount,
    required this.kdsScreens,
    required this.devices,
    required this.branches,
  });

  final int kdsScreenCount;
  final int deviceCount;
  final int branchCount;
  final List<TenantActiveKdsScreen> kdsScreens;
  final List<TenantActiveDevice> devices;
  final List<TenantActiveBranch> branches;

  factory TenantActiveItems.fromJson(Map<String, dynamic> json) {
    List<Map<String, dynamic>> rows(String key) {
      final raw = json[key];
      if (raw is! List) return const [];
      return raw
          .whereType<Map>()
          .map((row) => Map<String, dynamic>.from(row))
          .toList();
    }

    String text(Object? raw) => (raw as String?)?.trim() ?? '';
    DateTime? when(Object? raw) =>
        raw is String ? DateTime.tryParse(raw)?.toLocal() : null;
    int count(Object? raw) => (raw as num?)?.toInt() ?? 0;

    final counts = json['counts'];
    final countMap = counts is Map ? counts : const {};
    final kds = rows('kds_screens');
    final devices = rows('devices');
    final branches = rows('branches');

    return TenantActiveItems(
      kdsScreenCount: (countMap['kds_screens'] as num?)?.toInt() ?? kds.length,
      deviceCount: (countMap['devices'] as num?)?.toInt() ?? devices.length,
      branchCount: (countMap['branches'] as num?)?.toInt() ?? branches.length,
      kdsScreens: [
        for (final row in kds)
          TenantActiveKdsScreen(
            id: text(row['id']),
            name: text(row['name']),
            role: text(row['role']),
            branchName: text(row['branch_name']),
            lastSeenAt: when(row['last_seen_at']),
          ),
      ],
      devices: [
        for (final row in devices)
          TenantActiveDevice(
            id: text(row['id']),
            name: text(row['label']),
            branchName: text(row['branch_name']),
            lastSeenAt: when(row['last_sign_in_at']),
          ),
      ],
      branches: [
        for (final row in branches)
          TenantActiveBranch(
            id: text(row['id']),
            name: text(row['name']),
            activeDeviceCount: count(row['active_device_count']),
            activeEmployeeCount: count(row['active_employee_count']),
            selectable: row['selectable'] != false,
            blockReason: row['block_reason'] as String?,
          ),
      ],
    );
  }
}

/// Server-confirmed limits after an update. [changedFields] is empty when
/// both supplied values already matched the stored ones (a no-op that the
/// server reports as success).
class TenantLimitsUpdateResult {
  const TenantLimitsUpdateResult({
    required this.maxDevices,
    required this.maxBranches,
    this.maxKdsScreens,
    required this.changedFields,
  });

  final int maxDevices;
  final int maxBranches;
  final int? maxKdsScreens;
  final List<String> changedFields;
}
