class MigrationLogModel {
  final String id;
  final String sourceLicenseId;
  final String destinationLicenseId;
  final int backupCount;
  final String status;
  final String? performedBy;
  final DateTime performedAt;
  final String? errorMessage;

  const MigrationLogModel({
    required this.id,
    required this.sourceLicenseId,
    required this.destinationLicenseId,
    required this.backupCount,
    required this.status,
    this.performedBy,
    required this.performedAt,
    this.errorMessage,
  });

  factory MigrationLogModel.fromJson(Map<String, dynamic> json) {
    return MigrationLogModel(
      id: json['id'] as String,
      sourceLicenseId: json['source_license_id'] as String,
      destinationLicenseId: json['destination_license_id'] as String,
      backupCount: (json['backup_count'] as num?)?.toInt() ?? 0,
      status: json['status'] as String? ?? 'unknown',
      performedBy: json['performed_by'] as String?,
      performedAt: DateTime.parse(json['performed_at'] as String),
      errorMessage: json['error_message'] as String?,
    );
  }

  bool get isSuccess => status == 'success';
  bool get isFailed => status == 'failed';
}
