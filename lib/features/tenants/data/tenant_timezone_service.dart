import '../../../core/services/admin_gateway_service.dart';

/// Default tenant timezone across the platform (GULF-02 D01).
const String kDefaultTenantTimezone = 'Africa/Cairo';

/// Mandatory Arabic notice shown wherever tenant timezone is displayed or edited.
const String kTimezoneForwardOnlyWarningAr =
    'يؤثر تغيير المنطقة الزمنية على الحسابات والتقارير المستقبلية، '
    'ولا يعيد احتساب البيانات التاريخية.';

/// Explicit Phase 1 status message when non-Cairo activation is disabled.
const String kTimezoneActivationDisabledNoticeAr =
    'تفعيل منطقة زمنية مختلفة للمستأجرين التشغيليين غير متاح حالياً حتى اكتمال '
    'تحديث النظام — يُستخدم توقيت القاهرة (Africa/Cairo) افتراضياً.';

/// One valid IANA timezone entry returned by `admin-gateway`'s
/// `tenants.listTimezones` action.
///
/// [utcOffset] is strictly for display — only [name] (the canonical IANA ID)
/// is ever submitted or persisted.
class TimezoneOption {
  final String name;
  final int utcOffsetSeconds;
  final String utcOffset;
  final bool isDst;

  const TimezoneOption({
    required this.name,
    required this.utcOffsetSeconds,
    required this.utcOffset,
    this.isDst = false,
  });

  factory TimezoneOption.fromJson(Map<String, dynamic> json) {
    return TimezoneOption(
      name: (json['name'] as String? ?? '').trim(),
      utcOffsetSeconds: (json['utc_offset_seconds'] as num?)?.toInt() ?? 0,
      utcOffset: (json['utc_offset'] as String? ?? '+00:00').trim(),
      isDst: json['is_dst'] as bool? ?? false,
    );
  }

  /// Human-friendly Arabic/English label for the city/region.
  String get displayLabel => formatTimezoneFriendlyLabel(name);

  /// Display-only UTC offset tag, e.g. `UTC+02:00`.
  String get utcOffsetDisplay => 'UTC$utcOffset';

  /// Combined search haystack (Arabic label + English city/region + IANA + offset).
  String get searchText =>
      '$displayLabel $name ${name.replaceAll('_', ' ')} $utcOffsetDisplay'
          .toLowerCase();
}

class TimezoneCatalogResult {
  final List<TimezoneOption> options;
  final String defaultTimezone;
  final bool activationEnabled;

  const TimezoneCatalogResult({
    required this.options,
    this.defaultTimezone = kDefaultTenantTimezone,
    this.activationEnabled = false,
  });
}

class TenantTimezoneUpdateResult {
  final bool changed;
  final String tenantId;
  final String timezone;
  final int timezoneVersion;
  final String? oldTimezone;
  final DateTime? effectiveAt;

  const TenantTimezoneUpdateResult({
    required this.changed,
    required this.tenantId,
    required this.timezone,
    required this.timezoneVersion,
    this.oldTimezone,
    this.effectiveAt,
  });

  factory TenantTimezoneUpdateResult.fromJson(Map<String, dynamic> json) {
    return TenantTimezoneUpdateResult(
      changed: json['changed'] as bool? ?? false,
      tenantId: json['tenant_id'] as String? ?? '',
      timezone: (json['timezone'] as String? ?? kDefaultTenantTimezone).trim(),
      timezoneVersion: (json['timezone_version'] as num?)?.toInt() ?? 1,
      oldTimezone: json['old_timezone'] as String?,
      effectiveAt: json['effective_at'] != null
          ? DateTime.tryParse(json['effective_at'] as String)
          : null,
    );
  }
}

/// Service for GULF-02 Phase 1 tenant timezone catalog & admin updates via
/// `admin-gateway`.
class TenantTimezoneService {
  TenantTimezoneService._();

  static final instance = TenantTimezoneService._();

  Future<TimezoneCatalogResult> listTimezones() async {
    final response = await AdminGatewayService.instance.call(
      'tenants.listTimezones',
    );
    final rawList = response['data'] as List<dynamic>? ?? const [];
    final options = rawList
        .whereType<Map<String, dynamic>>()
        .map(TimezoneOption.fromJson)
        .where((o) => o.name.isNotEmpty)
        .toList();

    return TimezoneCatalogResult(
      options: options,
      defaultTimezone:
          (response['default_timezone'] as String?)?.trim().isNotEmpty == true
              ? (response['default_timezone'] as String).trim()
              : kDefaultTenantTimezone,
      activationEnabled: response['activation_enabled'] as bool? ?? false,
    );
  }

  Future<TenantTimezoneUpdateResult> setTimezone({
    required String tenantId,
    required String timezone,
    required int expectedVersion,
    required String reason,
  }) async {
    final response = await AdminGatewayService.instance.call(
      'tenants.setTimezone',
      {
        'tenantId': tenantId,
        'timezone': timezone,
        'expectedVersion': expectedVersion,
        'reason': reason.trim(),
      },
    );
    return TenantTimezoneUpdateResult.fromJson(response);
  }
}

