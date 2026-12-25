import 'package:flutter/foundation.dart';

import '../../../core/constants/entitlement_keys.dart';
import '../../../core/models/license_model.dart';
import '../../../core/services/admin_gateway_service.dart';
import '../../../core/utils/phone_validator.dart';

class LicensesService {
  LicensesService._();

  static final instance = LicensesService._();

  /// plan_online_migration.md P5's `licenses.list` action, via
  /// `admin-gateway` (P6 — repointed from a direct `.from('licenses')`
  /// PostgREST call).
  Future<List<LicenseModel>> getLicenses() async {
    final response = await AdminGatewayService.instance.call('licenses.list');
    final data = response['data'] as List;
    return data
        .map((row) => LicenseModel.fromJson(row as Map<String, dynamic>))
        .toList();
  }

  /// P5's `licenses.revoke` action, via `admin-gateway` (P6).
  Future<void> revokeLicense(String licenseId) async {
    await AdminGatewayService.instance.call('licenses.revoke', {
      'licenseId': licenseId,
    });
  }

  /// `licenses.linkReplacement` via `admin-gateway`: marks [newLicenseId] as
  /// the replacement of the REVOKED [oldLicenseId] so the new license sees
  /// the old one's cloud backups. Throws [AdminGatewayException] whose
  /// message is the server validation code (see [replacementErrorMessage]).
  /// Returns the non-blocking `warnings` codes (customer data differs).
  Future<List<String>> linkReplacement({
    required String newLicenseId,
    required String oldLicenseId,
  }) async {
    final response = await AdminGatewayService.instance.call(
      'licenses.linkReplacement',
      {'newLicenseId': newLicenseId, 'oldLicenseId': oldLicenseId},
    );
    return (response['warnings'] as List?)?.whereType<String>().toList() ??
        const [];
  }

  /// `backups.resetFolder` via `admin-gateway`: deletes ONLY this license's
  /// own Google-Drive folder row (backup records are kept), so the customer's
  /// app creates/reconnects a folder on its next connect.
  ///
  /// When the license has no folder of its own but inherits an earlier
  /// license's folder, the server answers `NO_FOLDER_ROW` with an
  /// `inheritedFrom` object (in [AdminGatewayException.body]); calling again
  /// with [resetInherited] `true` removes ONLY that earlier license's folder
  /// row (never any backup record).
  Future<void> resetBackupFolder(
    String licenseId, {
    bool resetInherited = false,
  }) async {
    await AdminGatewayService.instance.call('backups.resetFolder', {
      'licenseId': licenseId,
      if (resetInherited) 'resetInherited': true,
    });
  }

  /// `licenses.unlinkReplacement` via `admin-gateway`: removes the
  /// replacement link of [newLicenseId] (the old license is named too, so
  /// the server refuses if a different pair is linked).
  Future<void> unlinkReplacement({
    required String newLicenseId,
    required String oldLicenseId,
  }) async {
    await AdminGatewayService.instance.call('licenses.unlinkReplacement', {
      'newLicenseId': newLicenseId,
      'oldLicenseId': oldLicenseId,
    });
  }

