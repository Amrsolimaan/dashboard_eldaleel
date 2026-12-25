
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/models/license_model.dart';
import '../../../../core/services/admin_gateway_service.dart';
import '../../data/licenses_service.dart';
import 'licenses_state.dart';

class LicensesCubit extends Cubit<LicensesState> {
  LicensesCubit() : super(const LicensesInitial());


  Future<void> load() async {
    emit(const LicensesLoading());
    try {
      final licenses = await LicensesService.instance.getLicenses();
      emit(
        LicensesReady(
          licenses: licenses,
          filtered: licenses,
          groups: _buildGroups(licenses),
          searchQuery: '',
          expiringSoonCount: _countExpiringSoon(licenses),
        ),
      );
    } on AdminGatewayUnauthorizedException {
      // The 401 path already force-signed the caller out (see
      // AdminGatewayService.call) — AdminAuthCubit's own listener is
      // about to swap this whole screen for AdminAuthScreen. This state
      // is mostly transient, but still emitted in case that swap hasn't
      // happened yet by the time this frame renders.
      emit(const LicensesError('انتهت الجلسة، جارٍ تسجيل الخروج...'));
    } on AdminGatewayForbiddenException {
      emit(
        const LicensesError(
          'حسابك غير مُفعَّل كمسؤول منصة بعد. راجع خطوة إعداد '
          'is_platform_admin اليدوية قبل استخدام هذه الشاشة.',
        ),
      );
    } catch (e) {
      emit(LicensesError(e.toString()));
    }
  }

  int _countExpiringSoon(List<LicenseModel> licenses) {
    return licenses.where((l) => l.isExpiringSoon).length;
  }

  List<CustomerGroup> _buildGroups(List<LicenseModel> licenses) {
    final Map<String, List<LicenseModel>> byKey = {};

    for (final license in licenses) {
      final phone = license.customerPhone?.trim();
      final email = license.customerEmail?.trim().toLowerCase();
      final name = license.customerName?.trim();
      final normalizedName = name?.toLowerCase() ?? '';

      String key;
      if (phone != null && phone.isNotEmpty) {
        // نفس الرقم مع اسم مختلف = عميل مختلف (فروع مختلفة تشترك بنفس الرقم)
        final namePart =
            normalizedName.isNotEmpty ? normalizedName : '_noname';
        key = 'phone:$phone|name:$namePart';
      } else if (email != null && email.isNotEmpty) {
        final namePart =
            normalizedName.isNotEmpty ? normalizedName : '_noname';
        key = 'email:$email|name:$namePart';
      } else if (normalizedName.isNotEmpty) {
        key = 'name:$normalizedName';
      } else {
        key = 'id:${license.id}';
      }
      byKey.putIfAbsent(key, () => []).add(license);
    }

    final groups = byKey.values.map((groupLicenses) {
      // ترتيب المفاتيح داخل المجموعة زمنياً (الأقدم أولاً) ليتطابق مع العرض المتوقع
      groupLicenses.sort((a, b) => a.createdAt.compareTo(b.createdAt));
      final first = groupLicenses.first;
      // لو المجموعة كلها نفس الاسم/الهاتف نعرض بيانات الأول، وإلا نعرض الأكثر تكراراً
      return CustomerGroup(
        customerName: first.customerName,
        customerPhone: first.customerPhone,
        customerEmail: first.customerEmail,
        licenses: groupLicenses,
      );
    }).toList();

    groups.sort(
      (a, b) =>
          _statusRank(a.overallStatus).compareTo(_statusRank(b.overallStatus)),
    );

    return groups;
  }

  int _statusRank(LicenseStatus status) {
    switch (status) {
      case LicenseStatus.active:
        return 0;
      case LicenseStatus.unused:
        return 1;
      case LicenseStatus.revoked:
        return 2;
    }
  }

  bool _licenseMatchesFilter(LicenseModel license, String activeFilter) {
    switch (activeFilter) {
      case 'active':
        return license.isActive;
      case 'inactive':
        return !license.isActive;
      case 'expiring':
        return license.isExpiringSoon;
      default:
        return true;
    }
  }

  bool _groupMatchesFilter(CustomerGroup group, String activeFilter) {
    switch (activeFilter) {
      case 'active':
        return group.overallStatus == LicenseStatus.active;
      case 'inactive':
        return group.overallStatus != LicenseStatus.active;
      case 'expiring':
        return group.licenses.any((l) => l.isExpiringSoon);
      default:
        return true;
    }
  }

  /// Re-derives [filtered], [groups] and [expiringSoonCount] from the full
  /// [current.licenses] using both the current search query and status
  /// filter, so the two narrowings compose instead of overwriting each
  /// other, and so real-time updates stay consistent with whatever the
  /// user is currently searching/filtering by.
  void _applyFilters(LicensesReady current) {
    final query = current.searchQuery;
    final lowerQuery = query.toLowerCase();

    bool matchesSearch(LicenseModel l) {
      if (query.isEmpty) return true;
      return (l.customerName?.toLowerCase().contains(lowerQuery) ?? false) ||
          (l.customerEmail?.toLowerCase().contains(lowerQuery) ?? false) ||
          (l.customerPhone?.contains(query) ?? false);
    }

    final filtered = current.licenses.where((l) {
      return matchesSearch(l) && _licenseMatchesFilter(l, current.activeFilter);
    }).toList();

    final groups = _buildGroups(current.licenses).where((g) {
      final matchesGroupSearch =
          query.isEmpty ||
          g.displayName.toLowerCase().contains(lowerQuery) ||
          (g.customerPhone?.contains(query) ?? false) ||
          (g.customerEmail?.toLowerCase().contains(lowerQuery) ?? false);
      return matchesGroupSearch && _groupMatchesFilter(g, current.activeFilter);
    }).toList();

    emit(
      current.copyWith(
        filtered: filtered,
        groups: groups,
        expiringSoonCount: _countExpiringSoon(current.licenses),
      ),
    );
  }

