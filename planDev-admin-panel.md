# planDev-admin-panel.md — Admin Panel App
## Flutter Mobile — لوحة تحكم المطور
## إدارة تراخيص تطبيق El-Daleel POS

---

## أولاً: الفكرة الكاملة

```
تطبيق موبايل (Android) على هاتف المطور فقط:

الشاشة 1 — توليد مفتاح:
- أدخل اسم العميل + إيميل (اختياري)
- اختر مدة الصلاحية (مدى الحياة / سنة / 6 أشهر)
- اضغط "توليد مفتاح"
- يظهر المفتاح: XXXX-XXXX-XXXX-XXXX
- زر نسخ → تبعته للعميل على واتساب

الشاشة 2 — قائمة العملاء:
- كل العملاء + حالتهم
- ✅ مفعّل | ⏳ لم يُفعَّل | ❌ ملغي
- اسم + إيميل + تاريخ التفعيل + الجهاز
- زر إلغاء الترخيص (REVOKE)
- زر إعادة تعيين (RESET للنفس الجهاز بعد Format)
```

---

## ثانياً: Supabase Info

```
Project URL: https://zsifthqgcuyjoybekarg.supabase.co
Anon Key: "sb_publishable_s8xB5WGzmuemeZvrv_hPvg_RhmiCqna"

Edge Functions:
- /activate    → تفعيل بالكود (موجود ✅)
- /check       → تحقق تلقائي بالـ UUID (موجود ✅)
- /generate_key → توليد كود جديد (موجود ✅)

Secret:
- ADMIN_SECRET = ElDaleel2024Admin

Tables:
licenses:
  id, key_hash, status (UNUSED/ACTIVE/REVOKED),
  hw_fingerprint, customer_name, customer_email,
  expires_at, activated_at, product_version,
  activation_attempts, created_at

activation_history:
  id, license_id, hw_fingerprint, ip_address,
  app_version, reactivation_reason, is_new_device,
  activated_at
```

---

## ثالثاً: هيكل المجلدات

```
lib/
├── core/
│   ├── constants/
│   │   └── api_constants.dart
│   └── theme/
│       └── app_theme.dart
├── features/
│   ├── auth/
│   │   ├── admin_auth_screen.dart
│   │   └── admin_auth_cubit.dart
│   ├── generate/
│   │   ├── presentation/
│   │   │   ├── cubit/
│   │   │   │   ├── generate_cubit.dart
│   │   │   │   └── generate_state.dart
│   │   │   └── screens/
│   │   │       └── generate_screen.dart
│   │   └── data/
│   │       └── generate_service.dart
│   └── licenses/
│       ├── presentation/
│       │   ├── cubit/
│       │   │   ├── licenses_cubit.dart
│       │   │   └── licenses_state.dart
│       │   └── screens/
│       │       └── licenses_screen.dart
│       └── data/
│           └── licenses_service.dart
└── main.dart
```

---

## رابعاً: النماذج

```dart
// حالة الترخيص
enum LicenseStatus { unused, active, revoked }

class LicenseModel {
  final String id;
  final String keyHash;
  final LicenseStatus status;
  final String? hwFingerprint;
  final String? customerName;
  final String? customerEmail;
  final DateTime? activatedAt;
  final DateTime? expiresAt;
  final String? productVersion;
  final int activationAttempts;
  final DateTime createdAt;
  // fromJson
}

class GenerateKeyRequest {
  final String? customerName;
  final String? customerEmail;
  final int? expiresDays; // null = مدى الحياة
  final String adminSecret;
}

class GenerateKeyResponse {
  final bool success;
  final String? key;       // المفتاح الكامل XXXX-XXXX-XXXX-XXXX
  final DateTime? expiresAt;
  final String? error;
}
```

---

## خامساً: Services

### generate_service.dart
```
generateKey(GenerateKeyRequest) → GenerateKeyResponse
  POST /generate_key
  body: {
    customer_name, customer_email,
    expires_days, admin_secret
  }
  Parse response → GenerateKeyResponse
```

### licenses_service.dart
```
getLicenses() → List<LicenseModel>
  GET from Supabase directly using supabase_flutter package
  SELECT * FROM licenses ORDER BY created_at DESC

revokeLicense(String licenseId) → void
  UPDATE licenses SET status='REVOKED' WHERE id=?

resetLicense(String licenseId) → void
  UPDATE licenses SET status='UNUSED', hw_fingerprint=NULL
  WHERE id=?
  (يسمح للعميل يفعّل من جديد بنفس الكود)
```

