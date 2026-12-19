import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';

import '../constants/api_constants.dart';
import '../constants/entitlement_keys.dart';

/// Thrown when `admin-gateway` rejects a call with 401 — no session at
/// all, or the server itself rejected the token (expired/garbage/anon
/// key passed as a bearer token). Never thrown for a merely-missing
/// `is_platform_admin` claim; see [AdminGatewayForbiddenException] for
/// that.
class AdminGatewayUnauthorizedException implements Exception {
  const AdminGatewayUnauthorizedException();
}

/// Thrown when `admin-gateway` rejects a call with 403 — a real, valid
/// session whose `app_metadata.is_platform_admin` is not `true`. This is
/// the exact scenario `finished_online_migration.md`'s Phase 16 (P4)
/// flagged as still-pending (Amr's manual `app_metadata` step) — a real,
/// currently-live possibility, not a hypothetical.
class AdminGatewayForbiddenException implements Exception {
  const AdminGatewayForbiddenException();
}

/// Thrown for any other `admin-gateway` failure: no network, a non-2xx
/// status other than 401/403, or `{success: false, error}` in an
/// otherwise-200 body.
class AdminGatewayException implements Exception {
  final String message;

  /// The full decoded response body, when there was one (absent for a
  /// connection failure or an undecodable response). Lets a caller read
  /// action-specific extra fields on a structured error — e.g. P7's
  /// `entitlements.update` action returns `current_version` alongside
  /// `error: "VERSION_CONFLICT"` — without a bespoke exception subtype per
  /// action.
  final Map<String, dynamic>? body;

  const AdminGatewayException(this.message, [this.body]);

  @override
  String toString() => message;
}

/// Thin client for the Dashboard's admin-only Edge Functions
/// (plan_online_migration.md P5/P6/P7/P8) — everything that verifies the
/// caller via `verifyPlatformAdminCaller` (P5's `_shared/admin_auth.ts`)
/// goes through this one client instead of a direct PostgREST call with
/// the anon key. Lives under `core/` rather than a single feature's
/// `data/` folder because it's cross-feature by design: **P6** was its
/// first caller (`licenses_service.dart`), **P7** its second
/// (`tenant_entitlements_service.dart`), **P8** its third
/// (`tenant_provision_service.dart`), and **P22/P23** are each expected
/// to add more callers as their own gateway actions land.
///
/// Two distinct call shapes, both sharing the SAME auth/401/403/decode
/// logic via the private [_post] helper:
/// - [call] — the `admin-gateway` action-dispatch endpoint (P5/P6/P7):
///   `POST {action, payload}` to one fixed URL.
/// - [callFunction] — any OTHER standalone Edge Function that also
///   verifies the caller via `verifyPlatformAdminCaller` but is NOT an
///   `admin-gateway` action (P8's own `tenant-provision`, per D-8/P8's
///   own plan text: "its source lives in the POS project ... even though
///   the Dashboard is its only caller" — its own file, own URL, own
///   request shape, not `{action, payload}`). Added this phase rather
///   than assumed: `admin-gateway`'s fixed URL can't serve a genuinely
///   different Edge Function, so [call]'s own body was generalized into
///   [_post] instead of duplicating its auth/error handling in a second
///   file.
class AdminGatewayService {
  AdminGatewayService._();

  static final instance = AdminGatewayService._();

  /// Monotonic id so every request/response pair can be correlated in
  /// the console even when several admin actions overlap. Only used as
  /// a log tag — never sent to the server.
  static int _logSeq = 0;

  /// Test-only HTTP hook so unit tests can assert exact outbound payloads and
  /// simulate HTTP 409 responses (`SCHEMA_DOWNGRADE_REJECTED` / CAS conflicts)
  /// without a live Supabase session.
  @visibleForTesting
  Future<http.Response> Function(
    String url,
    Map<String, dynamic> body,
  )? httpPostOverrideForTest;

  SupabaseClient get _auth => Supabase.instance.client;

  /// Posts `{action, payload}` to `admin-gateway`. See [_post] for the
  /// shared auth/401/403/decode behaviour.
  Future<Map<String, dynamic>> call(
    String action, [
    Map<String, dynamic> payload = const {},
  ]) {
    return _post(ApiConstants.adminGatewayUrl, {
      'action': action,
      'payload': payload,
    });
  }

  /// Posts [body] to a DIFFERENT admin-only Edge Function at [url] (not
  /// `admin-gateway`) — same caller-token header, same 401/403/decode
  /// behaviour as [call], since every such function shares the identical
  /// `verifyPlatformAdminCaller` boundary. [body] is that function's own
  /// top-level request shape, not wrapped in `{action, payload}`.
  Future<Map<String, dynamic>> callFunction(
    String url,
    Map<String, dynamic> body,
  ) {
    return _post(url, body);
  }

