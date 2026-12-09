import 'package:equatable/equatable.dart';

import '../../../../core/models/backup_record_model.dart';

sealed class BackupInspectorState extends Equatable {
  const BackupInspectorState();

  @override
  List<Object?> get props => [];
}

class BackupInspectorInitial extends BackupInspectorState {
  const BackupInspectorInitial();
}

class BackupInspectorLoading extends BackupInspectorState {
  const BackupInspectorLoading();
}

class BackupInspectorLoaded extends BackupInspectorState {
  final List<BackupRecordModel> backups;
  final String licenseId;

  const BackupInspectorLoaded({required this.backups, required this.licenseId});

  @override
  List<Object?> get props => [backups, licenseId];
}

class BackupInspectorError extends BackupInspectorState {
  final String message;

  const BackupInspectorError(this.message);

  @override
  List<Object?> get props => [message];
}
