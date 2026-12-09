import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/models/license_model.dart';
import '../../../backups/data/backup_service.dart';
import '../../../licenses/data/licenses_service.dart';
import '../../data/migration_service.dart';
import 'migration_state.dart';

class MigrationCubit extends Cubit<MigrationState> {
  MigrationCubit() : super(const MigrationInitial(licenses: []));

  Future<void> loadLicenses() async {
    emit(const MigrationLoading());
    try {
      final licenses = await LicensesService.instance.getLicenses();
      emit(MigrationInitial(licenses: licenses));
    } catch (e) {
      emit(MigrationError('فشل في تحميل التراخيص: ${e.toString()}'));
    }
  }

  Future<void> selectLicenses({
    required String sourceLicenseId,
    required String destinationLicenseId,
  }) async {
    if (state is! MigrationInitial) return;

    if (sourceLicenseId == destinationLicenseId) {
      emit(
        const MigrationError('لا يمكن نقل النسخ الاحتياطية إلى نفس الترخيص'),
      );
      return;
    }

    final licenses = (state as MigrationInitial).licenses;
    final sourceLicense = licenses.firstWhere((l) => l.id == sourceLicenseId);
    final destinationLicense = licenses.firstWhere(
      (l) => l.id == destinationLicenseId,
    );

    emit(const MigrationLoading());

    try {
      final backupCount = await BackupService.instance
          .getBackupCountByLicenseId(sourceLicenseId);

      emit(
        MigrationValidating(
          sourceLicense: sourceLicense,
          destinationLicense: destinationLicense,
          backupCount: backupCount,
        ),
      );
    } catch (e) {
      emit(MigrationError('فشل في التحقق: ${e.toString()}'));
    }
  }

  Future<void> executeMigration() async {
    if (state is! MigrationValidating) return;

    final validating = state as MigrationValidating;
    emit(validating.copyWith(isLoading: true));

    try {
      final result = await MigrationService.instance.migrateBackups(
        sourceLicenseId: validating.sourceLicense.id,
        destinationLicenseId: validating.destinationLicense.id,
      );

      final migratedCount = result['migrated_count'] as int? ?? 0;

      emit(
        MigrationSuccess(
          migratedCount: migratedCount,
          sourceLicenseName:
              validating.sourceLicense.customerName ??
              validating.sourceLicense.id,
          destinationLicenseName:
              validating.destinationLicense.customerName ??
              validating.destinationLicense.id,
        ),
      );
    } catch (e) {
      emit(MigrationError('فشل في تنفيذ النقل: ${backupAdminErrorMessage(e)}'));
    }
  }

  void reset() {
    loadLicenses();
  }
}
