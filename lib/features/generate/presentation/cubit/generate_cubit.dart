import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../licenses/data/licenses_service.dart';
import '../../data/generate_service.dart';
import 'generate_state.dart';

class GenerateCubit extends Cubit<GenerateState> {
  GenerateCubit() : super(const GenerateInitial());

  Future<void> generate({
    String? customerName,
    String? customerEmail,
    String? customerPhone,
    int? expiresDays,
    List<String>? grantedKeys,
    String? replacesLicenseId,
  }) async {
    emit(const GenerateLoading());

    final result = await GenerateService.instance.generateKey(
      customerName: customerName,
      customerEmail: customerEmail,
      customerPhone: customerPhone,
      expiresDays: expiresDays,
      grantedKeys: grantedKeys,
      replacesLicenseId: replacesLicenseId,
    );

    if (result.success) {
      String? permissionsWarning;
      if (grantedKeys != null) {
        final licenseId = result.licenseId;
        if (licenseId == null) {
          permissionsWarning =
              'تم توليد المفتاح، لكن السيرفر لم يُرجع معرف الترخيص ولم تُحفظ '
              'الصلاحيات. قد يعمل الترخيص كترخيص قديم بصلاحيات كاملة حتى يتم '
              'تحديث السيرفر لدعم الصلاحيات.';
        } else {
          try {
            await LicensesService.instance.ensurePermissionsStored(
              licenseId: licenseId,
              grantedKeys: grantedKeys,
            );
          } catch (_) {
            permissionsWarning =
                'تم توليد المفتاح، لكن تعذر حفظ الصلاحيات الآن. قد يعمل '
                'الترخيص بصلاحيات كاملة حتى تُحفظ. يمكنك تعديلها من تبويب '
                'العملاء.';
          }
        }
      }
      emit(
        GenerateSuccess(
          key: result.key!,
          expiresAt: result.expiresAt,
          customerName: customerName,
          customerPhone: customerPhone,
          licenseId: result.licenseId,
          permissionsWarning: permissionsWarning,
          replacementWarning: result.warnings.isEmpty
              ? null
              : replacementWarningMessage(result.warnings),
        ),
      );
    } else {
      emit(
        GenerateError(
          (replacesLicenseId != null &&
                  result.error != 'SESSION_EXPIRED' &&
                  result.error != 'FORBIDDEN')
              ? replacementErrorMessage(result.error)
              : _errorMessage(result.error),
        ),
      );
    }
  }

  void reset() {
    emit(const GenerateInitial());
  }

  String _errorMessage(String? error) {
    switch (error) {
      case 'CONNECTION_ERROR':
        return 'تعذر الاتصال — تحقق من الإنترنت';
      case 'Unauthorized':
        return 'كلمة المرور غير صحيحة';
      case 'SESSION_EXPIRED':
        return 'انتهت الجلسة — سجّل الدخول مجدداً';
      case 'FORBIDDEN':
        return 'حسابك غير مُفعَّل كمسؤول منصة';
      default:
        return 'حدث خطأ — حاول مرة أخرى';
    }
  }
}
