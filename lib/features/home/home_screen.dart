import 'package:flutter/material.dart';

import '../generate/presentation/screens/generate_screen.dart';
import '../licenses/presentation/screens/licenses_screen.dart';
import '../migration/presentation/screens/backup_migration_screen.dart';
import '../tenants/presentation/screens/device_override_screen.dart';
import '../tenants/presentation/screens/menu_overview_screen.dart';
import '../tenants/presentation/screens/tenant_browse_screen.dart';
import '../tenants/presentation/screens/tenant_entitlements_screen.dart';
import '../tenants/presentation/screens/tenant_provision_screen.dart';

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 8,
      child: Scaffold(
        body: const SafeArea(
          bottom: false,
          child: TabBarView(
            physics: NeverScrollableScrollPhysics(),
            children: [
              GenerateScreen(),
              LicensesScreen(),
              BackupMigrationScreen(),
              // Phase 33 — the real tenant browse/list screen P7's own
              // entry flagged as unbuilt and unclaimed. Placed as the
              // FIRST of the tenant-related tabs (before the paste-a-UUID
              // screen it links into) so it is the natural default entry
              // point — see this phase's finished_online_migration.md
              // entry §3 for why the paste-a-UUID tab is kept alongside
              // it rather than replaced.
              TenantBrowseScreen(),
              // plan_online_migration.md P7 — new, ONLINE-tenant-only tab,
              // clearly separate from "العملاء" (the legacy licenses tab
              // above) per C-11's visual-distinction requirement. Still a
              // standalone entry point (paste a known UUID directly) —
              // kept per Phase 33's own placement decision, not replaced
              // by the browse screen above.
              TenantEntitlementsScreen(),
              // plan_online_migration.md P8 — the Dashboard's SECOND
              // issuance path (C-6/C-11), its own top-level tab rather
              // than a section inside GenerateScreen — reusing the exact
              // "separate top-level tab" precedent P7 already established
              // above, so the two issuance paths can never be confused
              // and generate_screen.dart itself stays completely
              // untouched (verified by diff — zero lines changed).
              TenantProvisionScreen(),
              // plan_online_migration.md P22 — owner-override device
              // deactivate/replace, its own top-level tab (emergency/
              // support tooling, §4.6/§4.9) — clearly separate from the
              // tenant entitlement editor above, red-themed rather than
              // indigo since this is a destructive/override action, not
              // routine tenant administration.
              DeviceOverrideScreen(),
              // plan_electronic_menu.md Phase 7b — cross-tenant control of the
              // electronic menu service (menu.list), a top-level tab.
              MenuOverviewScreen(),
            ],
          ),
        ),
        bottomNavigationBar: SafeArea(
          child: Container(
            decoration: const BoxDecoration(
              boxShadow: [
                BoxShadow(
                  color: Colors.black12,
                  blurRadius: 8,
                  offset: Offset(0, -2),
                ),
              ],
            ),
            child: const TabBar(
              isScrollable: true,
              tabAlignment: TabAlignment.start,
              tabs: [
                Tab(icon: Icon(Icons.vpn_key_rounded), text: 'توليد مفتاح'),
                Tab(icon: Icon(Icons.people_rounded), text: 'العملاء'),
                Tab(icon: Icon(Icons.sync_alt), text: 'نقل النسخ'),
                Tab(
                  icon: Icon(Icons.apartment_rounded, color: Colors.indigo),
                  text: 'تصفح المستأجرين',
                ),
                Tab(
                  icon: Icon(Icons.cloud_rounded, color: Colors.indigo),
                  text: 'مستأجرين أونلاين',
                ),
                Tab(
                  icon: Icon(Icons.add_business_rounded, color: Colors.indigo),
                  text: 'إصدار مستأجر',
                ),
                Tab(
                  icon: Icon(Icons.admin_panel_settings_rounded, color: Colors.red),
                  text: 'تجاوز الأجهزة',
                ),
                Tab(
                  icon: Icon(Icons.qr_code_2_rounded, color: Colors.indigo),
                  text: 'المنيو الإلكتروني',
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
