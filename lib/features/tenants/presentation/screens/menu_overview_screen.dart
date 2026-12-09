import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_hooks/flutter_hooks.dart';

import '../../data/tenant_menu_models.dart';
import '../cubit/menu_overview_cubit.dart';
import '../tenant_menu_texts.dart';
import '../widgets/menu_skeleton.dart';
import '../widgets/tenant_menu_section.dart' show menuStateColor;
import 'tenant_entitlements_screen.dart';

/// The list filters of the tab.
enum MenuFilter {
  all('الكل'),
  active('نشط'),
  grace('فترة سماح'),
  expired('منتهي'),
  suspended('موقوف'),
  expiring('ينتهي خلال 30 يومًا'),
  errors('أخطاء نشر'),
  domains('طلبات نطاق');

  const MenuFilter(this.label);

  final String label;

  bool matches(MenuTenantRow r, DateTime now) => switch (this) {
    MenuFilter.all => true,
    MenuFilter.active => r.state == MenuServiceState.active,
    MenuFilter.grace => r.state == MenuServiceState.grace,
    MenuFilter.expired => r.state == MenuServiceState.expired,
    MenuFilter.suspended => r.state == MenuServiceState.suspended,
    MenuFilter.expiring => r.expiresWithin(30, now),
    MenuFilter.errors => r.publishErrors7d > 0,
    MenuFilter.domains => r.pendingDomains > 0,
  };
}

/// plan_electronic_menu.md §9.7 / Phase 7b — the home tab «المنيو الإلكتروني»:
/// every tenant with a menu subscription (`menu.list`), filterable. Tapping a
/// row opens that tenant's screen. Loaded once per tab entry and on refresh.
class MenuOverviewScreen extends StatelessWidget {
  const MenuOverviewScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return BlocProvider(
      create: (_) => MenuOverviewCubit()..load(),
      child: const _Body(),
    );
  }
}

class _Body extends HookWidget {
  const _Body();

  @override
  Widget build(BuildContext context) {
    final cubit = context.read<MenuOverviewCubit>();
    final filter = useState(MenuFilter.all);
    final search = useTextEditingController();
    useListenable(search);

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 980),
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
                      menuTabTitle,
                      style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
                    ),
                  ),
                  IconButton(
                    tooltip: menuRefresh,
                    onPressed: cubit.load,
                    icon: const Icon(Icons.refresh_rounded),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              TextField(
                controller: search,
                decoration: const InputDecoration(
                  prefixIcon: Icon(Icons.search_rounded),
                  hintText: 'ابحث باسم العميل',
                  isDense: true,
                ),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final f in MenuFilter.values)
                    ChoiceChip(
                      label: Text(f.label),
                      selected: filter.value == f,
                      onSelected: (_) => filter.value = f,
                    ),
                ],
              ),
              const SizedBox(height: 10),
              Expanded(
                child: BlocBuilder<MenuOverviewCubit, MenuOverviewState>(
                  builder: (context, state) => switch (state) {
                    MenuOverviewLoading() => const SingleChildScrollView(child: MenuListSkeleton()),
                    MenuOverviewFailure() => Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(menuLoadError, style: TextStyle(color: Colors.red)),
                        TextButton.icon(
                          onPressed: cubit.load,
                          icon: const Icon(Icons.refresh_rounded, size: 18),
                          label: const Text(menuRetry),
                        ),
                      ],
                    ),
                    MenuOverviewLoaded(:final rows) => _List(
                      rows: rows,
                      filter: filter.value,
                      query: search.text.trim(),
                    ),
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _List extends StatelessWidget {
  const _List({required this.rows, required this.filter, required this.query});

  final List<MenuTenantRow> rows;
  final MenuFilter filter;
  final String query;

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final shown = rows
        .where((r) => filter.matches(r, now))
        .where((r) => query.isEmpty || r.tenantName.toLowerCase().contains(query.toLowerCase()))
        .toList();
    if (shown.isEmpty) {
      return Text(
        rows.isEmpty ? 'لا يوجد عملاء لديهم اشتراك منيو إلكتروني بعد.' : 'لا توجد نتائج لهذا التصفية.',
        style: TextStyle(color: Colors.grey.shade700),
      );
    }
    return ListView.builder(
      itemCount: shown.length,
      itemBuilder: (context, i) => _RowCard(row: shown[i]),
    );
  }
}

class _RowCard extends StatelessWidget {
  const _RowCard({required this.row});

  final MenuTenantRow row;

  static const TextStyle _small = TextStyle(fontSize: 12, color: Colors.black54);

  @override
  Widget build(BuildContext context) {
    final color = menuStateColor(row.state);
    return Card(
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () => Navigator.push(
          context,
          MaterialPageRoute<void>(
            builder: (_) => TenantEntitlementsScreen(initialTenantId: row.tenantId),
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      row.tenantName.isEmpty ? row.tenantId : row.tenantName,
                      style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 4),
                    Wrap(
                      spacing: 12,
                      runSpacing: 2,
                      children: [
                        Text('ينتهي: ${menuDate(row.expiresAt)}', style: _small),
                        Text('منيوهات: ${row.liveMenus}/${row.menusCount}', style: _small),
                        Text('زيارات 7/30: ${row.visits7d}/${row.visits30d}', style: _small),
                        Text('صور: ${row.imageMb} م.ب', style: _small),
                        Text('آخر نشر: ${menuDateTime(row.lastPublishAt)}', style: _small),
                      ],
                    ),
                    if (row.publishErrors7d > 0 || row.pendingDomains > 0)
                      Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: Wrap(
                          spacing: 8,
                          children: [
                            if (row.publishErrors7d > 0)
                              Text(
                                'أخطاء نشر (7 أيام): ${row.publishErrors7d}',
                                style: const TextStyle(fontSize: 12, color: Colors.red),
                              ),
                            if (row.pendingDomains > 0)
                              Text(
                                'طلبات نطاق: ${row.pendingDomains}',
                                style: TextStyle(fontSize: 12, color: Colors.orange.shade800),
                              ),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Chip(
                label: Text(
                  menuStateLabel(row.state),
                  style: TextStyle(color: color, fontWeight: FontWeight.w700),
                ),
                side: BorderSide(color: color),
                backgroundColor: Colors.transparent,
                visualDensity: VisualDensity.compact,
              ),
              const Icon(Icons.chevron_left_rounded),
            ],
          ),
        ),
      ),
    );
  }
}
