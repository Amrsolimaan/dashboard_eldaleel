import 'package:flutter/material.dart';
import 'package:flutter_hooks/flutter_hooks.dart';

import '../../../../core/services/admin_gateway_service.dart';
import '../../data/tenant_menu_models.dart';
import '../../data/tenant_menu_service.dart';
import '../tenant_menu_texts.dart';
import 'menu_skeleton.dart';

enum _Load { loading, ready, failed }

/// The «سجل المنيو الإلكتروني» dialog: audit rows newest first, from
/// `menu.history`. Loaded once when opened.
Future<void> showMenuHistoryDialog(
  BuildContext context, {
  required String tenantId,
}) {
  return showDialog<void>(
    context: context,
    builder: (_) => _HistoryDialog(tenantId: tenantId),
  );
}

class _HistoryDialog extends HookWidget {
  const _HistoryDialog({required this.tenantId});

  final String tenantId;

  @override
  Widget build(BuildContext context) {
    final load = useState(_Load.loading);
    final events = useState<List<MenuAuditEvent>>(const []);

    Future<void> fetch() async {
      try {
        final rows = await TenantMenuService.instance.history(tenantId);
        if (!context.mounted) return;
        events.value = rows;
        load.value = _Load.ready;
      } on AdminGatewayUnauthorizedException {
        // Session already force-signed-out by AdminGatewayService.
      } catch (_) {
        if (context.mounted) load.value = _Load.failed;
      }
    }

    useEffect(() {
      fetch();
      return null;
    }, const []);

    return AlertDialog(
      title: const Row(
        children: [
          Icon(Icons.history_rounded, color: Colors.indigo),
          SizedBox(width: 8),
          Expanded(child: Text(menuHistoryTitle)),
        ],
      ),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 520, maxHeight: 420),
        child: SingleChildScrollView(child: _body(load, events.value, fetch)),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text(menuClose),
        ),
      ],
    );
  }

  Widget _body(
    ValueNotifier<_Load> load,
    List<MenuAuditEvent> events,
    Future<void> Function() fetch,
  ) {
    switch (load.value) {
      case _Load.loading:
        return const Column(
          children: [
            MenuSkeletonBlock(height: 44),
            SizedBox(height: 8),
            MenuSkeletonBlock(height: 44),
            SizedBox(height: 8),
            MenuSkeletonBlock(height: 44),
          ],
        );
      case _Load.failed:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(menuHistoryLoadError, style: TextStyle(color: Colors.red)),
            TextButton.icon(
              onPressed: () {
                load.value = _Load.loading;
                fetch();
              },
              icon: const Icon(Icons.refresh_rounded, size: 18),
              label: const Text(menuRetry),
            ),
          ],
        );
      case _Load.ready:
        if (events.isEmpty) return const Text(menuHistoryEmpty);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (final e in events)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${menuAuditLabel(e.action)} — ${menuDateTime(e.actedAt)}',
                      style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
                    ),
                    if (e.reason.isNotEmpty)
                      Text(
                        e.reason,
                        style: TextStyle(fontSize: 12, color: Colors.grey.shade700),
                      ),
                    if (e.templatesChanged)
                      Text(
                        '$menuTemplatesLabel: ${menuTemplatesList(e.templatesBefore)} ← '
                        '${menuTemplatesList(e.templatesAfter)}',
                        style: TextStyle(fontSize: 12, color: Colors.grey.shade700),
                      ),
                    const Divider(height: 12),
                  ],
                ),
              ),
          ],
        );
    }
  }
}
