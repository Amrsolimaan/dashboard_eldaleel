import 'package:flutter/material.dart';
import 'package:flutter_hooks/flutter_hooks.dart';

import '../../../../core/models/device_model.dart';
import '../../../../core/services/admin_gateway_service.dart';
import '../../data/device_override_service.dart';

/// plan_online_migration.md P22 — Amr's emergency/support tool: force-
/// deactivate or force-replace a specific device immediately (theft,
/// hardware failure), bypassing cooldown/the monthly replacement cap.
/// **Deliberately a simple, fast workflow, not a polished device-
/// management UI** — per the task's own instruction, this is support
/// tooling: a tenant-UUID lookup (same convention `TenantEntitlementsScreen`
/// (P7) already established — no tenant browse/list screen exists yet,
/// unrelated and unchanged by this phase) + a plain list with two
/// clearly-separated action buttons per device.
class DeviceOverrideScreen extends HookWidget {
  /// Phase 33 addition — when provided (navigated here from the new
  /// tenant browse/list screen), pre-fills the UUID field and loads this
  /// tenant's devices immediately. `null` (the default) preserves this
  /// screen's own original paste-a-UUID behaviour exactly, still reachable
  /// directly as its own tab.
  final String? initialTenantId;

  const DeviceOverrideScreen({super.key, this.initialTenantId});