  /// Writes the entitlement block for [licenseId] and bumps
  /// `permissions_version` exactly once (previous + 1, or 1 for a legacy
  /// row at 0). Also sets `permissions_updated_at` to now.
  ///
  /// Concurrency-safe: the version bump is applied with an optimistic
  /// conditional UPDATE (`WHERE ... permissions_version = <read value>`), so
  /// it succeeds only when the expected version is still current. A
  /// conflicting modification is retried against a fresh read a bounded
  /// number of times; if it keeps losing the race it throws
  /// [PermissionsConcurrencyException] instead of silently overwriting.
  ///
  /// Validates every key against the catalog and rejects unknown keys.
  /// Returns the new `permissions_version`.
  Future<int> updatePermissions({
    required String licenseId,
    required List<String> grantedKeys,
    int? maxKdsScreens,
  }) async {
    final invalid = findInvalidEntitlementKeys(grantedKeys);
    if (invalid.isNotEmpty) {
      throw ArgumentError(
        'Keys not in entitlement catalog: ${invalid.join(', ')}',
      );
    }

    // Phase 8S: the read + optimistic conditional update (3 attempts) now run
    // server-side in `licenses.updatePermissions` (admin-gateway), so this
    // app no longer touches the `licenses` table directly.
    try {
      final response = await AdminGatewayService.instance.call(
        'licenses.updatePermissions',
        {
          'licenseId': licenseId,
          'grantedKeys': grantedKeys,
          // plan_kds.md DA-6: the catalog these keys were picked from; the
          // server stores it as the block's `schema_version`.
          'schemaVersion': entitlementSchemaVersion,
          if (maxKdsScreens != null) 'maxKdsScreens': maxKdsScreens,
        },
      );
      return ((response['data'] as Map)['permissionsVersion'] as num).toInt();
    } on SchemaDowngradeRejectedException {
      // Never auto-retry a schema downgrade rejection.
      rethrow;
    } on AdminGatewayException catch (e) {
      if (e.message == schemaDowngradeErrorCode ||
          e.body?['error_code'] == schemaDowngradeErrorCode) {
        throw SchemaDowngradeRejectedException.fromResponseBody(e.body);
      }
      // Fail-closed with ZERO retry on 400 (INVALID_ENTITLEMENT_KEYS /
      // UNSUPPORTED_KEYS_FOR_SCHEMA) and 409 CLIENT_COVERAGE_GATE_LOCKED.
      if (e.message == invalidEntitlementKeysErrorCode ||
          e.message == unsupportedKeysForSchemaErrorCode ||
          e.message == clientCoverageGateLockedErrorCode ||
          e.body?['error_code'] == invalidEntitlementKeysErrorCode ||
          e.body?['error_code'] == unsupportedKeysForSchemaErrorCode ||
          e.body?['error_code'] == clientCoverageGateLockedErrorCode) {
        rethrow;
      }
      if (e.message == 'PERMISSIONS_CONFLICT') {
        throw const PermissionsConcurrencyException(
          'Permissions for this license were modified concurrently; '
          'the entitlement update was not applied. Please retry.',
        );
      }
      rethrow;
    }
  }

  /// Phase 2 (SEC-OFF-03): updates ONLY `max_kds_screens` on a legacy license
  /// via `admin-gateway`'s `licenses.updateMaxKdsScreens` action.
  Future<int> updateMaxKdsScreens({
    required String licenseId,
    required int maxKdsScreens,
  }) async {
    final response = await AdminGatewayService.instance.call(
      'licenses.updateMaxKdsScreens',
      {
        'licenseId': licenseId,
        'maxKdsScreens': maxKdsScreens,
      },
    );
    return ((response['data'] as Map)['maxKdsScreens'] as num).toInt();
  }

  /// Makes a legacy license (version 0 / NULL permissions) explicitly
  /// granted the full catalog at `permissions_version = 1`.
  Future<int> makePermissionsExplicit(String licenseId) {
    return updatePermissions(
      licenseId: licenseId,
      grantedKeys: allEntitlementKeys,
    );
  }

  /// Ensures [licenseId] carries an explicit entitlement block.
  ///
  /// Issuance fallback (Flow B): if the server already stored the block at
  /// issuance (Flow A) this is a no-op; otherwise the Dashboard writes it
  /// directly (previous version 0 → 1). Prevents a double version bump.
  /// Returns true when an explicit block is in place afterwards.
  Future<bool> ensurePermissionsStored({
    required String licenseId,
    required List<String> grantedKeys,
  }) async {
    // Phase 8S: server-side `licenses.ensurePermissionsStored` (no-op when an
    // explicit block already exists, otherwise writes it).
    try {
      await AdminGatewayService.instance.call(
        'licenses.ensurePermissionsStored',
        {
          'licenseId': licenseId,
          'grantedKeys': grantedKeys,
          'schemaVersion': entitlementSchemaVersion,
        },
      );
      return true;
    } on SchemaDowngradeRejectedException {
      // Never auto-retry a schema downgrade rejection.
      rethrow;
    } on AdminGatewayException catch (e) {
      if (e.message == schemaDowngradeErrorCode ||
          e.body?['error_code'] == schemaDowngradeErrorCode) {
        throw SchemaDowngradeRejectedException.fromResponseBody(e.body);
      }
      // Fail-closed with ZERO retry on 400 (INVALID_ENTITLEMENT_KEYS /
      // UNSUPPORTED_KEYS_FOR_SCHEMA) and 409 CLIENT_COVERAGE_GATE_LOCKED.
      if (e.message == invalidEntitlementKeysErrorCode ||
          e.message == unsupportedKeysForSchemaErrorCode ||
          e.message == clientCoverageGateLockedErrorCode ||
          e.body?['error_code'] == invalidEntitlementKeysErrorCode ||
          e.body?['error_code'] == unsupportedKeysForSchemaErrorCode ||
          e.body?['error_code'] == clientCoverageGateLockedErrorCode) {
        rethrow;
      }
      if (e.message == 'PERMISSIONS_CONFLICT') {
        throw const PermissionsConcurrencyException(
          'Permissions for this license were modified concurrently; '
          'the entitlement update was not applied. Please retry.',
        );
      }
      rethrow;
    }
  }

