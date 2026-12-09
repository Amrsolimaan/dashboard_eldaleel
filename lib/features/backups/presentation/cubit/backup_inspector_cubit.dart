import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/services/admin_gateway_service.dart';
import '../../data/backup_service.dart';
import 'backup_inspector_state.dart';

class BackupInspectorCubit extends Cubit<BackupInspectorState> {
  final String licenseId;

  BackupInspectorCubit(this.licenseId) : super(const BackupInspectorInitial());

  Future<void> load() async {
    print('BackupInspectorCubit: Loading backups for license: $licenseId');
    emit(const BackupInspectorLoading());
    try {
      final backups = await BackupService.instance.getBackupsByLicenseId(
        licenseId,
      );
      print('BackupInspectorCubit: Loaded ${backups.length} backups');
      emit(BackupInspectorLoaded(backups: backups, licenseId: licenseId));
    } catch (e, stackTrace) {
      print('BackupInspectorCubit: Error loading backups: $e');
      print('Stack trace: $stackTrace');
      final detail =
          (e is AdminGatewayException ||
              e is AdminGatewayForbiddenException ||
              e is AdminGatewayUnauthorizedException)
          ? backupAdminErrorMessage(e)
          : e.toString();
      emit(BackupInspectorError('فشل في تحميل النسخ الاحتياطية: $detail'));
    }
  }
}
