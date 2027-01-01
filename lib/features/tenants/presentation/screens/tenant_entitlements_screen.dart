import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_hooks/flutter_hooks.dart';

import '../../../../core/constants/entitlement_keys.dart';
import '../../../../core/models/tenant_model.dart';
import '../../../../core/services/admin_gateway_service.dart';
import '../../../../core/widgets/revocation_settings_dialog.dart';
import '../../../licenses/presentation/widgets/entitlement_editor_dialog.dart';
import '../../data/tenant_entitlements_service.dart';
import '../../data/tenant_revocation_service.dart';
import '../../data/tenant_timezone_service.dart';
import '../widgets/tenant_limits_dialog.dart';
import '../widgets/tenant_limits_summary.dart';
import '../widgets/tenant_menu_section.dart';
import '../widgets/tenant_suspension_section.dart';
import '../widgets/tenant_timezone_dialog.dart';

/// plan_online_migration.md P7 — the minimum viable UI to actually USE and
/// manually verify `admin-gateway`'s new `tenants.get`/`entitlements.update`
/// actions. **Deliberately not a tenant list/browse/search screen** — zero
/// tenant-related UI existed anywhere in this repo before this phase
/// (confirmed by grep), and a real browse screen is a bigger, unclaimed
/// piece of future work (see `finished_online_migration.md`'s entry for
/// this phase). Amr pastes a tenant's UUID (from Studio, the same
/// convention P3's own manual-insert testing already established) to load
/// it, then edits its entitlements through the SAME `EntitlementEditorDialog`
/// the legacy `licenses` editor uses, in [EntitlementEditorKind.tenant]
/// mode — visually distinct per C-11 (see that widget's own doc comment).
class TenantEntitlementsScreen extends HookWidget {
  /// Phase 33 addition — when provided (navigated here from the new
  /// tenant browse/list screen), pre-fills the UUID field and loads
  /// immediately, so the browse screen is a genuine entry point into this
  /// SAME screen rather than a rebuild of it. `null` (the default)
  /// preserves this screen's own original paste-a-UUID behaviour exactly,
  /// still reachable directly as its own tab — see this feature's own
  /// `TenantBrowseScreen` doc comment for the placement decision.
  final String? initialTenantId;

  const TenantEntitlementsScreen({super.key, this.initialTenantId});

