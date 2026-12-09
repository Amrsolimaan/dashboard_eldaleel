import 'package:equatable/equatable.dart';

import '../../../../core/models/license_model.dart';

sealed class MigrationState extends Equatable {
  const MigrationState();

  @override
  List<Object?> get props => [];
}

class MigrationInitial extends MigrationState {
  final List<LicenseModel> licenses;

  const MigrationInitial({required this.licenses});

  @override
  List<Object?> get props => [licenses];
}

class MigrationLoading extends MigrationState {
  const MigrationLoading();
}

class MigrationValidating extends MigrationState {
  final LicenseModel sourceLicense;
  final LicenseModel destinationLicense;
  final int backupCount;
  final bool isLoading;

  const MigrationValidating({
    required this.sourceLicense,
    required this.destinationLicense,
    required this.backupCount,
    this.isLoading = false,
  });

  MigrationValidating copyWith({
    LicenseModel? sourceLicense,
    LicenseModel? destinationLicense,
    int? backupCount,
    bool? isLoading,
  }) {
    return MigrationValidating(
      sourceLicense: sourceLicense ?? this.sourceLicense,
      destinationLicense: destinationLicense ?? this.destinationLicense,
      backupCount: backupCount ?? this.backupCount,
      isLoading: isLoading ?? this.isLoading,
    );
  }

  @override
  List<Object?> get props => [
    sourceLicense,
    destinationLicense,
    backupCount,
    isLoading,
  ];
}

class MigrationSuccess extends MigrationState {
  final int migratedCount;
  final String sourceLicenseName;
  final String destinationLicenseName;

  const MigrationSuccess({
    required this.migratedCount,
    required this.sourceLicenseName,
    required this.destinationLicenseName,
  });

  @override
  List<Object?> get props => [
    migratedCount,
    sourceLicenseName,
    destinationLicenseName,
  ];
}

class MigrationError extends MigrationState {
  final String message;

  const MigrationError(this.message);

  @override
  List<Object?> get props => [message];
}
