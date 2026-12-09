import '../data/tenant_menu_models.dart';

/// plan_electronic_menu.md Phase 7b — the Dashboard's Arabic texts for the
/// electronic-menu control. Nothing here shows a raw exception or a server
/// `detail` as the message of a failed ACTION (publish rows show their own
/// stored error code, which is data, not an exception).

const String menuSectionTitle = 'المنيو الإلكتروني';
const String menuTabTitle = 'المنيو الإلكتروني';
const String menuSectionNote =
    'اشتراك المنيو الإلكتروني للعميل: التفعيل والتجديد والإيقاف والنطاقات '
    'الخاصة. كل إجراء يُسجَّل في السجل.';
const String menuLoading = 'جارٍ تحميل المنيو الإلكتروني…';
const String menuLoadError = 'تعذر تحميل بيانات المنيو الإلكتروني. حاول مرة أخرى.';
const String menuRetry = 'إعادة المحاولة';
const String menuRefresh = 'تحديث';
const String menuHistoryTitle = 'سجل المنيو الإلكتروني';
const String menuHistoryEmpty = 'لا يوجد سجل لهذا العميل بعد.';
const String menuHistoryLoadError = 'تعذر تحميل السجل. حاول مرة أخرى.';
const String menuReasonHint = 'اكتب السبب (إلزامي)';
const String menuReasonRequired = 'يجب كتابة السبب (3 أحرف على الأقل)';
const String menuCancel = 'إلغاء';
const String menuBack = 'رجوع';
const String menuClose = 'إغلاق';
const String menuSave = 'حفظ';
const String menuNoData = '—';

const String menuDateOnlyHint =
    'التاريخ فقط = نهاية ذلك اليوم بتوقيت القاهرة (23:59:59).';
const String menuDatePickerHelp = 'اختر تاريخ الانتهاء (نهاية اليوم بتوقيت القاهرة)';

const String domainDnsTarget = 'customers.menu.eldaleel.online';
const String domainDnsLine = 'على العميل إضافة CNAME إلى: $domainDnsTarget';
const String domainDnsCopied = 'تم نسخ العنوان';
const String domainCheckHint =
    'تُصدَر الشهادة بعد أن يضيف العميل سجل CNAME. اضغط «فحص» بعد إضافته '
    '(التحقق بطريقة HTTP، لا يوجد سجل TXT).';
const String domainRemoveWarning =
    'الإزالة لا تحذف سجل DNS الخاص بالعميل. اطلب منه حذف سجل CNAME من عنده.';

/// The Arabic name of a service state.
String menuStateLabel(String state) => switch (state) {
  MenuServiceState.active => 'نشط',
  MenuServiceState.grace => 'فترة سماح',
  MenuServiceState.expired => 'منتهي',
  MenuServiceState.suspended => 'موقوف',
  MenuServiceState.scheduled => 'مجدول',
  MenuServiceState.stopped => 'متوقف',
  _ => 'غير مفعّل',
};

/// The Arabic name of a domain status.
String domainStatusLabel(String status) => switch (status) {
  MenuDomainStatus.requested => 'بانتظار الاعتماد',
  MenuDomainStatus.approved => 'معتمد',
  MenuDomainStatus.pendingValidation => 'بانتظار التحقق',
  MenuDomainStatus.active => 'نشط',
  MenuDomainStatus.failed => 'فشل',
  MenuDomainStatus.rejected => 'مرفوض',
  MenuDomainStatus.removed => 'تمت الإزالة',
  _ => status,
};

/// The Arabic name of an audit action (`menu_subscription_events.action`).
/// Public-menu template names (plan_menu_web.md owner decision 9).
String menuTemplateName(String id) => switch (id) {
  MenuTemplateId.restaurant => 'سُفرة (مطاعم وكافيهات)',
  MenuTemplateId.universal => 'فسيفساء (عام)',
  MenuTemplateId.retail => 'المحل (محلات وماركت)',
  MenuTemplateId.boutique => 'الدولاب (أزياء وبوتيك)',
  _ => id,
};

/// Short names (summary line, history).
String menuTemplateShortName(String id) => switch (id) {
  MenuTemplateId.restaurant => 'سُفرة',
  MenuTemplateId.universal => 'فسيفساء',
  MenuTemplateId.retail => 'المحل',
  MenuTemplateId.boutique => 'الدولاب',
  _ => id,
};

String menuTemplatesList(List<String> ids) =>
    ids.isEmpty ? '—' : ids.map(menuTemplateShortName).join('، ');

const String menuTemplatesLabel = 'القوالب المسموحة';
const String menuTemplatesHint =
    'يختار العميل قالبًا واحدًا منها من تطبيق الدليل، ويظهر للزوار بعد النشر.';
const String menuTemplatesRequired = 'اختر قالبًا واحدًا على الأقل.';

