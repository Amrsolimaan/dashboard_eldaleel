import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_hooks/flutter_hooks.dart';

import '../../../../core/models/tenant_summary_model.dart';
import '../../../../core/services/admin_gateway_service.dart';
import '../../data/tenant_list_service.dart';
import 'device_override_screen.dart';
import 'tenant_entitlements_screen.dart';

/// plan_online_migration.md — Phase 33: the real tenant browse/list
/// screen `finished_online_migration.md`'s Phase 19 (P7) entry explicitly
/// flagged as unbuilt and unclaimed ("No phase in the plan currently
/// claims this"). Mirrors `licenses_screen.dart`'s own LIVE list+search
/// shape (AppBar title+count+refresh, a top search field, a scrollable
/// list of cards) and its own LIVE search behaviour (client-side
/// filtering over an already-loaded list — Phase 18 §1's finding that the
/// server-side `licenses.search` action is dead code today) — same tool,
/// same feel, for the admin who already knows the licenses tab.
///
/// **Does NOT duplicate any single-tenant UI.** Tapping a row pushes the
/// EXISTING `TenantEntitlementsScreen` (P7 — entitlements + P23's
/// revocation button already live inside it) pre-filled with that
/// tenant's id; a secondary "الأجهزة" action pushes the EXISTING
/// `DeviceOverrideScreen` (P22) the same way. Both screens' own
/// paste-a-UUID field still works standalone (their own still-existing
/// tab) — this screen is a better DEFAULT entry point alongside it, not a
/// replacement. See this phase's `finished_online_migration.md` entry §3
/// for the full placement reasoning.
class TenantBrowseScreen extends HookWidget {
  const TenantBrowseScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final searchCtrl = useTextEditingController();
    final searchQuery = useState('');
    final allTenants = useState<List<TenantSummaryModel>>(const []);
    final isLoading = useState(false);
    final errorMsg = useState<String?>(null);

    Future<void> load() async {
      isLoading.value = true;
      errorMsg.value = null;
      try {
        final result = await TenantListService.instance.listTenants();
        allTenants.value = result;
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

    useEffect(() {
      load();
      return null;
    }, const []);

    final query = searchQuery.value.trim().toLowerCase();
    final filtered = query.isEmpty
        ? allTenants.value
        : allTenants.value
            .where(
              (t) =>
                  t.name.toLowerCase().contains(query) ||
                  t.id.toLowerCase().contains(query),
            )
            .toList();

    void openEntitlements(TenantSummaryModel t) {
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => TenantEntitlementsScreen(initialTenantId: t.id),
        ),
      );
    }