  /// Shared implementation: carries the CURRENT signed-in admin's own
  /// access token — never a hardcoded secret, never the anon key alone as
  /// the caller's identity. The target function verifies this token
  /// server-side (P5's `verifyPlatformAdminCaller`) and rejects with
  /// 401/403 before touching any data, so this header is the actual
  /// security boundary, not a convenience.
  ///
  /// Session handling: the token comes from `auth.getSession()` (refreshed
  /// first if expired). A 401 triggers exactly one forced refresh + retry;
  /// only a 401 on that fresh token signs the admin out, which
  /// `AdminAuthCubit` (listening to `onAuthStateChange`) turns into the
  /// login screen. Transient refresh failures (offline) never sign out —
  /// they surface as `CONNECTION_ERROR` and the saved session is kept.
  ///
  /// Returns the decoded `{success: true, ...}` body on success. Throws
  /// [AdminGatewayUnauthorizedException], [AdminGatewayForbiddenException]
  /// or [AdminGatewayException] otherwise — callers decide how to surface
  /// each to the user.
  Future<Map<String, dynamic>> _post(
    String url,
    Map<String, dynamic> body,
  ) async {
    final callId = ++_logSeq;
    const tag = '[ADMIN_GW]';
    final startedAt = DateTime.now();
    debugPrint(
      '$tag #$callId ──▶ POST $url\n'
      '$tag #$callId env=${ApiConstants.environment} url=${ApiConstants.supabaseUrl}\n'
      '$tag #$callId requestBody=${_truncate(jsonEncode(body), 2000)}',
    );

    final override = httpPostOverrideForTest;
    if (override != null) {
      final response = await override(url, body);
      return _decodeResponse(response, callId, tag, startedAt);
    }

    // 1) A token that is GUARANTEED valid right now. `getSession()` (unlike
    //    the synchronous `currentSession`) refreshes an expired access
    //    token first, sharing one in-flight refresh with GoTrue's own
    //    background recovery. Without this, the first call after reopening
    //    the app (> 1h since last use) sent the expired restored token,
    //    got a 401 and force-signed the admin out — i.e. "I have to log in
    //    every time I open the app".
    var token = await _validAccessToken(callId, tag);

    // 2) Send. On a 401 the server rejected the token BEFORE touching any
    //    data (verifyPlatformAdminCaller runs first), so one retry with a
    //    freshly refreshed token is safe even for non-idempotent actions.
    //    This covers a token revoked/rotated server-side or device clock
    //    skew, without bouncing the admin to the login screen.
    var response = await _send(url, body, token, callId, tag, startedAt);
    if (response.statusCode == 401) {
      debugPrint(
        '$tag #$callId 401 with current token — forcing one refresh + retry. '
        'RawBody=${_truncate(response.body, 1000)}',
      );
      token = await _forceRefreshedAccessToken(callId, tag);
      response = await _send(url, body, token, callId, tag, startedAt);
    }

    // 3) Still 401 with a token GoTrue just minted → the session really is
    //    dead server-side. Only now sign out (AdminAuthCubit's listener
    //    swaps HomeScreen for AdminAuthScreen).
    if (response.statusCode == 401) {
      debugPrint(
        '$tag #$callId ✖ 401 UNAUTHORIZED even after refresh. '
        'RawBody=${_truncate(response.body, 1000)} — '
        'signing out + throwing AdminGatewayUnauthorizedException.',
      );
      await _auth.auth.signOut();
      throw const AdminGatewayUnauthorizedException();
    }
    if (response.statusCode == 403) {
      debugPrint(
        '$tag #$callId ✖ 403 FORBIDDEN — valid session but '
        'app_metadata.is_platform_admin != true. '
        'RawBody=${_truncate(response.body, 1000)} — '
        'throwing AdminGatewayForbiddenException.',
      );
      throw const AdminGatewayForbiddenException();
    }

    return _decodeResponse(response, callId, tag, startedAt);
  }

  Map<String, dynamic> _decodeResponse(
    http.Response response,
    int callId,
    String tag,
    DateTime startedAt,
  ) {
    Map<String, dynamic> decoded;
    try {
      decoded = jsonDecode(response.body) as Map<String, dynamic>;
      debugPrint(
        '$tag #$callId decoded JSON keys=${decoded.keys.toList()} '
        'success=${decoded['success']} error=${decoded['error']} '
        'fullBody=${_truncate(response.body, 4000)}',
      );
    } catch (_) {
      debugPrint(
        '$tag #$callId ✖ UNDECODABLE body (status=${response.statusCode}, '
        'len=${response.body.length}): ${_truncate(response.body, 2000)} — '
        'throwing INVALID_RESPONSE.',
      );
      throw AdminGatewayException('INVALID_RESPONSE_${response.statusCode}');
    }

    if (response.statusCode != 200 || decoded['success'] != true) {
      final err = (decoded['error'] as String?) ?? 'SERVER_ERROR';
      final errCode = decoded['error_code'] as String?;
      if (response.statusCode == 409 &&
          (err == schemaDowngradeErrorCode ||
              errCode == schemaDowngradeErrorCode)) {
        debugPrint(
          '$tag #$callId ✖ 409 $schemaDowngradeErrorCode — '
          'stored=${decoded['stored_schema_version']} '
          'writer=${decoded['writer_schema_version']} (no auto-retry).',
        );
        throw SchemaDowngradeRejectedException.fromResponseBody(decoded);
      }
      final extraKeys =
          decoded.keys.where((k) => k != 'success' && k != 'error').toList();
      debugPrint(
        '$tag #$callId ✖ SERVER REPORTED FAILURE: status=${response.statusCode} '
        'error=$err extraKeys=$extraKeys '
        'extraPayload=${_truncate(jsonEncode(Map.fromEntries(decoded.entries.where((e) => e.key != 'success' && e.key != 'error'))), 4000)} '
        '(elapsed=${DateTime.now().difference(startedAt).inMilliseconds}ms)',
      );
      throw AdminGatewayException(err, decoded);
    }
    debugPrint(
      '$tag #$callId ✔ SUCCESS (elapsed=${DateTime.now().difference(startedAt).inMilliseconds}ms) '
      'responseKeys=${decoded.keys.toList()}',
    );
    return decoded;
  }

