import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_hooks/flutter_hooks.dart';

import '../../data/tenant_menu_models.dart';
import '../cubit/tenant_menu_cubit.dart';
import '../tenant_menu_texts.dart';
import 'tenant_menu_dialogs.dart';

/// The custom-domain list of a tenant: one row per domain with its status,
/// the DNS target the customer must add, and the buttons its status allows.
/// Finished domains (rejected / removed) sit under an expander.
class TenantMenuDomains extends HookWidget {
  const TenantMenuDomains({
    super.key,
    required this.detail,
    required this.cubit,
    required this.busy,
  });

  final MenuDetail detail;
  final TenantMenuCubit cubit;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    final showFinished = useState(false);
    final open = detail.domains.where((d) => !d.finished).toList();
    final finished = detail.domains.where((d) => d.finished).toList();
    final slugOf = {for (final m in detail.menus) m.id: m.slug};

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'النطاقات الخاصة',
          style: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 4),
        Text(
          detail.state.customDomainsAllowed
              ? 'مسموح للعميل بطلب نطاق خاص.'
              : 'النطاقات الخاصة غير مسموحة لهذا العميل (فعّلها من «الخيارات»).',
          style: TextStyle(fontSize: 12, color: Colors.grey.shade700),
        ),
        const SizedBox(height: 8),
        if (detail.domains.isEmpty)
          Text('لا توجد طلبات نطاق.', style: TextStyle(fontSize: 13, color: Colors.grey.shade700)),
        for (final d in open)
          _DomainRow(
            domain: d,
            menuSlug: slugOf[d.menuId] ?? '',
            tenantId: detail.tenantId,
            cubit: cubit,
            busy: busy,
          ),
        if (finished.isNotEmpty)
          TextButton.icon(
            onPressed: () => showFinished.value = !showFinished.value,
            icon: Icon(showFinished.value ? Icons.expand_less : Icons.expand_more),
            label: Text('نطاقات منتهية (${finished.length})'),
          ),
        if (showFinished.value)
          for (final d in finished)
            _DomainRow(
              domain: d,
              menuSlug: slugOf[d.menuId] ?? '',
              tenantId: detail.tenantId,
              cubit: cubit,
              busy: busy,
            ),
      ],
    );
  }
}

Color _statusColor(String status) => switch (status) {
  MenuDomainStatus.active => Colors.green,
  MenuDomainStatus.failed || MenuDomainStatus.rejected => Colors.red,
  MenuDomainStatus.requested => Colors.orange,
  MenuDomainStatus.removed => Colors.grey,
  _ => Colors.indigo,
};

class _DomainRow extends StatelessWidget {
  const _DomainRow({
    required this.domain,
    required this.menuSlug,
    required this.tenantId,
    required this.cubit,
    required this.busy,
  });

  final MenuDomain domain;
  final String menuSlug;
  final String tenantId;
  final TenantMenuCubit cubit;
  final bool busy;

  bool get _showDns => !domain.finished;