  /// P5's `licenses.reset` action, via `admin-gateway` (P6).
  Future<void> resetLicense(String licenseId) async {
    await AdminGatewayService.instance.call('licenses.reset', {
      'licenseId': licenseId,
    });
  }

  /// P5's `licenses.delete` action, via `admin-gateway` (P6). Deliberately
  /// distinct from [deleteCustomer]'s own cascading delete below, which
  /// stays on PostgREST-direct — see that method's own doc comment.
  Future<void> deleteLicense(String licenseId) async {
    await AdminGatewayService.instance.call('licenses.delete', {
      'licenseId': licenseId,
    });
  }

  /// P23's `licenses.setRevocation` action, via `admin-gateway`. **Fully
  /// independent of [revokeLicense]/[resetLicense]** — confirmed by
  /// checking `admin-gateway/index.ts` directly before adding this:
  /// `licenses.revoke` only ever writes `status`, never this trio.
  /// Configuring the mode/message/contact here takes effect the next time
  /// `status` is (or already is) `'REVOKED'` — no version check, per
  /// `admin-gateway/index.ts`'s own P23 header note (no existing version
  /// column is scoped to this trio, and this is an inherently rare,
  /// single-actor action).
  Future<void> setRevocation({
    required String licenseId,
    required String mode,
    String? message,
    String? supportContact,
  }) async {
    await AdminGatewayService.instance.call('licenses.setRevocation', {
      'licenseId': licenseId,
      'revocationMode': mode,
      'revocationMessage': message,
      'supportContact': supportContact,
    });
  }

  /// **Stays on PostgREST-direct — not repointed by P6.** `admin-gateway`
  /// (P5) has no action for this: it needs `phone_validator.dart`'s
  /// validation, which is Dart-only and wasn't re-derived for the Deno
  /// side in P5. See `finished_online_migration.md`'s Phase 17 §4A.
  Future<void> updateCustomer({
    required String licenseId,
    String? customerName,
    String? customerEmail,
    String? customerPhone,
  }) async {
    final updates = <String, dynamic>{};
    // Use empty string to clear field (store NULL)
    if (customerName != null) {
      final trimmed = customerName.trim();
      updates['customer_name'] = trimmed.isEmpty ? null : trimmed;
    }
    if (customerEmail != null) {
      final trimmed = customerEmail.trim();
      updates['customer_email'] = trimmed.isEmpty ? null : trimmed;
    }
    if (customerPhone != null) {
      final trimmed = customerPhone.trim();
      if (trimmed.isEmpty) {
        updates['customer_phone'] = null;
      } else {
        final err = validatePhone(trimmed, required: true);
        if (err != null) throw ArgumentError(err);
        updates['customer_phone'] = normalizePhone(trimmed);
      }
    }
    if (updates.isEmpty) return;
    // Phase 8S: `licenses.updateCustomer` via admin-gateway (a null value
    // clears the column, same as before). Validation/normalisation of the
    // phone above stays here; the server re-checks the shape.
    await AdminGatewayService.instance.call('licenses.updateCustomer', {
      'licenseId': licenseId,
      ...updates.map(
        (column, value) => MapEntry(switch (column) {
          'customer_name' => 'customerName',
          'customer_email' => 'customerEmail',
          _ => 'customerPhone',
        }, value),
      ),
    });
  }

  /// Updates the expiry for a license, via `admin-gateway`'s
  /// `licenses.updateExpiry` action (P5/P6).
  ///
  /// - `expiresAt == null` => lifetime (NULL in DB)
  /// - otherwise the exact UTC timestamp is stored.
  /// Does NOT touch status/hw_fingerprint/permissions — no re-activation needed.
  /// The POS client picks the new value on its next online `/check`.
  Future<void> updateExpiry({
    required String licenseId,
    required DateTime? expiresAt,
  }) async {
    await AdminGatewayService.instance.call('licenses.updateExpiry', {
      'licenseId': licenseId,
      'expiresAt': expiresAt?.toUtc().toIso8601String(),
    });
  }