String menuAuditLabel(String action) => switch (action) {
  'ACTIVATE' => 'تفعيل',
  'RENEW' => 'تجديد',
  'SET_EXPIRY' => 'تعديل الانتهاء',
  'SET_OPTIONS' => 'تعديل الخيارات',
  'SUSPEND' => 'إيقاف',
  'RESTORE' => 'استعادة',
  'APPLY_STATE' => 'تطبيق الحالة',
  'REPOINT' => 'إرجاع إصدار',
  'SLUG_RELEASE' => 'تحرير رابط',
  'DOMAIN_APPROVE' => 'اعتماد نطاق',
  'DOMAIN_REJECT' => 'رفض نطاق',
  'DOMAIN_ACTIVE' => 'تفعيل نطاق',
  'DOMAIN_FAILED' => 'فشل نطاق',
  'DOMAIN_REMOVE' => 'إزالة نطاق',
  _ => action,
};

const String _generic = 'تعذر تنفيذ الإجراء. حاول مرة أخرى.';

/// Arabic message of a failed `menu.*` action, by the gateway's error code.
String menuErrorMessage(String code) => switch (code) {
  'REASON_REQUIRED' => menuReasonRequired,
  'INVALID_DATES' => 'التواريخ غير صحيحة: يجب أن يكون الانتهاء بعد البداية.',
  'INVALID_ARGUMENT' => 'البيانات المُدخلة غير صحيحة. راجعها وحاول مرة أخرى.',
  'TENANT_NOT_FOUND' => 'العميل غير موجود.',
  'MENU_NOT_ACTIVE' => 'خدمة المنيو غير نشطة لهذا العميل. فعّلها أو جدّدها أولًا.',
  'DOMAIN_NOT_FOUND' => 'النطاق غير موجود. حدّث الصفحة.',
  'DOMAIN_STATE_INVALID' =>
    'لا يمكن تنفيذ هذا الإجراء على حالة النطاق الحالية. حدّث الصفحة.',
  'CUSTOM_DOMAINS_NOT_ALLOWED' =>
    'النطاقات الخاصة غير مسموحة لهذا العميل. فعّلها من «الخيارات».',
  'SLUG_REQUIRED' => 'المنيو المرتبط بالنطاق ليس له رابط (slug). أنشئه أولًا.',
  'SLUG_IN_USE' => 'الرابط مستخدم حاليًا في منيو فعّال ولا يمكن تحريره.',
  'SLUG_NOT_FOUND' => 'الرابط غير موجود لهذا العميل.',
  'SLUG_NOT_RELEASABLE' => 'هذا الرابط لا يمكن تحريره.',
  'MENU_NOT_FOUND' => 'المنيو غير موجود. حدّث الصفحة.',
  'PUBLISH_NOT_FOUND' => 'الإصدار غير موجود أو لم يعد متاحًا للإرجاع.',
  'MENU_STORAGE_NOT_CONFIGURED' =>
    'تخزين المنيو غير مُعدّ على الخادم. تواصل مع المطوّر.',
  'HOST_MAP_FAILED' => 'تعذر كتابة خريطة النطاق على التخزين. حاول مرة أخرى.',
  'MENU_WORKER_NOT_CONFIGURED' =>
    'خدمة المنيو (Worker) غير مُعدّة على الخادم. تواصل مع المطوّر.',
  'WORKER_ERROR' || 'WORKER_UNREACHABLE' =>
    'تعذر تسجيل النطاق على خدمة المنيو. حاول مرة أخرى.',
  'CLOUDFLARE_NOT_CONFIGURED' =>
    'إعدادات Cloudflare غير مُكتملة على الخادم. تواصل مع المطوّر.',
  'CLOUDFLARE_SAAS_NOT_ENABLED' =>
    'ميزة النطاقات الخاصة (Cloudflare for SaaS) غير مفعّلة على الحساب.',
  'CLOUDFLARE_AUTH_FAILED' =>
    'رفض Cloudflare بيانات الدخول المحفوظة. تواصل مع المطوّر.',
  'CLOUDFLARE_UNREACHABLE' => 'تعذر الاتصال بـ Cloudflare. حاول بعد قليل.',
  'CLOUDFLARE_ERROR' ||
  'CLOUDFLARE_DUPLICATE' ||
  'CLOUDFLARE_NOT_FOUND' => 'أعاد Cloudflare خطأً. حاول مرة أخرى أو راجع النطاق.',
  'COMMIT_FINISH_FAILED' =>
    'فشل تثبيت الإصدار على الخادم. حاول مرة أخرى بعد دقيقتين.',
  'COMMIT_BUSY' => 'يوجد نشر آخر جارٍ لهذا المنيو. حاول بعد دقيقتين.',
  _ => _generic,
};

/// «dd/MM/yyyy HH:mm» (local time); [menuNoData] when null.
String menuDateTime(DateTime? at) {
  if (at == null) return menuNoData;
  String two(int n) => n.toString().padLeft(2, '0');
  return '${two(at.day)}/${two(at.month)}/${at.year} ${two(at.hour)}:${two(at.minute)}';
}

/// «dd/MM/yyyy»; [menuNoData] when null.
String menuDate(DateTime? at) {
  if (at == null) return menuNoData;
  String two(int n) => n.toString().padLeft(2, '0');
  return '${two(at.day)}/${two(at.month)}/${at.year}';
}

/// «yyyy-MM-dd» — the date-only text the gateway reads as end of Cairo day.
String menuIsoDate(DateTime at) {
  String two(int n) => n.toString().padLeft(2, '0');
  return '${at.year}-${two(at.month)}-${two(at.day)}';
}
