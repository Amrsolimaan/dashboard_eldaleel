import '../../../core/models/backup_record_model.dart';
import '../../../core/services/admin_gateway_service.dart';

/// Arabic text for an `admin-gateway` failure of a `backups.*` action (the
/// server's error code travels in [AdminGatewayException.message]).
String backupAdminErrorMessage(Object e) {
  if (e is AdminGatewayForbiddenException) {
    return 'حسابك غير مُفعَّل كمسؤول منصة (is_platform_admin)';
  }
  if (e is AdminGatewayUnauthorizedException) {
    return 'انتهت الجلسة، جارٍ تسجيل الخروج...';
  }
  if (e is AdminGatewayException) {
    switch (e.message) {
      case 'SOURCE_LICENSE_NOT_FOUND':
        return 'الترخيص المصدر غير موجود';
      case 'DESTINATION_LICENSE_NOT_FOUND':
        return 'الترخيص الوجهة غير موجود';
      case 'SAME_LICENSE':
        return 'لا يمكن نقل النسخ الاحتياطية إلى نفس الترخيص';
      case 'INVALID_LICENSE_ID':
      case 'MISSING_LICENSE_ID':
      case 'MISSING_FROM_LICENSE_ID':
      case 'MISSING_TO_LICENSE_ID':
        return 'معرّف الترخيص غير صالح';
      case 'MIGRATION_FAILED':
        return 'فشل نقل النسخ الاحتياطية — راجع سجل النقل';
      case 'CONNECTION_ERROR':
        return 'تعذر الاتصال — تحقق من الإنترنت';
      default:
        return 'تعذر تنفيذ العملية (${e.message})';
    }
  }
  return 'تعذر تنفيذ العملية';
}

class BackupService {
  BackupService._();

  static final instance = BackupService._();

  /// `backups.list` via `admin-gateway` (replaces the old anon-key
  /// PostgREST select on `backup_records`): newest first, up to 1000.
  Future<List<BackupRecordModel>> getBackupsByLicenseId(
    String licenseId,
  ) async {
    try {
      print('🔍 [BackupService] Fetching backups for license: $licenseId');

      final response = await AdminGatewayService.instance.call(
        'backups.list',
        {'licenseId': licenseId, 'limit': 1000},
      );
      final rows = response['data'];

      if (rows is! List) {
        print('❌ [BackupService] Response is not a List!');
        return [];
      }

      print('✅ [BackupService] Got ${rows.length} records');

      if (rows.isEmpty) {
        print('⚠️ [BackupService] No backup records found for this license');
        return [];
      }

      final backups = rows.map((row) {
        try {
          return BackupRecordModel.fromJson(row as Map<String, dynamic>);
        } catch (e) {
          print('❌ [BackupService] Failed to parse record: $e');
          rethrow;
        }
      }).toList();

      print('✅ [BackupService] Successfully parsed ${backups.length} backups');
      return backups;
    } catch (e, stackTrace) {
      print('❌ [BackupService] Error: $e');
      print('📍 [BackupService] Stack trace: $stackTrace');
      rethrow;
    }
  }

  /// `backups.list` with `limit: 0` (count only), via `admin-gateway`.
  Future<int> getBackupCountByLicenseId(String licenseId) async {
    try {
      final response = await AdminGatewayService.instance.call(
        'backups.list',
        {'licenseId': licenseId, 'limit': 0},
      );
      return (response['total'] as num?)?.toInt() ?? 0;
    } catch (e) {
      return 0;
    }
  }
}