  @override
  Widget build(BuildContext context) {
    final idCtrl = useTextEditingController(text: initialTenantId ?? '');
    final tenant = useState<TenantModel?>(null);
    final isLoading = useState(false);
    final errorMsg = useState<String?>(null);
    // Phase 35 — the shadow-row identification follow-up's reverse
    // direction (tenant → its source legacy license, if any). `null`
    // covers both "not loaded yet" and "genuinely never upgraded" —
    // distinguished in the UI below only by whether a tenant is loaded at
    // all, since showing nothing in either case is the correct display.
    final sourceLicense = useState<SourceLicenseResult?>(null);
    // Bumped to make the «الإيقاف المؤقت» section reload its list.
    final suspensionRefresh = useState(0);

    Future<void> load() async {
      final id = idCtrl.text.trim();
      if (id.isEmpty) {
        errorMsg.value = 'أدخل معرّف المستأجر (UUID)';
        return;
      }
      isLoading.value = true;
      errorMsg.value = null;
      sourceLicense.value = null;
      try {
        final result = await TenantEntitlementsService.instance.fetchTenant(id);
        tenant.value = result;
        // Best-effort, deliberately not folded into the try/catch above —
        // a failure here (e.g. a transient gateway error) should never
        // block or error out the tenant load itself, which is the load's
        // own primary purpose. Silently leaves sourceLicense at null on
        // failure, same as the genuinely-never-upgraded case; Amr loses
        // nothing but this one informational banner, never the screen.
        unawaited(() async {
          try {
            sourceLicense.value = await TenantEntitlementsService.instance
                .findSourceLicense(id);
          } catch (_) {
            // Swallowed deliberately — see this call site's own comment.
          }
        }());
      } on AdminGatewayForbiddenException {
        errorMsg.value =
            'حسابك غير مُفعَّل كمسؤول منصة بعد (is_platform_admin). '
            'راجع خطوة الإعداد اليدوي المطلوبة.';
      } on AdminGatewayUnauthorizedException {
        errorMsg.value = 'انتهت الجلسة، جارٍ تسجيل الخروج...';
      } on AdminGatewayException catch (e) {
        errorMsg.value = e.message == 'TENANT_NOT_FOUND'
            ? 'لا يوجد مستأجر بهذا المعرّف'
            : 'تعذر التحميل: ${e.message}';
      } catch (e) {
        errorMsg.value = 'تعذر التحميل: $e';
      } finally {
        isLoading.value = false;
      }
    }

    // Phase 33 — auto-load exactly once when arriving with a pre-filled
    // tenant id from the browse screen. Runs post-frame (useEffect, not
    // inline in build), matching this codebase's existing convention for
    // a one-shot side effect on mount (mirrors how every other screen in
    // this feature triggers its own load only from an explicit user
    // action — this is the one exception, and only when navigated with an
    // id already known).
    useEffect(() {
      if (initialTenantId != null && initialTenantId!.trim().isNotEmpty) {
        load();
      }
      return null;
      // ignore: exhaustive_keys — intentionally once-only (mount), per
      // the doc comment above.
    }, const []);

    Future<void> editEntitlements() async {
      final current = tenant.value;
      if (current == null) return;

      final selected = await showDialog<Set<String>>(
        context: context,
        builder: (_) => EntitlementEditorDialog(
          kind: EntitlementEditorKind.tenant,
          currentVersion: current.entitlementsVersion,
          currentGrantedKeys: current.grantedKeys,
          classification: current.entitlementsClassification,
        ),
      );
      if (selected == null || !context.mounted) return;

      isLoading.value = true;
      errorMsg.value = null;
      try {
        await TenantEntitlementsService.instance.updateEntitlements(
          tenantId: current.id,
          grantedKeys: selected.toList(),
          startingVersion: current.entitlementsVersion,
        );
        // Re-fetch rather than locally guessing the new state, so the
        // displayed version/keys are always exactly what the server has,
        // even if a retry inside updateEntitlements() silently resolved a
        // conflict against a version newer than what this screen last saw.
        final refreshed = await TenantEntitlementsService.instance.fetchTenant(
          current.id,
        );
        tenant.value = refreshed;
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('تم حفظ صلاحيات المستأجر بنجاح'),
              backgroundColor: Colors.green,
            ),
          );
        }
      } on SchemaDowngradeRejectedException catch (e) {
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(e.messageAr),
              backgroundColor: Colors.deepOrange,
              duration: const Duration(seconds: 8),
              action: SnackBarAction(
                label: 'تحديث الصف',
                textColor: Colors.white,
                onPressed: () {
                  load();
                },
              ),
            ),
          );
        }
      } on PermissionsConcurrencyException {
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text(
                'تعذر الحفظ: تغيّرت الصلاحيات من مكان آخر في نفس اللحظة، '
                'حتى بعد إعادة المحاولة. أعد المحاولة لتطبيق تعديلك.',
              ),
              backgroundColor: Colors.orange,
            ),
          );
        }
      } on AdminGatewayForbiddenException {
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text(
                'حسابك غير مُفعَّل كمسؤول منصة بعد (is_platform_admin).',
              ),
              backgroundColor: Colors.red,
            ),
          );
        }
      } on AdminGatewayUnauthorizedException {
        // Session already force-signed-out by AdminGatewayService — the
        // app root will swap to AdminAuthScreen; nothing else to do here.
      } on AdminGatewayException catch (e) {
        if (context.mounted) {
          final formatted = formatEntitlementGatewayErrorAr(e.message, e.body);
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(formatted ?? 'تعذر الحفظ: ${e.message}'),
              backgroundColor: Colors.red,
              duration: const Duration(seconds: 8),
            ),
          );
        }
      } catch (e) {
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('تعذر الحفظ: $e'),
              backgroundColor: Colors.red,
            ),
          );
        }
      } finally {
        isLoading.value = false;
      }
    }

    Future<void> editLimits() async {
      final current = tenant.value;
      if (current == null) return;

      // plan_kds_license_limit.md Phase 5: the dialog saves the limits itself
      // (so a stale list or a server refusal never closes it) and returns
      // true once they were saved.
      final saved = await showTenantLimitsDialog(
        context,
        tenantId: current.id,
        currentMaxDevices: current.maxDevices,
        currentMaxBranches: current.maxBranches,
        // plan_kds_license_limit.md (0168): an older gateway sends none;
        // the dialog then starts from the column default 1.
        currentMaxKdsScreens: current.maxKdsScreens ?? 1,
      );
      if (saved != true || !context.mounted) return;
      // The limits dialog may have closed items (even suspended ones).
      suspensionRefresh.value++;

      isLoading.value = true;
      errorMsg.value = null;
      try {
        final refreshed = await TenantEntitlementsService.instance.fetchTenant(
          current.id,
        );
        tenant.value = refreshed;
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('تم تحديث حدود المستأجر بنجاح'),
              backgroundColor: Colors.green,
            ),
          );
        }
      } on AdminGatewayUnauthorizedException {
        // Session already force-signed-out by AdminGatewayService.
      } catch (_) {
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text(
                'تم حفظ الحدود، لكن تعذر تحديث الشاشة. أعد فتح المستأجر.',
              ),
              backgroundColor: Colors.orange,
            ),
          );
        }
      } finally {
        isLoading.value = false;
      }
    }

    Future<void> editRevocation() async {
      final current = tenant.value;
      if (current == null) return;

      final result = await showRevocationSettingsDialog(
        context,
        title: 'إعدادات إلغاء المستأجر (P23)',
        currentMode: current.revocationMode,
        currentMessage: current.revocationMessage,
        currentSupportContact: current.supportContact,
      );
      if (result == null || !context.mounted) return;

      isLoading.value = true;
      errorMsg.value = null;
      try {
        await TenantRevocationService.instance.setRevocation(
          tenantId: current.id,
          mode: result.mode,
          message: result.message,
          supportContact: result.supportContact,
        );
        final refreshed = await TenantEntitlementsService.instance.fetchTenant(
          current.id,
        );
        tenant.value = refreshed;
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('تم حفظ إعدادات الإلغاء'),
              backgroundColor: Colors.green,
            ),
          );
        }
      } on AdminGatewayForbiddenException {
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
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
      } catch (e) {
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('تعذر الحفظ: $e'),
              backgroundColor: Colors.red,
            ),
          );
        }
      } finally {
        isLoading.value = false;
      }
    }

    Future<void> editTimezone() async {
      final current = tenant.value;
      if (current == null) return;

      final saved = await showTenantTimezoneDialog(
        context,
        tenantId: current.id,
        currentTimezone: current.timezone,
        currentVersion: current.timezoneVersion,
        activationEnabled: current.timezoneActivationEnabled,
      );
      if (saved != true || !context.mounted) return;

      isLoading.value = true;
      errorMsg.value = null;
      try {
        final refreshed = await TenantEntitlementsService.instance.fetchTenant(
          current.id,
        );
        tenant.value = refreshed;
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('تم تحديث المنطقة الزمنية للمستأجر بنجاح'),
              backgroundColor: Colors.green,
            ),
          );
        }
      } on AdminGatewayUnauthorizedException {
        // Session already force-signed-out by AdminGatewayService.
      } catch (_) {
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text(
                'تم حفظ المنطقة الزمنية، لكن تعذر تحديث الشاشة. أعد فتح المستأجر.',
              ),
              backgroundColor: Colors.orange,
            ),
          );
        }
      } finally {
        isLoading.value = false;
      }
    }

    final t = tenant.value;

    return Scaffold(
      appBar: AppBar(
        title: const Row(
          children: [
            Icon(Icons.cloud_rounded, color: Colors.indigo),
            SizedBox(width: 8),
            Text('صلاحيات المستأجرين (أونلاين)'),
          ],
        ),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          child: Padding(
            padding: const EdgeInsets.all(16),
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
                  child: Text(
                    'هذه الشاشة لتعديل صلاحيات مستأجر أونلاين موجود فقط — '
                    'لا توجد هنا قائمة بكل المستأجرين بعد؛ الصق معرّف '
                    '(UUID) المستأجر من Supabase Studio.',
                    style: TextStyle(
                      fontSize: 12,
                      color: Colors.indigo.shade800,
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
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.indigo,
                      ),
                      child: const Text('تحميل'),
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
                if (t != null) ...[
                  const SizedBox(height: 20),
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  t.name.isEmpty ? '(بدون اسم)' : t.name,
                                  style: const TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 4,
                                ),
                                decoration: BoxDecoration(
                                  color: Colors.indigo.shade50,
                                  borderRadius: BorderRadius.circular(99),
                                ),
                                child: Text(
                                  t.status,
                                  style: TextStyle(
                                    fontSize: 11,
                                    color: Colors.indigo.shade700,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          Text(
                            'نسخة الصلاحيات: ${t.entitlementsVersion}',
                            style: TextStyle(
                              fontSize: 12,
                              color: Colors.grey.shade700,
                            ),
                          ),
                          Text(
                            t.isMalformedEntitlements
                                ? 'الحالة: بيانات صلاحيات غير صالحة (${t.entitlementsClassification.reason ?? 'UNKNOWN'})'
                                : t.isOpenByDefault
                                    ? 'الحالة: مفتوح بالكامل (لا صلاحيات صريحة بعد)'
                                    : '${t.grantedKeys.length}/${allEntitlementKeys.length} صلاحية ممنوحة (schema ${t.storedSchemaVersion})',
                            style: TextStyle(
                              fontSize: 12,
                              color: t.isMalformedEntitlements
                                  ? Colors.red.shade700
                                  : Colors.grey.shade700,
                              fontWeight: t.isMalformedEntitlements
                                  ? FontWeight.w600
                                  : FontWeight.normal,
                            ),
                          ),
                          const SizedBox(height: 10),
                          TenantLimitsSummary(
                            maxDevices: t.maxDevices,
                            maxBranches: t.maxBranches,
                            maxKdsScreens: t.maxKdsScreens,
                            kdsScreensUsed: t.kdsScreensUsed,
                          ),
                          const SizedBox(height: 8),
                          Container(
                            key: const Key('tenant_timezone_summary_chip'),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 8,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.teal.shade50,
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(color: Colors.teal.shade200),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.public_rounded,
                                  size: 16,
                                  color: Colors.teal.shade800,
                                ),
                                const SizedBox(width: 6),
                                Flexible(
                                  child: Text(
                                    'المنطقة الزمنية: ${formatTimezoneFriendlyLabel(t.timezone)} (${t.timezone}) • إصدار ${t.timezoneVersion}',
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: Colors.teal.shade900,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          if (t.revocationMode != null &&
                              t.revocationMode != 'SHOW_ACTIVATION')
                            Padding(
                              padding: const EdgeInsets.only(top: 4),
                              child: Text(
                                'وضع الإلغاء الحالي: ${revocationModeLabel(t.revocationMode!)}',
                                style: TextStyle(
                                  fontSize: 12,
                                  color: Colors.red.shade700,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          // Phase 35 — the shadow-row identification
                          // follow-up: this tenant was created by upgrading
                          // a legacy license (P25). Shown only when the
                          // join actually finds one — the common case is no
                          // banner at all. No deep-link into a SPECIFIC
                          // license row exists anywhere in this codebase
                          // (`licenses_screen.dart` has no "open by id" entry
                          // point — its own list is local-filter-only, per
                          // Phase 18's own finding), so this offers a
                          // copyable license id instead of a misleading
                          // button that would land on the licenses tab
                          // without actually locating this specific row.
                          if (sourceLicense.value?.ambiguous == true)
                            Padding(
                              padding: const EdgeInsets.only(top: 8),
                              child: Container(
                                width: double.infinity,
                                padding: const EdgeInsets.all(10),
                                decoration: BoxDecoration(
                                  color: Colors.orange.shade50,
                                  borderRadius: BorderRadius.circular(8),
                                  border: Border.all(
                                    color: Colors.orange.shade300,
                                  ),
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        Icon(
                                          Icons.warning_amber_rounded,
                                          size: 16,
                                          color: Colors.orange.shade900,
                                        ),
                                        const SizedBox(width: 6),
                                        Expanded(
                                          child: Text(
                                            'نتيجة البحث غامضة — أكثر من ترخيص '
                                            'قديم يطابق أجهزة هذا المستأجر',
                                            style: TextStyle(
                                              fontSize: 11,
                                              color: Colors.orange.shade900,
                                              fontWeight: FontWeight.w700,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      'لم يُعتبر أي ترخيص مصدراً مؤكداً. '
                                      'راجع المرشحين:',
                                      style: TextStyle(
                                        fontSize: 11,
                                        color: Colors.orange.shade900,
                                      ),
                                    ),
                                    ...sourceLicense.value!.candidates.map(
                                      (candidate) => Padding(
                                        padding: const EdgeInsets.only(top: 4),
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              candidate.customerName != null &&
                                                      candidate.customerName!
                                                          .trim()
                                                          .isNotEmpty
                                                  ? candidate.customerName!
                                                  : '(بدون اسم)',
                                              style: TextStyle(
                                                fontSize: 11,
                                                color: Colors.orange.shade900,
                                                fontWeight: FontWeight.w600,
                                              ),
                                            ),
                                            SelectableText(
                                              candidate.licenseId,
                                              style: TextStyle(
                                                fontSize: 11,
                                                color: Colors.orange.shade800,
                                                fontFamily: 'monospace',
                                              ),
                                            ),
                                            SelectableText(
                                              'بصمة الجهاز: ${candidate.hwFingerprint == null || candidate.hwFingerprint!.isEmpty ? '(غير متاحة)' : candidate.hwFingerprint!}',
                                              style: TextStyle(
                                                fontSize: 11,
                                                color: Colors.orange.shade800,
                                                fontFamily: 'monospace',
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            )
                          else if (sourceLicense.value?.wasUpgraded == true)
                            Padding(
                              padding: const EdgeInsets.only(top: 8),
                              child: Container(
                                width: double.infinity,
                                padding: const EdgeInsets.all(10),
                                decoration: BoxDecoration(
                                  color: Colors.purple.shade50,
                                  borderRadius: BorderRadius.circular(8),
                                  border: Border.all(
                                    color: Colors.purple.shade200,
                                  ),
                                ),
                                child: Row(
                                  children: [
                                    Icon(
                                      Icons.cloud_upload_rounded,
                                      size: 16,
                                      color: Colors.purple.shade700,
                                    ),
                                    const SizedBox(width: 6),
                                    Expanded(
                                      child: Text(
                                        'هذا المستأجر تمت ترقيته من ترخيص '
                                        'قديم'
                                        '${sourceLicense.value?.customerName != null ? ' — ${sourceLicense.value!.customerName}' : ''}',
                                        style: TextStyle(
                                          fontSize: 11,
                                          color: Colors.purple.shade900,
                                        ),
                                      ),
                                    ),
                                    GestureDetector(
                                      onTap: () {
                                        final id =
                                            sourceLicense.value!.licenseId!;
                                        Clipboard.setData(
                                          ClipboardData(text: id),
                                        );
                                        ScaffoldMessenger.of(
                                          context,
                                        ).showSnackBar(
                                          const SnackBar(
                                            content: Text(
                                              'تم نسخ معرّف الترخيص — البحث في تبويب '
                                              '«العملاء» يعمل بالاسم/الهاتف/الإيميل فقط، '
                                              'وليس بالمعرّف',
                                            ),
                                          ),
                                        );
                                      },
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Text(
                                            'نسخ معرّف الترخيص',
                                            style: TextStyle(
                                              fontSize: 11,
                                              color: Colors.purple.shade700,
                                              fontWeight: FontWeight.w600,
                                            ),
                                          ),
                                          const SizedBox(width: 3),
                                          Icon(
                                            Icons.copy,
                                            size: 12,
                                            color: Colors.purple.shade700,
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          const SizedBox(height: 12),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              ElevatedButton.icon(
                                onPressed: isLoading.value
                                    ? null
                                    : editEntitlements,
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: Colors.indigo,
                                ),
                                icon: const Icon(Icons.shield_outlined),
                                label: const Text('تعديل الصلاحيات'),
                              ),
                              OutlinedButton.icon(
                                onPressed: isLoading.value ? null : editLimits,
                                style: OutlinedButton.styleFrom(
                                  foregroundColor: Colors.indigo,
                                ),
                                icon: const Icon(Icons.tune_rounded),
                                label: const Text('تعديل الحدود'),
                              ),
                              OutlinedButton.icon(
                                key: const Key('edit_timezone_button'),
                                onPressed:
                                    isLoading.value ? null : editTimezone,
                                style: OutlinedButton.styleFrom(
                                  foregroundColor: Colors.teal.shade800,
                                ),
                                icon: const Icon(Icons.public_rounded),
                                label: const Text('المنطقة الزمنية'),
                              ),
                              OutlinedButton.icon(
                                onPressed: isLoading.value
                                    ? null
                                    : editRevocation,
                                style: OutlinedButton.styleFrom(
                                  foregroundColor: Colors.red,
                                ),
                                icon: const Icon(Icons.block_rounded),
                                label: const Text('إعدادات الإلغاء'),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                  // plan_force_suspension.md Phase 3: one section card for the
                  // forced, reversible suspension of a branch / device / screen.
                  const SizedBox(height: 16),
                  TenantSuspensionSection(
                    key: ValueKey(t.id),
                    tenantId: t.id,
                    refreshToken: suspensionRefresh.value,
                  ),
                  // plan_electronic_menu.md Phase 7b: the electronic-menu control.
                  const SizedBox(height: 16),
                  TenantMenuSection(
                    key: ValueKey('menu-${t.id}'),
                    tenantId: t.id,
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
