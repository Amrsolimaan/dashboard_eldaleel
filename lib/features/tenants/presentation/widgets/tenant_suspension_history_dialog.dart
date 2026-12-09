import 'package:flutter/material.dart';
import 'package:flutter_hooks/flutter_hooks.dart';

import '../../../../core/services/admin_gateway_service.dart';
import '../../data/tenant_suspension_models.dart';
import '../../data/tenant_suspension_service.dart';
import '../tenant_suspension_texts.dart';

enum _HistoryLoad { loading, ready, failed }

/// Opens the «سجل الإيقاف والاستعادة» dialog: the audit rows of the tenant,
/// newest first, scrollable, loaded from `tenants.suspensionHistory`.
Future<void> showSuspensionHistoryDialog(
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

  static const double _maxListHeight = 420;

  @override
  Widget build(BuildContext context) {
    final load = useState(_HistoryLoad.loading);
    final events = useState<List<TenantSuspensionEvent>>(const []);

    Future<void> fetch() async {
      try {
        final rows = await TenantSuspensionService.instance.fetchHistory(
          tenantId,
        );
        if (!context.mounted) return;
        events.value = rows;
        load.value = _HistoryLoad.ready;
      } on AdminGatewayUnauthorizedException {
        // Session already force-signed-out by AdminGatewayService.
      } catch (_) {
        if (context.mounted) load.value = _HistoryLoad.failed;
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
          Expanded(child: Text(suspensionHistoryTitle)),
        ],
      ),
      content: ConstrainedBox(
        constraints: const BoxConstraints(
          maxWidth: 520,
          maxHeight: _maxListHeight,
        ),
        child: SingleChildScrollView(
          child: _body(load.value, events.value, () {
            load.value = _HistoryLoad.loading;
            fetch();
          }),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('إغلاق'),
        ),
      ],
    );
  }

  Widget _body(
    _HistoryLoad state,
    List<TenantSuspensionEvent> rows,
    VoidCallback retry,
  ) {
    switch (state) {
      case _HistoryLoad.loading:
        return Padding(
          padding: const EdgeInsets.symmetric(vertical: 16),
          child: Row(
            children: [
              const SizedBox(
                width: 16,
                height: 16,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  suspensionHistoryLoading,
                  style: TextStyle(fontSize: 12, color: Colors.grey.shade700),
                ),
              ),
            ],
          ),
        );
      case _HistoryLoad.failed:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              suspensionHistoryLoadError,
              style: TextStyle(fontSize: 13, color: Colors.red),
            ),
            TextButton.icon(
              onPressed: retry,
              icon: const Icon(Icons.refresh_rounded, size: 18),
              label: const Text('إعادة المحاولة'),
            ),
          ],
        );
      case _HistoryLoad.ready:
        if (rows.isEmpty) {
          return Text(
            suspensionHistoryEmpty,
            style: TextStyle(fontSize: 13, color: Colors.grey.shade700),
          );
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [for (final event in rows) _HistoryRow(event: event)],
        );
    }
  }
}

class _HistoryRow extends StatelessWidget {
  const _HistoryRow({required this.event});

  final TenantSuspensionEvent event;

  @override
  Widget build(BuildContext context) {
    final color = event.isRestore ? Colors.green : Colors.orange.shade800;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            event.isRestore
                ? Icons.play_circle_outline_rounded
                : Icons.pause_circle_outline_rounded,
            size: 18,
            color: color,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              suspensionHistoryLine(event),
              style: const TextStyle(fontSize: 13, height: 1.4),
            ),
          ),
        ],
      ),
    );
  }
}
