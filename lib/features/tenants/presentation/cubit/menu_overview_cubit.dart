import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/services/admin_gateway_service.dart';
import '../../data/tenant_menu_models.dart';
import '../../data/tenant_menu_service.dart';

/// State of the «المنيو الإلكتروني» home tab.
sealed class MenuOverviewState extends Equatable {
  const MenuOverviewState();

  @override
  List<Object?> get props => [];
}

class MenuOverviewLoading extends MenuOverviewState {
  const MenuOverviewLoading();
}

class MenuOverviewFailure extends MenuOverviewState {
  const MenuOverviewFailure();
}

class MenuOverviewLoaded extends MenuOverviewState {
  const MenuOverviewLoaded(this.rows);

  final List<MenuTenantRow> rows;

  @override
  List<Object?> get props => [rows];
}

/// Loads `menu.list` once on creation and on an explicit [load] (no polling).
class MenuOverviewCubit extends Cubit<MenuOverviewState> {
  MenuOverviewCubit() : super(const MenuOverviewLoading());

  Future<void> load() async {
    emit(const MenuOverviewLoading());
    try {
      final rows = await TenantMenuService.instance.list();
      if (!isClosed) emit(MenuOverviewLoaded(rows));
    } on AdminGatewayUnauthorizedException {
      // Session already force-signed-out by AdminGatewayService.
    } catch (_) {
      if (!isClosed) emit(const MenuOverviewFailure());
    }
  }
}
