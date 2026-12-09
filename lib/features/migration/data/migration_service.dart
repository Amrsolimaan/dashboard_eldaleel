import '../../../core/models/migration_log_model.dart';
import '../../../core/services/admin_gateway_service.dart';

class MigrationService {
  MigrationService._();

  static final instance = MigrationService._();

  /// `backups.migrate` via `admin-gateway` (replaces the old direct
  /// PostgREST update + broken `migration_logs` insert). The server
  /// validates both licenses first, pins any NULL `encryption_key_license_id`
  /// to the original license id (so moved backups stay decryptable), moves
  /// the records and writes a correct `migration_logs` row. Throws
  /// [AdminGatewayException] (server error code in `message`) on failure.
  Future<Map<String, dynamic>> migrateBackups({
    required String sourceLicenseId,
    required String destinationLicenseId,
  }) async {
    try {
      print('🔄 [MigrationService] Starting migration...');
      print('   Source: $sourceLicenseId');
      print('   Destination: $destinationLicenseId');

      final response = await AdminGatewayService.instance.call(
        'backups.migrate',
        {
          'fromLicenseId': sourceLicenseId,
          'toLicenseId': destinationLicenseId,
        },
      );
      final count = (response['migrated_count'] as num?)?.toInt() ?? 0;

      print('✅ [MigrationService] Migration completed: $count backups');
      return {'migrated_count': count};
    } catch (e, stack) {
      print('❌ [MigrationService] Migration failed: $e');
      print('   Stack: $stack');
      rethrow;
    }
  }

  /// `backups.migrationLogs` via `admin-gateway`.
  Future<List<MigrationLogModel>> getMigrationLogs() async {
    try {
      final response = await AdminGatewayService.instance.call(
        'backups.migrationLogs',
        {'limit': 50},
      );
      return (response['data'] as List)
          .map((row) => MigrationLogModel.fromJson(row as Map<String, dynamic>))
          .toList();
    } catch (e) {
      // Same as before: a failure to read the log shows an empty list.
      return [];
    }
  }
}
