import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/services/admin_gateway_service.dart';
import '../../data/tenant_suspension_service.dart';
import '../tenant_suspension_texts.dart';
import 'tenant_suspension_state.dart';

/// How a suspend / restore call ended.
enum SuspensionOutcomeKind { done, alreadyChanged, failed, signedOut }

/// Result of [TenantSuspensionCubit.perform]. [message] is a ready Arabic
/// text for `failed` (never a raw exception or server detail).
class SuspensionOutcome {
  const SuspensionOutcome(this.kind, [this.message = '']);

  final SuspensionOutcomeKind kind;
  final String message;
}

/// Loads the suspension list of one tenant and runs suspend / restore.
/// Success (or `changed:false`, or an object that is gone) reloads the list.
class TenantSuspensionCubit extends Cubit<TenantSuspensionState> {
  TenantSuspensionCubit(this.tenantId) : super(const TenantSuspensionLoading());

  final String tenantId;

  /// (Re)loads the list, showing the loading state.
  Future<void> load() async {
    emit(const TenantSuspensionLoading());
    await _fetch();
  }

  Future<void> _fetch() async {
    try {
      final items = await TenantSuspensionService.instance.fetchItems(tenantId);
      if (!isClosed) emit(TenantSuspensionLoaded(items));
    } on AdminGatewayUnauthorizedException {
      // Session already force-signed-out by AdminGatewayService.
    } catch (_) {
      if (!isClosed) emit(const TenantSuspensionFailure());
    }
  }

  void _setBusy(bool busy) {
    final current = state;
    if (isClosed || current is! TenantSuspensionLoaded) return;
    emit(TenantSuspensionLoaded(current.items, busy: busy));
  }

  /// Suspends ([suspend] true) or restores one object with the admin's
  /// [reason], then reloads the list.
  Future<SuspensionOutcome> perform({
    required bool suspend,
    required String objectType,
    required String objectId,
    required String reason,
  }) async {
    _setBusy(true);
    try {
      final service = TenantSuspensionService.instance;
      final result = suspend
          ? await service.suspend(
              tenantId: tenantId,
              objectType: objectType,
              objectId: objectId,
              reason: reason,
            )
          : await service.restore(
              tenantId: tenantId,
              objectType: objectType,
              objectId: objectId,
              reason: reason,
            );
      await _fetch();
      return SuspensionOutcome(
        result.changed
            ? SuspensionOutcomeKind.done
            : SuspensionOutcomeKind.alreadyChanged,
      );
    } on AdminGatewayUnauthorizedException {
      return const SuspensionOutcome(SuspensionOutcomeKind.signedOut);
    } on AdminGatewayException catch (e) {
      return _failed(tenantSuspensionErrorMessage(e.message), e.message);
    } catch (_) {
      return _failed(tenantSuspensionErrorMessage(''), '');
    }
  }

  /// A failed call: the list is reloaded when the object is gone (stale
  /// list), else only the busy flag is cleared.
  Future<SuspensionOutcome> _failed(String message, String code) async {
    if (code == 'SUSPEND_OBJECT_NOT_FOUND') {
      await _fetch();
    } else {
      _setBusy(false);
    }
    return SuspensionOutcome(SuspensionOutcomeKind.failed, message);
  }
}
