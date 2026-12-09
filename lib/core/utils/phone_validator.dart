/// دالة تحقق مركزية لأرقام الهاتف - تدعم مصر + 7 دول خليجية/عربية
/// مصر، السعودية، الإمارات، الكويت، قطر، عمان، العراق، البحرين، اليمن
library;

/// يطبيع الرقم: يزيل المسافات والشرطات والأقواس والـ + و 00 الدولية
String normalizePhone(String input) {
  var s = input.trim().replaceAll(RegExp(r'[\s\-\(\)]'), '');
  if (s.startsWith('+')) s = s.substring(1);
  if (s.startsWith('00')) s = s.substring(2);
  return s;
}

/// أنماط الدول بعد التطبيع (بدون + أو 00)
/// كل نمط يغطي الصيغ المحلية ومع مفتاح الدولة
final Map<String, List<RegExp>> _countryPatterns = {
  // مصر: 01xxxxxxxxx (11 رقم) - 010/011/012/015
  'EG': [
    RegExp(r'^01[0-9]\d{8}$'), // 11 رقم يبدأ 01
  ],
  // السعودية: 5xxxxxxxx (9)، 05xxxxxxxx (10)، 9665xxxxxxxx (12)
  'SA': [
    RegExp(r'^9665\d{8}$'),
    RegExp(r'^05\d{8}$'),
    RegExp(r'^5\d{8}$'),
  ],
  // الإمارات: 5xxxxxxxx (9)، 05xxxxxxxx (10)، 9715xxxxxxxx (12)
  'AE': [
    RegExp(r'^9715\d{8}$'),
    RegExp(r'^05\d{8}$'),
    RegExp(r'^5\d{8}$'),
  ],
  // الكويت: 5/6/9xxxxxxx (8)، 9655/6/9xxxxxxx (11)
  'KW': [
    RegExp(r'^965[569]\d{7}$'),
    RegExp(r'^[569]\d{7}$'),
  ],
  // قطر: 3/5/6/7xxxxxxx (8)، 9743/5/6/7xxxxxxx (11)
  'QA': [
    RegExp(r'^974[3567]\d{7}$'),
    RegExp(r'^[3567]\d{7}$'),
  ],
  // عمان: 7/9xxxxxxx (8)، 9687/9xxxxxxx (11) - يغطي 71/72/78/79/91-99
  'OM': [
    RegExp(r'^968[79]\d{7}$'),
    RegExp(r'^[79]\d{7}$'),
  ],
  // العراق: 7xxxxxxxxx (10)، 07xxxxxxxxx (11)، 9647xxxxxxxxx (13)
  'IQ': [
    RegExp(r'^9647\d{9}$'),
    RegExp(r'^07\d{9}$'),
    RegExp(r'^7\d{9}$'),
  ],
  // البحرين: 3/6xxxxxxx (8)، 9733/6xxxxxxx (11)
  'BH': [
    RegExp(r'^973[36]\d{7}$'),
    RegExp(r'^[36]\d{7}$'),
  ],
  // اليمن: 7xxxxxxxx (9)، 07xxxxxxxx (10)، 9677xxxxxxxx (12)
  'YE': [
    RegExp(r'^9677\d{8}$'),
    RegExp(r'^07\d{8}$'),
    RegExp(r'^7\d{8}$'),
  ],
};

/// يتحقق هل الرقم صالح لإحدى الدول المدعومة
bool isValidPhone(String input) {
  final normalized = normalizePhone(input);
  // يجب أن يكون أرقام فقط وطول 8-15 (E.164)
  if (!RegExp(r'^\d{8,15}$').hasMatch(normalized)) return false;
  // جرب كل الأنماط
  for (final patterns in _countryPatterns.values) {
    for (final re in patterns) {
      if (re.hasMatch(normalized)) return true;
    }
  }
  return false;
}

/// يرجع اسم الدولة أو null إذا غير صالح
String? detectCountry(String input) {
  final normalized = normalizePhone(input);
  for (final entry in _countryPatterns.entries) {
    for (final re in entry.value) {
      if (re.hasMatch(normalized)) return entry.key;
    }
  }
  return null;
}

/// يرجع رسالة خطأ أو null إذا صالح - للاستخدام في SnackBar/Validator
String? validatePhone(String? input, {bool required = true}) {
  if (input == null || input.trim().isEmpty) {
    if (required) return 'يجب إدخال رقم الهاتف *';
    return null;
  }
  final trimmed = input.trim();
  // تحقق مبدئي: يسمح بـ + ومسافات وشرطات لكن بعد التطبيع يجب أن يكون أرقام
  final normalized = normalizePhone(trimmed);
  if (!RegExp(r'^\d+$').hasMatch(normalized)) {
    return 'رقم الهاتف يجب أن يحتوي أرقام فقط';
  }
  if (normalized.length < 8 || normalized.length > 15) {
    return 'رقم الهاتف يجب أن يكون بين 8 و 15 رقماً';
  }
  if (!isValidPhone(trimmed)) {
    return 'رقم الهاتف غير صحيح — تأكد من الصيغة (مصر 01xxxxxxxxx، السعودية 05xxxxxxxx أو +9665xxxxxxxx، الإمارات +9715xxxxxxxx، إلخ)';
  }
  return null;
}

/// أمثلة للـ hint
const String phoneHintExamples =
    'مصر 01xxxxxxxxx • السعودية +9665xxxxxxxx • الإمارات +9715xxxxxxxx • الكويت 5xxxxxxx';
