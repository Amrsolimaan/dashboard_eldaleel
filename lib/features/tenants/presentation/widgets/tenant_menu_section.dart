import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../data/tenant_menu_models.dart';
import '../cubit/tenant_menu_cubit.dart';
import '../cubit/tenant_menu_state.dart';
import '../tenant_menu_texts.dart';
import 'menu_skeleton.dart';
import 'tenant_menu_dialogs.dart';
import 'tenant_menu_domains.dart';
import 'tenant_menu_forms.dart';
import 'tenant_menu_history_dialog.dart';
import 'tenant_menu_support_tools.dart';

/// plan_electronic_menu.md §9.7 / Phase 7b — the tenant screen's
/// «المنيو الإلكتروني» section card (after the suspension section): state
/// chip, dates, grace, the subscription buttons, the menus table, domains,
/// publish errors, image usage, history and the support tools. Data loads
/// once when the screen shows it and on the explicit refresh button.
class TenantMenuSection extends StatelessWidget {
  const TenantMenuSection({super.key, required this.tenantId});

  final String tenantId;

  @override
  Widget build(BuildContext context) {
    return BlocProvider(
      create: (_) => TenantMenuCubit(tenantId)..load(),
      child: const _SectionCard(),
    );
  }
}

Color menuStateColor(String state) => switch (state) {
  MenuServiceState.active => Colors.green,
  MenuServiceState.grace => Colors.orange,
  MenuServiceState.expired || MenuServiceState.suspended => Colors.red,
  MenuServiceState.scheduled => Colors.blue,
  _ => Colors.grey,
};

class _SectionCard extends StatelessWidget {
  const _SectionCard();

  @override
  Widget build(BuildContext context) {
    final cubit = context.read<TenantMenuCubit>();
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.qr_code_2_rounded, color: Colors.indigo),
                const SizedBox(width: 8),
                const Expanded(
                  child: Text(
                    menuSectionTitle,
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                  ),
                ),
                IconButton(
                  tooltip: menuRefresh,
                  onPressed: cubit.load,
                  icon: const Icon(Icons.refresh_rounded),
                ),
              ],
            ),
            Text(
              menuSectionNote,
              style: TextStyle(fontSize: 12, color: Colors.grey.shade700, height: 1.4),
            ),
            const SizedBox(height: 12),
            BlocBuilder<TenantMenuCubit, TenantMenuState>(
              builder: (context, state) => switch (state) {
                TenantMenuLoading() => const MenuSectionSkeleton(),
                TenantMenuFailure() => Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(menuLoadError, style: TextStyle(fontSize: 13, color: Colors.red)),
                    TextButton.icon(
                      onPressed: cubit.load,
                      icon: const Icon(Icons.refresh_rounded, size: 18),
                      label: const Text(menuRetry),
                    ),
                  ],
                ),
                TenantMenuLoaded(:final detail, :final busy) => _Loaded(
                  detail: detail,
                  busy: busy,
                  cubit: cubit,
                ),
              },
            ),
          ],
        ),
      ),
    );
  }
}

class _Loaded extends StatelessWidget {
  const _Loaded({required this.detail, required this.busy, required this.cubit});

  final MenuDetail detail;
  final bool busy;
  final TenantMenuCubit cubit;