    void openDevices(TenantSummaryModel t) {
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => DeviceOverrideScreen(initialTenantId: t.id),
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: Row(
          children: [
            const Icon(Icons.apartment_rounded, color: Colors.indigo),
            const SizedBox(width: 8),
            Text('تصفح المستأجرين (${filtered.length})'),
          ],
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: isLoading.value ? null : load,
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(12),
            child: TextField(
              controller: searchCtrl,
              onChanged: (q) => searchQuery.value = q,
              decoration: const InputDecoration(
                hintText: 'بحث بالاسم أو المعرّف (UUID)...',
                prefixIcon: Icon(Icons.search),
              ),
            ),
          ),
          if (isLoading.value && allTenants.value.isEmpty)
            const Expanded(child: Center(child: CircularProgressIndicator()))
          else if (errorMsg.value != null && allTenants.value.isEmpty)
            Expanded(
              child: Center(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 24),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const Icon(Icons.error_outline, size: 48, color: Colors.red),
                      const SizedBox(height: 12),
                      Text(
                        errorMsg.value!,
                        textAlign: TextAlign.center,
                        style: const TextStyle(color: Colors.red),
                      ),
                      const SizedBox(height: 12),
                      TextButton(onPressed: load, child: const Text('حاول مرة أخرى')),
                    ],
                  ),
                ),
              ),
            )
          else if (filtered.isEmpty)
            Expanded(
              child: Center(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(Icons.inbox_outlined, size: 48, color: Colors.grey.shade400),
                    const SizedBox(height: 12),
                    Text(
                      allTenants.value.isEmpty
                          ? 'لا يوجد مستأجرون أونلاين بعد'
                          : 'لا توجد نتائج مطابقة',
                      style: TextStyle(fontSize: 14, color: Colors.grey.shade600),
                    ),
                  ],
                ),
              ),
            )
          else
            Expanded(
              child: RefreshIndicator(
                onRefresh: load,
                child: ListView.separated(
                  padding: const EdgeInsets.all(12),
                  itemCount: filtered.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 8),
                  itemBuilder: (context, index) {
                    final t = filtered[index];
                    return _TenantCard(
                      tenant: t,
                      onOpenEntitlements: () => openEntitlements(t),
                      onOpenDevices: () => openDevices(t),
                    );
                  },
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _TenantCard extends StatelessWidget {
  final TenantSummaryModel tenant;
  final VoidCallback onOpenEntitlements;
  final VoidCallback onOpenDevices;

  const _TenantCard({
    required this.tenant,
    required this.onOpenEntitlements,
    required this.onOpenDevices,
  });

  Color get _statusColor {
    switch (tenant.status) {
      case 'ACTIVE':
        return Colors.green;
      case 'SUSPENDED':
        return Colors.orange;
      case 'CANCELLED':
        return Colors.red;
      default:
        return Colors.grey;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Card(
      elevation: 2,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: InkWell(
        onTap: onOpenEntitlements,
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 8,
                height: 8,
                margin: const EdgeInsets.only(top: 6),
                decoration: BoxDecoration(color: _statusColor, shape: BoxShape.circle),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            tenant.name.isEmpty ? '(بدون اسم)' : tenant.name,
                            style: const TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w600,
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        if (!tenant.isClaimed)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.amber.shade50,
                              borderRadius: BorderRadius.circular(99),
                            ),
                            child: Text(
                              'غير مُطالَب بعد',
                              style: TextStyle(
                                fontSize: 10,
                                color: Colors.amber.shade900,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    GestureDetector(
                      onTap: () {
                        Clipboard.setData(ClipboardData(text: tenant.id));
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text('تم نسخ معرّف المستأجر')),
                        );
                      },
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Flexible(
                            child: Text(
                              'UUID: ${tenant.id.substring(0, 8)}...',
                              style: TextStyle(
                                fontSize: 10,
                                fontFamily: 'monospace',
                                color: Colors.grey.shade600,
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          const SizedBox(width: 3),
                          Icon(Icons.copy, size: 10, color: Colors.grey.shade500),
                        ],
                      ),
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 8,
                      runSpacing: 4,
                      children: [
                        Text(
                          tenant.isOpenByDefault
                              ? 'مفتوح بالكامل'
                              : 'صلاحيات صريحة (نسخة ${tenant.entitlementsVersion})',
                          style: TextStyle(fontSize: 11, color: Colors.grey.shade700),
                        ),
                        Text(
                          'حد الأجهزة: ${tenant.maxDevices}',
                          style: TextStyle(fontSize: 11, color: Colors.grey.shade700),
                        ),
                        Text(
                          'التوقيت: ${tenant.timezone}',
                          style: TextStyle(fontSize: 11, color: Colors.teal.shade800),
                        ),
                        Text(
                          tenant.expiresAt != null
                              ? 'ينتهي: ${_formatDate(tenant.expiresAt!)}'
                              : 'مدى الحياة ♾️',
                          style: TextStyle(fontSize: 11, color: Colors.grey.shade700),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Column(
                children: [
                  IconButton(
                    tooltip: 'إدارة الأجهزة',
                    icon: const Icon(Icons.devices_rounded, size: 20),
                    onPressed: onOpenDevices,
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

String _formatDate(DateTime dt) {
  return '${dt.day}/${dt.month}/${dt.year}';
}