  /// Convenience: set expiry by duration from now.
  /// `days == null` => lifetime.
  Future<void> updateExpiryByDays({
    required String licenseId,
    required int? days,
  }) async {
    DateTime? expiresAt;
    if (days != null) {
      expiresAt = DateTime.now().toUtc().add(Duration(days: days));
    }
    await updateExpiry(licenseId: licenseId, expiresAt: expiresAt);
  }

  /// **Stays on PostgREST-direct — not repointed by P6.** A cascading
  /// delete across `backup_records`/`activation_history`/`licenses` is a
  /// delete-*workflow* decision, not pure single-table CRUD; `admin-gateway`
  /// (P5) has no action for it. See `finished_online_migration.md`'s
  /// Phase 17 §4A. Its final step happens to touch the same `licenses`
  /// table `deleteLicense` does above, but is deliberately left as its own
  /// direct call rather than calling `deleteLicense`/`admin-gateway`
  /// mid-cascade — this method's own transaction shape (backups → history
  /// → license) is unchanged by P6.
  ///
  /// Phase 7B: the backup rows and the final license delete now go through
  /// `admin-gateway` (`backups.deleteForLicense`, `licenses.delete`) so the
  /// anon key no longer needs access to `backup_records`. Before deleting
  /// anything a read-only `licenses.deleteBlockers` check refuses (with the
  /// server's error code, shown as Arabic text by the screen) when the
  /// license is linked to an ONLINE tenant, has a replacement license, or
  /// still has backup rows the admin did not tick for deletion — so a refused
  /// delete leaves everything intact. Links are never removed or nulled.
  /// `activation_history` stays a direct delete (unchanged).
  Future<void> deleteCustomer({
    required String licenseId,
    bool deleteBackupMetadata = false,
  }) async {
    final check = await AdminGatewayService.instance.call(
      'licenses.deleteBlockers',
      {'licenseId': licenseId},
    );
    final blockers = (check['data'] as Map?) ?? const {};
    int n(String key) => (blockers[key] as num?)?.toInt() ?? 0;
    if (n('tenantLinks') > 0) {
      throw const AdminGatewayException('LICENSE_LINKED_TO_TENANT');
    }
    if (n('successors') > 0) {
      throw const AdminGatewayException('LICENSE_HAS_SUCCESSOR');
    }
    if (!deleteBackupMetadata &&
        (n('backupRecords') > 0 || n('driveFolders') > 0)) {
      throw const AdminGatewayException('LICENSE_HAS_BACKUPS');
    }

    // Delete backup metadata if requested
    if (deleteBackupMetadata) {
      await AdminGatewayService.instance.call('backups.deleteForLicense', {
        'licenseId': licenseId,
      });
    }

    // Delete activation history
    await AdminGatewayService.instance.call(
      'licenses.deleteActivationHistory',
      {'licenseId': licenseId},
    );

    // Delete the license (refused with a coded error if still referenced).
    await AdminGatewayService.instance.call('licenses.delete', {
      'licenseId': licenseId,
    });
  }

  /// P5's `licenses.search` action, via `admin-gateway` (P6). **Dead code
  /// as of this phase, confirmed by grep**: `LicensesCubit.search()` does
  /// its own local, in-memory filtering over the already-loaded list and
  /// never calls this method — nothing in the app currently exercises
  /// this path. Repointed anyway for consistency with the other 5 P5
  /// actions (P6's own instruction: repoint every implemented action, not
  /// only the ones a live caller happens to reach) and so it's correct,
  /// not merely present, if something starts calling it later.
  Future<List<LicenseModel>> searchLicenses(String query) async {
    if (query.isEmpty) return getLicenses();

    final response = await AdminGatewayService.instance.call(
      'licenses.search',
      {'query': query},
    );
    final data = response['data'] as List;
    return data
        .map((row) => LicenseModel.fromJson(row as Map<String, dynamic>))
        .toList();
  }