  /// Returns a currently-valid access token, refreshing first if needed.
  ///
  /// Never signs out on its own. If the refresh token itself is invalid or
  /// revoked, GoTrue has ALREADY removed the session and emitted
  /// `signedOut` (so `currentSession` is null) → unauthorized. Any other
  /// failure (offline, timeout, 5xx) is transient: the saved session is
  /// kept and the caller just sees a connection error.
  Future<String> _validAccessToken(int callId, String tag) async {
    final Session? session;
    try {
      session = await _auth.auth.getSession();
    } catch (e) {
      return _onRefreshFailure(e, callId, tag);
    }
    if (session == null) {
      debugPrint('$tag #$callId ✖ ABORT: no local Supabase session.');
      throw const AdminGatewayUnauthorizedException();
    }
    _logSession(session, callId, tag);
    return session.accessToken;
  }

  /// Forces a refresh regardless of local expiry (used after a 401).
  Future<String> _forceRefreshedAccessToken(int callId, String tag) async {
    try {
      final session = (await _auth.auth.refreshSession()).session;
      if (session == null) throw const AdminGatewayUnauthorizedException();
      _logSession(session, callId, tag);
      return session.accessToken;
    } on AdminGatewayUnauthorizedException {
      rethrow;
    } catch (e) {
      return _onRefreshFailure(e, callId, tag);
    }
  }

  Never _onRefreshFailure(Object error, int callId, String tag) {
    if (_auth.auth.currentSession == null) {
      debugPrint(
        '$tag #$callId ✖ refresh rejected, session ended by GoTrue: $error',
      );
      throw const AdminGatewayUnauthorizedException();
    }
    debugPrint(
      '$tag #$callId ✖ transient refresh failure, session KEPT: $error',
    );
    throw const AdminGatewayException('CONNECTION_ERROR');
  }

  void _logSession(Session session, int callId, String tag) {
    final token = session.accessToken;
    final tokenPrefix = token.length > 12 ? token.substring(0, 12) : token;
    debugPrint(
      '$tag #$callId auth: userId=${session.user.id} '
      'email=${session.user.email ?? '<no-email>'} '
      'tokenLen=${token.length} tokenPrefix=$tokenPrefix… '
      'expiresAt=${session.expiresAt} '
      'isExpired=${session.isExpired}',
    );
  }

  Future<http.Response> _send(
    String url,
    Map<String, dynamic> body,
    String token,
    int callId,
    String tag,
    DateTime startedAt,
  ) async {
    try {
      debugPrint('$tag #$callId … sending HTTP POST (timeout=15s) …');
      final response = await http
          .post(
            Uri.parse(url),
            headers: {
              'Content-Type': 'application/json',
              'apikey': ApiConstants.supabaseAnonKey,
              'Authorization': 'Bearer $token',
            },
            body: jsonEncode(body),
          )
          .timeout(const Duration(seconds: 15));
      debugPrint(
        '$tag #$callId ◀── HTTP ${response.statusCode} '
        '(elapsed=${DateTime.now().difference(startedAt).inMilliseconds}ms, '
        'bodyLen=${response.body.length})',
      );
      return response;
    } catch (e, stack) {
      debugPrint(
        '$tag #$callId ✖ TRANSPORT FAILURE after '
        '${DateTime.now().difference(startedAt).inMilliseconds}ms: '
        '${e.runtimeType}: $e\n'
        '$tag #$callId stack: $stack',
      );
      throw const AdminGatewayException('CONNECTION_ERROR');
    }
  }

  /// Console-safe truncation: keeps massive Edge Function payloads from
  /// flooding the debug console while preserving the head (where the
  /// error/ids live) plus the true length for correlation.
  static String _truncate(String s, int max) {
    if (s.length <= max) return s;
    return '${s.substring(0, max)}…<truncated totalLen=${s.length}>';
  }
}
