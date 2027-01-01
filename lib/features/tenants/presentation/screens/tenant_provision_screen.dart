import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:share_plus/share_plus.dart' show Share;

import '../../../../core/constants/entitlement_keys.dart';
import '../../../../core/services/admin_gateway_service.dart';
import '../../../licenses/presentation/widgets/entitlement_picker.dart';
import '../cubit/tenant_provision_cubit.dart';
import '../cubit/tenant_provision_state.dart';
import '../../data/tenant_provision_service.dart';
import '../../data/tenant_timezone_service.dart';
import '../widgets/timezone_picker_field.dart';

/// plan_online_migration.md P8 — the Dashboard's SECOND, structurally
/// separate issuance path (C-6/C-11). Its own top-level home tab (see
/// `home_screen.dart`), not a section inside `GenerateScreen` — reusing
/// the exact same "separate top-level tab" precedent P7/Phase 19 already
/// established for the tenant entitlement editor, one of the two forms
/// the plan's own P8 text explicitly sanctions ("separate screens or
/// hard-separated sections"). `generate_screen.dart` itself is not
/// imported, referenced, or modified anywhere in this file.
class TenantProvisionScreen extends HookWidget {
  const TenantProvisionScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final nameCtrl = useTextEditingController();
    final tierCtrl = useTextEditingController();
    final maxBranchesCtrl = useTextEditingController(text: '1');
    final maxDevicesCtrl = useTextEditingController(text: '1');
    final maxKdsScreensCtrl = useTextEditingController(text: '1');
    final cooldownDaysCtrl = useTextEditingController(text: '7');
    final replacementsPerMonthCtrl = useTextEditingController(text: '1');
    final selectedDays = useState<int?>(null);
    final selectedKeys = useState<Set<String>>(
      allEntitlementKeys.where((k) => k != kdsEntitlementKey).toSet(),
    );
    final kdsEnabled = selectedKeys.value.contains(kdsEntitlementKey);

    // GULF-02 Phase 1 (0241): tenant timezone picker state.
    final selectedTimezone = useState<String>(kDefaultTenantTimezone);
    final timezoneOptions = useState<List<TimezoneOption>>(const []);
    final isLoadingTimezones = useState<bool>(true);
    final timezoneLoadError = useState<String?>(null);
    final timezoneActivationEnabled = useState<bool>(false);

    Future<void> loadTimezones() async {
      isLoadingTimezones.value = true;
      timezoneLoadError.value = null;
      try {
        final catalog = await TenantTimezoneService.instance.listTimezones();
        if (!context.mounted) return;
        timezoneOptions.value = catalog.options;
        timezoneActivationEnabled.value = catalog.activationEnabled;
      } on AdminGatewayForbiddenException {
        if (!context.mounted) return;
        timezoneLoadError.value =
            'حسابك غير مُفعَّل كمسؤول منصة (is_platform_admin).';
      } on AdminGatewayUnauthorizedException {
        if (!context.mounted) return;
        timezoneLoadError.value = 'انتهت الجلسة، جارٍ تسجيل الخروج...';
      } on AdminGatewayException catch (e) {
        if (!context.mounted) return;
        timezoneLoadError.value = formatTimezoneGatewayErrorAr(
          e.message,
          e.body,
        );
      } catch (e) {
        if (!context.mounted) return;
        timezoneLoadError.value = 'تعذر تحميل قائمة المناطق الزمنية ($e)';
      } finally {
        if (context.mounted) {
          isLoadingTimezones.value = false;
        }
      }
    }

    useEffect(() {
      loadTimezones();
      return null;
    }, const []);

    final blockedNonCairo = !timezoneActivationEnabled.value &&
        selectedTimezone.value != kDefaultTenantTimezone;

