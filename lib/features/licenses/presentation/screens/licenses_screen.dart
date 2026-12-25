import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_hooks/flutter_hooks.dart';

import '../../../../core/constants/entitlement_keys.dart';
import '../../../../core/models/license_model.dart';
import '../../../../core/services/admin_gateway_service.dart';
import '../../../../core/utils/phone_validator.dart';
import '../../../../core/widgets/revocation_settings_dialog.dart';
import '../../../backups/presentation/screens/backup_inspector_screen.dart';
import '../../../tenants/data/legacy_upgrade_service.dart';
import '../../../tenants/presentation/screens/tenant_entitlements_screen.dart';
import '../../data/licenses_service.dart';
import '../cubit/licenses_cubit.dart';
import '../cubit/licenses_state.dart';
import '../widgets/entitlement_editor_dialog.dart';

class LicensesScreen extends HookWidget {
  const LicensesScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final searchCtrl = useTextEditingController();

    return BlocProvider(
      create: (_) => LicensesCubit()..load(),
      child: Builder(
        builder: (context) {
          return Scaffold(
            appBar: AppBar(
              title: BlocBuilder<LicensesCubit, LicensesState>(
                builder: (context, state) {
                  final count = state is LicensesReady
                      ? state.filtered.length
                      : 0;
                  return Text('العملاء ($count)');
                },
              ),
              actions: [
                IconButton(
                  icon: const Icon(Icons.refresh),
                  onPressed: () => context.read<LicensesCubit>().load(),
                ),
              ],
            ),
            body: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.all(12),
                  child: TextField(
                    controller: searchCtrl,
                    onChanged: (q) => context.read<LicensesCubit>().search(q),
                    decoration: const InputDecoration(
                      hintText: 'بحث بالاسم أو الهاتف أو الإيميل...',
                      prefixIcon: Icon(Icons.search),
                    ),
                  ),
                ),
                BlocBuilder<LicensesCubit, LicensesState>(
                  builder: (context, state) {
                    final activeFilter = state is LicensesReady
                        ? state.activeFilter
                        : 'all';
                    final cubit = context.read<LicensesCubit>();
                    return Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 8,
                      ),
                      child: SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: Row(
                          children: [
                            _FilterButton(
                              label: 'الكل',
                              value: 'all',
                              currentFilter: activeFilter,
                              onTap: () => cubit.filterByStatus('all'),
                            ),
                            const SizedBox(width: 8),
                            _FilterButton(
                              label: '✅ نشط',
                              value: 'active',
                              currentFilter: activeFilter,
                              onTap: () => cubit.filterByStatus('active'),
                            ),
                            const SizedBox(width: 8),
                            _FilterButton(
                              label: '⏸️ غير نشط',
                              value: 'inactive',
                              currentFilter: activeFilter,
                              onTap: () => cubit.filterByStatus('inactive'),
                            ),
                            const SizedBox(width: 8),
                            _FilterButton(
                              label: '⚠️ قريب الانتهاء',
                              value: 'expiring',
                              currentFilter: activeFilter,
                              onTap: () => cubit.filterByStatus('expiring'),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
                BlocBuilder<LicensesCubit, LicensesState>(
                  builder: (context, state) {
                    if (state is! LicensesReady ||
                        state.expiringSoonCount <= 0) {
                      return const SizedBox.shrink();
                    }
                    final cubit = context.read<LicensesCubit>();
                    return Container(
                      margin: const EdgeInsetsDirectional.fromSTEB(
                        12,
                        0,
                        12,
                        8,
                      ),
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: Colors.orange.shade50,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: Colors.orange.shade300),
                      ),
                      child: Row(
                        children: [
                          const Icon(
                            Icons.warning_amber_rounded,
                            color: Colors.orange,
                            size: 20,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              '${state.expiringSoonCount} اشتراك ينتهي خلال 7 أيام',
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w500,
                                color: Colors.orange.shade800,
                              ),
                            ),
                          ),
                          TextButton(
                            onPressed: () => cubit.filterByStatus('expiring'),
                            style: TextButton.styleFrom(
                              foregroundColor: Colors.orange.shade800,
                            ),
                            child: const Text('عرض'),
                          ),
                        ],
                      ),
                    );
                  },
                ),
                Expanded(
                  child: BlocBuilder<LicensesCubit, LicensesState>(
                    builder: (context, state) {
                      if (state is LicensesLoading ||
                          state is LicensesInitial) {
                        return const Center(child: CircularProgressIndicator());
                      }

                      if (state is LicensesError) {
                        return _ErrorView(
                          message: state.message,
                          onRetry: () => context.read<LicensesCubit>().load(),
                        );
                      }

                      final ready = state as LicensesReady;
                      if (ready.groups.isEmpty) {
                        return const _EmptyView();
                      }

                      return RefreshIndicator(
                        onRefresh: () => context.read<LicensesCubit>().load(),
                        child: ListView.separated(
                          padding: const EdgeInsets.all(12),
                          itemCount: ready.groups.length,
                          separatorBuilder: (_, __) =>
                              const SizedBox(height: 8),
                          itemBuilder: (context, index) {
                            final group = ready.groups[index];
                            return _CustomerGroupCard(
                              group: group,
                              onRevoke: (license) =>
                                  _confirmRevoke(context, license),
                              onReset: (license) =>
                                  _confirmReset(context, license),
                              onDelete: (license) =>
                                  _confirmDelete(context, license),
                              onViewBackups: (license) =>
                                  _navigateToBackups(context, license),
                              onDeleteCustomer: (license) =>
                                  _confirmDeleteCustomer(context, license),
                              onEditPermissions: (license) =>
                                  _openEntitlementEditor(context, license),
                              onEditCustomer: (license) =>
                                  _openEditCustomerDialog(context, license),
                              onEditExpiry: (license) =>
                                  _openEditExpiryDialog(context, license),
                              onEditRevocation: (license) =>
                                  _openRevocationDialog(context, license),
                              onUpgradeToOnline: (license) =>
                                  _confirmUpgradeToOnline(context, license),
                              onCheckUpgradeLink: (license) =>
                                  _checkUpgradeLink(context, license),
                              allLicenses: ready.licenses,
                              onLinkReplacement: (license) =>
                                  _openLinkReplacementDialog(
                                    context,
                                    license,
                                    ready.licenses,
                                  ),
                              onUnlinkReplacement: (license) =>
                                  _confirmUnlinkReplacement(
                                    context,
                                    license,
                                    ready.licenses,
                                  ),
                              onResetBackupFolder: (license) =>
                                  _confirmResetBackupFolder(context, license),
                            );
                          },
                        ),
                      );
                    },
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

/// Maps an `admin-gateway`-originated failure (P5/P6) to a message that
/// distinguishes "your session expired" from "your account isn't a
/// platform admin yet" from a generic error — per P6's own requirement
/// not to let 401/403 surface as an undifferentiated failure. The 403
/// case is the exact, currently-live possibility `finished_online_migration.md`'s
/// Phase 16 (P4) flagged: Amr's manual `app_metadata.is_platform_admin`
/// step may not be done yet.
String _friendlyGatewayErrorMessage(Object e, [StackTrace? stack]) {
  const tag = '[UPGRADE_FLOW][friendlyError]';
  if (e is AdminGatewayException) {
    debugPrint(
      '$tag type=AdminGatewayException code=${e.message} body=${e.body} stack=$stack',
    );
  } else {
    debugPrint('$tag type=${e.runtimeType} error=$e stack=$stack');
  }
  if (e is AdminGatewayException) {
    // Phase 7B: delete refused because the license is still referenced
    // (tenant link, replacement license, backups, history).
    final deleteMessage = licenseDeleteErrorMessage(e.message);
    if (deleteMessage != null) return deleteMessage;
    // plan_kds_license_limit.md (0168): the server refused the KDS screen
    // count (the dialog validates it first, so this is a safety net).
    if (e.message == 'INVALID_MAXKDSSCREENS') {
      return 'عدد شاشات المطبخ يجب أن يكون عدداً صحيحاً صفراً أو أكثر';
    }
  }
  if (e is AdminGatewayForbiddenException) {
    return 'حسابك غير مُفعَّل كمسؤول منصة بعد (is_platform_admin). '
        'راجع خطوة الإعداد اليدوي المطلوبة قبل استخدام هذا الإجراء.';
  }
  if (e is AdminGatewayUnauthorizedException) {
    return 'انتهت الجلسة، جارٍ تسجيل الخروج...';
  }
  return 'تعذر تنفيذ العملية: $e';
}

void _confirmRevoke(BuildContext context, LicenseModel license) {
  final cubit = context.read<LicensesCubit>();
  showDialog(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: const Text('إلغاء الترخيص؟'),
      content: const Text('لن يتمكن العميل من استخدام التطبيق'),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialogContext),
          child: const Text('إلغاء'),
        ),
        ElevatedButton(
          style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
          onPressed: () async {
            Navigator.pop(dialogContext);
            try {
              await cubit.revoke(license.id);
            } catch (e) {
              if (context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(_friendlyGatewayErrorMessage(e)),
                    backgroundColor: Colors.red,
                  ),
                );
              }
            }
          },
          child: const Text('تأكيد'),
        ),
      ],
    ),
  );
}

/// Maps a failed replacement-link call to an Arabic message: the server's
/// validation code (e.g. OLD_LICENSE_NOT_REVOKED) for gateway rejections,
/// the usual session/permission wording otherwise.
String _replacementFailureMessage(Object e) {
  if (e is AdminGatewayException) return replacementErrorMessage(e.message);
  return _friendlyGatewayErrorMessage(e);
}

