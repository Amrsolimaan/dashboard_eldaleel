class BackupRecordModel {
  final String id;
  final String licenseId;
  final String fileName;
  final String? driveFileId; // Optional - might not exist in old data
  final int fileSize;
  final BackupStatus status;
  final DateTime createdAt;
  final DateTime updatedAt;

  const BackupRecordModel({
    required this.id,
    required this.licenseId,
    required this.fileName,
    this.driveFileId,
    required this.fileSize,
    required this.status,
    required this.createdAt,
    required this.updatedAt,
  });

  factory BackupRecordModel.fromJson(Map<String, dynamic> json) {
    try {
      final createdAt = DateTime.parse(json['created_at'] as String);

      return BackupRecordModel(
        id: json['id'] as String,
        licenseId: json['license_id'] as String,
        fileName: json['file_name'] as String,
        driveFileId: json['drive_file_id'] as String?, // Nullable
        fileSize: (json['file_size'] as num?)?.toInt() ?? 0,
        status: _statusFromString(json['status'] as String?),
        createdAt: createdAt,
        // Use created_at if updated_at doesn't exist
        updatedAt: json['updated_at'] != null
            ? DateTime.parse(json['updated_at'] as String)
            : createdAt,
      );
    } catch (e) {
      // Fallback for debugging
      print('Error parsing backup record: $e');
      print('JSON: $json');
      rethrow;
    }
  }

  static BackupStatus _statusFromString(String? value) {
    switch (value?.toLowerCase()) {
      case 'completed':
      case 'success': // Support both 'completed' and 'success'
        return BackupStatus.completed;
      case 'failed':
      case 'error': // Support 'error' as well
        return BackupStatus.failed;
      case 'pending':
      case 'processing': // Support 'processing' as well
        return BackupStatus.pending;
      default:
        return BackupStatus.completed; // Default to completed for old data
    }
  }

  String get statusLabel {
    switch (status) {
      case BackupStatus.pending:
        return 'قيد المعالجة';
      case BackupStatus.completed:
        return 'مكتمل';
      case BackupStatus.failed:
        return 'فشل';
    }
  }

  String get formattedSize {
    if (fileSize < 1024) {
      return '$fileSize بايت';
    } else if (fileSize < 1024 * 1024) {
      return '${(fileSize / 1024).toStringAsFixed(1)} كيلوبايت';
    } else if (fileSize < 1024 * 1024 * 1024) {
      return '${(fileSize / (1024 * 1024)).toStringAsFixed(1)} ميغابايت';
    } else {
      return '${(fileSize / (1024 * 1024 * 1024)).toStringAsFixed(2)} غيغابايت';
    }
  }
}

enum BackupStatus { pending, completed, failed }
