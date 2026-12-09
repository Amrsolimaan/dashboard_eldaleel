import 'package:flutter/material.dart';
import 'package:flutter_hooks/flutter_hooks.dart';

import '../../data/tenant_suspension_models.dart';
import '../tenant_suspension_texts.dart';
import 'suspension_row.dart';
import 'tenant_suspension_dialogs.dart';

/// Called when the admin presses a row's button.
typedef SuspensionRequestHandler = void Function(SuspensionRequest request);

/// One branch of the suspension section: its own row (badge, «إيقاف» /
/// «استعادة») with an expand toggle that shows its POS devices and kitchen
/// screens. [enabled] is false while an action is running.
class TenantSuspensionBranchTile extends HookWidget {
  const TenantSuspensionBranchTile({
    super.key,
    required this.branch,
    required this.enabled,
    required this.onRequest,
  });

  final TenantSuspensionBranch branch;
  final bool enabled;
  final SuspensionRequestHandler onRequest;

  @override
  Widget build(BuildContext context) {
    final expanded = useState(false);
    final name = branchDisplayName(branch.name);
    final own = branch.ownSuspended;
    final count =
        '${branch.devices.length} جهاز كاشير — ${branch.kdsScreens.length} شاشة مطبخ';

    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: own ? Colors.red.shade50.withValues(alpha: 0.6) : Colors.white,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: own ? Colors.red.shade200 : Colors.grey.shade300,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SuspensionRow(
            icon: Icons.account_tree_rounded,
            title: name,
            typeLabel: 'فرع — $count',
            badge: own ? suspendedBadge : null,
            suspendedAt: branch.suspendedAt,
            reason: branch.suspendedReason,
            leading: IconButton(
              tooltip: expanded.value ? 'إخفاء' : 'عرض الأجهزة والشاشات',
              visualDensity: VisualDensity.compact,
              onPressed: () => expanded.value = !expanded.value,
              icon: Icon(
                expanded.value
                    ? Icons.expand_less_rounded
                    : Icons.expand_more_rounded,
              ),
            ),
            action: SuspensionRowAction(
              label: own ? restoreLabel : suspendLabel,
              restore: own,
              onPressed: enabled
                  ? () => onRequest(
                      SuspensionRequest(
                        restore: own,
                        objectType: SuspensionObjectType.branch,
                        objectId: branch.id,
                        name: name,
                        isBranch: true,
                      ),
                    )
                  : null,
            ),
          ),
          if (expanded.value) ...[
            const Divider(height: 16),
            if (branch.devices.isEmpty && branch.kdsScreens.isEmpty)
              Text(
                'لا توجد أجهزة أو شاشات نشطة في هذا الفرع.',
                style: TextStyle(fontSize: 12, color: Colors.grey.shade700),
              ),
            for (final device in branch.devices)
              TenantSuspensionDeviceRow(
                device: device,
                enabled: enabled,
                onRequest: onRequest,
              ),
            for (final screen in branch.kdsScreens)
              TenantSuspensionScreenRow(
                screen: screen,
                enabled: enabled,
                onRequest: onRequest,
              ),
          ],
        ],
      ),
    );
  }
}

/// A POS device row. Own suspension → «موقوف» + «استعادة»; suspended only
/// through its branch → «موقوف مع الفرع», a hint, and «إيقاف الجهاز نفسه».
class TenantSuspensionDeviceRow extends StatelessWidget {
  const TenantSuspensionDeviceRow({
    super.key,
    required this.device,
    required this.enabled,
    required this.onRequest,
  });

  final TenantSuspensionDevice device;
  final bool enabled;
  final SuspensionRequestHandler onRequest;

  @override
  Widget build(BuildContext context) {
    final name = deviceDisplayName(device);
    return _ChildRow(
      child: SuspensionRow(
        icon: Icons.point_of_sale_rounded,
        title: name,
        typeLabel: 'جهاز كاشير',
        badge: device.ownSuspended
            ? suspendedBadge
            : device.viaBranchOnly
            ? suspendedWithBranchBadge
            : null,
        badgeColor: device.viaBranchOnly ? Colors.orange.shade800 : null,
        suspendedAt: device.suspendedAt,
        reason: device.suspendedReason,
        hint: device.viaBranchOnly ? restoreAfterBranchHint : null,
        action: SuspensionRowAction(
          label: device.ownSuspended
              ? restoreLabel
              : device.viaBranchOnly
              ? suspendSelfLabel
              : suspendLabel,
          restore: device.ownSuspended,
          onPressed: enabled
              ? () => onRequest(
                  SuspensionRequest(
                    restore: device.ownSuspended,
                    objectType: SuspensionObjectType.device,
                    objectId: device.id,
                    name: name,
                    isBranch: false,
                  ),
                )
              : null,
        ),
      ),
    );
  }
}

/// A kitchen-screen row, same rules as [TenantSuspensionDeviceRow].
class TenantSuspensionScreenRow extends StatelessWidget {
  const TenantSuspensionScreenRow({
    super.key,
    required this.screen,
    required this.enabled,
    required this.onRequest,
  });

  final TenantSuspensionKdsScreen screen;
  final bool enabled;
  final SuspensionRequestHandler onRequest;

  @override
  Widget build(BuildContext context) {
    final name = screenDisplayName(screen);
    return _ChildRow(
      child: SuspensionRow(
        icon: Icons.kitchen_outlined,
        title: name,
        typeLabel: screenRoleLabel(screen.role),
        badge: screen.ownSuspended
            ? suspendedBadge
            : screen.viaBranchOnly
            ? suspendedWithBranchBadge
            : null,
        badgeColor: screen.viaBranchOnly ? Colors.orange.shade800 : null,
        suspendedAt: screen.suspendedAt,
        reason: screen.suspendedReason,
        hint: screen.viaBranchOnly ? restoreAfterBranchHint : null,
        action: SuspensionRowAction(
          label: screen.ownSuspended
              ? restoreLabel
              : screen.viaBranchOnly
              ? suspendSelfLabel
              : suspendLabel,
          restore: screen.ownSuspended,
          onPressed: enabled
              ? () => onRequest(
                  SuspensionRequest(
                    restore: screen.ownSuspended,
                    objectType: SuspensionObjectType.kdsScreen,
                    objectId: screen.id,
                    name: name,
                    isBranch: false,
                  ),
                )
              : null,
        ),
      ),
    );
  }
}

/// Indents a child row under its branch and separates it from the next.
class _ChildRow extends StatelessWidget {
  const _ChildRow({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsetsDirectional.only(start: 12, top: 6, bottom: 6),
      child: child,
    );
  }
}
