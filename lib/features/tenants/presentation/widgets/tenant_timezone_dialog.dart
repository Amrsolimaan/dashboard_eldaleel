import 'package:flutter/material.dart';
import 'package:flutter_hooks/flutter_hooks.dart';

import '../../../../core/services/admin_gateway_service.dart';
import '../../data/tenant_timezone_service.dart';
import 'timezone_picker_field.dart';

/// Opens the tenant timezone settings dialog. Returns `true` only when the
/// server actually confirmed a timezone mutation; returns `null` when dismissed.
Future<bool?> showTenantTimezoneDialog(
  BuildContext context, {
  required String tenantId,
  required String currentTimezone,
  required int currentVersion,
  required bool activationEnabled,
}) {
  return showDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (_) => TenantTimezoneDialog(
      tenantId: tenantId,
      currentTimezone: currentTimezone,
      currentVersion: currentVersion,
      initialActivationEnabled: activationEnabled,
    ),
  );
}

/// Dialog for viewing and (when Phase 4 activation is enabled) updating a
/// tenant's authoritative IANA timezone via `admin-gateway`'s
/// `tenants.setTimezone` action.
class TenantTimezoneDialog extends HookWidget {
  const TenantTimezoneDialog({
    super.key,
    required this.tenantId,
    required this.currentTimezone,
    required this.currentVersion,
    required this.initialActivationEnabled,
  });

  final String tenantId;
  final String currentTimezone;
  final int currentVersion;
  final bool initialActivationEnabled;

  @override
  Widget build(BuildContext context) {
    final selectedTz = useState(currentTimezone);
    final reasonCtrl = useTextEditingController();
    useListenable(reasonCtrl);

    final options = useState<List<TimezoneOption>>(const []);
    final isLoadingCatalog = useState(true);
    final catalogError = useState<String?>(null);
    final activationEnabled = useState(initialActivationEnabled);

    final isSaving = useState(false);
    final saveError = useState<String?>(null);

    Future<void> loadCatalog() async {
      isLoadingCatalog.value = true;
      catalogError.value = null;
      try {
        final result = await TenantTimezoneService.instance.listTimezones();
        if (!context.mounted) return;
        options.value = result.options;
        activationEnabled.value = result.activationEnabled;
      } on AdminGatewayForbiddenException {
        if (!context.mounted) return;
        catalogError.value =
            'حسابك غير مُفعَّل كمسؤول منصة (is_platform_admin).';
      } on AdminGatewayUnauthorizedException {
        if (!context.mounted) return;
        catalogError.value = 'انتهت الجلسة، جارٍ تسجيل الخروج...';
      } on AdminGatewayException catch (e) {
        if (!context.mounted) return;
        catalogError.value = formatTimezoneGatewayErrorAr(e.message, e.body);
      } catch (e) {
        if (!context.mounted) return;
        catalogError.value = 'تعذر تحميل قائمة المناطق الزمنية ($e)';
      } finally {
        if (context.mounted) {
          isLoadingCatalog.value = false;
        }
      }
    }

    useEffect(() {
      loadCatalog();
      return null;
    }, const []);

    final isChanged = selectedTz.value != currentTimezone;
    final blockedByActivation = !activationEnabled.value &&
        selectedTz.value != kDefaultTenantTimezone;
    final canSubmit = !isSaving.value &&
        !isLoadingCatalog.value &&
        isChanged &&
        !blockedByActivation;

    Future<void> save() async {
      if (!canSubmit) return;
      final reason = reasonCtrl.text.trim();
      if (reason.isEmpty) {
        saveError.value =
            'يرجى إدخال سبب تغيير المنطقة الزمنية لتوثيقه في سجل المراجعة.';
        return;
      }

      isSaving.value = true;
      saveError.value = null;
      try {
        final result = await TenantTimezoneService.instance.setTimezone(
          tenantId: tenantId,
          timezone: selectedTz.value,
          expectedVersion: currentVersion,
          reason: reason,
        );
        if (!context.mounted) return;
        Navigator.pop(context, result.changed);
      } on AdminGatewayForbiddenException {
        if (!context.mounted) return;
        saveError.value =
            'حسابك غير مُفعَّل كمسؤول منصة (is_platform_admin) — لم يُحفظ التغيير.';
      } on AdminGatewayUnauthorizedException {
        if (!context.mounted) return;
        saveError.value = 'انتهت الجلسة، جارٍ تسجيل الخروج...';
      } on AdminGatewayException catch (e) {
        if (!context.mounted) return;
        saveError.value = formatTimezoneGatewayErrorAr(e.message, e.body);
      } catch (e) {
        if (!context.mounted) return;
        saveError.value = 'تعذر حفظ المنطقة الزمنية ($e)';
      } finally {
        if (context.mounted) {
          isSaving.value = false;
        }
      }
    }

    return AlertDialog(
      title: const Row(
        children: [
          Icon(Icons.public_rounded, color: Colors.indigo),
          SizedBox(width: 8),
          Expanded(child: Text('إعداد المنطقة الزمنية للمستأجر')),
        ],
      ),
      content: SizedBox(
        width: 460,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: Colors.grey.shade100,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'المنطقة الزمنية الحالية: ${formatTimezoneFriendlyLabel(currentTimezone)}',
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'المعرّف: $currentTimezone  •  الإصدار: $currentVersion',
                      style: TextStyle(
                        fontSize: 12,
                        color: Colors.grey.shade700,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              TimezonePickerField(
                selectedTimezone: selectedTz.value,
                options: options.value,
                isLoading: isLoadingCatalog.value,
                activationEnabled: activationEnabled.value,
                loadError: catalogError.value,
                onRetryLoad: loadCatalog,
                onSelected: (tz) {
                  selectedTz.value = tz;
                  saveError.value = null;
                },
              ),
              const SizedBox(height: 12),
              TextField(
                key: const Key('timezone_reason_input'),
                controller: reasonCtrl,
                enabled: !isSaving.value && activationEnabled.value,
                maxLines: 2,
                maxLength: 500,
                decoration: const InputDecoration(
                  labelText: 'سبب التغيير (مطلوب لسجل التدقيق)',
                  hintText: 'مثال: تفعيل توقيت الرياض بعد اعتماد الجاهزية',
                ),
              ),
              if (saveError.value != null) ...[
                const SizedBox(height: 8),
                Container(
                  key: const Key('timezone_save_error'),
                  width: double.infinity,
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: Colors.red.shade50,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: Colors.red.shade200),
                  ),
                  child: Text(
                    saveError.value!,
                    style: TextStyle(
                      fontSize: 12,
                      color: Colors.red.shade900,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: isSaving.value ? null : () => Navigator.pop(context),
          child: const Text('إغلاق'),
        ),
        ElevatedButton.icon(
          key: const Key('timezone_save_button'),
          style: ElevatedButton.styleFrom(backgroundColor: Colors.indigo),
          onPressed: canSubmit ? save : null,
          icon: isSaving.value
              ? const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: Colors.white,
                  ),
                )
              : const Icon(Icons.save_rounded),
          label: const Text('حفظ المنطقة الزمنية'),
        ),
      ],
    );
  }
}
