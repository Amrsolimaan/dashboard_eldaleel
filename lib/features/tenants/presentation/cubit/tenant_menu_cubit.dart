import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/services/admin_gateway_service.dart';
import '../../data/tenant_menu_service.dart';
import '../tenant_menu_texts.dart';
import 'tenant_menu_state.dart';

/// How a menu action ended.
enum MenuOutcomeKind { done, unchanged, failed, signedOut }

/// Result of [TenantMenuCubit.perform]. [message] is a ready Arabic text for
/// `failed` (never a raw exception or server detail).
class MenuOutcome {
  const MenuOutcome(this.kind, [this.message = '']);

  final MenuOutcomeKind kind;
  final String message;
}

/// Loads one tenant's electronic-menu data and runs its actions. Data is
/// loaded on creation and on an explicit [load]; a finished action reloads.
class TenantMenuCubit extends Cubit<TenantMenuState> {
  TenantMenuCubit(this.tenantId) : super(const TenantMenuLoading());

  final String tenantId;

  Future<void> load() async {
    emit(const TenantMenuLoading());
    await _fetch();
  }

  Future<void> _fetch() async {
    try {
      final detail = await TenantMenuService.instance.get(tenantId);
      if (!isClosed) emit(TenantMenuLoaded(detail));
    } on AdminGatewayUnauthorizedException {
      // Session already force-signed-out by AdminGatewayService.
    } catch (_) {
      if (!isClosed) emit(const TenantMenuFailure());
    }
  }

  void _setBusy(bool busy) {
    final current = state;
    if (isClosed || current is! TenantMenuLoaded) return;
    emit(TenantMenuLoaded(current.detail, busy: busy));
  }

  /// Runs one gateway action and reloads the data. `changed:false` in the
  /// answer gives [MenuOutcomeKind.unchanged].
  Future<MenuOutcome> perform(
    Future<Map<String, dynamic>> Function(TenantMenuService service) run,
  ) async {
    _setBusy(true);
    try {
      final response = await run(TenantMenuService.instance);
      await _fetch();
      return MenuOutcome(
        response['changed'] == false
            ? MenuOutcomeKind.unchanged
            : MenuOutcomeKind.done,
      );
    } on AdminGatewayUnauthorizedException {
      return const MenuOutcome(MenuOutcomeKind.signedOut);
    } on AdminGatewayException catch (e) {
      // A domain step may have moved the status before failing: reload.
      await _fetch();
      return MenuOutcome(MenuOutcomeKind.failed, menuErrorMessage(e.message));
    } catch (_) {
      _setBusy(false);
      return MenuOutcome(MenuOutcomeKind.failed, menuErrorMessage(''));
    }
  }
}