  @override
  Widget build(BuildContext context) {
    final s = detail.state;
    final color = menuStateColor(s.state);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (busy) const LinearProgressIndicator(minHeight: 2),
        if (busy) const SizedBox(height: 8),
        Wrap(
          spacing: 12,
          runSpacing: 6,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Chip(
              label: Text(menuStateLabel(s.state), style: TextStyle(color: color, fontWeight: FontWeight.w700)),
              side: BorderSide(color: color),
              backgroundColor: Colors.transparent,
              visualDensity: VisualDensity.compact,
            ),
            if (detail.hasService) ...[
              _kv('البداية', menuDate(s.startsAt)),
              _kv('الانتهاء', menuDateTime(s.expiresAt)),
              _kv('فترة السماح', '${s.graceDays} يوم (حتى ${menuDate(s.graceUntil)})'),
            ],
          ],
        ),
        if (detail.hasService) ...[
          const SizedBox(height: 6),
          Wrap(
            spacing: 12,
            runSpacing: 4,
            children: [
              _kv('نطاقات خاصة', s.customDomainsAllowed ? 'مسموحة' : 'غير مسموحة'),
              _kv('أقصى منيوهات', s.maxMenus?.toString() ?? 'بلا حد'),
              _kv(menuTemplatesLabel, menuTemplatesList(s.allowedTemplates)),
              _kv('الحالة المطبّقة', detail.appliedState.isEmpty ? menuNoData : detail.appliedState),
              _kv('زيارات 7 / 30 يوم', '${detail.visits7d} / ${detail.visits30d}'),
            ],
          ),
          if (detail.suspended && detail.suspendedReason.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                'سبب الإيقاف: ${detail.suspendedReason}',
                style: const TextStyle(fontSize: 12, color: Colors.red),
              ),
            ),
          if (detail.notes.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text('ملاحظات: ${detail.notes}', style: TextStyle(fontSize: 12, color: Colors.grey.shade800)),
            ),
        ],
        const SizedBox(height: 12),
        _Buttons(detail: detail, busy: busy, cubit: cubit),
        if (detail.hasService) ...[
          const Divider(height: 28),
          _MenusTable(detail: detail),
          const SizedBox(height: 12),
          _ImagesAndErrors(detail: detail),
          const Divider(height: 28),
          TenantMenuDomains(detail: detail, cubit: cubit, busy: busy),
          const Divider(height: 20),
          TenantMenuSupportTools(detail: detail, cubit: cubit, busy: busy),
        ],
      ],
    );
  }

  static Widget _kv(String k, String v) => Text.rich(
    TextSpan(
      children: [
        TextSpan(text: '$k: ', style: const TextStyle(color: Colors.black54)),
        TextSpan(text: v, style: const TextStyle(fontWeight: FontWeight.w600)),
      ],
    ),
    style: const TextStyle(fontSize: 12.5),
  );
}

class _Buttons extends StatelessWidget {
  const _Buttons({required this.detail, required this.busy, required this.cubit});

  final MenuDetail detail;
  final bool busy;
  final TenantMenuCubit cubit;