/// Client-side preview of the server's customer-data `warnings` (same
/// normalisation: trimmed/lower-cased name+email, digits-only phone), so the
/// notice can be shown BEFORE Amr confirms. Warn only, never blocks.
List<String> _localMismatchCodes(LicenseModel old, LicenseModel newer) {
  String text(String? v) => (v ?? '').trim().toLowerCase();
  String digits(String? v) => (v ?? '').replaceAll(RegExp(r'\D'), '');
  return [
    if (text(old.customerName) != text(newer.customerName))
      'CUSTOMER_NAME_DIFFERS',
    if (text(old.customerEmail) != text(newer.customerEmail))
      'CUSTOMER_EMAIL_DIFFERS',
    if (digits(old.customerPhone) != digits(newer.customerPhone))
      'CUSTOMER_PHONE_DIFFERS',
  ];
}

/// "ربط كبديل لترخيص ملغي": [license] becomes the replacement of a REVOKED
/// license that has no successor, via `licenses.linkReplacement`.
Future<void> _openLinkReplacementDialog(
  BuildContext context,
  LicenseModel license,
  List<LicenseModel> all,
) async {
  final cubit = context.read<LicensesCubit>();
  final candidates = replaceableLicenses(
    all,
  ).where((l) => l.id != license.id).toList();

  final picked = await showDialog<LicenseModel>(
    context: context,
    builder: (dialogContext) {
      LicenseModel? selected;
      return StatefulBuilder(
        builder: (context, setState) {
          final mismatch = selected == null
              ? ''
              : replacementWarningMessage(
                  _localMismatchCodes(selected!, license),
                );
          return AlertDialog(
            title: const Text('ربط كبديل لترخيص ملغي'),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'اختر الترخيص الملغي الذي يحل هذا الترخيص '
                    '(${licenseShortLabel(license)}) محله. سيرى هذا الترخيص '
                    'النسخ الاحتياطية السحابية للترخيص القديم.',
                    style: const TextStyle(fontSize: 12, height: 1.5),
                  ),
                  const SizedBox(height: 12),
                  if (candidates.isEmpty)
                    Text(
                      'لا توجد تراخيص ملغية بدون بديل. ألغِ الترخيص القديم '
                      'أولاً.',
                      style: TextStyle(
                        fontSize: 12,
                        color: Colors.red.shade700,
                      ),
                    )
                  else
                    DropdownButtonFormField<LicenseModel>(
                      isExpanded: true,
                      value: selected,
                      decoration: const InputDecoration(
                        labelText: 'الترخيص الملغي',
                        prefixIcon: Icon(Icons.link_rounded),
                      ),
                      items: [
                        for (final l in candidates)
                          DropdownMenuItem<LicenseModel>(
                            value: l,
                            child: Text(
                              licenseShortLabel(l),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                      ],
                      onChanged: (value) => setState(() => selected = value),
                    ),
                  if (mismatch.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: Colors.amber.shade50,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: Colors.amber.shade300),
                      ),
                      child: Text(
                        mismatch,
                        style: TextStyle(
                          fontSize: 11,
                          color: Colors.amber.shade800,
                          height: 1.4,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogContext),
                child: const Text('إلغاء'),
              ),
              ElevatedButton(
                onPressed: selected == null
                    ? null
                    : () => Navigator.pop(dialogContext, selected),
                child: const Text('ربط'),
              ),
            ],
          );
        },
      );
    },
  );
  if (picked == null || !context.mounted) return;

  try {
    final warnings = await cubit.linkReplacement(
      newLicenseId: license.id,
      oldLicenseId: picked.id,
    );
    if (!context.mounted) return;
    final notice = replacementWarningMessage(warnings);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          notice.isEmpty ? 'تم ربط الترخيص ✅' : 'تم ربط الترخيص ✅\n$notice',
        ),
        backgroundColor: notice.isEmpty ? Colors.green : Colors.amber.shade800,
        duration: Duration(seconds: notice.isEmpty ? 4 : 10),
      ),
    );
  } catch (e) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(_replacementFailureMessage(e)),
          backgroundColor: Colors.red,
        ),
      );
    }
  }
}

/// "إلغاء ربط الاستبدال": confirmation, then `licenses.unlinkReplacement`.
void _confirmUnlinkReplacement(
  BuildContext context,
  LicenseModel license,
  List<LicenseModel> all,
) {
  final oldId = license.replacesLicenseId;
  if (oldId == null) return;
  final cubit = context.read<LicensesCubit>();
  final old = all.where((l) => l.id == oldId).firstOrNull;
  final oldLabel = old == null ? oldId.substring(0, 8) : licenseShortLabel(old);
  showDialog(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: const Text('إلغاء ربط الاستبدال؟'),
      content: Text(
        'لن يرى الترخيص (${licenseShortLabel(license)}) بعد الآن النسخ '
        'الاحتياطية السحابية للترخيص ($oldLabel). لا يتم حذف أي نسخة.',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialogContext),
          child: const Text('إلغاء'),
        ),
        ElevatedButton(
          style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
          onPressed: () async {
            Navigator.pop(dialogContext);
            try {
              await cubit.unlinkReplacement(
                newLicenseId: license.id,
                oldLicenseId: oldId,
              );
              if (context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text('تم إلغاء ربط الاستبدال ✅'),
                    backgroundColor: Colors.green,
                  ),
                );
              }
            } catch (e) {
              if (context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(_replacementFailureMessage(e)),
                    backgroundColor: Colors.red,
                  ),
                );
              }
            }
          },
          child: const Text('تأكيد'),
        ),
      ],
    ),
  );
}

/// «إعادة تعيين مجلد النسخ الاحتياطي»: confirmation, then
/// `backups.resetFolder` (only the license's own folder row is removed).
void _confirmResetBackupFolder(BuildContext context, LicenseModel license) {
  final cubit = context.read<LicensesCubit>();
  showDialog(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: const Text('إعادة تعيين مجلد النسخ الاحتياطي؟'),
      content: Text(
        'استخدم هذا الإجراء فقط إذا تم حذف مجلد النسخ الاحتياطي على '
        'Google Drive الخاص بالعميل.\n\n'
        'سجلات النسخ الاحتياطية تبقى كما هي، ولا يتم حذف أي ملف. بعد ذلك '
        'يجب على العميل إعادة ربط Google Drive من التطبيق.\n\n'
        'الترخيص: ${licenseShortLabel(license)}',
        style: const TextStyle(height: 1.6),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialogContext),
          child: const Text('إلغاء'),
        ),
        ElevatedButton(
          style: ElevatedButton.styleFrom(backgroundColor: Colors.brown),
          onPressed: () async {
            Navigator.pop(dialogContext);
            try {
              await cubit.resetBackupFolder(license.id);
              if (context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text(
                      'تمت إعادة تعيين مجلد النسخ الاحتياطي — على العميل إعادة ربط Google Drive',
                    ),
                    backgroundColor: Colors.green,
                  ),
                );
              }
            } catch (e) {
              if (context.mounted) {
                // No own folder row but an earlier license's folder is being
                // inherited: offer the guided second step instead of the
                // plain "nothing to reset" message.
                Object? inheritedFrom;
                if (e is AdminGatewayException &&
                    e.message == 'NO_FOLDER_ROW') {
                  inheritedFrom = e.body?['inheritedFrom'];
                }
                if (inheritedFrom is Map) {
                  _confirmResetInheritedBackupFolder(
                    context,
                    license,
                    Map<String, dynamic>.from(inheritedFrom),
                  );
                  return;
                }
                final message = e is AdminGatewayException
                    ? resetBackupFolderErrorMessage(e.message)
                    : null;
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(message ?? _friendlyGatewayErrorMessage(e)),
                    backgroundColor: Colors.red,
                  ),
                );
              }
            }
          },
          child: const Text('تأكيد'),
        ),
      ],
    ),
  );
}

/// Second confirmation for «إعادة تعيين مجلد النسخ الاحتياطي» when the license
/// has no folder of its own and uses an EARLIER license's Google Drive folder
/// ([inheritedFrom] = the server's `inheritedFrom` object). On confirm calls
/// `backups.resetFolder` again with `resetInherited: true` (removes only that
/// earlier license's folder row; backup records are never touched).
void _confirmResetInheritedBackupFolder(
  BuildContext context,
  LicenseModel license,
  Map<String, dynamic> inheritedFrom,
) {
  final cubit = context.read<LicensesCubit>();
  final fromId = (inheritedFrom['licenseId'] as String?) ?? '';
  final shortId = fromId.length >= 8 ? fromId.substring(0, 8) : fromId;
  final email = (inheritedFrom['googleAccountEmail'] as String?) ?? '—';
  showDialog(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: const Text('هذا الترخيص يستخدم مجلد ترخيص سابق'),
      content: Text(
        'هذا الترخيص (${licenseShortLabel(license)}) ليس له مجلد نسخ احتياطي '
        'خاص به، ويستخدم مجلد Google Drive الخاص بترخيص سابق '
        '($shortId) على حساب Google: $email.\n\n'
        'استخدم هذا الإجراء فقط إذا تم حذف هذا المجلد على Google Drive. '
        'سجلات النسخ الاحتياطية تبقى كما هي، ولا يتم حذف أي ملف. بعد ذلك '
        'يجب على العميل إعادة ربط Google Drive من التطبيق.',
        style: const TextStyle(height: 1.6),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialogContext),
          child: const Text('إلغاء'),
        ),
        ElevatedButton(
          style: ElevatedButton.styleFrom(backgroundColor: Colors.brown),
          onPressed: () async {
            Navigator.pop(dialogContext);
            try {
              await cubit.resetBackupFolder(license.id, resetInherited: true);
              if (context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text(
                      'تمت إعادة تعيين مجلد النسخ الاحتياطي — على العميل إعادة ربط Google Drive',
                    ),
                    backgroundColor: Colors.green,
                  ),
                );
              }
            } catch (e) {
              if (context.mounted) {
                final message = e is AdminGatewayException
                    ? resetBackupFolderErrorMessage(e.message)
                    : null;
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(message ?? _friendlyGatewayErrorMessage(e)),
                    backgroundColor: Colors.red,
                  ),
                );
              }
            }
          },
          child: const Text('تأكيد'),
        ),
      ],
    ),
  );
}