  @override
  Widget build(BuildContext context) {
    final idCtrl = useTextEditingController(text: initialTenantId ?? '');
    final tenantId = useState<String?>(null);
    final devices = useState<List<DeviceModel>>(const []);
    final isLoading = useState(false);
    final errorMsg = useState<String?>(null);

    Future<void> load() async {
      final id = idCtrl.text.trim();
      if (id.isEmpty) {
        errorMsg.value = 'أدخل معرّف المستأجر (UUID)';
        return;
      }
      isLoading.value = true;
      errorMsg.value = null;
      try {
        final result = await DeviceOverrideService.instance.listForTenant(id);
        tenantId.value = id;
        devices.value = result;
      } on AdminGatewayForbiddenException {
        errorMsg.value =
            'حسابك غير مُفعَّل كمسؤول منصة بعد (is_platform_admin). '
            'راجع خطوة الإعداد اليدوي المطلوبة.';
      } on AdminGatewayUnauthorizedException {
        errorMsg.value = 'انتهت الجلسة، جارٍ تسجيل الخروج...';
      } on AdminGatewayException catch (e) {
        errorMsg.value = 'تعذر التحميل: ${e.message}';
      } catch (e) {
        errorMsg.value = 'تعذر التحميل: $e';
      } finally {
        isLoading.value = false;
      }
    }

    // Phase 33 — auto-load exactly once when arriving with a pre-filled
    // tenant id from the browse screen. See TenantEntitlementsScreen's
    // identical addition for the full reasoning.
    useEffect(() {
      if (initialTenantId != null && initialTenantId!.trim().isNotEmpty) {
        load();
      }
      return null;
    }, const []);

    Future<void> reload() async {
      final id = tenantId.value;
      if (id == null) return;
      isLoading.value = true;
      try {
        devices.value = await DeviceOverrideService.instance.listForTenant(
          id,
        );
      } catch (_) {
        // Best-effort refresh — a failure here doesn't undo the action
        // that already succeeded; the next manual "تحميل" retries.
      } finally {
        isLoading.value = false;
      }
    }

    Future<void> confirmAndAct({
      required BuildContext dialogParentContext,
      required DeviceModel device,
      required bool isForceDeactivate,
    }) async {
      final reasonCtrl = TextEditingController();
      final confirmed = await showDialog<bool>(
        context: dialogParentContext,
        builder: (dialogContext) => AlertDialog(
          title: Row(
            children: [
              Icon(
                isForceDeactivate
                    ? Icons.block_rounded
                    : Icons.restart_alt_rounded,
                color: Colors.red,
              ),
              const SizedBox(width: 8),
              Text(
                isForceDeactivate
                    ? 'إلغاء فوري للجهاز؟'
                    : 'استبدال فوري (تفعيل الجهاز)؟',
              ),
            ],
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                isForceDeactivate
                    ? 'سيتم إلغاء تفعيل هذا الجهاز فوراً على السيرفر مباشرة — '
                        'لا ينتظر اتصال الجهاز نفسه. إجراء دعم فني استثنائي، '
                        'يُسجَّل باسمك ولا يمكن الخلط بينه وبين إلغاء المالك '
                        'الذاتي.'
                    : 'سيتم تفعيل هذا الجهاز فوراً متجاوزاً فترة التهدئة '
                        'وحد الاستبدال الشهري — إجراء دعم فني استثنائي، '
                        'يُسجَّل باسمك.',
                style: const TextStyle(fontSize: 13),
              ),
              const SizedBox(height: 12),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: Colors.grey.shade100,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  'الجهاز: ${device.displayIdentifier} (${device.platform})',
                  style: TextStyle(fontSize: 11, color: Colors.grey.shade700),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: reasonCtrl,
                autofocus: true,
                minLines: 2,
                maxLines: 4,
                decoration: const InputDecoration(
                  labelText: 'السبب * (إلزامي)',
                  hintText: 'مثال: سرقة الجهاز — بلاغ العميل بتاريخ ...',
                  border: OutlineInputBorder(),
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('إلغاء'),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
              onPressed: () {
                if (reasonCtrl.text.trim().isEmpty) return;
                Navigator.pop(dialogContext, true);
              },
              child: const Text('تأكيد'),
            ),
          ],
        ),
      );

      if (confirmed != true) {
        reasonCtrl.dispose();
        return;
      }
      final reason = reasonCtrl.text.trim();
      reasonCtrl.dispose();
      if (reason.isEmpty || tenantId.value == null) return;

      isLoading.value = true;
      try {
        if (isForceDeactivate) {
          await DeviceOverrideService.instance.forceDeactivate(
            tenantId: tenantId.value!,
            deviceId: device.id,
            reason: reason,
          );
        } else {
          await DeviceOverrideService.instance.forceReplace(
            tenantId: tenantId.value!,
            deviceId: device.id,
            reason: reason,
          );
        }
        if (dialogParentContext.mounted) {
          ScaffoldMessenger.of(dialogParentContext).showSnackBar(
            SnackBar(
              content: Text(
                isForceDeactivate ? 'تم إلغاء تفعيل الجهاز' : 'تم تفعيل الجهاز',
              ),
              backgroundColor: Colors.green,
            ),
          );
        }
        await reload();
      } on AdminGatewayForbiddenException {
        if (dialogParentContext.mounted) {
          ScaffoldMessenger.of(dialogParentContext).showSnackBar(
            const SnackBar(
              content: Text(
                'حسابك غير مُفعَّل كمسؤول منصة بعد (is_platform_admin).',
              ),
              backgroundColor: Colors.red,
            ),
          );
        }
      } on AdminGatewayUnauthorizedException {
        // Session already force-signed-out by AdminGatewayService.
      } on AdminGatewayException catch (e) {
        if (dialogParentContext.mounted) {
          ScaffoldMessenger.of(dialogParentContext).showSnackBar(
            SnackBar(
              content: Text('فشل الإجراء: ${e.message}'),
              backgroundColor: Colors.red,
            ),
          );
        }
      } catch (e) {
        if (dialogParentContext.mounted) {
          ScaffoldMessenger.of(dialogParentContext).showSnackBar(
            SnackBar(
              content: Text('فشل الإجراء: $e'),
              backgroundColor: Colors.red,
            ),
          );
        }
      } finally {
        isLoading.value = false;
      }
    }

