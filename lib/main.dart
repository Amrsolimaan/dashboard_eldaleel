import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'core/constants/api_constants.dart';
import 'core/theme/app_theme.dart';
import 'features/auth/admin_auth_cubit.dart';
import 'features/auth/admin_auth_screen.dart';
import 'features/home/home_screen.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Unmissable startup indicator — plan_online_migration.md §0.3. The
  // very first thing this app does, before even Supabase.initialize(), so
  // the environment is known from the console even if initialization
  // itself fails.
  print(
    ApiConstants.isStaging
        ? '=== SUPABASE ENVIRONMENT: STAGING (yrtkohwkbpzxmgxkqtqj) ==='
        : '=== SUPABASE ENVIRONMENT: PRODUCTION (zsifthqgcuyjoybekarg) ===',
  );

  // Session persistence is ON by default (SharedPreferences on Android /
  // iOS / Windows / macOS / Linux, localStorage on web) together with
  // auto-refresh. Both are spelled out here so nobody turns them off by
  // accident: they are what keeps the admin signed in across app restarts.
  // This call only returns once the saved session (if any) has been loaded
  // into `auth.currentSession` — AdminAuthCubit relies on that.
  await Supabase.initialize(
    url: ApiConstants.supabaseUrl,
    publishableKey: ApiConstants.supabaseAnonKey,
    authOptions: const FlutterAuthClientOptions(
      persistSession: true,
      autoRefreshToken: true,
    ),
  );

  runApp(const AdminApp());
}

class AdminApp extends StatelessWidget {
  const AdminApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: ApiConstants.isStaging
          ? 'El-Daleel Admin [STAGING]'
          : 'El-Daleel Admin',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      locale: const Locale('ar'),
      builder: (context, child) => Directionality(
        textDirection: TextDirection.rtl,
        // The environment banner is inserted HERE, at the MaterialApp
        // builder level, rather than edited into admin_auth_screen.dart
        // and home_screen.dart separately — it then applies to EVERY
        // screen this app ever shows (the login screen included, before
        // any credentials are entered) from one single insertion point,
        // with no risk of the two per-screen copies ever drifting apart.
        child: Column(
          children: [
            const _EnvironmentBanner(),
            Expanded(child: child!),
          ],
        ),
      ),
      home: BlocProvider(
        create: (_) => AdminAuthCubit(),
        child: BlocBuilder<AdminAuthCubit, bool>(
          builder: (context, isAuthenticated) {
            if (isAuthenticated) return const HomeScreen();
            return const AdminAuthScreen();
          },
        ),
      ),
    );
  }
}

/// plan_online_migration.md §0.3 — a persistent, impossible-to-miss strip
/// naming the active Supabase environment, shown ABOVE every screen this
/// app renders (see [AdminApp]'s own `builder`). Deliberately invisible
/// for production (`SizedBox.shrink()`) — matching today's existing,
/// silent behavior exactly for the common case — and only ever appears
/// for staging, in an unmissable color, specifically so a mistaken
/// staging login attempt is caught on sight, on the login screen itself,
/// before a single credential is typed.
class _EnvironmentBanner extends StatelessWidget {
  const _EnvironmentBanner();

  @override
  Widget build(BuildContext context) {
    if (!ApiConstants.isStaging) return const SizedBox.shrink();
    return Container(
      width: double.infinity,
      color: Colors.orange.shade800,
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: const Text(
        '⚠️ بيئة تجريبية (STAGING) — yrtkohwkbpzxmgxkqtqj — ليست بيانات حقيقية',
        textAlign: TextAlign.center,
        style: TextStyle(
          color: Colors.white,
          fontWeight: FontWeight.w700,
          fontSize: 12,
        ),
      ),
    );
  }
}