  void search(String query) {
    if (state is! LicensesReady) return;
    final current = state as LicensesReady;
    _applyFilters(current.copyWith(searchQuery: query));
  }

  void filterByStatus(String filter) {
    if (state is! LicensesReady) return;
    final current = state as LicensesReady;
    _applyFilters(current.copyWith(activeFilter: filter));
  }

  Future<void> revoke(String licenseId) async {
    await LicensesService.instance.revokeLicense(licenseId);
    await load();
  }

  /// Links [newLicenseId] as the replacement of the REVOKED [oldLicenseId]
  /// (`licenses.linkReplacement`). Returns the server's non-blocking
  /// `warnings` codes. Throws [AdminGatewayException] with the validation
  /// code on rejection; the list is only reloaded on success.
  Future<List<String>> linkReplacement({
    required String newLicenseId,
    required String oldLicenseId,
  }) async {
    final warnings = await LicensesService.instance.linkReplacement(
      newLicenseId: newLicenseId,
      oldLicenseId: oldLicenseId,
    );
    await load();
    return warnings;
  }

  /// Removes the replacement link of [newLicenseId]
  /// (`licenses.unlinkReplacement`).
  Future<void> unlinkReplacement({
    required String newLicenseId,
    required String oldLicenseId,
  }) async {
    await LicensesService.instance.unlinkReplacement(
      newLicenseId: newLicenseId,
      oldLicenseId: oldLicenseId,
    );
    await load();
  }

  /// Removes only this license's own backup Drive-folder row
  /// (`backups.resetFolder`); the license list does not change, so no reload.
  Future<void> resetBackupFolder(
    String licenseId, {
    bool resetInherited = false,
  }) {
    return LicensesService.instance.resetBackupFolder(
      licenseId,
      resetInherited: resetInherited,
    );
  }

  Future<void> reset(String licenseId) async {
    await LicensesService.instance.resetLicense(licenseId);
    await load();
  }

  Future<void> delete(String licenseId) async {
    await LicensesService.instance.deleteLicense(licenseId);
    await load();
  }

  /// P23 — independent of [revoke]/[reset]; see
  /// `LicensesService.setRevocation`'s own doc comment.
  Future<void> editRevocation({
    required String licenseId,
    required String mode,
    String? message,
    String? supportContact,
  }) async {
    await LicensesService.instance.setRevocation(
      licenseId: licenseId,
      mode: mode,
      message: message,
      supportContact: supportContact,
    );
    await load();
  }

  Future<void> deleteCustomer({
    required String licenseId,
    bool deleteBackupMetadata = false,
  }) async {
    await LicensesService.instance.deleteCustomer(
      licenseId: licenseId,
      deleteBackupMetadata: deleteBackupMetadata,
    );
    await load();
  }

  Future<void> editCustomer({
    required String licenseId,
    String? customerName,
    String? customerEmail,
    String? customerPhone,
  }) async {
    await LicensesService.instance.updateCustomer(
      licenseId: licenseId,
      customerName: customerName,
      customerEmail: customerEmail,
      customerPhone: customerPhone,
    );
    await load();
  }

  Future<void> editExpiry({
    required String licenseId,
    DateTime? expiresAt,
  }) async {
    await LicensesService.instance.updateExpiry(
      licenseId: licenseId,
      expiresAt: expiresAt,
    );
    await load();
  }

  Future<void> editExpiryByDays({
    required String licenseId,
    int? days,
  }) async {
    await LicensesService.instance.updateExpiryByDays(
      licenseId: licenseId,
      days: days,
    );
    await load();
  }

  Future<void> editPermissions({
    required String licenseId,
    required List<String> grantedKeys,
    int? maxKdsScreens,
  }) async {
    await LicensesService.instance.updatePermissions(
      licenseId: licenseId,
      grantedKeys: grantedKeys,
      maxKdsScreens: maxKdsScreens,
    );
    await load();
  }

  /// Phase 2 (SEC-OFF-03): updates only `max_kds_screens` on a legacy license.
  Future<void> editMaxKdsScreens({
    required String licenseId,
    required int maxKdsScreens,
  }) async {
    await LicensesService.instance.updateMaxKdsScreens(
      licenseId: licenseId,
      maxKdsScreens: maxKdsScreens,
    );
    await load();
  }

  Future<void> makePermissionsExplicit(String licenseId) async {
    await LicensesService.instance.makePermissionsExplicit(licenseId);
    await load();
  }

  @override
  Future<void> close() {
    return super.close();
  }
}