void _confirmReset(BuildContext context, LicenseModel license) {
  final cubit = context.read<LicensesCubit>();
  showDialog(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: const Text('إعادة تعيين الترخيص؟'),
      content: const Text('سيتمكن العميل من التفعيل مجدداً بنفس الكود'),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialogContext),
          child: const Text('إلغاء'),
        ),
        ElevatedButton(
          style: ElevatedButton.styleFrom(backgroundColor: Colors.blue),
          onPressed: () async {
            Navigator.pop(dialogContext);
            try {
              await cubit.reset(license.id);
            } catch (e) {
              if (context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(_friendlyGatewayErrorMessage(e)),
                    backgroundColor: Colors.red,
                  ),
                );
              }
            }
          },
          child: const Text('تأكيد'),
        ),
      ],
    ),
  );
}

void _confirmDelete(BuildContext context, LicenseModel license) {
  final cubit = context.read<LicensesCubit>();
  showDialog(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: const Text('حذف الترخيص نهائياً؟'),
      content: const Text('لا يمكن التراجع عن هذا الإجراء'),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialogContext),
          child: const Text('إلغاء'),
        ),
        ElevatedButton(
          style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
          onPressed: () async {
            Navigator.pop(dialogContext);
            try {
              await cubit.delete(license.id);
            } catch (e) {
              if (context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(_friendlyGatewayErrorMessage(e)),
                    backgroundColor: Colors.red,
                  ),
                );
              }
            }
          },
          child: const Text('تأكيد'),
        ),
      ],
    ),
  );
}

void _confirmDeleteCustomer(BuildContext context, LicenseModel license) {
  bool deleteBackups = false;
  final cubit = context.read<LicensesCubit>();

  showDialog(
    context: context,
    builder: (dialogContext) => StatefulBuilder(
      builder: (context, setState) => AlertDialog(
        title: const Text('حذف العميل نهائياً؟'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'سيتم حذف الترخيص وجميع السجلات المرتبطة به.\n\n'
              'هذا الإجراء لا يمكن التراجع عنه!',
              style: TextStyle(color: Colors.red),
            ),
            const SizedBox(height: 16),
            CheckboxListTile(
              title: const Text(
                'حذف بيانات النسخ الاحتياطية',
                style: TextStyle(fontSize: 14),
              ),
              subtitle: const Text(
                'سيتم حذف معلومات النسخ الاحتياطية فقط، '
                'الملفات على Google Drive لن تُحذف',
                style: TextStyle(fontSize: 11),
              ),
              value: deleteBackups,
              onChanged: (value) {
                setState(() => deleteBackups = value ?? false);
              },
              contentPadding: EdgeInsets.zero,
              controlAffinity: ListTileControlAffinity.leading,
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('إلغاء'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () async {
              Navigator.pop(dialogContext);
              try {
                await cubit.deleteCustomer(
                  licenseId: license.id,
                  deleteBackupMetadata: deleteBackups,
                );
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text('تم حذف العميل بنجاح'),
                      backgroundColor: Colors.green,
                    ),
                  );
                }
              } catch (e) {
                // Phase 7B: a refused delete (linked license) is reported in
                // Arabic instead of the success message / a raw error.
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(_friendlyGatewayErrorMessage(e)),
                      backgroundColor: Colors.red,
                    ),
                  );
                }
              }
            },
            child: const Text('حذف نهائياً'),
          ),
        ],
      ),
    ),
  );
}

void _navigateToBackups(BuildContext context, LicenseModel license) {
  Navigator.push(
    context,
    MaterialPageRoute(builder: (_) => BackupInspectorScreen(license: license)),
  );
}

Future<void> _openEditCustomerDialog(
  BuildContext context,
  LicenseModel license,
) async {
  final nameCtrl = TextEditingController(text: license.customerName ?? '');
  final emailCtrl = TextEditingController(text: license.customerEmail ?? '');
  final phoneCtrl = TextEditingController(text: license.customerPhone ?? '');

  final formKey = GlobalKey<FormState>();

  final saved = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: const Text('تعديل بيانات العميل'),
      content: Form(
        key: formKey,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextFormField(
                controller: nameCtrl,
                decoration: const InputDecoration(
                  labelText: 'اسم العميل',
                  prefixIcon: Icon(Icons.person_outline_rounded),
                  hintText: 'مثال: مطعم الأصيل',
                ),
                textInputAction: TextInputAction.next,
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: emailCtrl,
                keyboardType: TextInputType.emailAddress,
                decoration: const InputDecoration(
                  labelText: 'البريد الإلكتروني',
                  prefixIcon: Icon(Icons.email_outlined),
                  hintText: 'اختياري',
                ),
                textInputAction: TextInputAction.next,
                validator: (v) {
                  if (v == null || v.trim().isEmpty) return null;
                  if (!v.contains('@')) return 'بريد غير صحيح';
                  return null;
                },
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: phoneCtrl,
                keyboardType: TextInputType.phone,
                decoration: const InputDecoration(
                  labelText: 'رقم الهاتف',
                  prefixIcon: Icon(Icons.phone_rounded),
                  hintText: '01xxxxxxxxx أو +9665xxxxxxxx',
                  helperText:
                      'مصر/السعودية/الإمارات/الكويت/قطر/عمان/العراق/البحرين/اليمن',
                  helperStyle: TextStyle(fontSize: 9),
                ),
                inputFormatters: [
                  FilteringTextInputFormatter.allow(RegExp(r'[0-9+\s\-]')),
                  LengthLimitingTextInputFormatter(16),
                ],
                validator: (v) => validatePhone(v, required: false),
              ),
              const SizedBox(height: 8),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: Colors.blue.shade50,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: Colors.blue.shade200),
                ),
                child: Text(
                  'تنبيه: تغيير الهاتف قد يغيّر تجميع العميل في القائمة (التجميع حسب الهاتف+الاسم). '
                  'التغيير ينعكس على جهاز العميل في الفحص الأونلاين القادم.',
                  style: TextStyle(
                    fontSize: 11,
                    color: Colors.blue.shade800,
                    height: 1.3,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialogContext, false),
          child: const Text('إلغاء'),
        ),
        ElevatedButton(
          onPressed: () {
            if (formKey.currentState?.validate() ?? false) {
              Navigator.pop(dialogContext, true);
            }
          },
          child: const Text('حفظ'),
        ),
      ],
    ),
  );

  if (saved != true || !context.mounted) {
    nameCtrl.dispose();
    emailCtrl.dispose();
    phoneCtrl.dispose();
    return;
  }

  try {
    await context.read<LicensesCubit>().editCustomer(
      licenseId: license.id,
      customerName: nameCtrl.text,
      customerEmail: emailCtrl.text,
      customerPhone: phoneCtrl.text,
    );
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('تم تحديث بيانات العميل بنجاح ✅'),
          backgroundColor: Colors.green,
        ),
      );
    }
  } catch (e) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('تعذر التحديث: $e'),
          backgroundColor: Colors.red,
        ),
      );
    }
  } finally {
    nameCtrl.dispose();
    emailCtrl.dispose();
    phoneCtrl.dispose();
  }
}

