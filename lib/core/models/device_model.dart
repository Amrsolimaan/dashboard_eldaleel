/// A minimal read of one `devices` row — only the fields P22's
/// owner-override screen needs to show and act on. NOT a general device
/// model: no branch/roaming fields are surfaced here since this screen
/// neither reads nor edits them (P22's own narrow scope).
class DeviceModel {
  final String id;
  final String? hwFingerprint;
  final String? deviceUuid;
  final String? label;
  final String platform;
  final String status;
  final bool isRoaming;
  final DateTime? registeredAt;
  final DateTime? deactivatedAt;
  final DateTime? cooldownUntil;
  final String? revocationMessage;

  const DeviceModel({
    required this.id,
    this.hwFingerprint,
    this.deviceUuid,
    this.label,
    required this.platform,
    required this.status,
    this.isRoaming = false,
    this.registeredAt,
    this.deactivatedAt,
    this.cooldownUntil,
    this.revocationMessage,
  });

  factory DeviceModel.fromJson(Map<String, dynamic> json) {
    return DeviceModel(
      id: json['id'] as String,
      hwFingerprint: json['hw_fingerprint'] as String?,
      deviceUuid: json['device_uuid'] as String?,
      label: json['label'] as String?,
      platform: json['platform'] as String? ?? '',
      status: json['status'] as String? ?? 'ACTIVE',
      isRoaming: json['is_roaming'] as bool? ?? false,
      registeredAt: json['registered_at'] != null
          ? DateTime.parse(json['registered_at'] as String)
          : null,
      deactivatedAt: json['deactivated_at'] != null
          ? DateTime.parse(json['deactivated_at'] as String)
          : null,
      cooldownUntil: json['cooldown_until'] != null
          ? DateTime.parse(json['cooldown_until'] as String)
          : null,
      revocationMessage: json['revocation_message'] as String?,
    );
  }

  bool get isActive => status == 'ACTIVE';

  bool get isInCooldown =>
      cooldownUntil != null && cooldownUntil!.isAfter(DateTime.now());

  String get displayIdentifier =>
      hwFingerprint ?? deviceUuid ?? id.substring(0, 8);
}
