import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/constants/api_constants.dart';

/// Gates the Dashboard on a real Supabase Auth session that additionally
/// carries `app_metadata.is_platform_admin == true`.
///
/// This cubit only ever CHECKS that claim — it has no way to set it. GoTrue
/// restricts writing `app_metadata` to the Auth Admin API / service role, so
/// the claim must be set once, out of band, by Amr (see
/// `finished_online_migration.md`'s entry for this phase for the exact
/// manual step).
class AdminAuthCubit extends Cubit<bool> {
  /// Seeded SYNCHRONOUSLY from the session GoTrue already restored from
  /// local storage. `await Supabase.initialize()` (see `main()`) only
  /// returns after `SupabaseAuth.initialize()` has loaded the persisted
  /// session into `currentSession` via `setInitialSession`, so by the time
  /// this cubit exists the saved login is already known — no async
  /// "check saved auth" step, no login-screen flash, no race with the
  /// stream's first event.
  ///
  /// The restored session may carry an EXPIRED access token (app reopened
  /// more than an hour after last use). That is intentional and fine: the
  /// refresh token is what keeps the admin signed in, GoTrue refreshes it
  /// in the background (`recoverSession`), and `AdminGatewayService` waits
  /// for a valid token via `auth.getSession()` before every call.
  AdminAuthCubit()
      : super(_isAuthorizedSession(
          Supabase.instance.client.auth.currentSession,
        )) {
    _authSubscription = _client.auth.onAuthStateChange.listen(
      (data) => emit(_isAuthorizedSession(data.session)),
      // GoTrue reports RETRYABLE failures (offline, timeout, 5xx during a
      // token refresh) as stream errors while KEEPING the session. Those
      // must never log the admin out, so the current state is kept as-is.
      // A genuinely dead session (revoked / invalid refresh token) arrives
      // as a normal `signedOut` event with a null session instead.
      onError: (Object error, StackTrace stackTrace) {
        debugPrint('[AUTH] transient auth stream error (session kept): $error');
      },
    );
  }

  static const _isPlatformAdminClaim = 'is_platform_admin';

  SupabaseClient get _client => Supabase.instance.client;
  late final StreamSubscription<AuthState> _authSubscription;

  static bool _isAuthorizedSession(Session? session) {
    return session?.user.appMetadata[_isPlatformAdminClaim] == true;
  }

  Future<bool> login(String email, String password) async {
    try {
      // TEMPORARY DEBUG LOGGING — added to diagnose a live login failure.
      // Remove once diagnosed (or gate behind a debug flag) — must not
      // ship in a real build.
      print('[LOGIN DEBUG] Target Supabase URL: ${ApiConstants.supabaseUrl}');
      print(
        '[PWD DEBUG] email="$email" (len=${email.length}) '
        'password length=${password.length}, '
        'first=${password.isNotEmpty ? password.codeUnitAt(0) : null}, '
        'last=${password.isNotEmpty ? password.codeUnitAt(password.length - 1) : null}',
      );
      final response = await _client.auth.signInWithPassword(
        email: email,
        password: password,
      );
      if (!_isAuthorizedSession(response.session)) {
        // Real credentials, but not a platform admin — don't leave a
        // signed-in GoTrue session sitting around for a non-admin account.
        await _client.auth.signOut();
        return false;
      }
      return true;
    } on AuthException catch (e) {
      // TEMPORARY DEBUG LOGGING — see the note above. Prints the RAW
      // exception before this method genericizes it into the UI's
      // "بيانات الدخول غير صحيحة" message (deliberate, per this phase's own
      // original design — GoTrue doesn't distinguish unknown-email from
      // wrong-password at the UI level). The raw object still carries more
      // detail (e.g. "Invalid login credentials" vs. a network/DNS-level
      // failure vs. a different status code) that this print surfaces
      // without changing what the UI itself shows.
      print(
        '[LOGIN DEBUG] Raw auth exception: runtimeType=${e.runtimeType}, '
        'message=${e.message}, statusCode=${e.statusCode}, code=${e.code}',
      );
      return false;
    }
  }

  Future<void> logout() async {
    await _client.auth.signOut();
  }

  @override
  Future<void> close() {
    _authSubscription.cancel();
    return super.close();
  }
}
