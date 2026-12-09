import 'package:equatable/equatable.dart';

import '../../../../core/models/license_model.dart';

class CustomerGroup extends Equatable {
  final String? customerName;
  final String? customerPhone;
  final String? customerEmail;
  final List<LicenseModel> licenses;

  const CustomerGroup({
    this.customerName,
    this.customerPhone,
    this.customerEmail,
    required this.licenses,
  });

  String get displayName =>
      customerName ?? customerPhone ?? customerEmail ?? 'بدون اسم';

  LicenseStatus get overallStatus {
    if (licenses.any((l) => l.isActive)) return LicenseStatus.active;
    if (licenses.any((l) => l.isUnused)) return LicenseStatus.unused;
    return LicenseStatus.revoked;
  }

  int get activeCount => licenses.where((l) => l.isActive).length;
  int get totalCount => licenses.length;

  @override
  List<Object?> get props => [
        customerName,
        customerPhone,
        customerEmail,
        licenses,
      ];
}

sealed class LicensesState extends Equatable {
  const LicensesState();

  @override
  List<Object?> get props => [];
}

class LicensesInitial extends LicensesState {
  const LicensesInitial();
}

class LicensesLoading extends LicensesState {
  const LicensesLoading();
}

class LicensesReady extends LicensesState {
  final List<LicenseModel> licenses;
  final List<LicenseModel> filtered;
  final List<CustomerGroup> groups;
  final String searchQuery;
  final String activeFilter;
  final int expiringSoonCount;

  const LicensesReady({
    required this.licenses,
    required this.filtered,
    required this.groups,
    required this.searchQuery,
    this.activeFilter = 'all',
    this.expiringSoonCount = 0,
  });

  LicensesReady copyWith({
    List<LicenseModel>? licenses,
    List<LicenseModel>? filtered,
    List<CustomerGroup>? groups,
    String? searchQuery,
    String? activeFilter,
    int? expiringSoonCount,
  }) {
    return LicensesReady(
      licenses: licenses ?? this.licenses,
      filtered: filtered ?? this.filtered,
      groups: groups ?? this.groups,
      searchQuery: searchQuery ?? this.searchQuery,
      activeFilter: activeFilter ?? this.activeFilter,
      expiringSoonCount: expiringSoonCount ?? this.expiringSoonCount,
    );
  }

  @override
  List<Object?> get props => [
        licenses,
        filtered,
        groups,
        searchQuery,
        activeFilter,
        expiringSoonCount,
      ];
}

class LicensesError extends LicensesState {
  final String message;

  const LicensesError(this.message);

  @override
  List<Object?> get props => [message];
}