  /// plan_online_migration.md — the shadow-row identification follow-up
  /// Phase 25 (P25 Part C) documented and left unattempted: once [licenseId]
  /// has been upgraded to an ONLINE tenant (via "ترقية العميل لأونلاين"),
  /// its `expires_at` is nulled and it becomes visually indistinguishable
  /// from an ordinary lifetime legacy license in this screen's own list.
  /// This resolves, server-side, whether that's the case and which tenant
  /// it became — [LinkedTenantResult.tenantId] is `null` for the common
  /// case (most licenses were never upgraded), not an error.
  ///
  /// Deliberately ON-DEMAND (called only when the admin explicitly asks,
  /// via a menu action), not automatically for every rendered license row
  /// — see `admin-gateway/index.ts`'s own Phase 35 header note for why a
  /// per-row automatic check (or folding this into `licenses.list`'s own
  /// response) was considered and rejected as bigger scope than this
  /// narrow follow-up.
  Future<LinkedTenantResult> findLinkedTenant(String licenseId) async {
    const tag = '[UPGRADE_FLOW][findLinkedTenant]';
    debugPrint(
      '$tag ──▶ licenseId=$licenseId via admin-gateway/licenses.findLinkedTenant',
    );
    try {
      final response = await AdminGatewayService.instance.call(
        'licenses.findLinkedTenant',
        {'licenseId': licenseId},
      );
      debugPrint(
        '$tag ◀── OK: tenant_id=${response['tenant_id']} '
        'tenant_name=${response['tenant_name']} keys=${response.keys.toList()}',
      );
      final rawCandidates = response['candidates'];
      final candidates = rawCandidates is List
          ? rawCandidates
                .whereType<Map>()
                .map(
                  (row) => LinkedTenantCandidate(
                    tenantId: row['tenant_id'] as String? ?? '',
                    tenantName: row['tenant_name'] as String?,
                    hwFingerprint: row['hw_fingerprint'] as String?,
                  ),
                )
                .where((candidate) => candidate.tenantId.isNotEmpty)
                .toList()
          : const <LinkedTenantCandidate>[];
      return LinkedTenantResult(
        tenantId: response['tenant_id'] as String?,
        tenantName: response['tenant_name'] as String?,
        ambiguous: response['ambiguous'] == true,
        candidates: candidates,
      );
    } catch (e, stack) {
      debugPrint('$tag ✖ FAILED: ${e.runtimeType}: $e\n$tag stack: $stack');
      rethrow;
    }
  }
}

/// Result of [LicensesService.findLinkedTenant] — [tenantId] is `null` when
/// this license was never upgraded (the common case), a real tenant UUID
/// when it was. [ambiguous] means the same ACTIVE device fingerprint exists
/// in more than one tenant: the server returns null link fields plus
/// [candidates] rather than choosing one.
class LinkedTenantResult {
  const LinkedTenantResult({
    required this.tenantId,
    this.tenantName,
    this.ambiguous = false,
    this.candidates = const [],
  });

  final String? tenantId;
  final String? tenantName;
  final bool ambiguous;
  final List<LinkedTenantCandidate> candidates;

  bool get wasUpgraded => tenantId != null;
}

/// One `candidates[]` entry from `licenses.findLinkedTenant` — the matched
/// tenant plus the license `hw_fingerprint` that produced the match.
class LinkedTenantCandidate {
  const LinkedTenantCandidate({
    required this.tenantId,
    this.tenantName,
    this.hwFingerprint,
  });

  final String tenantId;
  final String? tenantName;
  final String? hwFingerprint;
}

/// Arabic message for a replacement-chain validation code returned by
/// `generate_key` (`replacesLicenseId`) or `admin-gateway`
/// (`licenses.linkReplacement` / `licenses.unlinkReplacement`).
String replacementErrorMessage(String? code) {
  switch (code) {
    case 'OLD_LICENSE_NOT_REVOKED':
      return 'الترخيص المراد استبداله غير ملغي — ألغِه أولاً ثم أعد المحاولة';
    case 'OLD_LICENSE_ALREADY_REPLACED':
      return 'هذا الترخيص لديه بديل مرتبط به بالفعل';
    case 'NEW_LICENSE_ALREADY_REPLACES':
      return 'هذا الترخيص مرتبط بالفعل كبديل لترخيص آخر — ألغِ الربط أولاً';
    case 'CYCLE_DETECTED':
      return 'لا يمكن الربط: سيُنشئ حلقة مغلقة بين التراخيص';
    case 'CHAIN_TOO_LONG':
      return 'سلسلة الاستبدال أطول من الحد المسموح (10 تراخيص)';
    case 'CANNOT_REPLACE_SELF':
      return 'لا يمكن ربط الترخيص بنفسه';
    case 'OLD_LICENSE_NOT_FOUND':
    case 'NEW_LICENSE_NOT_FOUND':
      return 'الترخيص غير موجود';
    case 'NOT_LINKED':
      return 'هذا الترخيص غير مرتبط بأي ترخيص سابق';
    case 'LINK_MISMATCH':
      return 'الترخيص مرتبط بترخيص مختلف عن المحدد — حدّث القائمة';
    case 'INVALID_REPLACES_LICENSE_ID':
    case 'INVALID_LICENSE_ID':
      return 'معرّف الترخيص غير صالح';
    case 'CONNECTION_ERROR':
      return 'تعذر الاتصال — تحقق من الإنترنت';
    default:
      return 'تعذر تنفيذ العملية${code == null ? '' : ' ($code)'}';
  }
}