  @override
  Widget build(BuildContext context) {
    final id = detail.tenantId;
    final s = detail.state.state;
    final offerActivate = s == MenuServiceState.none ||
        s == MenuServiceState.expired ||
        s == MenuServiceState.stopped;
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        if (offerActivate)
          ElevatedButton.icon(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.indigo),
            onPressed: busy
                ? null
                : () async {
                    final f = await showMenuActivateDialog(context, detail);
                    if (f == null || !context.mounted) return;
                    await runMenuAction(
                      context,
                      cubit,
                      run: (svc) => svc.activate(
                        tenantId: id,
                        months: f.months,
                        expiresAt: f.expiresAt,
                        startsAt: f.startsAt,
                        graceDays: f.graceDays,
                        customDomainsAllowed: f.customDomainsAllowed,
                        maxMenus: f.maxMenus,
                        notes: f.notes,
                        allowedTemplates: f.allowedTemplates,
                        allowedOccasions: detail.state.allowedOccasions,
                      ),
                      success: 'تم تفعيل المنيو الإلكتروني.',
                    );
                  },
            icon: const Icon(Icons.power_settings_new_rounded),
            label: const Text('تفعيل'),
          ),
        if (detail.hasService) ...[
          OutlinedButton.icon(
            onPressed: busy
                ? null
                : () async {
                    final f = await showMenuRenewDialog(context);
                    if (f == null || !context.mounted) return;
                    await runMenuAction(
                      context,
                      cubit,
                      run: (svc) => svc.renew(
                        tenantId: id,
                        months: f.months,
                        expiresAt: f.expiresAt,
                        reason: f.reason,
                      ),
                      success: 'تم تجديد الاشتراك.',
                    );
                  },
            icon: const Icon(Icons.autorenew_rounded),
            label: const Text('تجديد'),
          ),
          OutlinedButton.icon(
            onPressed: busy
                ? null
                : () async {
                    final f = await showMenuExpiryDialog(context, detail.state.expiresAt);
                    if (f == null || !context.mounted) return;
                    await runMenuAction(
                      context,
                      cubit,
                      run: (svc) => svc.setExpiry(tenantId: id, expiresAt: f.expiresAt, reason: f.reason),
                      success: 'تم تعديل تاريخ الانتهاء.',
                    );
                  },
            icon: const Icon(Icons.edit_calendar_rounded),
            label: const Text('تعديل الانتهاء'),
          ),
          if (detail.suspended)
            OutlinedButton.icon(
              style: OutlinedButton.styleFrom(foregroundColor: Colors.green),
              onPressed: busy ? null : () => _suspendFlow(context, restore: true),
              icon: const Icon(Icons.play_circle_outline_rounded),
              label: const Text('استعادة'),
            )
          else
            OutlinedButton.icon(
              style: OutlinedButton.styleFrom(foregroundColor: Colors.red),
              onPressed: busy ? null : () => _suspendFlow(context, restore: false),
              icon: const Icon(Icons.pause_circle_outline_rounded),
              label: const Text('إيقاف'),
            ),
          OutlinedButton.icon(
            onPressed: busy
                ? null
                : () async {
                    final f = await showMenuOptionsDialog(context, detail);
                    if (f == null || !context.mounted) return;
                    final st = detail.state;
                    final maxChanged = f.maxMenus != st.maxMenus;
                    // ONE atomic call: setOptions also takes graceDays.
                    await runMenuAction(
                      context,
                      cubit,
                      run: (svc) => svc.setOptions(
                        tenantId: id,
                        customDomainsAllowed: f.customDomainsAllowed,
                        notes: f.notes,
                        graceDays: f.graceDays,
                        changeMaxMenus: maxChanged,
                        maxMenus: f.maxMenus,
                        allowedTemplates: f.allowedTemplates,
                        allowedOccasions: st.allowedOccasions,
                      ),
                      success: 'تم حفظ الخيارات.',
                    );
                  },
            icon: const Icon(Icons.tune_rounded),
            label: const Text('خيارات'),
          ),
          OutlinedButton.icon(
            onPressed: busy
                ? null
                : () async {
                    final ok = await showMenuConfirm(
                      context,
                      title: 'تطبيق الحالة الآن',
                      text: 'سيُعاد كتابة روابط المنيو العامة لهذا العميل لتطابق حالة '
                          'الاشتراك الحالية (إيقاف أو استعادة) فورًا.',
                      confirmLabel: 'تطبيق',
                    );
                    if (!ok || !context.mounted) return;
                    await runMenuAction(
                      context,
                      cubit,
                      run: (svc) => svc.applyState(id),
                      success: 'تم تطبيق الحالة.',
                    );
                  },
            icon: const Icon(Icons.sync_rounded),
            label: const Text('تطبيق الحالة الآن'),
          ),
        ],
        OutlinedButton.icon(
          onPressed: () => showMenuHistoryDialog(context, tenantId: id),
          icon: const Icon(Icons.history_rounded),
          label: const Text(menuHistoryTitle),
        ),
      ],
    );
  }

  Future<void> _suspendFlow(BuildContext context, {required bool restore}) async {
    final ok = await showMenuConfirm(
      context,
      title: restore ? 'تأكيد الاستعادة' : 'تأكيد الإيقاف',
      text: restore
          ? 'سيعود المنيو العام للعميل للعمل فورًا.'
          : 'سيتوقف المنيو العام للعميل فورًا ويظهر للزبائن أنه متوقف. لا يُحذف أي '
              'شيء ويمكن استعادته في أي وقت.',
      confirmLabel: restore ? 'استعادة' : 'إيقاف',
      danger: !restore,
    );
    if (!ok || !context.mounted) return;
    final reason = await showMenuReasonDialog(
      context,
      title: restore ? 'سبب الاستعادة' : 'سبب الإيقاف',
      confirmLabel: restore ? 'استعادة' : 'إيقاف',
      danger: !restore,
    );
    if (reason == null || !context.mounted) return;
    await runMenuAction(
      context,
      cubit,
      run: (svc) => restore
          ? svc.restore(tenantId: detail.tenantId, reason: reason)
          : svc.suspend(tenantId: detail.tenantId, reason: reason),
      success: restore ? 'تمت الاستعادة.' : 'تم الإيقاف.',
    );
  }
}