Future<void> _openEditExpiryDialog(
  BuildContext context,
  LicenseModel license,
) async {
  int? selectedDays; // null = مدى الحياة, -1 = تاريخ مخصص
  DateTime? customDate;
  final isCurrentlyLifetime = license.expiresAt == null;

  // نستخدم sentinel واضح: 'lifetime' للتحويل إلى مدى الحياة، DateTime للتاريخ، null للإلغاء
  final result = await showDialog<dynamic>(
    context: context,
    builder: (dialogContext) => StatefulBuilder(
      builder: (context, setState) {
        final now = DateTime.now();

        String previewText() {
          if (selectedDays == -1 && customDate != null) {
            return 'ينتهي في: ${_formatDate(customDate!)}';
          }
          if (selectedDays == null) {
            if (isCurrentlyLifetime) {
              return 'الحالي: مدى الحياة ♾️ → سيبقى مدى الحياة';
            }
            return 'الحالي: ينتهي ${_formatDate(license.expiresAt!)} → سيصبح مدى الحياة ♾️';
          }
          final target = now.add(Duration(days: selectedDays!));
          return 'سينتهي في: ${_formatDate(target)} (بعد $selectedDays يوم من الآن)';
        }

        Widget chip(String label, int? days) {
          final isSelected = selectedDays == days;
          final primary = Theme.of(context).colorScheme.primary;
          return FilterChip(
            label: Text(label),
            selected: isSelected,
            onSelected: (_) => setState(() {
              selectedDays = days;
              if (days != -1) customDate = null;
            }),
            selectedColor: primary.withValues(alpha: 0.2),
            checkmarkColor: primary,
          );
        }

        return AlertDialog(
          title: const Text('تعديل مدة الصلاحية'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: license.isExpired
                        ? Colors.red.shade50
                        : Colors.blue.shade50,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                      color: license.isExpired
                          ? Colors.red.shade200
                          : Colors.blue.shade200,
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        license.customerName != null
                            ? 'العميل: ${license.customerName}'
                            : 'الترخيص: ${license.id.substring(0, 8)}...',
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        license.expiresAt == null
                            ? 'الحالة الحالية: مدى الحياة ♾️'
                            : license.isExpired
                            ? 'الحالة الحالية: منتهي منذ ${_formatDate(license.expiresAt!)}'
                            : 'الحالة الحالية: ينتهي ${_formatDate(license.expiresAt!)}',
                        style: TextStyle(
                          fontSize: 11,
                          color: license.isExpired
                              ? Colors.red.shade700
                              : Colors.blue.shade800,
                        ),
                      ),
                      if (license.expiresAt != null && !license.isExpired)
                        Text(
                          'متبقي: ${license.daysUntilExpiry} يوم',
                          style: TextStyle(
                            fontSize: 11,
                            color: Colors.grey.shade700,
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                const Text(
                  'اختر المدة الجديدة (تحسب من الآن):',
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    chip('مدى الحياة ♾️', null),
                    chip('شهر', 30),
                    chip('3 أشهر', 90),
                    chip('6 أشهر', 180),
                    chip('سنة', 365),
                    FilterChip(
                      label: const Text('تاريخ مخصص 📅'),
                      selected: selectedDays == -1,
                      onSelected: (_) async {
                        final picked = await showDatePicker(
                          context: context,
                          initialDate:
                              customDate ?? now.add(const Duration(days: 365)),
                          firstDate: now,
                          lastDate: now.add(const Duration(days: 365 * 10)),
                        );
                        if (picked != null) {
                          setState(() {
                            selectedDays = -1;
                            customDate = picked;
                          });
                        }
                      },
                      selectedColor: Theme.of(
                        context,
                      ).colorScheme.primary.withValues(alpha: 0.2),
                      checkmarkColor: Theme.of(context).colorScheme.primary,
                    ),
                  ],
                ),
                if (customDate != null && selectedDays == -1) ...[
                  const SizedBox(height: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.grey.shade100,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Row(
                      children: [
                        const Icon(Icons.calendar_today, size: 14),
                        const SizedBox(width: 6),
                        Text(
                          _formatDate(customDate!),
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const Spacer(),
                        TextButton(
                          onPressed: () async {
                            final picked = await showDatePicker(
                              context: context,
                              initialDate: customDate!,
                              firstDate: now,
                              lastDate: now.add(const Duration(days: 365 * 10)),
                            );
                            if (picked != null) {
                              setState(() => customDate = picked);
                            }
                          },
                          child: const Text('تغيير'),
                        ),
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: 12),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: Colors.amber.shade50,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: Colors.amber.shade200),
                  ),
                  child: Text(
                    previewText(),
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: Colors.amber.shade900,
                    ),
                    textAlign: TextAlign.center,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  'يُطبق فورا عند أول فحص أونلاين للعميل (عند فتح التطبيق بالإنترنت) — لا حاجة لإعادة التفعيل.',
                  style: TextStyle(fontSize: 10, color: Colors.grey.shade600),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('إلغاء'),
            ),
            ElevatedButton(
              onPressed: () {
                // لا شيء مختار
                if (selectedDays == null &&
                    isCurrentlyLifetime &&
                    customDate == null) {
                  // لم يختر شيئا وهي بالفعل مدى الحياة → إلغاء
                  Navigator.pop(dialogContext);
                  return;
                }
                if (selectedDays == -1 && customDate == null) return;
                if (selectedDays == null) {
                  Navigator.pop(
                    dialogContext,
                    'lifetime',
                  ); // sentinel لمدى الحياة
                } else if (selectedDays == -1) {
                  final toSave = DateTime(
                    customDate!.year,
                    customDate!.month,
                    customDate!.day,
                    23,
                    59,
                    59,
                  ).toUtc();
                  Navigator.pop(dialogContext, toSave);
                } else {
                  final toSave = now.add(Duration(days: selectedDays!)).toUtc();
                  Navigator.pop(dialogContext, toSave);
                }
              },
              child: const Text('حفظ'),
            ),
          ],
        );
      },
    ),
  );

  if (result == null) return; // إلغاء
  if (!context.mounted) return;

  DateTime? expiresAt;
  if (result == 'lifetime') {
    expiresAt = null;
  } else if (result is DateTime) {
    expiresAt = result;
  } else {
    return;
  }

  // لا تحفظ إذا لم يتغير شيء (مدى الحياة → مدى الحياة)
  if (expiresAt == null && isCurrentlyLifetime) return;

  try {
    await context.read<LicensesCubit>().editExpiry(
      licenseId: license.id,
      expiresAt: expiresAt,
    );
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            expiresAt == null
                ? 'تم التحويل إلى مدى الحياة ♾️ بنجاح'
                : 'تم تحديث الصلاحية إلى ${_formatDate(expiresAt.toLocal())} ✅\nيطبق عند أول اتصال للعميل',
          ),
          backgroundColor: Colors.green,
        ),
      );
    }
  } catch (e) {
    // editExpiry (unlike editCustomer above) is repointed to admin-gateway
    // (P6) — distinguish 401/403 from a generic failure, per P6's own
    // requirement.
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(_friendlyGatewayErrorMessage(e)),
          backgroundColor: Colors.red,
        ),
      );
    }
  }
}

/// plan_online_migration.md P23 — the legacy-license target. Reuses the
/// EXACT SAME shared dialog the tenant path uses
/// (`showRevocationSettingsDialog`, `core/widgets/`) — one widget, two
/// callers, same as `EntitlementEditorDialog`'s own precedent (P7). Placed
/// here, alongside the existing revoke/reset/editExpiry actions in this
/// same screen's per-license menu, rather than a new screen — per the
/// task's own instruction to check for a natural existing home first.
Future<void> _openRevocationDialog(
  BuildContext context,
  LicenseModel license,
) async {
  final result = await showRevocationSettingsDialog(
    context,
    title: 'إعدادات إلغاء الترخيص',
    currentMode: license.revocationMode,
    currentMessage: license.revocationMessage,
    currentSupportContact: license.supportContact,
  );
  if (result == null || !context.mounted) return;

  try {
    await context.read<LicensesCubit>().editRevocation(
      licenseId: license.id,
      mode: result.mode,
      message: result.message,
      supportContact: result.supportContact,
    );
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('تم حفظ إعدادات الإلغاء ✅'),
          backgroundColor: Colors.green,
        ),
      );
    }
  } catch (e) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(_friendlyGatewayErrorMessage(e)),
          backgroundColor: Colors.red,
        ),
      );
    }
  }
}

