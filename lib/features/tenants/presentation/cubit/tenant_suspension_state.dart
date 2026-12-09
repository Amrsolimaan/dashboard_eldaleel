import 'package:equatable/equatable.dart';

import '../../data/tenant_suspension_models.dart';

/// State of the tenant screen's «الإيقاف المؤقت» section.
sealed class TenantSuspensionState extends Equatable {
  const TenantSuspensionState();

  @override
  List<Object?> get props => [];
}

class TenantSuspensionLoading extends TenantSuspensionState {
  const TenantSuspensionLoading();
}

class TenantSuspensionFailure extends TenantSuspensionState {
  const TenantSuspensionFailure();
}

class TenantSuspensionLoaded extends TenantSuspensionState {
  const TenantSuspensionLoaded(this.items, {this.busy = false});

  final TenantSuspensionItems items;

  /// A suspend / restore call is in flight: the buttons are disabled.
  final bool busy;

  @override
  List<Object?> get props => [items, busy];
}
