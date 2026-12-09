import 'package:equatable/equatable.dart';

import '../../data/tenant_menu_models.dart';

/// State of the tenant screen's «المنيو الإلكتروني» section.
sealed class TenantMenuState extends Equatable {
  const TenantMenuState();

  @override
  List<Object?> get props => [];
}

class TenantMenuLoading extends TenantMenuState {
  const TenantMenuLoading();
}

class TenantMenuFailure extends TenantMenuState {
  const TenantMenuFailure();
}

class TenantMenuLoaded extends TenantMenuState {
  const TenantMenuLoaded(this.detail, {this.busy = false});

  final MenuDetail detail;

  /// An action is in flight: every button is disabled.
  final bool busy;

  @override
  List<Object?> get props => [detail, busy];
}
