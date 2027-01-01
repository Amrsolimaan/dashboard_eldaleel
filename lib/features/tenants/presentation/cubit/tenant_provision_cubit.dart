import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/constants/entitlement_keys.dart';
import '../../../../core/services/admin_gateway_service.dart';
import '../../data/tenant_provision_service.dart';
import '../../data/tenant_timezone_service.dart';
import 'tenant_provision_state.dart';

class TenantProvisionCubit extends Cubit<TenantProvisionState> {
  TenantProvisionCubit() : super(const TenantProvisionInitial());

  Future<void> provision({
    required String name,
    String? subscriptionTier,
    required int maxBranches,
    required int maxDevices,
    required int maxKdsScreens,
    required int deviceCooldownDays,
    required int deviceReplacementsPerMonth,
    DateTime? expiresAt,
    required List<String> grantedKeys,
    String timezone = kDefaultTenantTimezone,
  }) async {
    emit(const TenantProvisionLoading());
    try {
      final result = await TenantProvisionService.instance.provision(
        name: name,
        subscriptionTier: subscriptionTier,
        maxBranches: maxBranches,
        maxDevices: maxDevices,
        maxKdsScreens: maxKdsScreens,
        deviceCooldownDays: deviceCooldownDays,
        deviceReplacementsPerMonth: deviceReplacementsPerMonth,
        expiresAt: expiresAt,
        grantedKeys: grantedKeys,
        timezone: timezone,
      );
      emit(TenantProvisionSuccess(result));
    } on AdminGatewayForbiddenException {
      emit(
        const TenantProvisionError(
          'حسابك غير مُفعَّل كمسؤول منصة بعد (is_platform_admin). '
          'راجع خطوة الإعداد اليدوي المطلوبة.',
        ),
      );
    } on AdminGatewayUnauthorizedException {
      emit(const TenantProvisionError('انتهت الجلسة، جارٍ تسجيل الخروج...'));
    } on AdminGatewayException catch (e) {
      emit(TenantProvisionError(_errorMessage(e.message, e.body)));
    } catch (e) {
      emit(TenantProvisionError('حدث خطأ — حاول مرة أخرى ($e)'));
    }
  }

  void reset() {
    emit(const TenantProvisionInitial());
  }

  String _errorMessage(String error, [Map<String, dynamic>? body]) {
    final formatted = formatEntitlementGatewayErrorAr(error, body);
    if (formatted != null) return formatted;
    switch (error) {
      case 'MISSING_NAME':
        return 'يجب إدخال اسم المستأجر';
      case 'MAX_DEVICES_MUST_BE_AT_LEAST_1':
        return 'الحد الأقصى للأجهزة يجب أن يكون 1 على الأقل';
      case 'INVALID_MAX_KDS_SCREENS':
        return 'عدد شاشات المطبخ يجب أن يكون عدداً صحيحاً صفراً أو أكثر';
      case 'INVALID_SCHEMA_VERSION':
      case 'INVALID_GRANTED_KEYS':
      case 'INVALID_PERMISSIONS':
        return 'صيغة الصلاحيات المرسلة غير صالحة — لم يُنشأ المستأجر';
      case 'INVALID_TIMEZONE':
      case 'TIMEZONE_ACTIVATION_DISABLED':
        return formatTimezoneGatewayErrorAr(error, body);
      case 'CONNECTION_ERROR':
        return 'تعذر الاتصال — تحقق من الإنترنت';
      default:
        return 'حدث خطأ — حاول مرة أخرى';
    }
  }
}