/// plan_online_migration.md P25 — **PART A ONLY** (steps 1-2: provision
/// `tenants`/`devices`/an upgrade `activation_codes` row from this
/// license). Does NOT touch the license itself, does NOT flip any
/// AppMode, does NOT null `expires_at` — those are Part B/C, separate
/// future work. Per C-14, this is deliberately NOT a casual toggle: its
/// own menu item is divider-separated and only shown for an ACTIVE
/// license (§ the popup menu above), and this confirmation dialog names
/// the specific customer/license and states the one-way constraint
/// verbatim before any request is sent.
Future<void> _confirmUpgradeToOnline(
  BuildContext context,
  LicenseModel license,
) async {
  const tag = '[UPGRADE_FLOW]';
  final flowStartedAt = DateTime.now();
  // ── STEP 1: full client-side snapshot of the license row the admin
  // tapped "upgrade" on. This is EVERYTHING the UI knows BEFORE any
  // network call — compare it with what the server sees in [ADMIN_GW]
  // logs and with the server-side error that follows.
  final hw = license.hwFingerprint;
  debugPrint(
    '$tag ═══════ UPGRADE FLOW START ($flowStartedAt) ═══════\n'
    '$tag STEP 1 — license snapshot (client-side, from licenses.list):\n'
    '$tag   licenseId=${license.id}\n'
    '$tag   status=${license.status} isActive=${license.isActive} '
    'isRevoked=${license.isRevoked} isUnused=${license.isUnused}\n'
    '$tag   hwFingerprint=${hw == null
        ? '<NULL>'
        : hw.isEmpty
        ? '<EMPTY>'
        : hw} '
    '(len=${hw?.length ?? 0})\n'
    '$tag   customerName=${license.customerName} phone=${license.customerPhone} '
    'email=${license.customerEmail}\n'
    '$tag   activatedAt=${license.activatedAt} expiresAt=${license.expiresAt} '
    'isExpired=${license.isExpired}\n'
    '$tag   permissionsVersion=${license.permissionsVersion} '
    'hasExplicit=${license.hasExplicitPermissions} '
    'grantedKeys(${license.grantedKeys.length})=${license.grantedKeys}\n'
    '$tag   revocationMode=${license.revocationMode} '
    'productVersion=${license.productVersion} '
    'activationAttempts=${license.activationAttempts} '
    'createdAt=${license.createdAt}\n'
    '$tag   keyHash(prefix)=${license.keyHash.length > 10 ? license.keyHash.substring(0, 10) : license.keyHash}…',
  );
  if (hw == null || hw.isEmpty) {
    debugPrint(
      '$tag ⚠️ WARNING: this license has NO hw_fingerprint on the client. '
      'The server upgrade-legacy-license reads hw_fingerprint itself — '
      'expect a server-side error like LICENSE_NOT_ACTIVE or similar if '
      'the row was never activated.',
    );
  }
  if (!license.isActive) {
    debugPrint(
      '$tag ⚠️ WARNING: menu should only offer upgrade for ACTIVE licenses '
      'but this row is ${license.status} — proceeding anyway to capture '
      'the server verdict in logs.',
    );
  }
  final maxBranchesCtrl = TextEditingController(text: '1');
  final maxDevicesCtrl = TextEditingController(text: '1');
  final maxKdsScreensCtrl = TextEditingController(
    text: license.hasKdsEntitlement
        ? '${(license.maxKdsScreens != null && license.maxKdsScreens! >= 1) ? license.maxKdsScreens! : 1}'
        : '0',
  );
  final cooldownDaysCtrl = TextEditingController(text: '7');
  final replacementsPerMonthCtrl = TextEditingController(text: '1');
  final customerLabel = license.customerName?.trim().isNotEmpty == true
      ? license.customerName!.trim()
      : license.id;

  final confirmed = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: const Row(
        children: [
          Icon(Icons.cloud_upload_rounded, color: Colors.purple),
          SizedBox(width: 8),
          Expanded(child: Text('ترقية العميل لأونلاين')),
        ],
      ),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: Colors.purple.shade50,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: Colors.purple.shade200),
              ),
              child: Text(
                'سيتم ترقية العميل "$customerLabel" (ترخيص قديم) إلى مستأجر '
                'أونلاين: يُنشأ مستأجر جديد بنفس الصلاحيات، وجهازه الحالي '
                '(نفس بصمة الجهاز) يبقى مفعّلاً بلا انقطاع، ويُصدر كود '
                'تفعيل للترقية يُدخله العميل لاحقاً في التطبيق. المالك '
                'يسجّل دخوله لاحقاً (لا حساب مطلوب الآن).',
                style: TextStyle(
                  fontSize: 12,
                  color: Colors.purple.shade900,
                  height: 1.5,
                ),
              ),
            ),
            const SizedBox(height: 10),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: Colors.red.shade50,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: Colors.red.shade300),
              ),
              child: const Text(
                '⚠️ هذا إجراء نهائي لا رجعة فيه — الانتقال من أونلاين إلى '
                'أوفلاين (النظام القديم) غير مسموح به إطلاقاً في هذا النظام. '
                'لا تنفّذ هذا إلا بطلب صريح من العميل.',
                style: TextStyle(
                  fontSize: 12,
                  color: Colors.red,
                  fontWeight: FontWeight.w600,
                  height: 1.5,
                ),
              ),
            ),
            const SizedBox(height: 12),
            const Text(
              'الحدود (قابلة للتعديل)',
              style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 6),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: maxBranchesCtrl,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: 'الحد الأقصى للفروع',
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: TextField(
                    controller: maxDevicesCtrl,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: 'الحد الأقصى للأجهزة',
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            // plan_kds_license_limit.md (0168): full width so it never
            // squeezes in the dialog; 0 is valid (no KDS screens).
            TextField(
              controller: maxKdsScreensCtrl,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              decoration: const InputDecoration(
                labelText: 'عدد شاشات المطبخ',
                helperText: '0 = بدون شاشات مطبخ',
              ),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: cooldownDaysCtrl,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: 'أيام تهدئة استبدال الجهاز',
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: TextField(
                    controller: replacementsPerMonthCtrl,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: 'استبدالات الجهاز شهرياً',
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialogContext, false),
          child: const Text('إلغاء'),
        ),
        ElevatedButton(
          style: ElevatedButton.styleFrom(backgroundColor: Colors.purple),
          onPressed: () => Navigator.pop(dialogContext, true),
          child: const Text('نعم، رقّي هذا العميل نهائياً'),
        ),
      ],
    ),
  );

  if (confirmed != true || !context.mounted) {
    debugPrint(
      '$tag STEP 2 — confirmation dialog DISMISSED by admin '
      '(confirmed=$confirmed, mounted=${context.mounted}) — '
      'no network call sent. Flow END.',
    );
    maxBranchesCtrl.dispose();
    maxDevicesCtrl.dispose();
    maxKdsScreensCtrl.dispose();
    cooldownDaysCtrl.dispose();
    replacementsPerMonthCtrl.dispose();
    return;
  }

  final maxBranches = int.tryParse(maxBranchesCtrl.text) ?? 1;
  final maxDevices = int.tryParse(maxDevicesCtrl.text) ?? 1;
  final maxKdsScreens = int.tryParse(maxKdsScreensCtrl.text.trim());
  final cooldownDays = int.tryParse(cooldownDaysCtrl.text) ?? 7;
  final replacementsPerMonth = int.tryParse(replacementsPerMonthCtrl.text) ?? 1;
  debugPrint(
    '$tag STEP 2 — admin CONFIRMED upgrade dialog\n'
    '$tag   rawInputs: branches="${maxBranchesCtrl.text}" devices="${maxDevicesCtrl.text}" '
    'cooldown="${cooldownDaysCtrl.text}" repl/month="${replacementsPerMonthCtrl.text}"\n'
    '$tag   parsed: maxBranches=$maxBranches maxDevices=$maxDevices '
    'maxKdsScreens=$maxKdsScreens '
    'cooldownDays=$cooldownDays replacementsPerMonth=$replacementsPerMonth',
  );
  maxBranchesCtrl.dispose();
  maxDevicesCtrl.dispose();
  maxKdsScreensCtrl.dispose();
  cooldownDaysCtrl.dispose();
  replacementsPerMonthCtrl.dispose();

  if (maxDevices < 1) {
    debugPrint('$tag ✖ STEP 2 validation FAILED: maxDevices=$maxDevices < 1');
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('الحد الأقصى للأجهزة يجب أن يكون 1 على الأقل'),
        backgroundColor: Colors.red,
      ),
    );
    return;
  }
  if (maxKdsScreens == null || maxKdsScreens < 0) {
    debugPrint(
      '$tag ✖ STEP 2 validation FAILED: maxKdsScreens=$maxKdsScreens',
    );
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('عدد شاشات المطبخ يجب أن يكون عدداً صحيحاً صفراً أو أكثر'),
        backgroundColor: Colors.red,
      ),
    );
    return;
  }

  try {
    debugPrint(
      '$tag STEP 3 — calling LegacyUpgradeService.upgrade(licenseId=${license.id}) …',
    );
    final callStartedAt = DateTime.now();
    final result = await LegacyUpgradeService.instance.upgrade(
      licenseId: license.id,
      maxBranches: maxBranches,
      maxDevices: maxDevices,
      maxKdsScreens: maxKdsScreens,
      deviceCooldownDays: cooldownDays,
      deviceReplacementsPerMonth: replacementsPerMonth,
    );
    debugPrint(
      '$tag STEP 4 — ✔ UPGRADE SUCCEEDED in '
      '${DateTime.now().difference(callStartedAt).inMilliseconds}ms '
      '(total flow ${DateTime.now().difference(flowStartedAt).inMilliseconds}ms)\n'
      '$tag   tenantId=${result.tenantId} activationCode=${result.activationCode}\n'
      '$tag   deviceId=${result.deviceId} hwFingerprint=${result.hwFingerprint}\n'
      '$tag   showing activation-code dialog to admin …',
    );
    if (!context.mounted) return;
    await showDialog<void>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Row(
          children: [
            Icon(Icons.check_circle, color: Colors.purple),
            SizedBox(width: 8),
            Text('تمت الترقية — كود التفعيل'),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'سلّم هذا الكود للعميل ليُدخله في التطبيق لإتمام الترقية '
              '(الخطوة التالية، على جهاز العميل — الجزء ب، لم يتم بعد).',
              style: TextStyle(fontSize: 12, color: Colors.grey.shade700),
            ),
            const SizedBox(height: 12),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.purple.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: Colors.purple.withValues(alpha: 0.3)),
              ),
              child: SelectableText(
                result.activationCode,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 3,
                  fontFamily: 'monospace',
                ),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'معرّف المستأجر: ${result.tenantId}',
              style: TextStyle(
                fontSize: 11,
                color: Colors.grey.shade600,
                fontFamily: 'monospace',
              ),
            ),
          ],
        ),
        actions: [
          OutlinedButton.icon(
            icon: const Icon(Icons.content_copy),
            label: const Text('نسخ'),
            onPressed: () {
              Clipboard.setData(ClipboardData(text: result.activationCode));
            },
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('تم'),
          ),
        ],
      ),
    );
    debugPrint(
      '$tag STEP 5 — activation-code dialog closed by admin. Flow END.',
    );
  } catch (e, stack) {
    debugPrint(
      '$tag STEP 4 — ✖ UPGRADE FAILED '
      '(total flow ${DateTime.now().difference(flowStartedAt).inMilliseconds}ms)\n'
      '$tag   licenseId=${license.id} hwFingerprint=${license.hwFingerprint}\n'
      '$tag   exceptionType=${e.runtimeType} error=$e\n'
      '$tag   stack=$stack',
    );
    if (e is AdminGatewayException) {
      debugPrint(
        '$tag   serverErrorCode=${e.message} serverBody=${e.body}\n'
        '$tag   ── HW_FINGERPRINT_ALREADY_UPGRADED = السيرفر وجد جهازاً بنفس '
        'البصمة مُرقّى سابقاً. نفّذ "التحقق من الترقية" على نفس الترخيص '
        'لمعرفة المستأجر المرتبط (tenant_id).',
      );
    }
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(_friendlyGatewayErrorMessage(e, stack)),
          backgroundColor: Colors.red,
        ),
      );
    }
  }
  debugPrint('$tag ═══════ UPGRADE FLOW END ═══════');
}