    return Scaffold(
      appBar: AppBar(
        title: const Row(
          children: [
            Icon(Icons.add_business_rounded, color: Colors.indigo),
            SizedBox(width: 8),
            Text('إصدار مستأجر أونلاين جديد'),
          ],
        ),
      ),
      body: BlocProvider(
        create: (_) => TenantProvisionCubit(),
        child: BlocBuilder<TenantProvisionCubit, TenantProvisionState>(
          builder: (context, state) {
            return SingleChildScrollView(
              padding: EdgeInsets.fromLTRB(
                20,
                20,
                20,
                20 + MediaQuery.of(context).padding.bottom + 12,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: Colors.indigo.shade50,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: Colors.indigo.shade200),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          Icons.cloud_rounded,
                          size: 14,
                          color: Colors.indigo.shade700,
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            'هذا يُنشئ مستأجراً أونلاين جديداً وكود تفعيل له — '
                            'مختلف تماماً عن "توليد مفتاح" (الترخيص القديم).',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                              color: Colors.indigo.shade800,
                              height: 1.4,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 20),
                  const _SectionTitle('بيانات المستأجر'),
                  TextField(
                    controller: nameCtrl,
                    textInputAction: TextInputAction.next,
                    decoration: const InputDecoration(
                      labelText: 'اسم المستأجر *',
                      hintText: 'مثال: مطعم الأصيل',
                      prefixIcon: Icon(Icons.storefront_rounded),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: tierCtrl,
                    textInputAction: TextInputAction.next,
                    decoration: const InputDecoration(
                      labelText: 'فئة الاشتراك (اختياري)',
                      hintText: 'مثال: basic / pro',
                      prefixIcon: Icon(Icons.workspace_premium_outlined),
                    ),
                  ),
                  const SizedBox(height: 24),
                  const _SectionTitle('المنطقة الزمنية'),
                  TimezonePickerField(
                    selectedTimezone: selectedTimezone.value,
                    options: timezoneOptions.value,
                    isLoading: isLoadingTimezones.value,
                    activationEnabled: timezoneActivationEnabled.value,
                    loadError: timezoneLoadError.value,
                    onRetryLoad: loadTimezones,
                    onSelected: (tz) => selectedTimezone.value = tz,
                  ),
                  const SizedBox(height: 24),
                  const _SectionTitle('الحدود'),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: maxBranchesCtrl,
                          keyboardType: TextInputType.number,
                          inputFormatters: [
                            FilteringTextInputFormatter.digitsOnly,
                          ],
                          decoration: const InputDecoration(
                            labelText: 'الحد الأقصى للفروع',
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: TextField(
                          controller: maxDevicesCtrl,
                          keyboardType: TextInputType.number,
                          inputFormatters: [
                            FilteringTextInputFormatter.digitsOnly,
                          ],
                          decoration: const InputDecoration(
                            labelText: 'الحد الأقصى للأجهزة',
                            helperText: 'يجب ألا يقل عن 1',
                            helperStyle: TextStyle(fontSize: 10),
                          ),
                        ),
                      ),
                    ],
                  ),
                  if (kdsEnabled) ...[
                    const SizedBox(height: 12),
                    TextField(
                      controller: maxKdsScreensCtrl,
                      keyboardType: TextInputType.number,
                      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                      decoration: const InputDecoration(
                        labelText: 'عدد شاشات المطبخ',
                        helperText: 'عدد صحيح 1 على الأقل عند تفعيل KDS',
                        helperStyle: TextStyle(fontSize: 10),
                        prefixIcon: Icon(Icons.kitchen_outlined),
                      ),
                    ),
                  ],
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: cooldownDaysCtrl,
                          keyboardType: TextInputType.number,
                          inputFormatters: [
                            FilteringTextInputFormatter.digitsOnly,
                          ],
                          decoration: const InputDecoration(
                            labelText: 'أيام تهدئة استبدال الجهاز',
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: TextField(
                          controller: replacementsPerMonthCtrl,
                          keyboardType: TextInputType.number,
                          inputFormatters: [
                            FilteringTextInputFormatter.digitsOnly,
                          ],
                          decoration: const InputDecoration(
                            labelText: 'استبدالات الجهاز شهرياً',
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 24),
                  const _SectionTitle('صلاحية اشتراك المستأجر'),
                  Wrap(
                    spacing: 8,
                    children: [
                      _DayChip(
                        label: 'مدى الحياة',
                        value: null,
                        selectedDays: selectedDays,
                      ),
                      _DayChip(
                        label: 'شهر',
                        value: 30,
                        selectedDays: selectedDays,
                      ),
                      _DayChip(
                        label: '3 أشهر',
                        value: 90,
                        selectedDays: selectedDays,
                      ),
                      _DayChip(
                        label: '6 أشهر',
                        value: 180,
                        selectedDays: selectedDays,
                      ),
                      _DayChip(
                        label: 'سنة',
                        value: 365,
                        selectedDays: selectedDays,
                      ),
                    ],
                  ),
                  const SizedBox(height: 24),
                  const _SectionTitle('الصلاحيات الأولية الممنوحة'),
                  EntitlementPicker(
                    selectedKeys: selectedKeys.value,
                    onChanged: (keys) => selectedKeys.value = keys,
                  ),
                  const SizedBox(height: 32),
                  if (state is TenantProvisionLoading)
                    const Center(child: CircularProgressIndicator())
                  else
                    SizedBox(
                      width: double.infinity,
                      height: 52,
                      child: ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.indigo,
                        ),
                        icon: const Icon(Icons.cloud_upload_rounded),
                        label: const Text(
                          'إصدار مستأجر جديد',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        onPressed: blockedNonCairo
                            ? null
                            : () {
                          final name = nameCtrl.text.trim();
                          if (name.isEmpty) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text('يجب إدخال اسم المستأجر *'),
                                backgroundColor: Colors.red,
                              ),
                            );
                            return;
                          }
                          final maxBranches =
                              int.tryParse(maxBranchesCtrl.text) ?? 1;
                          final maxDevices =
                              int.tryParse(maxDevicesCtrl.text) ?? 1;
                          if (maxDevices < 1) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text(
                                  'الحد الأقصى للأجهزة يجب أن يكون 1 على الأقل',
                                ),
                                backgroundColor: Colors.red,
                              ),
                            );
                            return;
                          }
                          final int maxKdsScreens;
                          if (!kdsEnabled) {
                            maxKdsScreens = 0;
                          } else {
                            final parsed = int.tryParse(
                              maxKdsScreensCtrl.text.trim(),
                            );
                            if (parsed == null || parsed < 1) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                  content: Text(
                                    'عدد شاشات المطبخ يجب أن يكون عدداً صحيحاً '
                                    '1 على الأقل عند تفعيل KDS',
                                  ),
                                  backgroundColor: Colors.red,
                                ),
                              );
                              return;
                            }
                            maxKdsScreens = parsed;
                          }
                          final cooldownDays =
                              int.tryParse(cooldownDaysCtrl.text) ?? 7;
                          final replacementsPerMonth =
                              int.tryParse(replacementsPerMonthCtrl.text) ?? 1;
                          final tier = tierCtrl.text.trim();

                          DateTime? expiresAt;
                          if (selectedDays.value != null) {
                            expiresAt = DateTime.now()
                                .toUtc()
                                .add(Duration(days: selectedDays.value!));
                          }

                          // Confirmation step naming which kind of code is
                          // being issued (P8's own explicit requirement,
                          // C-11) — distinct from the legacy path, which
                          // has no such confirmation step at all.
                          showDialog(
                            context: context,
                            builder: (dialogContext) => AlertDialog(
                              title: const Row(
                                children: [
                                  Icon(Icons.cloud_rounded, color: Colors.indigo),
                                  SizedBox(width: 8),
                                  Text('تأكيد إصدار مستأجر أونلاين'),
                                ],
                              ),
                              content: Text(
                                'سيتم إنشاء مستأجر أونلاين جديد باسم "$name" '
                                'وكود تفعيل له — هذا ليس مفتاح ترخيص قديم. متابعة؟',
                              ),
                              actions: [
                                TextButton(
                                  onPressed: () =>
                                      Navigator.pop(dialogContext),
                                  child: const Text('إلغاء'),
                                ),
                                ElevatedButton(
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: Colors.indigo,
                                  ),
                                  onPressed: () {
                                    Navigator.pop(dialogContext);
                                    context
                                        .read<TenantProvisionCubit>()
                                        .provision(
                                          name: name,
                                          subscriptionTier:
                                              tier.isEmpty ? null : tier,
                                          maxBranches: maxBranches,
                                          maxDevices: maxDevices,
                                          maxKdsScreens: maxKdsScreens,
                                          deviceCooldownDays: cooldownDays,
                                          deviceReplacementsPerMonth:
                                              replacementsPerMonth,
                                          expiresAt: expiresAt,
                                          grantedKeys:
                                              selectedKeys.value.toList(),
                                          timezone: selectedTimezone.value,
                                        );
                                  },
                                  child: const Text('تأكيد الإصدار'),
                                ),
                              ],
                            ),
                          );
                        },
                      ),
                    ),
                  const SizedBox(height: 24),
                  if (state is TenantProvisionSuccess)
                    _TenantResultCard(result: state.result),
                  if (state is TenantProvisionError)
                    _ErrorCard(
                      message: state.message,
                      onRetry: () =>
                          context.read<TenantProvisionCubit>().reset(),
                    ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  final String title;

  const _SectionTitle(this.title);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Text(
        title,
        style: TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w600,
          color: Colors.grey.shade600,
        ),
      ),
    );
  }
}

