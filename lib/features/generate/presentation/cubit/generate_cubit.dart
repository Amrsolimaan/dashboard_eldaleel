import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/constants/entitlement_keys.dart';
import '../../../../core/services/admin_gateway_service.dart';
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
    int? maxKdsScreens,
    String? replacesLicenseId,
  }) async {
    emit(const GenerateLoading());

    final expectedKeys = grantedKeys != null
        ? dedupeAndSortEntitlementKeys(grantedKeys)
        : null;

    final result = await GenerateService.instance.generateKey(
      customerName: customerName,
      customerEmail: customerEmail,
      customerPhone: customerPhone,
      expiresDays: expiresDays,
      grantedKeys: expectedKeys,
      maxKdsScreens: maxKdsScreens,
      replacesLicenseId: replacesLicenseId,
    );

    if (result.success) {
      final rawLicenseId = result.licenseId?.trim();
      final licenseId =
          (rawLicenseId != null && rawLicenseId.isNotEmpty) ? rawLicenseId : null;

      if (expectedKeys != null) {
        // 1) Atomic direct confirmation: generate_key returned a non-empty
        //    license_id plus a permissions block & version >= 1 matching the
        //    exact requested selection at schema 4.
        final atomicallyConfirmed = licenseId != null &&
            matchesExpectedPermissionsBlock(
              rawPermissions: result.rawPermissions,
              permissionsVersion: result.permissionsVersion,
              expectedKeys: expectedKeys,
            );

        if (!atomicallyConfirmed) {
          // 2) Compatibility fallback — FAIL-CLOSED if license_id is absent,
          //    ensurePermissionsStored fails, or the final persisted block does
          //    not strictly match what the admin selected. Never emits
          //    GenerateSuccess, never exposes the key, and never auto-retries
          //    key issuance.
          if (licenseId == null) {
            emit(
              const GenerateError(
                'تم رفض عرض المفتاح: تعذر تأكيد حفظ الصلاحيات لأن السيرفر لم '
                'يُرجع معرّف الترخيص. لم يُعد إصدار مفتاح جديد — راجع السيرفر '
                'وتبويب العملاء قبل المحاولة مجدداً.',
              ),
            );
            return;
          }

          try {
            final verified =
                await GenerateService.instance.ensureAndVerifyPermissionsStored(
              licenseId: licenseId,
              expectedKeys: expectedKeys,
            );
            if (!verified) {
              emit(
                GenerateError(
                  'تم رفض عرض المفتاح: الصلاحيات المحفوظة للترخيص ($licenseId) '
                  'لا تطابق الصلاحيات المطلوبة. لم يُعد إصدار مفتاح جديد — راجع '
                  'الترخيص في تبويب العملاء.',
                ),
              );
              return;
            }
          } on SchemaDowngradeRejectedException catch (e) {
            emit(
              GenerateError(
                '${e.messageAr} (معرّف الترخيص للمراجعة: $licenseId — '
                'لم يُعرض المفتاح).',
              ),
            );
            return;
          } on AdminGatewayException catch (e) {
            final formatted =
                formatEntitlementGatewayErrorAr(e.message, e.body);
            emit(
              GenerateError(
                formatted != null
                    ? '$formatted (معرّف الترخيص للمراجعة: $licenseId — '
                        'لم يُعرض المفتاح).'
                    : 'تم رفض عرض المفتاح: تعذر تأكيد حفظ الصلاحيات للترخيص '
                        '($licenseId). لم يُعد إصدار مفتاح جديد — راجع الترخيص '
                        'في تبويب العملاء.',
              ),
            );
            return;
          } catch (_) {
            emit(
              GenerateError(
                'تم رفض عرض المفتاح: تعذر تأكيد حفظ الصلاحيات للترخيص '
                '($licenseId). لم يُعد إصدار مفتاح جديد — راجع الترخيص في '
                'تبويب العملاء.',
              ),
            );
            return;
          }
        }
      }

      emit(
        GenerateSuccess(
          key: result.key!,
          expiresAt: result.expiresAt,
          customerName: customerName,
          customerPhone: customerPhone,
          licenseId: licenseId ?? result.licenseId,
          replacementWarning: result.warnings.isEmpty
              ? null
              : replacementWarningMessage(result.warnings),
        ),
      );
    } else {
      final entitlementError = formatEntitlementGatewayErrorAr(
        result.error,
        result.errorBody,
      );
      emit(
        GenerateError(
          entitlementError ??
              ((replacesLicenseId != null &&
                      result.error != 'SESSION_EXPIRED' &&
                      result.error != 'FORBIDDEN')
                  ? replacementErrorMessage(result.error)
                  : _errorMessage(result.error, result.errorBody)),
        ),
      );
    }
  }

  void reset() {
    emit(const GenerateInitial());
  }

  String _errorMessage(String? error, [Map<String, dynamic>? body]) {
    final formatted = formatEntitlementGatewayErrorAr(error, body);
    if (formatted != null) return formatted;
    switch (error) {
      case 'CONNECTION_ERROR':
        return 'تعذر الاتصال — تحقق من الإنترنت';
      case 'Unauthorized':
        return 'كلمة المرور غير صحيحة';
      case 'SESSION_EXPIRED':
        return 'انتهت الجلسة — سجّل الدخول مجدداً';
      case 'FORBIDDEN':
        return 'حسابك غير مُفعَّل كمسؤول منصة';
      case 'INVALID_SCHEMA_VERSION':
      case 'INVALID_GRANTED_KEYS':
      case 'INVALID_PERMISSIONS':
        return 'صيغة الصلاحيات المرسلة غير صالحة — لم يُنشأ المفتاح';
      case 'INVALID_MAX_KDS_SCREENS':
        return 'عدد شاشات المطبخ غير صالح (يجب أن يكون 1 على الأقل عند تفعيل KDS)';
      default:
        return 'حدث خطأ — حاول مرة أخرى';
    }
  }
}