class _MenusTable extends StatelessWidget {
  const _MenusTable({required this.detail});

  final MenuDetail detail;

  @override
  Widget build(BuildContext context) {
    final menus = detail.menus;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'المنيوهات (${menus.length})',
          style: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 6),
        if (menus.isEmpty)
          Text('لا توجد منيوهات بعد.', style: TextStyle(fontSize: 13, color: Colors.grey.shade700))
        else
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: DataTable(
              headingRowHeight: 36,
              dataRowMinHeight: 36,
              dataRowMaxHeight: 48,
              columns: const [
                DataColumn(label: Text('الرابط')),
                DataColumn(label: Text('النوع')),
                DataColumn(label: Text('النشر')),
                DataColumn(label: Text('الإصدار')),
                DataColumn(label: Text('آخر نشر')),
                DataColumn(label: Text('الحالة')),
              ],
              rows: [
                for (final m in menus)
                  DataRow(
                    cells: [
                      DataCell(SelectableText(m.slug.isEmpty ? menuNoData : m.slug)),
                      DataCell(Text(m.kind == 'BRANCH' ? 'فرع' : 'عام')),
                      DataCell(Text(m.publishMode == 'AUTO' ? 'تلقائي' : 'يدوي')),
                      DataCell(Text(m.liveVersion == 0 ? menuNoData : '${m.liveVersion}')),
                      DataCell(Text(
                        m.lastPublishStatus.isEmpty
                            ? menuNoData
                            : '${menuDateTime(m.lastPublishAt)}'
                                '${m.lastPublishError.isEmpty ? '' : ' (${m.lastPublishError})'}',
                      )),
                      DataCell(Text(m.deleted ? 'محذوف' : (m.isEnabled ? 'مفعّل' : 'معطّل'))),
                    ],
                  ),
              ],
            ),
          ),
      ],
    );
  }
}

class _ImagesAndErrors extends StatelessWidget {
  const _ImagesAndErrors({required this.detail});

  final MenuDetail detail;

  @override
  Widget build(BuildContext context) {
    final img = detail.images;
    final errors = detail.failedPublishes.take(5).toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'الصور: ${img.committedCount} صورة — ${img.committedMb} ميجابايت'
          '${img.pendingCount > 0 ? ' — قيد الرفع ${img.pendingCount}' : ''}'
          '${img.orphanCount > 0 ? ' — يتيمة ${img.orphanCount}' : ''}',
          style: const TextStyle(fontSize: 12.5),
        ),
        const SizedBox(height: 8),
        Text(
          errors.isEmpty ? 'لا توجد أخطاء نشر في آخر 50 عملية.' : 'آخر أخطاء النشر',
          style: TextStyle(
            fontSize: 12.5,
            fontWeight: FontWeight.w700,
            color: errors.isEmpty ? Colors.green : Colors.red,
          ),
        ),
        for (final e in errors)
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Text(
              '${menuDateTime(e.startedAt)} — ${e.errorCode.isEmpty ? 'FAILED' : e.errorCode}'
              '${e.errorDetail.isEmpty ? '' : ' — ${e.errorDetail}'}',
              style: const TextStyle(fontSize: 11.5, color: Colors.red),
            ),
          ),
      ],
    );
  }
}
