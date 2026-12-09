class ApiConstants {
  ApiConstants._();

  // ── Environment selection — plan_online_migration.md §0.3 ─────────────
  // TWO real Supabase projects exist for this plan: staging
  // (yrtkohwkbpzxmgxkqtqj) and production (zsifthqgcuyjoybekarg). Which
  // one this Dashboard binary talks to is now a BUILD-TIME choice, via
  // `--dart-define=SUPABASE_ENV=staging` (or `=production`) — never a
  // runtime toggle, so a running app can never drift from what it was
  // actually launched with.
  //
  // Defaults to 'production' when the define is omitted — matching this
  // constant's own PRE-EXISTING hardcoded behavior exactly (it was always
  // `zsifthqgcuyjoybekarg`), so a plain `flutter run` with no flag is
  // still safe and can never accidentally target staging by omission.
  //
  // Built specifically because of a real incident: Amr deployed every
  // migration/Edge Function and set `is_platform_admin` on STAGING, then
  // tried logging into the Dashboard — which was silently still pointed
  // at PRODUCTION the whole time, with no indication anywhere in the UI
  // or logs. See `finished_online_migration.md`'s entry for this phase.
  static const String environment = String.fromEnvironment(
    'SUPABASE_ENV',
    defaultValue: 'production',
  );

  static const bool isStaging = environment == 'staging';

  static const _stagingUrl = 'https://yrtkohwkbpzxmgxkqtqj.supabase.co';
  static const _productionUrl = 'https://zsifthqgcuyjoybekarg.supabase.co';

  static const _stagingAnonKey =
      'sb_publishable_xq9Q4VEFIY1MDZ9Av3-mYg_TtEfiZyv';

  static const _productionAnonKey =
      'sb_publishable_s8xB5WGzmuemeZvrv_hPvg_RhmiCqna';

  static const supabaseUrl = isStaging ? _stagingUrl : _productionUrl;
  static const supabaseAnonKey = isStaging
      ? _stagingAnonKey
      : _productionAnonKey;

  static const generateKeyUrl = '$supabaseUrl/functions/v1/generate_key';

  // plan_online_migration.md P5 — the admin-gateway Edge Function. Every
  // call must carry the CURRENT signed-in platform admin's own access
  // token as the Authorization header (see AdminGatewayService); this URL
  // alone grants nothing.
  static const adminGatewayUrl = '$supabaseUrl/functions/v1/admin-gateway';

  // plan_online_migration.md P8 — a STANDALONE Edge Function, not an
  // admin-gateway action (D-8: its own file, own URL, own request shape;
  // the Dashboard is its only caller). Same auth contract as
  // admin-gateway (verifyPlatformAdminCaller) — called via
  // AdminGatewayService.callFunction(), not .call().
  static const tenantProvisionUrl =
      '$supabaseUrl/functions/v1/tenant-provision';

  // plan_online_migration.md P25 Part A — another standalone Edge
  // Function (same reasoning as tenantProvisionUrl above), called via
  // AdminGatewayService.callFunction().
  static const upgradeLegacyLicenseUrl =
      '$supabaseUrl/functions/v1/upgrade-legacy-license';
}