    return Scaffold(
      appBar: AppBar(
        title: const Row(
          children: [
            Icon(Icons.admin_panel_settings_rounded, color: Colors.red),
            SizedBox(width: 8),
            Text('تجاوز إداري للأجهزة (طوارئ)'),
          ],
        ),
      ),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: Colors.red.shade50,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: Colors.red.shade200),
                ),
                child: Text(
                  'أداة دعم فني استثنائية — للسرقة أو أعطال الأجهزة فقط. '
                  'يتجاوز فترة التهدئة وحد الاستبدال الشهري، ويُسجَّل باسمك '
                  'دائماً. غير هذا: العميل يدير أجهزته بنفسه من التطبيق.',
                  style: TextStyle(
                    fontSize: 12,
                    color: Colors.red.shade800,
                    height: 1.4,
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: idCtrl,
                      onSubmitted: (_) => load(),
                      decoration: const InputDecoration(
                        labelText: 'معرّف المستأجر (tenant UUID)',
                        prefixIcon: Icon(Icons.tag_rounded),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  ElevatedButton(
                    onPressed: isLoading.value ? null : load,
                    child: const Text('تحميل الأجهزة'),
                  ),
                ],
              ),
              if (isLoading.value) ...[
                const SizedBox(height: 16),
                const Center(child: CircularProgressIndicator()),
              ],
              if (errorMsg.value != null) ...[
                const SizedBox(height: 12),
                Text(
                  errorMsg.value!,
                  style: const TextStyle(color: Colors.red),
                ),
              ],
              if (tenantId.value != null && !isLoading.value) ...[
                const SizedBox(height: 16),
                if (devices.value.isEmpty)
                  Text(
                    'لا توجد أجهزة مسجلة لهذا المستأجر',
                    style: TextStyle(color: Colors.grey.shade600),
                  )
                else
                  Expanded(
                    child: ListView.separated(
                      itemCount: devices.value.length,
                      separatorBuilder: (_, __) => const SizedBox(height: 8),
                      itemBuilder: (context, index) {
                        final device = devices.value[index];
                        return Card(
                          child: Padding(
                            padding: const EdgeInsets.all(12),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 8,
                                        vertical: 3,
                                      ),
                                      decoration: BoxDecoration(
                                        color: device.isActive
                                            ? Colors.green.shade50
                                            : Colors.grey.shade200,
                                        borderRadius:
                                            BorderRadius.circular(99),
                                      ),
                                      child: Text(
                                        device.isActive
                                            ? 'مفعّل'
                                            : 'غير مفعّل',
                                        style: TextStyle(
                                          fontSize: 11,
                                          fontWeight: FontWeight.w600,
                                          color: device.isActive
                                              ? Colors.green.shade800
                                              : Colors.grey.shade700,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: Text(
                                        device.displayIdentifier,
                                        style: const TextStyle(
                                          fontFamily: 'monospace',
                                          fontSize: 12,
                                        ),
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  'المنصة: ${device.platform}'
                                  '${device.label != null ? ' — ${device.label}' : ''}',
                                  style: TextStyle(
                                    fontSize: 11,
                                    color: Colors.grey.shade600,
                                  ),
                                ),
                                if (device.isInCooldown)
                                  Text(
                                    'في فترة تهدئة حتى: ${device.cooldownUntil}',
                                    style: TextStyle(
                                      fontSize: 11,
                                      color: Colors.orange.shade800,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                const SizedBox(height: 8),
                                Row(
                                  children: [
                                    if (device.isActive)
                                      Expanded(
                                        child: OutlinedButton.icon(
                                          style: OutlinedButton.styleFrom(
                                            foregroundColor: Colors.red,
                                          ),
                                          icon: const Icon(
                                            Icons.block_rounded,
                                            size: 16,
                                          ),
                                          label: const Text('إلغاء فوري'),
                                          onPressed: () => confirmAndAct(
                                            dialogParentContext: context,
                                            device: device,
                                            isForceDeactivate: true,
                                          ),
                                        ),
                                      ),
                                    if (!device.isActive) ...[
                                      const SizedBox(width: 8),
                                      Expanded(
                                        child: ElevatedButton.icon(
                                          style: ElevatedButton.styleFrom(
                                            backgroundColor: Colors.red,
                                          ),
                                          icon: const Icon(
                                            Icons.restart_alt_rounded,
                                            size: 16,
                                          ),
                                          label: const Text('استبدال فوري'),
                                          onPressed: () => confirmAndAct(
                                            dialogParentContext: context,
                                            device: device,
                                            isForceDeactivate: false,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ],
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
                  ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