---

## سادساً: Screens

### admin_auth_screen.dart
```
شاشة بسيطة عند فتح التطبيق:
- TextField: أدخل كلمة المرور
- Button: دخول
- يتحقق من: password == ADMIN_SECRET hardcoded
  (مش محتاج API — التطبيق على هاتفك بس)
- لو صح: يحفظ في SharedPreferences + يفتح HomeScreen
- HomeScreen: BottomNavigationBar
  Tab 1: GenerateScreen
  Tab 2: LicensesScreen
```

### generate_screen.dart
```
Layout: Scaffold → SingleChildScrollView → Padding → Column:

Section 1 — بيانات العميل:
- TextField: اسم العميل (اختياري)
- TextField: البريد الإلكتروني (اختياري)

Section 2 — مدة الصلاحية:
SegmentedButton أو RadioGroup:
- مدى الحياة (null)
- سنة (365 يوم)
- 6 أشهر (180 يوم)
- 3 أشهر (90 يوم)

Section 3 — زر التوليد:
ElevatedButton('توليد مفتاح جديد', full width)
→ GenerateCubit.generateKey()

Section 4 — النتيجة (تظهر بعد النجاح):
Card:
  Text('المفتاح:', small gray)
  Text('XXXX-XXXX-XXXX-XXXX', large, bold, letterSpacing: 3)
  Row:
    IconButton(copy) → Clipboard.setData + SnackBar 'تم النسخ'
    IconButton(share) → Share.share(key)
  if expiresAt != null:
    Text('تنتهي في: ${formatDate(expiresAt)}', small gray)
```

### licenses_screen.dart
```
Layout: Scaffold:
  AppBar: 'العملاء (${count})'
  RefreshIndicator:
    ListView of LicenseCard:

LicenseCard:
  Row:
    StatusIcon:
      UNUSED → Icon(hourglass, amber)
      ACTIVE  → Icon(check_circle, green)
      REVOKED → Icon(cancel, red)
    Column:
      Text(customerName ?? 'بدون اسم', bold)
      Text(customerEmail ?? '', small gray)
    Spacer()
    PopupMenuButton:
      - 'إلغاء الترخيص' → REVOKE (تأكيد)
      - 'إعادة تعيين'   → RESET (تأكيد)

Expanded card (عند الضغط):
  - تاريخ الإنشاء
  - تاريخ التفعيل (لو موجود)
  - تاريخ الانتهاء (لو موجود)
  - رقم الجهاز (hw_fingerprint أول 8 أحرف...)
  - عدد محاولات التفعيل
```

---

## سابعاً: pubspec.yaml

```yaml
dependencies:
  flutter:
    sdk: flutter
  flutter_bloc: ^8.x
  flutter_hooks: ^0.20.x
  supabase_flutter: ^2.x    # للاتصال بـ Supabase مباشرة
  http: ^1.x                # للـ Edge Functions
  shared_preferences: ^2.x  # لحفظ حالة الدخول
  share_plus: ^7.x          # لمشاركة المفتاح
```

---

## ثامناً: main.dart

```dart
void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  
  await Supabase.initialize(
    url: 'https://zsifthqgcuyjoybekarg.supabase.co',
    anonKey: 'YOUR_ANON_KEY',
  );
  
  runApp(const AdminApp());
}

// AdminApp:
// تحقق من SharedPreferences لو مسجّل دخول
// لو آه → HomeScreen
// لو لأ → AdminAuthScreen
```

---

## تاسعاً: ترتيب التنفيذ

```
Phase 1: Setup + Theme + Constants
Phase 2: Admin Auth Screen
Phase 3: Generate Service + Cubit + Screen
Phase 4: Licenses Service + Cubit + Screen
Phase 5: Home (BottomNav) + main.dart
```

---

## عاشراً: ملاحظات مهمة

```
1. التطبيق على هاتفك فقط — مش للعملاء
2. ADMIN_SECRET = ElDaleel2024Admin
3. Supabase SERVICE_ROLE_KEY مش موجود في التطبيق
   — بس في Edge Functions على السيرفر
4. اللغة: عربي كامل
5. الألوان: تختار بسيط وعملي
   (مش محتاج يبقى زي POS بالظبط)
```
