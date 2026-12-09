import 'package:flutter/material.dart';
import 'package:flutter_hooks/flutter_hooks.dart';

import '../../data/tenant_menu_models.dart';
import '../cubit/tenant_menu_cubit.dart';
import '../tenant_menu_texts.dart';
import 'tenant_menu_dialogs.dart';

/// «أدوات الدعم»: re-point a menu to an earlier committed version, and free
/// a slug. Both are confirmed and need a reason.
class TenantMenuSupportTools extends StatelessWidget {
  const TenantMenuSupportTools({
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
    return ExpansionTile(
      tilePadding: EdgeInsets.zero,
      childrenPadding: EdgeInsets.zero,
      leading: const Icon(Icons.build_circle_outlined, color: Colors.indigo),
      title: const Text('أدوات الدعم', style: TextStyle(fontWeight: FontWeight.w700)),
      subtitle: const Text(
        'إرجاع إصدار سابق وتحرير رابط. للاستخدام عند طلب الدعم فقط.',
        style: TextStyle(fontSize: 12),
      ),
      children: [
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              OutlinedButton.icon(
                onPressed: busy ? null : () => _repoint(context),
                icon: const Icon(Icons.undo_rounded),
                label: const Text('إرجاع إصدار سابق'),
              ),
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(foregroundColor: Colors.red),
                onPressed: busy ? null : () => _slugRelease(context),
                icon: const Icon(Icons.link_off_rounded),
                label: const Text('تحرير رابط'),
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),
      ],
    );
  }

  Future<void> _repoint(BuildContext context) async {
    final pick = await showDialog<_RepointPick>(
      context: context,
      builder: (_) => _RepointDialog(detail: detail),
    );
    if (pick == null || !context.mounted) return;
    final ok = await showMenuConfirm(
      context,
      title: 'تأكيد إرجاع الإصدار',
      text: 'سيعود المنيو العام لهذا المنيو إلى الإصدار ${pick.versionLabel} فورًا، '
          'وسيرى الزبائن هذا الإصدار حتى يُنشر إصدار جديد.',
      confirmLabel: 'متابعة',
      danger: true,
    );
    if (!ok || !context.mounted) return;
    final reason = await showMenuReasonDialog(
      context,
      title: 'سبب إرجاع الإصدار',
      confirmLabel: 'إرجاع',
      danger: true,
    );
    if (reason == null || !context.mounted) return;
    await runMenuAction(
      context,
      cubit,
      run: (s) => s.repoint(
        tenantId: detail.tenantId,
        menuId: pick.menuId,
        publishId: pick.publishId,
        reason: reason,
      ),
      success: 'تم إرجاع الإصدار.',
    );
  }

  Future<void> _slugRelease(BuildContext context) async {
    final slug = await showDialog<String>(
      context: context,
      builder: (_) => const _SlugDialog(),
    );
    if (slug == null || !context.mounted) return;
    final ok = await showMenuConfirm(
      context,
      title: 'تأكيد تحرير الرابط',
      text: 'سيُحذف الرابط «$slug» من هذا العميل ويصبح متاحًا لغيره، وتتوقف '
          'أكواد QR المطبوعة التي تشير إليه عن العمل.',
      confirmLabel: 'متابعة',
      danger: true,
    );
    if (!ok || !context.mounted) return;
    final reason = await showMenuReasonDialog(
      context,
      title: 'سبب تحرير الرابط',
      confirmLabel: 'تحرير',
      danger: true,
    );
    if (reason == null || !context.mounted) return;
    await runMenuAction(
      context,
      cubit,
      run: (s) => s.slugRelease(tenantId: detail.tenantId, slug: slug, reason: reason),
      success: 'تم تحرير الرابط «$slug».',
    );
  }
}

class _RepointPick {
  const _RepointPick(this.menuId, this.publishId, this.versionLabel);

  final String menuId;
  final String publishId;
  final String versionLabel;
}

class _RepointDialog extends HookWidget {
  const _RepointDialog({required this.detail});

  final MenuDetail detail;

  @override
  Widget build(BuildContext context) {
    final menus = detail.menus.where((m) => !m.deleted).toList();
    final menuId = useState<String?>(menus.isEmpty ? null : menus.first.id);
    final publishId = useState<String?>(null);
    final sources = detail.publishes
        .where((p) => p.repointable && p.menuId == menuId.value)
        .toList();

    return AlertDialog(
      scrollable: true,
      title: const Text('إرجاع إصدار سابق'),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 520),
        child: menus.isEmpty
            ? const Text('لا توجد منيوهات لهذا العميل.')
            : Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  DropdownButtonFormField<String>(
                    initialValue: menuId.value,
                    isExpanded: true,
                    decoration: const InputDecoration(labelText: 'المنيو'),
                    items: [
                      for (final m in menus)
                        DropdownMenuItem(value: m.id, child: Text(m.label, overflow: TextOverflow.ellipsis)),
                    ],
                    onChanged: (v) {
                      menuId.value = v;
                      publishId.value = null;
                    },
                  ),
                  const SizedBox(height: 12),
                  if (sources.isEmpty)
                    const Text(
                      'لا توجد إصدارات منشورة سابقة متاحة للإرجاع في آخر 50 عملية نشر.',
                      style: TextStyle(fontSize: 12),
                    )
                  else
                    DropdownButtonFormField<String>(
                      initialValue: publishId.value,
                      isExpanded: true,
                      decoration: const InputDecoration(labelText: 'الإصدار'),
                      items: [
                        for (final p in sources)
                          DropdownMenuItem(
                            value: p.id,
                            child: Text('إصدار ${p.version} — ${menuDateTime(p.committedAt ?? p.startedAt)}'),
                          ),
                      ],
                      onChanged: (v) => publishId.value = v,
                    ),
                ],
              ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text(menuCancel)),
        ElevatedButton(
          style: ElevatedButton.styleFrom(backgroundColor: Colors.indigo),
          onPressed: menuId.value == null || publishId.value == null
              ? null
              : () {
                  final p = sources.firstWhere((s) => s.id == publishId.value);
                  Navigator.pop(
                    context,
                    _RepointPick(menuId.value!, p.id, '${p.version}'),
                  );
                },
          child: const Text('التالي'),
        ),
      ],
    );
  }
}

class _SlugDialog extends HookWidget {
  const _SlugDialog();

  @override
  Widget build(BuildContext context) {
    final controller = useTextEditingController();
    final error = useState<String?>(null);

    void submit() {
      final slug = controller.text.trim().toLowerCase();
      if (slug.isEmpty) {
        error.value = 'اكتب الرابط (slug).';
        return;
      }
      Navigator.pop(context, slug);
    }

    return AlertDialog(
      scrollable: true,
      title: const Text('تحرير رابط'),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 520),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'الرابط المراد تحريره (مثل رابط قديم تحوّل إلى بديل). لا يمكن تحرير '
              'رابط يستخدمه منيو فعّال.',
              style: TextStyle(fontSize: 12, height: 1.5),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: controller,
              autofocus: true,
              textDirection: TextDirection.ltr,
              onChanged: (_) => error.value = null,
              decoration: InputDecoration(labelText: 'slug', errorText: error.value),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text(menuCancel)),
        ElevatedButton(
          style: ElevatedButton.styleFrom(backgroundColor: Colors.indigo),
          onPressed: submit,
          child: const Text('التالي'),
        ),
      ],
    );
  }
}
