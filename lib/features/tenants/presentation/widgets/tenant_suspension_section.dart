import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_hooks/flutter_hooks.dart';

import '../../data/tenant_suspension_models.dart';
import '../cubit/tenant_suspension_cubit.dart';
import '../cubit/tenant_suspension_state.dart';
import '../tenant_suspension_texts.dart';
import 'tenant_suspension_branch_tile.dart';
import 'tenant_suspension_dialogs.dart';
import 'tenant_suspension_history_dialog.dart';

/// plan_force_suspension.md Phase 3 — the tenant screen's «الإيقاف المؤقت»
/// section card: branches (each expandable to its POS devices and kitchen
/// screens, scrollable inside the card), badges, «إيقاف» / «استعادة» per row,
/// and a button opening the history dialog.
///
/// [refreshToken] reloads the list whenever it changes (the tenant screen
/// bumps it after the limits dialog saved, which may close suspended items).
class TenantSuspensionSection extends StatelessWidget {
  const TenantSuspensionSection({
    super.key,
    required this.tenantId,
    this.refreshToken = 0,
  });

  final String tenantId;
  final int refreshToken;

  @override
  Widget build(BuildContext context) {
    return BlocProvider(
      create: (_) => TenantSuspensionCubit(tenantId)..load(),
      child: _SectionCard(tenantId: tenantId, refreshToken: refreshToken),
    );
  }
}

class _SectionCard extends HookWidget {
  const _SectionCard({required this.tenantId, required this.refreshToken});

  final String tenantId;
  final int refreshToken;

  /// Max height of the branch list before it scrolls inside the card.
  static const double _maxListHeight = 480;

  @override
  Widget build(BuildContext context) {
    final cubit = context.read<TenantSuspensionCubit>();
    final first = useRef(true);
    useEffect(() {
      // The first load is started by the provider; later token changes reload.
      if (first.value) {
        first.value = false;
      } else {
        cubit.load();
      }
      return null;
    }, [refreshToken]);

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(
                  Icons.pause_circle_outline_rounded,
                  color: Colors.indigo,
                ),
                const SizedBox(width: 8),
                const Expanded(
                  child: Text(
                    suspensionSectionTitle,
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                  ),
                ),
                IconButton(
                  tooltip: 'تحديث',
                  onPressed: cubit.load,
                  icon: const Icon(Icons.refresh_rounded),
                ),
              ],
            ),
            Text(
              suspensionSectionNote,
              style: TextStyle(
                fontSize: 12,
                color: Colors.grey.shade700,
                height: 1.4,
              ),
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                OutlinedButton.icon(
                  onPressed: () =>
                      showSuspensionHistoryDialog(context, tenantId: tenantId),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: Colors.indigo,
                  ),
                  icon: const Icon(Icons.history_rounded),
                  label: const Text(suspensionHistoryTitle),
                ),
              ],
            ),
            const SizedBox(height: 12),
            BlocBuilder<TenantSuspensionCubit, TenantSuspensionState>(
              builder: (context, state) => _body(context, cubit, state),
            ),
          ],
        ),
      ),
    );
  }

  Widget _body(
    BuildContext context,
    TenantSuspensionCubit cubit,
    TenantSuspensionState state,
  ) {
    switch (state) {
      case TenantSuspensionLoading():
        return Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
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
                  suspensionLoading,
                  style: TextStyle(fontSize: 12, color: Colors.grey.shade700),
                ),
              ),
            ],
          ),
        );
      case TenantSuspensionFailure():
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              suspensionLoadError,
              style: TextStyle(fontSize: 13, color: Colors.red),
            ),
            TextButton.icon(
              onPressed: cubit.load,
              icon: const Icon(Icons.refresh_rounded, size: 18),
              label: const Text('إعادة المحاولة'),
            ),
          ],
        );
      case TenantSuspensionLoaded(:final items, :final busy):
        return _list(context, cubit, items, busy);
    }
  }

  Widget _list(
    BuildContext context,
    TenantSuspensionCubit cubit,
    TenantSuspensionItems items,
    bool busy,
  ) {
    if (items.isEmpty) {
      return Text(
        suspensionEmpty,
        style: TextStyle(fontSize: 13, color: Colors.grey.shade700),
      );
    }
    void onRequest(SuspensionRequest request) =>
        runSuspensionAction(context, cubit, request);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (busy) const LinearProgressIndicator(minHeight: 2),
        if (busy) const SizedBox(height: 8),
        ConstrainedBox(
          constraints: const BoxConstraints(maxHeight: _maxListHeight),
          child: Scrollbar(
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (final branch in items.branches)
                    TenantSuspensionBranchTile(
                      key: ValueKey(branch.id),
                      branch: branch,
                      enabled: !busy,
                      onRequest: onRequest,
                    ),
                  if (items.unassignedDevices.isNotEmpty)
                    _UnassignedDevices(
                      devices: items.unassignedDevices,
                      enabled: !busy,
                      onRequest: onRequest,
                    ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// POS devices that belong to no branch (they can only be suspended alone).
class _UnassignedDevices extends StatelessWidget {
  const _UnassignedDevices({
    required this.devices,
    required this.enabled,
    required this.onRequest,
  });

  final List<TenantSuspensionDevice> devices;
  final bool enabled;
  final SuspensionRequestHandler onRequest;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: Colors.grey.shade300),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'أجهزة كاشير بدون فرع',
            style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
          ),
          for (final device in devices)
            TenantSuspensionDeviceRow(
              device: device,
              enabled: enabled,
              onRequest: onRequest,
            ),
        ],
      ),
    );
  }
}