/// Curated Arabic + regional labels for common IANA timezones. Any other valid
/// IANA timezone returned by PostgreSQL `pg_timezone_names` is also supported
/// and formatted cleanly from its IANA region/city segments.
const Map<String, String> _knownArabicLabels = {
  'Africa/Cairo': 'القاهرة — مصر',
  'Asia/Riyadh': 'الرياض — السعودية',
  'Asia/Dubai': 'دبي — الإمارات',
  'Asia/Kuwait': 'الكويت',
  'Asia/Qatar': 'الدوحة — قطر',
  'Asia/Bahrain': 'المنامة — البحرين',
  'Asia/Muscat': 'مسقط — عُمان',
  'Asia/Amman': 'عمّان — الأردن',
  'Asia/Beirut': 'بيروت — لبنان',
  'Asia/Baghdad': 'بغداد — العراق',
  'Asia/Damascus': 'دمشق — سوريا',
  'Asia/Aden': 'عدن — اليمن',
  'Africa/Tripoli': 'طرابلس — ليبيا',
  'Africa/Tunis': 'تونس',
  'Africa/Algiers': 'الجزائر',
  'Africa/Casablanca': 'الدار البيضاء — المغرب',
  'Africa/Khartoum': 'الخرطوم — السودان',
  'Europe/London': 'لندن — المملكة المتحدة',
  'Europe/Berlin': 'برلين — ألمانيا',
  'Europe/Paris': 'باريس — فرنسا',
  'Europe/Istanbul': 'إسطنبول — تركيا',
  'Europe/Madrid': 'مدريد — إسبانيا',
  'Europe/Rome': 'روما — إيطاليا',
  'America/New_York': 'نيويورك — الولايات المتحدة',
  'America/Chicago': 'شيكاغو — الولايات المتحدة',
  'America/Los_Angeles': 'لوس أنجلوس — الولايات المتحدة',
  'America/Toronto': 'تورونتو — كندا',
  'Asia/Karachi': 'كراتشي — باكستان',
  'Asia/Kolkata': 'كولكاتا — الهند',
  'Asia/Singapore': 'سنغافورة',
  'Asia/Tokyo': 'طوكيو — اليابان',
  'Australia/Sydney': 'سيدني — أستراليا',
  'Etc/UTC': 'التوقيت العالمي المنسق (UTC)',
};

const Map<String, String> _regionArabicPrefix = {
  'Africa': 'أفريقيا',
  'America': 'الأمريكتان',
  'Antarctica': 'أنتاركتيكا',
  'Arctic': 'القطب الشمالي',
  'Asia': 'آسيا',
  'Atlantic': 'الأطلسي',
  'Australia': 'أستراليا',
  'Europe': 'أوروبا',
  'Indian': 'المحيط الهندي',
  'Pacific': 'المحيط الهادئ',
  'Etc': 'عالمي',
};

/// Returns a readable label for any IANA timezone name (e.g. `القاهرة — مصر`
/// for `Africa/Cairo`, or `آسيا / Jakarta` for `Asia/Jakarta`).
String formatTimezoneFriendlyLabel(String ianaName) {
  final trimmed = ianaName.trim();
  final known = _knownArabicLabels[trimmed];
  if (known != null) return known;
  final parts = trimmed.split('/');
  if (parts.length >= 2) {
    final regionAr = _regionArabicPrefix[parts.first] ?? parts.first;
    final city = parts.sublist(1).join(' / ').replaceAll('_', ' ');
    return '$city — $regionAr';
  }
  return trimmed;
}

/// Translates `admin-gateway` / `tenant-provision` timezone error codes into
/// clear, honest Arabic user messages.
String formatTimezoneGatewayErrorAr(
  String error, [
  Map<String, dynamic>? body,
]) {
  switch (error) {
    case 'TIMEZONE_ACTIVATION_DISABLED':
      return 'تفعيل منطقة زمنية غير القاهرة غير متاح حالياً حتى اكتمال تحديث النظام — لم يُطبَّق التغيير.';
    case 'INVALID_TIMEZONE':
      return 'المنطقة الزمنية المحددة غير صالحة — يجب اختيار اسم IANA معتمد.';
    case 'VERSION_CONFLICT':
      final currentVer = body?['current_version'];
      return currentVer != null
          ? 'تغيّرت المنطقة الزمنية من مكان آخر (الإصدار الحالي: $currentVer). أعد تحميل المستأجر ثم حاول مجدداً.'
          : 'تغيّرت المنطقة الزمنية من مكان آخر. أعد تحميل المستأجر ثم حاول مجدداً.';
    case 'MISSING_OR_INVALID_REASON':
      return 'يرجى إدخال سبب واضح لتغيير المنطقة الزمنية (حتى 500 حرف).';
    case 'INVALID_EXPECTED_VERSION':
      return 'رقم الإصدار المتوقع غير صالح — أعد تحميل بيانات المستأجر.';
    case 'TENANT_NOT_FOUND':
      return 'لم يُعثر على المستأجر المطلوب.';
    case 'CONNECTION_ERROR':
      return 'تعذر الاتصال بالخادم — تحقق من الإنترنت وحاول مجدداً.';
    default:
      return 'تعذر حفظ المنطقة الزمنية ($error).';
  }
}
