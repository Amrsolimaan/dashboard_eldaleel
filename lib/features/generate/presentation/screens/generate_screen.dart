import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:share_plus/share_plus.dart' show Share;

import '../../../../core/constants/entitlement_keys.dart';
import '../../../../core/models/license_model.dart';
import '../../../../core/utils/phone_validator.dart';
import '../../../auth/admin_auth_cubit.dart';
import '../../../licenses/data/licenses_service.dart';
import '../../../licenses/presentation/widgets/entitlement_picker.dart';
import '../cubit/generate_cubit.dart';
import '../cubit/generate_state.dart';

class GenerateScreen extends HookWidget {
  const GenerateScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final nameCtrl = useTextEditingController();
    final emailCtrl = useTextEditingController();
    final phoneCtrl = useTextEditingController();
    final selectedDays = useState<int?>(null);
    final selectedKeys = useState<Set<String>>(
      allEntitlementKeys.where((k) => k != kdsEntitlementKey).toSet(),
    );
    final maxKdsScreensCtrl = useTextEditingController(text: '1');
    final replacesLicenseId = useState<String?>(null);
    final replacesReloadTick = useState<int>(0);
    final kdsEnabled = selectedKeys.value.contains(kdsEntitlementKey);

    return Scaffold(
      appBar: AppBar(
        title: const Text('توليد مفتاح جديد'),
        actions: [
          IconButton(
            icon: const Icon(Icons.logout_rounded),
            tooltip: 'تسجيل الخروج',
            onPressed: () => showDialog(
              context: context,
              builder: (dialogContext) => AlertDialog(
                title: const Text('تسجيل الخروج؟'),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.pop(dialogContext),
                    child: const Text('إلغاء'),
                  ),
                  ElevatedButton(
                    onPressed: () {
                      Navigator.pop(dialogContext);
                      context.read<AdminAuthCubit>().logout();
                    },
                    child: const Text('خروج'),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
      body: BlocProvider(
        create: (_) => GenerateCubit(),
        child: BlocConsumer<GenerateCubit, GenerateState>(
          listener: (context, state) {
            if (state is GenerateSuccess && replacesLicenseId.value != null) {
              // The replaced license now has a successor: clear the pick and
              // reload the candidate list.
              replacesLicenseId.value = null;
              replacesReloadTick.value++;
            }
          },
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
                  const _SectionTitle('بيانات العميل (الاسم والهاتف مطلوبان *)'),
                  TextField(
                    controller: nameCtrl,
                    textInputAction: TextInputAction.next,
                    decoration: const InputDecoration(
                      labelText: 'اسم العميل *',
                      hintText: 'مطلوب',
                      prefixIcon: Icon(Icons.person_outline_rounded),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: emailCtrl,
                    keyboardType: TextInputType.emailAddress,
                    textInputAction: TextInputAction.next,
                    decoration: const InputDecoration(
                      labelText: 'البريد الإلكتروني (اختياري)',
                      prefixIcon: Icon(Icons.email_outlined),
                      hintText: 'اختياري',
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: phoneCtrl,
                    keyboardType: TextInputType.phone,
                    textInputAction: TextInputAction.done,
                    decoration: const InputDecoration(
                      labelText: 'رقم الهاتف *',
                      hintText: '01xxxxxxxxx أو +9665xxxxxxxx أو +9715xxxxxxxx',
                      helperText: 'مصر/السعودية/الإمارات/الكويت/قطر/عمان/العراق/البحرين/اليمن',
                      helperStyle: TextStyle(fontSize: 10),
                      prefixIcon: Icon(Icons.phone_rounded),
                    ),
                    inputFormatters: [
                      FilteringTextInputFormatter.allow(RegExp(r'[0-9+\s\-]')),
                      LengthLimitingTextInputFormatter(16),
                    ],
                  ),
                  const SizedBox(height: 12),
                  _ReplacesLicenseField(
                    selectedId: replacesLicenseId,
                    reloadTick: replacesReloadTick,
                    onLicenseSelected: (picked) {
                      if (picked == null) {
                        selectedKeys.value = allEntitlementKeys
                            .where((k) => k != kdsEntitlementKey)
                            .toSet();
                        maxKdsScreensCtrl.text = '1';
                        return;
                      }
                      if (picked.hasKdsEntitlement) {
                        selectedKeys.value = {
                          ...selectedKeys.value,
                          kdsEntitlementKey,
                        };
                        final inherited = (picked.maxKdsScreens != null &&
                                picked.maxKdsScreens! >= 1)
                            ? picked.maxKdsScreens!
                            : 1;
                        maxKdsScreensCtrl.text = '$inherited';
                      } else {
                        selectedKeys.value = selectedKeys.value
                            .where((k) => k != kdsEntitlementKey)
                            .toSet();
                        maxKdsScreensCtrl.text = '1';
                      }
                    },
                  ),
                  const SizedBox(height: 24),
                  const _SectionTitle('مدة الصلاحية'),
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
                  const _SectionTitle('الصلاحيات الممنوحة'),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: Colors.blue.shade50,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: Colors.blue.shade200),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          Icons.info_outline,
                          size: 14,
                          color: Colors.blue.shade700,
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            'الهالك مرتبط بالمخزون — تفعيل/إلغاء المخزون يفعّل/يقفل الهالك تلقائياً',
                            style: TextStyle(
                              fontSize: 11,
                              color: Colors.blue.shade800,
                              height: 1.4,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 8),
                  EntitlementPicker(
                    selectedKeys: selectedKeys.value,
                    onChanged: (keys) => selectedKeys.value = keys,
                  ),
                  if (kdsEnabled) ...[
                    const SizedBox(height: 16),
                    TextField(
                      controller: maxKdsScreensCtrl,
                      keyboardType: TextInputType.number,
                      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                      decoration: const InputDecoration(
                        labelText: 'الحد الأقصى لشاشات المطبخ',
                        helperText: 'عدد صحيح 1 على الأقل عند تفعيل KDS',
                        helperStyle: TextStyle(fontSize: 10),
                        prefixIcon: Icon(Icons.kitchen_outlined),
                      ),
                    ),
                  ],
                  const SizedBox(height: 32),
                  if (state is GenerateLoading)
                    const Center(child: CircularProgressIndicator())
                  else
                    SizedBox(
                      width: double.infinity,
                      height: 52,
                      child: ElevatedButton.icon(
                        icon: const Icon(Icons.vpn_key_rounded),
                        label: const Text(
                          'توليد مفتاح جديد',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        onPressed: () {
                          final name = nameCtrl.text.trim();
                          final phone = phoneCtrl.text.trim();
                          final email = emailCtrl.text.trim();

                          // طبقة حماية: الاسم والهاتف إلزاميان + تحقق دولي
                          if (name.isEmpty) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text('يجب إدخال اسم العميل *'),
                                backgroundColor: Colors.red,
                              ),
                            );
                            return;
                          }
                          final phoneError = validatePhone(phone, required: true);
                          if (phoneError != null) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text(phoneError),
                                backgroundColor: Colors.red,
                              ),
                            );
                            return;
                          }
                          if (email.isNotEmpty && !email.contains('@')) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text('البريد الإلكتروني غير صحيح'),
                                backgroundColor: Colors.red,
                              ),
                            );
                            return;
                          }

                          final int resolvedMaxKds;
                          if (!kdsEnabled) {
                            resolvedMaxKds = 0;
                          } else {
                            final parsed =
                                int.tryParse(maxKdsScreensCtrl.text.trim());
                            if (parsed == null || parsed < 1) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                  content: Text(
                                    'الحد الأقصى لشاشات المطبخ يجب أن يكون '
                                    'عدداً صحيحاً 1 على الأقل عند تفعيل KDS',
                                  ),
                                  backgroundColor: Colors.red,
                                ),
                              );
                              return;
                            }
                            resolvedMaxKds = parsed;
                          }

                          context.read<GenerateCubit>().generate(
                                customerName: name,
                                customerEmail:
                                    email.isEmpty ? null : email,
                                customerPhone: normalizePhone(phone),
                                expiresDays: selectedDays.value,
                                grantedKeys: selectedKeys.value.toList(),
                                maxKdsScreens: resolvedMaxKds,
                                replacesLicenseId: replacesLicenseId.value,
                              );
                        },
                      ),
                    ),
                  const SizedBox(height: 24),
                  if (state is GenerateSuccess) _KeyResultCard(state: state),
                  if (state is GenerateError)
                    _ErrorCard(
                      message: state.message,
                      onRetry: () => context.read<GenerateCubit>().reset(),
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

/// Optional "replaces license" picker: REVOKED licenses that have no
/// successor yet. Left empty, the generate request is unchanged.
class _ReplacesLicenseField extends HookWidget {
  final ValueNotifier<String?> selectedId;
  final ValueNotifier<int> reloadTick;
  final ValueChanged<LicenseModel?>? onLicenseSelected;

  const _ReplacesLicenseField({
    required this.selectedId,
    required this.reloadTick,
    this.onLicenseSelected,
  });

  @override
  Widget build(BuildContext context) {
    final future = useMemoized(
      () => LicensesService.instance.getLicenses(),
      [reloadTick.value],
    );
    final snapshot = useFuture(future);

    final Widget field;
    if (snapshot.connectionState != ConnectionState.done) {
      field = const InputDecorator(
        decoration: InputDecoration(
          labelText: 'استبدال ترخيص ملغي (اختياري)',
          prefixIcon: Icon(Icons.link_rounded),
        ),
        child: Text(
          'جارٍ تحميل التراخيص الملغاة...',
          style: TextStyle(fontSize: 12),
        ),
      );
    } else if (snapshot.hasError || snapshot.data == null) {
      field = const InputDecorator(
        decoration: InputDecoration(
          labelText: 'استبدال ترخيص ملغي (اختياري)',
          prefixIcon: Icon(Icons.link_rounded),
        ),
        child: Text(
          'تعذر تحميل التراخيص — يمكنك المتابعة بدون ربط',
          style: TextStyle(fontSize: 12, color: Colors.red),
        ),
      );
    } else {
      final candidates = replaceableLicenses(snapshot.data!);
      final current = candidates.any((l) => l.id == selectedId.value)
          ? selectedId.value
          : null;
      field = DropdownButtonFormField<String?>(
        isExpanded: true,
        value: current,
        decoration: InputDecoration(
          labelText: 'استبدال ترخيص ملغي (اختياري)',
          helperText:
              'اختره ليرى الترخيص الجديد النسخ الاحتياطية السابقة للعميل',
          helperMaxLines: 2,
          helperStyle: const TextStyle(fontSize: 10),
          prefixIcon: const Icon(Icons.link_rounded),
          suffixIcon: IconButton(
            tooltip: 'تحديث القائمة',
            icon: const Icon(Icons.refresh_rounded, size: 18),
            onPressed: () => reloadTick.value++,
          ),
        ),
        items: [
          const DropdownMenuItem<String?>(
            value: null,
            child: Text('بدون (ترخيص جديد مستقل)'),
          ),
          for (final l in candidates)
            DropdownMenuItem<String?>(
              value: l.id,
              child: Text(
                licenseShortLabel(l),
                overflow: TextOverflow.ellipsis,
              ),
            ),
        ],
        onChanged: (value) {
          selectedId.value = value;
          final picked = value == null
              ? null
              : candidates.where((l) => l.id == value).firstOrNull;
          onLicenseSelected?.call(picked);
        },
      );
    }
    return field;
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
    final primary = Theme.of(context).colorScheme.primary;

    return FilterChip(
      label: Text(label),
      selected: isSelected,
      onSelected: (_) => selectedDays.value = value,
      selectedColor: primary.withValues(alpha: 0.2),
      checkmarkColor: primary,
    );
  }
}

class _KeyResultCard extends StatelessWidget {
  final GenerateSuccess state;

  const _KeyResultCard({required this.state});

  @override
  Widget build(BuildContext context) {
    final primary = Theme.of(context).colorScheme.primary;

    return Card(
      elevation: 4,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
      ),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Row(
              children: [
                Icon(Icons.check_circle, color: Colors.green, size: 20),
                SizedBox(width: 8),
                Text(
                  'تم توليد المفتاح بنجاح',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: Colors.green,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: primary.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: primary.withValues(alpha: 0.3)),
              ),
              child: SelectableText(
                state.key,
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
                      Clipboard.setData(ClipboardData(text: state.key));
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('تم نسخ المفتاح ✅')),
                      );
                    },
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: ElevatedButton.icon(
                    icon: const Icon(Icons.share),
                    label: const Text('مشاركة'),
                    onPressed: () => Share.share(
                      'كود تفعيل تطبيق El-Daleel:\n${state.key}'
                      '${state.customerName != null ? '\nالعميل: ${state.customerName}' : ''}',
                    ),
                  ),
                ),
              ],
            ),
            if (state.customerName != null) ...[
              const SizedBox(height: 12),
              Text(
                'العميل: ${state.customerName}',
                style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
              ),
            ],
            if (state.customerPhone != null) ...[
              const SizedBox(height: 4),
              Row(
                children: [
                  Icon(
                    Icons.phone_rounded,
                    size: 12,
                    color: Colors.grey.shade600,
                  ),
                  const SizedBox(width: 4),
                  Text(
                    state.customerPhone!,
                    style: TextStyle(
                      fontSize: 12,
                      color: Colors.grey.shade600,
                    ),
                  ),
                ],
              ),
            ],
            if (state.expiresAt != null)
              Text(
                'تنتهي في: ${_formatDate(state.expiresAt!)}',
                style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
              )
            else
              Text(
                'الصلاحية: مدى الحياة ♾️',
                style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
              ),
            if (state.replacementWarning != null) ...[
              const SizedBox(height: 12),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: Colors.amber.shade50,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: Colors.amber.shade300),
                ),
                child: Text(
                  state.replacementWarning!,
                  style: TextStyle(
                    fontSize: 11,
                    color: Colors.amber.shade800,
                    height: 1.4,
                  ),
                ),
              ),
            ],
            if (state.permissionsWarning != null) ...[
              const SizedBox(height: 12),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: Colors.amber.shade50,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: Colors.amber.shade300),
                ),
                child: Text(
                  state.permissionsWarning!,
                  style: TextStyle(
                    fontSize: 11,
                    color: Colors.amber.shade800,
                    height: 1.4,
                  ),
                ),
              ),
            ],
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
