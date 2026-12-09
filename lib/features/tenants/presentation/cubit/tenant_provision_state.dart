import 'package:equatable/equatable.dart';

import '../../data/tenant_provision_service.dart';

sealed class TenantProvisionState extends Equatable {
  const TenantProvisionState();

  @override
  List<Object?> get props => [];
}

class TenantProvisionInitial extends TenantProvisionState {
  const TenantProvisionInitial();
}

class TenantProvisionLoading extends TenantProvisionState {
  const TenantProvisionLoading();
}

class TenantProvisionSuccess extends TenantProvisionState {
  final TenantProvisionResult result;

  const TenantProvisionSuccess(this.result);

  @override
  List<Object?> get props => [result];
}

class TenantProvisionError extends TenantProvisionState {
  final String message;

  const TenantProvisionError(this.message);

  @override
  List<Object?> get props => [message];
}
