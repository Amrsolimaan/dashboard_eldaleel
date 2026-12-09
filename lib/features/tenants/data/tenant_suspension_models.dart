/// plan_force_suspension.md (0170): the three object types of the gateway's
/// `tenants.suspend` / `tenants.restore` actions.
abstract class SuspensionObjectType {
  static const String branch = 'BRANCH';
  static const String device = 'DEVICE';
  static const String kdsScreen = 'KDS_SCREEN';
}

/// The server's effective-suspension marker of a device or screen whose
/// BRANCH is suspended (`device_suspension` / `kds_device_suspension`).
const String _branchSuspendedCode = 'BRANCH_SUSPENDED';

String _text(Object? raw) => (raw as String?)?.trim() ?? '';

DateTime? _when(Object? raw) =>
    raw is String ? DateTime.tryParse(raw)?.toLocal() : null;

List<Map<String, dynamic>> _rows(Object? raw) {
  if (raw is! List) return const [];
  return raw
      .whereType<Map>()
      .map((row) => Map<String, dynamic>.from(row))
      .toList();
}

/// A POS device in `tenants.suspensionItems`.
class TenantSuspensionDevice {
  const TenantSuspensionDevice({
    required this.id,
    required this.name,
    required this.effective,
    this.suspendedAt,
    this.suspendedReason = '',
  });

  factory TenantSuspensionDevice.fromJson(Map<String, dynamic> json) {
    return TenantSuspensionDevice(
      id: _text(json['id']),
      name: _text(json['label']),
      effective: json['effective'] as String?,
      suspendedAt: _when(json['suspended_at']),
      suspendedReason: _text(json['suspended_reason']),
    );
  }

  final String id;
  final String name;

  /// `BRANCH_SUSPENDED`, `DEVICE_SUSPENDED` or null (works).
  final String? effective;
  final DateTime? suspendedAt;
  final String suspendedReason;

  /// The device carries its own suspension (restorable on its own).
  bool get ownSuspended => suspendedAt != null;

  /// Suspended only because its branch is.
  bool get viaBranchOnly => !ownSuspended && effective == _branchSuspendedCode;

  bool get effectivelySuspended => ownSuspended || effective != null;
}

/// A kitchen screen in `tenants.suspensionItems`.
class TenantSuspensionKdsScreen {
  const TenantSuspensionKdsScreen({
    required this.id,
    required this.name,
    required this.role,
    required this.effective,
    this.suspendedAt,
    this.suspendedReason = '',
  });

  factory TenantSuspensionKdsScreen.fromJson(Map<String, dynamic> json) {
    return TenantSuspensionKdsScreen(
      id: _text(json['id']),
      name: _text(json['name']),
      role: _text(json['role']),
      effective: json['effective'] as String?,
      suspendedAt: _when(json['suspended_at']),
      suspendedReason: _text(json['suspended_reason']),
    );
  }

  final String id;
  final String name;
  final String role;

  /// `BRANCH_SUSPENDED`, `KDS_DEVICE_SUSPENDED` or null (works).
  final String? effective;
  final DateTime? suspendedAt;
  final String suspendedReason;

  bool get ownSuspended => suspendedAt != null;

  bool get viaBranchOnly => !ownSuspended && effective == _branchSuspendedCode;

  bool get effectivelySuspended => ownSuspended || effective != null;
}

/// A branch with its POS devices and kitchen screens.
class TenantSuspensionBranch {
  const TenantSuspensionBranch({
    required this.id,
    required this.name,
    required this.devices,
    required this.kdsScreens,
    this.suspendedAt,
    this.suspendedReason = '',
  });

  factory TenantSuspensionBranch.fromJson(Map<String, dynamic> json) {
    return TenantSuspensionBranch(
      id: _text(json['id']),
      name: _text(json['name']),
      suspendedAt: _when(json['suspended_at']),
      suspendedReason: _text(json['suspended_reason']),
      devices: [
        for (final row in _rows(json['devices']))
          TenantSuspensionDevice.fromJson(row),
      ],
      kdsScreens: [
        for (final row in _rows(json['kds_screens']))
          TenantSuspensionKdsScreen.fromJson(row),
      ],
    );
  }

  final String id;
  final String name;
  final DateTime? suspendedAt;
  final String suspendedReason;
  final List<TenantSuspensionDevice> devices;
  final List<TenantSuspensionKdsScreen> kdsScreens;

  bool get ownSuspended => suspendedAt != null;
}

/// `tenants.suspensionItems` — the branches (with their devices and screens)
/// and the POS devices that belong to no branch.
class TenantSuspensionItems {
  const TenantSuspensionItems({
    required this.branches,
    required this.unassignedDevices,
  });

  factory TenantSuspensionItems.fromJson(Map<String, dynamic> json) {
    return TenantSuspensionItems(
      branches: [
        for (final row in _rows(json['branches']))
          TenantSuspensionBranch.fromJson(row),
      ],
      unassignedDevices: [
        for (final row in _rows(json['unassigned_devices']))
          TenantSuspensionDevice.fromJson(row),
      ],
    );
  }

  final List<TenantSuspensionBranch> branches;
  final List<TenantSuspensionDevice> unassignedDevices;

  bool get isEmpty => branches.isEmpty && unassignedDevices.isEmpty;

  /// Ids of every branch, device or screen that is suspended now (its own
  /// suspension or through its branch). Used by the limits dialog to mark an
  /// item «موقوف» (suspended items still count toward the limits).
  Set<String> get suspendedIds {
    final ids = <String>{};
    for (final device in unassignedDevices) {
      if (device.effectivelySuspended) ids.add(device.id);
    }
    for (final branch in branches) {
      if (branch.ownSuspended) ids.add(branch.id);
      for (final device in branch.devices) {
        if (device.effectivelySuspended) ids.add(device.id);
      }
      for (final screen in branch.kdsScreens) {
        if (screen.effectivelySuspended) ids.add(screen.id);
      }
    }
    return ids;
  }
}

/// One row of `tenants.suspensionHistory`.
class TenantSuspensionEvent {
  const TenantSuspensionEvent({
    required this.objectType,
    required this.objectName,
    required this.isRestore,
    required this.reason,
    this.at,
  });

  factory TenantSuspensionEvent.fromJson(Map<String, dynamic> json) {
    return TenantSuspensionEvent(
      objectType: _text(json['object_type']),
      objectName: _text(json['object_name']),
      isRestore: json['action'] == 'RESTORE',
      reason: _text(json['reason']),
      at: _when(json['at']),
    );
  }

  final String objectType;
  final String objectName;
  final bool isRestore;
  final String reason;
  final DateTime? at;
}

/// The answer of `tenants.suspend` / `tenants.restore`. [changed] is false
/// when the object was already in the asked state (the server is idempotent
/// and writes no audit row then).
class TenantSuspensionActionResult {
  const TenantSuspensionActionResult({required this.changed});

  final bool changed;
}
