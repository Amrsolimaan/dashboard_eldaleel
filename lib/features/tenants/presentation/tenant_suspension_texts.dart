import '../data/tenant_suspension_models.dart';

/// plan_force_suspension.md section 3.8 — the Dashboard's exact Arabic texts
/// for the temporary-suspension section. Nothing here ever shows a raw
/// exception text or the server's `detail`.

const String suspensionSectionTitle = 'الإيقاف المؤقت';
const String suspensionHistoryTitle = 'سجل الإيقاف والاستعادة';
const String suspendLabel = 'إيقاف';
const String restoreLabel = 'استعادة';
const String suspendSelfLabel = 'إيقاف الجهاز نفسه';
const String suspendedBadge = 'موقوف';
const String suspendedWithBranchBadge = 'موقوف مع الفرع';
const String restoreAfterBranchHint = 'يُستعاد بعد استعادة الفرع';
const String reasonHint = 'اكتب السبب (إلزامي)';
const String reasonRequiredError = 'يجب كتابة السبب';
const String suspendReasonTitle = 'سبب الإيقاف';
const String restoreReasonTitle = 'سبب الاستعادة';

const String suspensionLoadError =
    'تعذر تحميل حالة الإيقاف المؤقت. حاول مرة أخرى.';
const String suspensionHistoryLoadError =
    'تعذر تحميل سجل الإيقاف والاستعادة. حاول مرة أخرى.';
const String suspensionEmpty = 'لا توجد فروع أو أجهزة لهذا المستأجر.';
const String suspensionHistoryEmpty =
    'لا يوجد سجل إيقاف أو استعادة لهذا المستأجر بعد.';
const String suspensionLoading = 'جارٍ تحميل حالة الإيقاف المؤقت…';
const String suspensionHistoryLoading = 'جارٍ تحميل السجل…';
const String suspensionAlreadyChanged =
    'كانت الحالة قد تغيّرت بالفعل. تم تحديث القائمة.';
const String suspensionSectionNote =
    'إيقاف فرع أو جهاز كاشير أو شاشة مطبخ بالقوة وبشكل مؤقت، ويمكن استعادته '
    'في أي وقت. العناصر الموقوفة تبقى محسوبة ضمن حدود الترخيص.';

const String _genericActionError = 'تعذر تنفيذ الإجراء. حاول مرة أخرى.';

/// Arabic message of a failed suspend / restore, by the gateway's error code.
String tenantSuspensionErrorMessage(String code) => switch (code) {
  'SUSPEND_REASON_REQUIRED' => reasonRequiredError,
  'SUSPEND_OBJECT_NOT_FOUND' =>
    'العنصر غير موجود أو لم يعد تابعًا لهذا العميل. حدّث القائمة.',
  _ => _genericActionError,
};

/// Message after a successful suspend / restore.
String suspensionDoneMessage({required bool restore, required String name}) =>
    restore ? 'تمت استعادة «$name»' : 'تم إيقاف «$name»';

/// The confirmation text of a suspend.
String suspendConfirmText({required String name, required bool isBranch}) =>
    isBranch
    ? 'سيتم إيقاف الفرع «$name» وكل أجهزته وشاشات المطبخ فيه فورًا عند '
          'اتصالها بالخادم. لا يُحذف أي شيء، ويمكن استعادته في أي وقت.'
    : 'سيتم إيقاف «$name» فورًا عند اتصاله بالخادم. لا يُحذف أي شيء، ويمكن '
          'استعادته في أي وقت.';

/// The confirmation text of a restore (a branch adds one more line).
String restoreConfirmText({required String name, required bool isBranch}) {
  final first = 'سيعود «$name» للعمل عند الاتصال التالي بالخادم.';
  return isBranch ? '$first\nالأجهزة الموقوفة بشكل منفصل تبقى موقوفة.' : first;
}

/// Display name of a branch.
String branchDisplayName(String name) => name.isEmpty ? 'فرع بدون اسم' : name;

/// Display name of a POS device (its label, else a short id).
String deviceDisplayName(TenantSuspensionDevice device) {
  if (device.name.isNotEmpty) return device.name;
  final id = device.id;
  return 'جهاز كاشير ${id.length >= 8 ? id.substring(0, 8) : id}';
}

/// Display name of a kitchen screen.
String screenDisplayName(TenantSuspensionKdsScreen screen) =>
    screen.name.isEmpty ? 'شاشة مطبخ' : screen.name;

/// The kitchen screen role label.
String screenRoleLabel(String role) => switch (role) {
  'PREP_STATION' => 'شاشة المطبخ',
  'EXPO' => 'شاشة التجميع',
  'CUSTOMER_BOARD' => 'شاشة جاهزية الطلبات',
  _ => 'شاشة',
};

/// The object-type word used in the history rows.
String suspensionTypeLabel(String objectType) => switch (objectType) {
  SuspensionObjectType.branch => 'فرع',
  SuspensionObjectType.device => 'جهاز كاشير',
  SuspensionObjectType.kdsScreen => 'شاشة مطبخ',
  _ => 'عنصر',
};

/// `d/m/yyyy hh:mm` in local time.
String formatSuspensionTime(DateTime at) {
  String two(int n) => n.toString().padLeft(2, '0');
  return '${at.day}/${at.month}/${at.year} ${two(at.hour)}:${two(at.minute)}';
}

/// One history row: «{إيقاف|استعادة} — {النوع} «{name}» — {التاريخ} — {السبب}».
String suspensionHistoryLine(TenantSuspensionEvent event) {
  final action = event.isRestore ? restoreLabel : suspendLabel;
  final when = event.at == null ? '—' : formatSuspensionTime(event.at!);
  final reason = event.reason.isEmpty ? '—' : event.reason;
  final name = event.objectName.isEmpty ? '—' : event.objectName;
  return '$action — ${suspensionTypeLabel(event.objectType)} «$name» — '
      '$when — $reason';
}