/// plan_online_migration.md — the shadow-row identification follow-up
/// Phase 25 (P25 Part C) documented and left unattempted: once a legacy
/// license has been upgraded to an ONLINE tenant, its `expires_at` is
/// nulled and it becomes visually indistinguishable in this list from an
/// ordinary lifetime legacy license. This resolves — on demand, not
/// automatically for every rendered row, see `admin-gateway/index.ts`'s
/// own Phase 35 header note for why — whether that's the case for
/// [license] and offers a direct link into the linked tenant's own
/// screen (P7/P33) if so.
Future<void> _checkUpgradeLink(
  BuildContext context,
  LicenseModel license,
) async {
  const tag = '[UPGRADE_FLOW][checkLink]';
  final customerLabel = license.customerName?.trim().isNotEmpty == true
      ? license.customerName!.trim()
      : license.id;
  debugPrint(
    '$tag ──▶ check started for licenseId=${license.id} '
    'customer="$customerLabel" hwFingerprint=${license.hwFingerprint} '
    'status=${license.status}',
  );

  LinkedTenantResult result;
  try {
    result = await LicensesService.instance.findLinkedTenant(license.id);
    debugPrint(
      '$tag ◀── findLinkedTenant OK: wasUpgraded=${result.wasUpgraded} '
      'tenantId=${result.tenantId} tenantName=${result.tenantName}',
    );
  } catch (e, stack) {
    debugPrint(
      '$tag ✖ findLinkedTenant FAILED: ${e.runtimeType}: $e\n$tag stack: $stack',
    );
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(_friendlyGatewayErrorMessage(e, stack))),
      );
    }
    return;
  }
  if (!context.mounted) return;

  if (result.ambiguous) {
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        scrollable: true,
        title: const Row(
          children: [
            Icon(Icons.warning_amber_rounded, color: Colors.orange),
            SizedBox(width: 8),
            Expanded(child: Text('نتيجة التحقق غامضة')),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'بصمة جهاز هذا الترخيص موجودة في أكثر من مستأجر نشط. '
              'لم يُعتبر أي مستأجر مرتبطاً تلقائياً — راجع المرشحين:',
              style: TextStyle(
                fontSize: 12,
                color: Colors.orange.shade900,
                height: 1.4,
              ),
            ),
            const SizedBox(height: 12),
            Text(
              'المستأجرون المرشحون (${result.candidates.length}):',
              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 4),
            ...result.candidates.map(
              (candidate) => Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      candidate.tenantName != null &&
                              candidate.tenantName!.trim().isNotEmpty
                          ? candidate.tenantName!
                          : '(بدون اسم)',
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    SelectableText(
                      candidate.tenantId,
                      style: TextStyle(
                        fontSize: 11,
                        color: Colors.grey.shade700,
                        fontFamily: 'monospace',
                      ),
                    ),
                    SelectableText(
                      'بصمة الجهاز: ${candidate.hwFingerprint == null || candidate.hwFingerprint!.isEmpty ? '(غير متاحة)' : candidate.hwFingerprint!}',
                      style: TextStyle(
                        fontSize: 11,
                        color: Colors.grey.shade800,
                        fontFamily: 'monospace',
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('حسناً'),
          ),
        ],
      ),
    );
    return;
  }

  if (!result.wasUpgraded) {
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('حالة الترقية'),
        content: Text(
          'لم تتم ترقية ترخيص "$customerLabel" إلى أي مستأجر أونلاين حتى '
          'الآن.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('حسناً'),
          ),
        ],
      ),
    );
    return;
  }

  final tenantId = result.tenantId!;
  await showDialog<void>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: const Row(
        children: [
          Icon(Icons.cloud_upload_rounded, color: Colors.purple),
          SizedBox(width: 8),
          Expanded(child: Text('تمت ترقية هذا الترخيص')),
        ],
      ),
      content: Text(
        'ترخيص "$customerLabel" تمت ترقيته إلى مستأجر أونلاين'
        '${result.tenantName != null && result.tenantName!.trim().isNotEmpty ? ': ${result.tenantName}' : ''}.',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialogContext),
          child: const Text('إغلاق'),
        ),
        ElevatedButton(
          style: ElevatedButton.styleFrom(backgroundColor: Colors.purple),
          onPressed: () {
            Navigator.pop(dialogContext);
            Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) =>
                    TenantEntitlementsScreen(initialTenantId: tenantId),
              ),
            );
          },
          child: const Text('فتح المستأجر'),
        ),
      ],
    ),
  );
}

Future<void> _openEntitlementEditor(
  BuildContext context,
  LicenseModel license,
) async {
  final result = await showDialog<LegacyEntitlementEditResult>(
    context: context,
    builder: (_) => EntitlementEditorDialog(
      kind: EntitlementEditorKind.legacyLicense,
      currentVersion: license.permissionsVersion,
      currentGrantedKeys: license.grantedKeys,
      classification: license.permissionsClassification,
      initialMaxKdsScreens: license.maxKdsScreens,
      returnLegacyResult: true,
    ),
  );
  if (result == null || !context.mounted) return;

  final initialSorted = dedupeAndSortEntitlementKeys(license.grantedKeys);
  final nextSorted = dedupeAndSortEntitlementKeys(result.grantedKeys.toList());
  final keysChanged = initialSorted.length != nextSorted.length ||
      List<int>.generate(initialSorted.length, (i) => i)
          .any((i) => initialSorted[i] != nextSorted[i]);
  final initialEffectiveMax = license.effectiveMaxKdsScreens;
  final kdsLimitChanged = result.maxKdsScreens != initialEffectiveMax;
  final isLegacySchemaUpgrade =
      license.permissionsClassification.kind ==
          StoredEntitlementBlockKind.eligibleLegacyMissingBlock ||
      license.permissionsClassification.kind ==
          StoredEntitlementBlockKind.validLegacySchemaBlock;

  // P2-01: no-op save guard — never bump permissions_version on the server
  // when neither keys nor max_kds_screens changed (except explicit legacy
  // schema-4 pinning upgrades).
  if (!keysChanged && !kdsLimitChanged && !isLegacySchemaUpgrade) {
    return;
  }

  final cubit = context.read<LicensesCubit>();
  try {
    if (!keysChanged && kdsLimitChanged) {
      await cubit.editMaxKdsScreens(
        licenseId: license.id,
        maxKdsScreens: result.maxKdsScreens,
      );
    } else {
      await cubit.editPermissions(
        licenseId: license.id,
        grantedKeys: result.grantedKeys.toList(),
        maxKdsScreens: result.maxKdsScreens,
      );
    }
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            !keysChanged && kdsLimitChanged
                ? 'تم تحديث حد شاشات المطبخ بنجاح'
                : 'تم حفظ الصلاحيات بنجاح',
          ),
          backgroundColor: Colors.green,
        ),
      );
    }
  } on SchemaDowngradeRejectedException catch (e) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(e.messageAr),
          backgroundColor: Colors.deepOrange,
          duration: const Duration(seconds: 8),
          action: SnackBarAction(
            label: 'تحديث الصف',
            textColor: Colors.white,
            onPressed: () {
              cubit.load();
            },
          ),
        ),
      );
    }
  } on PermissionsConcurrencyException {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'تعذر الحفظ: تغيّرت الصلاحيات من مكان آخر في نفس اللحظة. '
            'أعد المحاولة لتطبيق تعديلك.',
          ),
          backgroundColor: Colors.orange,
        ),
      );
    }
  } on AdminGatewayException catch (e) {
    if (context.mounted) {
      final formatted = formatEntitlementGatewayErrorAr(e.message, e.body);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(formatted ?? 'تعذر حفظ الصلاحيات (${e.message})'),
          backgroundColor: Colors.red,
          duration: const Duration(seconds: 8),
        ),
      );
    }
  } catch (_) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('تعذر حفظ الصلاحيات'),
          backgroundColor: Colors.red,
        ),
      );
    }
  }
}

class _FilterButton extends StatelessWidget {
  final String label;
  final String value;
  final String currentFilter;
  final VoidCallback onTap;

  const _FilterButton({
    required this.label,
    required this.value,
    required this.currentFilter,
    required this.onTap,
  });

  bool get isSelected => value == currentFilter;

  @override
  Widget build(BuildContext context) {
    final primary = Theme.of(context).colorScheme.primary;

    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: isSelected ? primary : Colors.grey.shade200,
          borderRadius: BorderRadius.circular(99),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 12,
            color: isSelected ? Colors.white : Colors.grey.shade700,
            fontWeight: isSelected ? FontWeight.w600 : FontWeight.w400,
          ),
        ),
      ),
    );
  }
}

class _CustomerGroupCard extends HookWidget {
  final CustomerGroup group;
  final void Function(LicenseModel license) onRevoke;
  final void Function(LicenseModel license) onReset;
  final void Function(LicenseModel license) onDelete;
  final void Function(LicenseModel license) onViewBackups;
  final void Function(LicenseModel license) onDeleteCustomer;
  final void Function(LicenseModel license) onEditPermissions;
  final void Function(LicenseModel license) onEditCustomer;
  final void Function(LicenseModel license) onEditExpiry;
  final void Function(LicenseModel license) onEditRevocation;
  final void Function(LicenseModel license) onUpgradeToOnline;
  final void Function(LicenseModel license) onCheckUpgradeLink;
  final List<LicenseModel> allLicenses;
  final void Function(LicenseModel license) onLinkReplacement;
  final void Function(LicenseModel license) onUnlinkReplacement;
  final void Function(LicenseModel license) onResetBackupFolder;

  const _CustomerGroupCard({
    required this.group,
    required this.onRevoke,
    required this.onReset,
    required this.onDelete,
    required this.onViewBackups,
    required this.onDeleteCustomer,
    required this.onEditPermissions,
    required this.onEditCustomer,
    required this.onEditExpiry,
    required this.onEditRevocation,
    required this.onUpgradeToOnline,
    required this.onCheckUpgradeLink,
    required this.allLicenses,
    required this.onLinkReplacement,
    required this.onUnlinkReplacement,
    required this.onResetBackupFolder,
  });

  /// "name • short id" of the license [license] replaces, if any.
  String? _replacesText(LicenseModel license) {
    final id = license.replacesLicenseId;
    if (id == null) return null;
    final old = allLicenses.where((l) => l.id == id).firstOrNull;
    return old == null ? id.substring(0, 8) : licenseShortLabel(old);
  }