/// Arabic notice for a non-blocking `warnings` code from the server when
/// the old and new license carry different customer data.
String replacementWarningMessage(List<String> warnings) {
  if (warnings.isEmpty) return '';
  final fields = <String>[
    if (warnings.contains('CUSTOMER_NAME_DIFFERS')) 'الاسم',
    if (warnings.contains('CUSTOMER_EMAIL_DIFFERS')) 'البريد الإلكتروني',
    if (warnings.contains('CUSTOMER_PHONE_DIFFERS')) 'رقم الهاتف',
  ];
  if (fields.isEmpty) return 'تنبيه: بيانات العميل تختلف بين الترخيصين';
  return 'تنبيه: ${fields.join(' و')} يختلف بين الترخيص القديم والجديد — '
      'تأكد أنهما لنفس العميل';
}

/// Licenses that can be named as "replaced by" a new key: REVOKED and not
/// yet the predecessor of any other license. Newest first.
List<LicenseModel> replaceableLicenses(List<LicenseModel> all) {
  final hasSuccessor = {
    for (final l in all)
      if (l.replacesLicenseId != null) l.replacesLicenseId!,
  };
  return all.where((l) => l.isRevoked && !hasSuccessor.contains(l.id)).toList()
    ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
}

/// Short human label so Amr can recognise a license: customer name (or
/// phone) plus the first 8 characters of its id (the plaintext key is never
/// stored, only its hash, so there is no key tail to show).
String licenseShortLabel(LicenseModel license) {
  final name = license.customerName?.trim();
  final who = (name != null && name.isNotEmpty)
      ? name
      : (license.customerPhone?.trim().isNotEmpty == true
            ? license.customerPhone!.trim()
            : 'بدون اسم');
  return '$who • ${license.id.substring(0, 8)}';
}

/// Arabic text for the delete-refusal codes `licenses.delete` /
/// `licenses.deleteBlockers` return when something still references the
/// license, or `null` for any other code. Nothing is cascaded or unlinked.
String? licenseDeleteErrorMessage(String? code) {
  switch (code) {
    case 'LICENSE_LINKED_TO_TENANT':
      return 'لا يمكن حذف هذا الترخيص لأنه مرتبط بحساب أونلاين (تمت ترقيته). '
          'لم يتم حذف أي شيء.';
    case 'LICENSE_HAS_SUCCESSOR':
      return 'لا يمكن حذف هذا الترخيص لأن هناك ترخيصاً بديلاً مرتبطاً به. '
          'ألغِ ربط الاستبدال أولاً. لم يتم حذف أي شيء.';
    case 'LICENSE_HAS_BACKUPS':
      return 'لا يمكن حذف هذا الترخيص لوجود نسخ احتياطية مرتبطة به. '
          'استخدم «حذف العميل» مع تحديد حذف بيانات النسخ الاحتياطية.';
    case 'LICENSE_HAS_HISTORY':
      return 'لا يمكن حذف هذا الترخيص لوجود سجل تفعيل مرتبط به. '
          'استخدم «حذف العميل» لحذفه مع سجلاته.';
    case 'LICENSE_IN_USE':
      return 'لا يمكن حذف هذا الترخيص لأنه مرتبط ببيانات أخرى.';
  }
  return null;
}

/// Arabic text for `backups.resetFolder` refusals, or `null` for any other
/// code.
String? resetBackupFolderErrorMessage(String? code) {
  switch (code) {
    case 'NO_FOLDER_ROW':
      return 'لا يوجد مجلد نسخ احتياطي مسجّل لهذا الترخيص — لا شيء لإعادة تعيينه';
    case 'LICENSE_NOT_FOUND':
      return 'الترخيص غير موجود';
    case 'INVALID_LICENSE_ID':
    case 'MISSING_LICENSE_ID':
      return 'معرّف الترخيص غير صالح';
  }
  return null;
}