class _DayChip extends HookWidget {
  final String label;
  final int? value;
  final ValueNotifier<int?> selectedDays;

  const _DayChip({
    required this.label,
    required this.value,
    required this.selectedDays,
  });

  @override
  Widget build(BuildContext context) {
    final isSelected = value == selectedDays.value;

    return FilterChip(
      label: Text(label),
      selected: isSelected,
      onSelected: (_) => selectedDays.value = value,
      selectedColor: Colors.indigo.withValues(alpha: 0.2),
      checkmarkColor: Colors.indigo,
    );
  }
}

/// Mirrors `generate_screen.dart`'s own `_KeyResultCard` presentation
/// convention (big monospace `SelectableText`, copy + share buttons) for
/// consistency — this is the code Amr hands to the actual customer,
/// exactly like the legacy key. Themed indigo, not the legacy card's
/// green-check/primary-color styling, so the two results are never
/// visually interchangeable either (C-11).
class _TenantResultCard extends StatelessWidget {
  final TenantProvisionResult result;

  const _TenantResultCard({required this.result});

  @override
  Widget build(BuildContext context) {
    return Card(
      elevation: 4,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.check_circle, color: Colors.indigo.shade700, size: 20),
                const SizedBox(width: 8),
                Text(
                  'تم إصدار المستأجر بنجاح — كود التفعيل:',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: Colors.indigo.shade700,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.indigo.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: Colors.indigo.withValues(alpha: 0.3)),
              ),
              child: SelectableText(
                result.activationCode,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 4,
                  fontFamily: 'monospace',
                ),
              ),
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    icon: const Icon(Icons.content_copy),
                    label: const Text('نسخ'),
                    onPressed: () {
                      Clipboard.setData(
                        ClipboardData(text: result.activationCode),
                      );
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('تم نسخ كود التفعيل ✅')),
                      );
                    },
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.indigo,
                    ),
                    icon: const Icon(Icons.share),
                    label: const Text('مشاركة'),
                    onPressed: () => Share.share(
                      'كود تفعيل مستأجر أونلاين — El-Daleel:\n'
                      '${result.activationCode}\nالاسم: ${result.name}',
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Text(
              'معرّف المستأجر: ${result.tenantId}',
              style: TextStyle(
                fontSize: 11,
                color: Colors.grey.shade600,
                fontFamily: 'monospace',
              ),
            ),
            Text(
              'الحدود: ${result.maxBranches} فرع، ${result.maxDevices} جهاز، '
              '${result.maxKdsScreens != null ? '${result.maxKdsScreens} شاشة مطبخ، ' : ''}'
              'تهدئة ${result.deviceCooldownDays} يوم، '
              '${result.deviceReplacementsPerMonth} استبدال/شهر',
              style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
            ),
            Text(
              'المنطقة الزمنية: ${formatTimezoneFriendlyLabel(result.timezone)} (${result.timezone})',
              style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
            ),
            if (result.expiresAt != null)
              Text(
                'ينتهي الاشتراك: ${_formatDate(result.expiresAt!)}',
                style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
              )
            else
              Text(
                'الاشتراك: مدى الحياة ♾️',
                style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
              ),
          ],
        ),
      ),
    );
  }
}

class _ErrorCard extends StatelessWidget {
  final String message;
  final VoidCallback onRetry;

  const _ErrorCard({required this.message, required this.onRetry});

  @override
  Widget build(BuildContext context) {
    return Card(
      color: Colors.red.withValues(alpha: 0.05),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.error_outline, color: Colors.red),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    message,
                    style: const TextStyle(color: Colors.red),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            TextButton(
              onPressed: onRetry,
              child: const Text('حاول مرة أخرى'),
            ),
          ],
        ),
      ),
    );
  }
}

String _formatDate(DateTime dt) {
  return '${dt.day}/${dt.month}/${dt.year}';
}