  /// "name • short id" of the license that replaced [license], if any.
  String? _successorText(LicenseModel license) {
    final next = allLicenses
        .where((l) => l.replacesLicenseId == license.id)
        .firstOrNull;
    return next == null ? null : licenseShortLabel(next);
  }

  @override
  Widget build(BuildContext context) {
    final isExpanded = useState(false);
    final primary = Theme.of(context).colorScheme.primary;

    return Card(
      elevation: 2,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: InkWell(
        onTap: () => isExpanded.value = !isExpanded.value,
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _StatusBadge(group.overallStatus),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          group.displayName,
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        if (group.customerPhone != null)
                          Row(
                            children: [
                              Icon(
                                Icons.phone_rounded,
                                size: 10,
                                color: Colors.grey.shade600,
                              ),
                              const SizedBox(width: 3),
                              Text(
                                group.customerPhone!,
                                style: TextStyle(
                                  fontSize: 12,
                                  color: Colors.grey.shade600,
                                ),
                              ),
                            ],
                          ),
                        if (group.customerEmail != null)
                          Text(
                            group.customerEmail!,
                            style: TextStyle(
                              fontSize: 11,
                              color: Colors.grey.shade600,
                            ),
                          ),
                        const SizedBox(height: 4),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: primary.withValues(alpha: 0.08),
                            borderRadius: BorderRadius.circular(99),
                          ),
                          child: Text(
                            '${group.totalCount} مفتاح • ${group.activeCount} نشط',
                            style: TextStyle(
                              fontSize: 11,
                              color: primary,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  Icon(
                    isExpanded.value
                        ? Icons.expand_less_rounded
                        : Icons.expand_more_rounded,
                    color: Colors.grey.shade600,
                  ),
                ],
              ),
              if (isExpanded.value) ...[
                const Divider(height: 16),
                // Customer Actions
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    _ActionChip(
                      label: 'عرض النسخ الاحتياطية',
                      icon: Icons.backup,
                      color: Colors.blue,
                      onTap: () => onViewBackups(group.licenses.first),
                    ),
                    _ActionChip(
                      label: 'حذف العميل',
                      icon: Icons.delete_forever,
                      color: Colors.red,
                      onTap: () => onDeleteCustomer(group.licenses.first),
                    ),
                  ],
                ),
                const Divider(height: 16),
                Column(
                  children: [
                    for (var i = 0; i < group.licenses.length; i++)
                      _LicenseRow(
                        license: group.licenses[i],
                        index: i,
                        onRevoke: () => onRevoke(group.licenses[i]),
                        onReset: () => onReset(group.licenses[i]),
                        onDelete: () => onDelete(group.licenses[i]),
                        onEditPermissions: () =>
                            onEditPermissions(group.licenses[i]),
                        onEditCustomer: () => onEditCustomer(group.licenses[i]),
                        onEditExpiry: () => onEditExpiry(group.licenses[i]),
                        onEditRevocation: () =>
                            onEditRevocation(group.licenses[i]),
                        onUpgradeToOnline: () =>
                            onUpgradeToOnline(group.licenses[i]),
                        onCheckUpgradeLink: () =>
                            onCheckUpgradeLink(group.licenses[i]),
                        replacesText: _replacesText(group.licenses[i]),
                        successorText: _successorText(group.licenses[i]),
                        onLinkReplacement: () =>
                            onLinkReplacement(group.licenses[i]),
                        onUnlinkReplacement: () =>
                            onUnlinkReplacement(group.licenses[i]),
                        onResetBackupFolder: () =>
                            onResetBackupFolder(group.licenses[i]),
                      ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _LicenseRow extends StatelessWidget {
  final LicenseModel license;
  final int index;
  final VoidCallback onRevoke;
  final VoidCallback onReset;
  final VoidCallback onDelete;
  final VoidCallback onEditPermissions;
  final VoidCallback onEditCustomer;
  final VoidCallback onEditExpiry;
  final VoidCallback onEditRevocation;
  final VoidCallback onUpgradeToOnline;
  final VoidCallback onCheckUpgradeLink;
  final String? replacesText;
  final String? successorText;
  final VoidCallback onLinkReplacement;
  final VoidCallback onUnlinkReplacement;
  final VoidCallback onResetBackupFolder;

  const _LicenseRow({
    required this.license,
    required this.index,
    required this.onRevoke,
    required this.onReset,
    required this.onDelete,
    required this.onEditPermissions,
    required this.onEditCustomer,
    required this.onEditExpiry,
    required this.onEditRevocation,
    required this.onUpgradeToOnline,
    required this.onCheckUpgradeLink,
    required this.replacesText,
    required this.successorText,
    required this.onLinkReplacement,
    required this.onUnlinkReplacement,
    required this.onResetBackupFolder,
  });

  Color get _statusColor {
    switch (license.status) {
      case LicenseStatus.active:
        return Colors.green;
      case LicenseStatus.unused:
        return Colors.amber.shade800;
      case LicenseStatus.revoked:
        return Colors.red;
    }
  }

  String get _permissionsLabel {
    if (license.isMalformedPermissions) return 'بيانات صلاحيات غير صالحة';
    if (license.isLegacyPermissions) return 'كامل الصلاحيات (قديم)';
    if (license.grantedKeys.length < allEntitlementKeys.length) {
      return 'صلاحيات محدودة';
    }
    return 'كامل الصلاحيات';
  }

  Color get _permissionsColor {
    if (license.isMalformedPermissions) return Colors.red;
    if (license.isLegacyPermissions) return Colors.green;
    if (license.grantedKeys.length < allEntitlementKeys.length) {
      return Colors.amber.shade800;
    }
    return Colors.green;
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
      child: Row(
        children: [
          Container(
            width: 8,
            height: 8,
            decoration: BoxDecoration(
              color: _statusColor,
              shape: BoxShape.circle,
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Text(
                      'مفتاح ${index + 1}',
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Flexible(
                      child: GestureDetector(
                        onTap: () {
                          Clipboard.setData(ClipboardData(text: license.id));
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text('تم نسخ معرف الترخيص'),
                            ),
                          );
                        },
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.grey.shade100,
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Flexible(
                                child: Text(
                                  'UUID: ${license.id.substring(0, 8)}...',
                                  style: TextStyle(
                                    fontSize: 9,
                                    fontFamily: 'monospace',
                                    color: Colors.grey.shade700,
                                  ),
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              const SizedBox(width: 2),
                              Icon(
                                Icons.copy,
                                size: 10,
                                color: Colors.grey.shade600,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                // Per-license customer info — يظهر الاسم/الهاتف الخاص بهذا المفتاح فقط
                if (license.customerName != null &&
                    license.customerName!.trim().isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 3),
                    child: Row(
                      children: [
                        Icon(
                          Icons.person_outline_rounded,
                          size: 11,
                          color: Colors.indigo.shade400,
                        ),
                        const SizedBox(width: 3),
                        Flexible(
                          child: Text(
                            license.customerName!,
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                              color: Colors.indigo.shade700,
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                  ),
                if (license.customerPhone != null &&
                    license.customerPhone!.trim().isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Row(
                      children: [
                        Icon(
                          Icons.phone_rounded,
                          size: 10,
                          color: Colors.grey.shade600,
                        ),
                        const SizedBox(width: 3),
                        Text(
                          license.customerPhone!,
                          style: TextStyle(
                            fontSize: 11,
                            color: Colors.grey.shade700,
                            fontFamily: 'monospace',
                          ),
                        ),
                      ],
                    ),
                  ),
                if (license.customerEmail != null &&
                    license.customerEmail!.trim().isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 1),
                    child: Text(
                      license.customerEmail!,
                      style: TextStyle(
                        fontSize: 10,
                        color: Colors.grey.shade600,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                Text(
                  license.activatedAt != null
                      ? 'فُعِّل: ${_formatDate(license.activatedAt!)}'
                      : 'لم يُفعَّل بعد',
                  style: TextStyle(fontSize: 11, color: Colors.grey.shade600),
                ),
                if (replacesText != null)
                  Text(
                    'يستبدل: $replacesText',
                    style: TextStyle(fontSize: 11, color: Colors.teal.shade700),
                    overflow: TextOverflow.ellipsis,
                  ),
                if (successorText != null)
                  Text(
                    'استُبدل بـ: $successorText',
                    style: TextStyle(fontSize: 11, color: Colors.teal.shade700),
                    overflow: TextOverflow.ellipsis,
                  ),
                if (license.hwFingerprint != null)
                  GestureDetector(
                    onTap: () {
                      Clipboard.setData(
                        ClipboardData(text: license.hwFingerprint!),
                      );
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('تم نسخ بصمة الجهاز')),
                      );
                    },
                    child: Row(
                      children: [
                        Icon(
                          Icons.fingerprint,
                          size: 10,
                          color: Colors.grey.shade600,
                        ),
                        const SizedBox(width: 4),
                        Flexible(
                          child: Text(
                            license.hwFingerprint!.length > 16
                                ? '${license.hwFingerprint!.substring(0, 16)}...'
                                : license.hwFingerprint!,
                            style: TextStyle(
                              fontSize: 10,
                              color: Colors.grey.shade600,
                              fontFamily: 'monospace',
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        const SizedBox(width: 4),
                        Icon(Icons.copy, size: 9, color: Colors.grey.shade500),
                      ],
                    ),
                  ),
                if (license.expiresAt != null)
                  Text(
                    'ينتهي: ${_formatDate(license.expiresAt!)}',
                    style: TextStyle(fontSize: 11, color: Colors.grey.shade600),
                  )
                else
                  Text(
                    'مدى الحياة ♾️',
                    style: TextStyle(fontSize: 11, color: Colors.grey.shade600),
                  ),
                if (license.isExpired)
                  const _ExpiryBadge(text: 'منتهي', color: Colors.red)
                else if (license.isExpiringTomorrow)
                  const _ExpiryBadge(text: 'ينتهي غداً ⚠️', color: Colors.red)
                else if (license.isExpiringSoon)
                  _ExpiryBadge(
                    text: 'ينتهي خلال ${license.daysUntilExpiry} أيام',
                    color: Colors.orange,
                  ),
                Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: Wrap(
                    spacing: 4,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Icon(
                        Icons.shield_outlined,
                        size: 11,
                        color: _permissionsColor,
                      ),
                      Text(
                        _permissionsLabel,
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w600,
                          color: _permissionsColor,
                        ),
                      ),
                      if (license.hasExplicitPermissions)
                        Text(
                          'نسخة ${license.permissionsVersion}',
                          style: TextStyle(
                            fontSize: 9,
                            color: Colors.grey.shade500,
                          ),
                        ),
                      if (license.hasKdsEntitlement) ...[
                        const SizedBox(width: 6),
                        Icon(
                          Icons.kitchen_outlined,
                          size: 11,
                          color: Colors.grey.shade600,
                        ),
                        Text(
                          'شاشات المطبخ: ${license.effectiveMaxKdsScreens}',
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w600,
                            color: Colors.grey.shade700,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
          PopupMenuButton<String>(
            icon: Icon(Icons.more_vert, size: 18, color: Colors.grey.shade600),
            onSelected: (value) {
              debugPrint(
                '[UPGRADE_FLOW] menu tapped: action=$value '
                'licenseId=${license.id} status=${license.status} '
                'hwFingerprint=${license.hwFingerprint}',
              );
              switch (value) {
                case 'editCustomer':
                  onEditCustomer();
                  break;
                case 'editExpiry':
                  onEditExpiry();
                  break;
                case 'revoke':
                  onRevoke();
                  break;
                case 'reset':
                  onReset();
                  break;
                case 'delete':
                  onDelete();
                  break;
                case 'editPermissions':
                  onEditPermissions();
                  break;
                case 'editRevocation':
                  onEditRevocation();
                  break;
                case 'upgradeToOnline':
                  onUpgradeToOnline();
                  break;
                case 'checkUpgradeLink':
                  onCheckUpgradeLink();
                  break;
                case 'linkReplacement':
                  onLinkReplacement();
                  break;
                case 'unlinkReplacement':
                  onUnlinkReplacement();
                  break;
                case 'resetBackupFolder':
                  onResetBackupFolder();
                  break;
              }
            },
            itemBuilder: (context) => [
              const PopupMenuItem(
                value: 'editCustomer',
                child: Row(
                  children: [
                    Icon(Icons.edit_rounded, color: Colors.teal),
                    SizedBox(width: 8),
                    Text('تعديل بيانات العميل'),
                  ],
                ),
              ),
              const PopupMenuItem(
                value: 'editExpiry',
                child: Row(
                  children: [
                    Icon(Icons.calendar_month_rounded, color: Colors.orange),
                    SizedBox(width: 8),
                    Text('تعديل مدة الصلاحية'),
                  ],
                ),
              ),
              const PopupMenuItem(
                value: 'editPermissions',
                child: Row(
                  children: [
                    Icon(Icons.shield_outlined, color: Colors.indigo),
                    SizedBox(width: 8),
                    Text('تعديل الصلاحيات'),
                  ],
                ),
              ),
              if (!license.isRevoked)
                const PopupMenuItem(
                  value: 'revoke',
                  child: Row(
                    children: [
                      Icon(Icons.block, color: Colors.red),
                      SizedBox(width: 8),
                      Text('إلغاء', style: TextStyle(color: Colors.red)),
                    ],
                  ),
                ),
              const PopupMenuItem(
                value: 'reset',
                child: Row(
                  children: [
                    Icon(Icons.refresh, color: Colors.blue),
                    SizedBox(width: 8),
                    Text('إعادة تعيين'),
                  ],
                ),
              ),
              // Replacement chain (server migration 0067): link this license
              // as the replacement of a revoked one, or undo that link.
              if (license.replacesLicenseId == null)
                const PopupMenuItem(
                  value: 'linkReplacement',
                  child: Row(
                    children: [
                      Icon(Icons.link_rounded, color: Colors.teal),
                      SizedBox(width: 8),
                      Text('ربط كبديل لترخيص ملغي'),
                    ],
                  ),
                )
              else
                const PopupMenuItem(
                  value: 'unlinkReplacement',
                  child: Row(
                    children: [
                      Icon(Icons.link_off_rounded, color: Colors.teal),
                      SizedBox(width: 8),
                      Text('إلغاء ربط الاستبدال'),
                    ],
                  ),
                ),
              // Recovery when the customer's Google Drive backup folder was
              // deleted (backups.resetFolder).
              const PopupMenuItem(
                value: 'resetBackupFolder',
                child: Row(
                  children: [
                    Icon(Icons.folder_off_rounded, color: Colors.brown),
                    SizedBox(width: 8),
                    Text('إعادة تعيين مجلد النسخ الاحتياطي'),
                  ],
                ),
              ),
              const PopupMenuItem(
                value: 'delete',
                child: Row(
                  children: [
                    Icon(Icons.delete, color: Colors.red),
                    SizedBox(width: 8),
                    Text('حذف', style: TextStyle(color: Colors.red)),
                  ],
                ),
              ),
              // plan_online_migration.md P23 — independent of
              // revoke/reset above (see licenses_service.dart's
              // setRevocation doc comment).
              const PopupMenuItem(
                value: 'editRevocation',
                child: Row(
                  children: [
                    Icon(Icons.block_rounded, color: Colors.deepOrange),
                    SizedBox(width: 8),
                    Text('إعدادات الإلغاء'),
                  ],
                ),
              ),
              // plan_online_migration.md P25 Part A — a rare, one-way,
              // irreversible transition (C-14), deliberately separated
              // from every action above by a divider and its own icon,
              // and only offered for a currently-ACTIVE license (matches
              // upgrade-legacy-license/index.ts's own server-side
              // LICENSE_NOT_ACTIVE check).
              if (license.isActive) ...[
                const PopupMenuDivider(),
                const PopupMenuItem(
                  value: 'upgradeToOnline',
                  child: Row(
                    children: [
                      Icon(Icons.cloud_upload_rounded, color: Colors.purple),
                      SizedBox(width: 8),
                      Text(
                        'ترقية العميل لأونلاين...',
                        style: TextStyle(
                          color: Colors.purple,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              // Phase 35 — the shadow-row identification follow-up.
              // Deliberately NOT gated on license.isActive (unlike
              // upgradeToOnline above) — checking whether a license WAS
              // upgraded is meaningful regardless of its CURRENT status
              // (e.g. after a later, separate revoke), and the check
              // itself is read-only with no state-mutation risk to guard
              // against the way the one-way upgrade action above does.
              const PopupMenuDivider(),
              const PopupMenuItem(
                value: 'checkUpgradeLink',
                child: Row(
                  children: [
                    Icon(Icons.search_rounded, color: Colors.purple),
                    SizedBox(width: 8),
                    Text('التحقق من الترقية'),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _ExpiryBadge extends StatelessWidget {
  final String text;
  final Color color;

  const _ExpiryBadge({required this.text, required this.color});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 2),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.1),
          borderRadius: BorderRadius.circular(6),
        ),
        child: Text(
          text,
          style: TextStyle(
            fontSize: 10,
            fontWeight: FontWeight.w600,
            color: color,
          ),
        ),
      ),
    );
  }
}

class _StatusBadge extends StatelessWidget {
  final LicenseStatus status;

  const _StatusBadge(this.status);

  @override
  Widget build(BuildContext context) {
    final Color color;
    final String label;
    switch (status) {
      case LicenseStatus.unused:
        color = Colors.amber.shade800;
        label = 'لم يُفعَّل';
        break;
      case LicenseStatus.active:
        color = Colors.green;
        label = 'مفعّل';
        break;
      case LicenseStatus.revoked:
        color = Colors.red;
        label = 'ملغي';
        break;
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(99),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 8,
            height: 8,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            style: TextStyle(
              fontSize: 9,
              color: color,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

class _EmptyView extends StatelessWidget {
  const _EmptyView();

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.inbox_outlined, size: 48, color: Colors.grey.shade400),
          const SizedBox(height: 12),
          Text(
            'لا يوجد عملاء',
            style: TextStyle(fontSize: 14, color: Colors.grey.shade600),
          ),
        ],
      ),
    );
  }
}

class _ErrorView extends StatelessWidget {
  final String message;
  final VoidCallback onRetry;

  const _ErrorView({required this.message, required this.onRetry});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Icon(Icons.error_outline, size: 48, color: Colors.red),
          const SizedBox(height: 12),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24),
            child: Text(
              message,
              textAlign: TextAlign.center,
              style: const TextStyle(color: Colors.red),
            ),
          ),
          const SizedBox(height: 12),
          TextButton(onPressed: onRetry, child: const Text('حاول مرة أخرى')),
        ],
      ),
    );
  }
}

class _ActionChip extends StatelessWidget {
  final String label;
  final IconData icon;
  final Color color;
  final VoidCallback onTap;

  const _ActionChip({
    required this.label,
    required this.icon,
    required this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.1),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: color.withValues(alpha: 0.3)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 16, color: color),
            const SizedBox(width: 6),
            Text(
              label,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w500,
                color: color,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

String _formatDate(DateTime dt) {
  return '${dt.day}/${dt.month}/${dt.year}';
}