  @override
  Widget build(BuildContext context) {
    final status = domain.status;
    final canApprove = status == MenuDomainStatus.requested;
    final canCheck = const {
      MenuDomainStatus.approved,
      MenuDomainStatus.pendingValidation,
      MenuDomainStatus.active,
      MenuDomainStatus.failed,
    }.contains(status);
    final canReject = const {
      MenuDomainStatus.requested,
      MenuDomainStatus.approved,
      MenuDomainStatus.pendingValidation,
      MenuDomainStatus.failed,
    }.contains(status);
    final canRemove = !domain.finished;

    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: Colors.grey.shade300),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              SelectableText(
                domain.hostname,
                style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
              ),
              Chip(
                label: Text(
                  domainStatusLabel(status),
                  style: TextStyle(color: _statusColor(status), fontSize: 12),
                ),
                visualDensity: VisualDensity.compact,
                side: BorderSide(color: _statusColor(status)),
                backgroundColor: Colors.transparent,
              ),
            ],
          ),
          Text(
            'المنيو: ${menuSlug.isEmpty ? menuNoData : menuSlug} — طُلب ${menuDateTime(domain.requestedAt)}',
            style: TextStyle(fontSize: 12, color: Colors.grey.shade700),
          ),
          if (domain.reason.isNotEmpty)
            Text('السبب: ${domain.reason}', style: TextStyle(fontSize: 12, color: Colors.grey.shade800)),
          if (domain.cfStatus.isNotEmpty || domain.sslStatus.isNotEmpty)
            Text(
              'Cloudflare: ${domain.cfStatus.isEmpty ? menuNoData : domain.cfStatus} / '
              'الشهادة: ${domain.sslStatus.isEmpty ? menuNoData : domain.sslStatus}',
              style: TextStyle(fontSize: 12, color: Colors.grey.shade700),
            ),
          for (final e in domain.verificationErrors)
            Text(e, style: const TextStyle(fontSize: 12, color: Colors.red)),
          if (_showDns) ...[
            const SizedBox(height: 6),
            Row(
              children: [
                const Expanded(
                  child: SelectableText(domainDnsLine, style: TextStyle(fontSize: 12)),
                ),
                IconButton(
                  tooltip: 'نسخ العنوان',
                  visualDensity: VisualDensity.compact,
                  onPressed: () async {
                    await Clipboard.setData(const ClipboardData(text: domainDnsTarget));
                    if (context.mounted) menuSnack(context, domainDnsCopied, Colors.green);
                  },
                  icon: const Icon(Icons.copy_rounded, size: 18),
                ),
              ],
            ),
            const Text(domainCheckHint, style: TextStyle(fontSize: 11, height: 1.4, color: Colors.black54)),
          ],
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              if (canApprove)
                ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(backgroundColor: Colors.green),
                  onPressed: busy ? null : () => _approve(context),
                  icon: const Icon(Icons.check_rounded, size: 18),
                  label: const Text('اعتماد'),
                ),
              if (canCheck)
                OutlinedButton.icon(
                  onPressed: busy ? null : () => _check(context),
                  icon: const Icon(Icons.search_rounded, size: 18),
                  label: const Text('فحص'),
                ),
              if (canReject)
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(foregroundColor: Colors.orange.shade800),
                  onPressed: busy ? null : () => _reject(context),
                  icon: const Icon(Icons.close_rounded, size: 18),
                  label: const Text('رفض'),
                ),
              if (canRemove)
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(foregroundColor: Colors.red),
                  onPressed: busy ? null : () => _remove(context),
                  icon: const Icon(Icons.delete_outline_rounded, size: 18),
                  label: const Text('إزالة'),
                ),
            ],
          ),
        ],
      ),
    );
  }

  Future<void> _approve(BuildContext context) async {
    final ok = await showMenuConfirm(
      context,
      title: 'اعتماد النطاق',
      text: 'سيُنشأ النطاق «${domain.hostname}» في Cloudflare. بعد أن يضيف العميل '
          'سجل CNAME إلى $domainDnsTarget تُصدَر الشهادة، ثم اضغط «فحص».',
      confirmLabel: 'اعتماد',
    );
    if (!ok || !context.mounted) return;
    await runMenuAction(
      context,
      cubit,
      run: (s) => s.domainApprove(tenantId, domain.id),
      success: 'تم اعتماد النطاق. اضغط «فحص» بعد أن يضيف العميل سجل CNAME.',
    );
  }

  Future<void> _check(BuildContext context) async {
    await runMenuAction(
      context,
      cubit,
      run: (s) => s.domainCheck(tenantId, domain.id),
      success: 'تم فحص النطاق وتحديث حالته.',
    );
  }

  Future<void> _reject(BuildContext context) async {
    final reason = await showMenuReasonDialog(
      context,
      title: 'سبب رفض النطاق',
      confirmLabel: 'رفض',
      danger: true,
    );
    if (reason == null || !context.mounted) return;
    await runMenuAction(
      context,
      cubit,
      run: (s) => s.domainReject(tenantId: tenantId, domainId: domain.id, reason: reason),
      success: 'تم رفض النطاق.',
    );
  }

  Future<void> _remove(BuildContext context) async {
    final ok = await showMenuConfirm(
      context,
      title: 'إزالة النطاق',
      text: 'سيُحذف «${domain.hostname}» من Cloudflare ويتوقف تقديمه فورًا.\n'
          '$domainRemoveWarning',
      confirmLabel: 'متابعة',
      danger: true,
    );
    if (!ok || !context.mounted) return;
    final reason = await showMenuReasonDialog(
      context,
      title: 'سبب إزالة النطاق',
      confirmLabel: 'إزالة',
      note: domainRemoveWarning,
      danger: true,
    );
    if (reason == null || !context.mounted) return;
    await runMenuAction(
      context,
      cubit,
      run: (s) => s.domainRemove(tenantId: tenantId, domainId: domain.id, reason: reason),
      success: 'تمت إزالة النطاق. اطلب من العميل حذف سجل CNAME عنده.',
    );
  }
}
