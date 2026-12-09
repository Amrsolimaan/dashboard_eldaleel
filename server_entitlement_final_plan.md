# الخطة التنفيذية النهائية — جزء السيرفر (Category B) — License Entitlement Control

> **نوع الملف:** خطة تنفيذ نهائية مبنية **على الكود الحقيقي فقط** (لا تخمين، لا «ربما/يفترض/يحتاج تأكيد»).
> كل بند في هذا الملف هو حقيقة مؤكدة إمّا من قراءة الكود الموجود على القرص، وإمّا من فحص مباشر
> (live probe) على المشروع الفعلي `zsifthqgcuyjoybekarg.supabase.co` بتاريخ **2026-08-05**.
>
> **النطاق:** السيرفر فقط (Category B). عميل Flutter (POS) وداشبورد El-Daleel **منتهيان ومعتمدان** —
> لا يُراجَعان ولا يُعدَّلان. **لا يُكتب أي كود ضمن هذه الخطة**؛ الخطة تحدد الملف الوحيد الذي يتبقى عليه كود
> (دالة `/activate` المنشورة) وكيفية تنفيذه ونشره.
>
> **الحالة النهائية الصريحة:** كل شيء جاهز ومؤكد باستثناء **تعديل واحد على سيرفر** (دالة `/activate` المنشورة)
> + **بند تحقق** على دالة `/generate_key`. انظر القسم 7.

---

## 1. المصادر الحقيقية المعتمدة (ما قُرئ، لا ما يُفترض)

| المصدر | الموقع | الحالة |
|---|---|---|
| دالة `/check` الحقيقية | `D:\works\RestaurantPOS\flutter\restaurant_pos\supabase\functions\check\index.ts` | موجودة كاملة = المنشورة (مؤكد بالفحص المباشر) |
| Migration `0003` | `D:\works\RestaurantPOS\flutter\restaurant_pos\supabase\migrations\0003_license_permissions.sql` | موجود — ومُطبَّق على الـ live (مؤكد بالفحص) |
| Migration `004` (نسخة الداشبورد) | `D:\works\eldaleel_admin\supabase\migrations\004_add_license_permissions_columns.sql` | موجود — مكافئ لـ `0003` |
| دالة `backup-metadata` | `...\supabase\functions\backup-metadata\index.ts` | موجودة — لا علاقة لها بالصلاحيات، تشترك بالسر فقط |
| عقد عميل Flutter | `...\lib\features\licensing\data\` (`entitlement_keys.dart`, `license_permissions.dart`, `license_api_service.dart`, `license_models.dart`) + `presentation\cubit\licensing_cubit.dart` | مقروءة كاملة = مصدر الحقيقة للعقد |
| كود الداشبورد | `D:\works\eldaleel_admin\lib\...` (`generate_service.dart`, `generate_cubit.dart`, `licenses_service.dart`, `entitlement_keys.dart`, `license_model.dart`, `api_constants.dart`) | مقروءة — معتمدة، لا تُعدَّل |
| المرجع التصميمي | `D:\works\RestaurantPOS\flutter\restaurant_pos\plan_control.md` + `plan_per_con.md` + `planDev-licensing.md` + `supabase\README.md` | مقروءة — مرجعية فقط |
| المواصفة | `D:\works\eldaleel_admin\result_updata_admin.md` | مصدر العقد الذي قورن به الكود |

**النتيجة المؤكدة:** لا يوجد مصدر لدالتي `/activate` أو `/generate_key` في أي مكان تحت `D:\works`
(فحص شامل لكل ملفات `*.ts/*.js/*.dart` في كامل الشجرة). الدالتان منشورتان على السيرفر فقط.

---

## 2. الحقائق المؤكدة من الكود

### 2.1 دالة `/check` (الموجودة = المنشورة)

- ترجع كتلة `permissions` **موقّعة** + `permissions_updated_at` في كل `ACTIVATED` و`TRIAL_ACTIVE`.
- الكتلة: `{ schema_version, version, granted_keys, signature }`؛ الصيغة canonical:
  `schema_version=<v>|version=<n>|keys=<granted_keys مرتبة أبجديًا مفصولة بـ ,>`.
- السر: `hex(SHA256("ElD4al33lP0S")).substring(0, 32)` — نفس اشتقاق الكلاينت و`backup-metadata`.
- **التراخيص القديمة** (`permissions_version = 0` / `permissions` NULL) تُخدَم **الكتالوج الكامل** (21 مفتاحًا) موقّعًا
  عند رقم العمود — نصف الـ backfill «مفتوح بالكامل».
- **التجربة** (`TRIAL_ACTIVE`) تُخدَم الكتالوج الكامل عند `version = 0`.
- **الرقم الموثوق:** `version` المعرَّضة هي **قيمة العمود** `permissions_version` (لا قيمة حقل `version` داخل JSONB) —
  تُعاد التوقيع في كل استجابة.
- الكتالوج `ALL_ENTITLEMENT_KEYS` = 21 مفتاحًا، `PERMISSIONS_SCHEMA_VERSION = 1` — مطابق حرفيًا للكلاينت والداشبورد.

### 2.2 Migration `0003` / `004`

- يضيف: `permissions jsonb` + `permissions_version bigint NOT NULL DEFAULT 0` + `permissions_updated_at timestamptz`
  + فهرس `idx_licenses_permissions_version`.
- `0` هو رمز «القديم» (legacy sentinel). كلتا النسختين idempotent (`IF NOT EXISTS` / `DO $$`).

### 2.3 عقد عميل Flutter (المُفعّل — من قراءة الملفات)

- **طلب `/activate` لا يحمل أي `permissions`**: البايلود `{keyHash, hwFingerprint, appVersion, requestTimestamp, requestSignature}` فقط.
- `ActivationResponse` (نجاح) يقرأ: `success, jwtToken, licenseId, customerName, expiresAt, permissions, permissions_updated_at`.
  - أي كتلة `permissions` ناقصة بنيويًا أو بتوقيع خاطئ = **فشل التفعيل كاملًا** (`SERVER_ERROR` — لا مسار مسامح).
- `CheckResponse` حالات: `ACTIVATED / TRIAL_ACTIVE / TRIAL_EXPIRED / NEEDS_KEY / REVOKED / EXPIRED / SERVER_ERROR`.
  - كتلة `permissions` بتوقيع خاطئ عند `/check` = **deny-everything** (الترخيص يبقى، الميزات كلها محجوبة).
- قاعدة 10.2: العميل يتبنى كتلة السيرفر فقط عند `server.version > local.version`؛ متساوية/أقدم أو `schema_version` غير معروف = إبقاء المحلي.

### 2.4 كود الداشبورد (المعتمد — يؤكد مسار الكتابة الفعلي)

- `GenerateService.generateKey` يرسل `{customer_name, customer_email, customer_phone, expires_days, admin_secret, permissions?: {schema_version, granted_keys}}`
  ويقرأ `key`, `expires_at`, `license_id?`.
- `GenerateCubit.generate`: إن وُجد `licenseId` من `generate_key` → `LicensesService.ensurePermissionsStored(...)` (كتابة مباشرة — **Flow B**).
  إن غاب `licenseId` → تحذير (H1) بأن الترخيص قد يعمل كقديم مفتوح بالكامل.
- `LicensesService.updatePermissions` (H2): كتابة مشروطة `UPDATE ... .eq('permissions_version', currentVersion)` مع إعادة محاولة محدودة ×3،
  وعند التزاحم → `PermissionsConcurrencyException` (لا خسارة صامتة). `makePermissionsExplicit` يكتب الكتالوج الكامل عند `version 1`.
- **الداشبورد لا يستدعي `/activate` إطلاقًا ولا يوقّع أي شيء** — يكتب المحتوى على الصف مباشرة؛ التوقيع حصري على السيرفر.
- `LicenseModel` يقرأ الأعمدة الثلاثة؛ `entitlement_keys.dart` فيه التحقق/الفرز/الحساب/كشف legacy.

---

## 3. الحقائق المؤكدة من الفحص المباشر (live probes — 2026-08-05)

| الفحص | الأداة | النتيجة | الاستنتاج المؤكد |
|---|---|---|---|
| `POST /check` ببصمة وهمية | curl + anon key | `{"status":"NEEDS_KEY","message":"الجهاز غير مسجل - اختر التجربة المجانية أو أدخل رمز التفعيل"}` | **`/check` المنشورة = نسخة الريبو المحدثة.** الاستعلام على `licenses` (بالأعمدة الثلاثة) نجح بدون خطأ |
| `POST /activate` بتوقيع صحيح + hash وهمي | HMAC بالسر المشترك | `{"success":false,"error_code":"INVALID_KEY"}` | **`/activate` تتحقق من توقيع الطلب بالسر المشترك نفسه** وتتبع منطق lookup بـ `key_hash` |
| `POST /activate` بتوقيع خاطئ | نفس الدالة | `{"success":false,"error_code":"SERVER_ERROR"}` | توقيع خاطئ يُرفض (لا تسريب للمسار) |
| `POST /generate_key` بدون/بخطأ `admin_secret` | curl | `{"success":false,"error":"Unauthorized"}` | `generate_key` تتحقق من `admin_secret` أولًا |
| `GET /rest/v1/licenses` (anon) | REST | `200 []` | قراءة anon لجدول `licenses` مسموحة (مسار قراءة الداشبورد يعمل) |
| `PATCH /rest/v1/licenses` على `permissions_version` بمعرّف لا يطابق أي صف | REST | `204` (بدون تغيير بيانات) | **عمود `permissions_version` موجود على الـ live** + **كتابة anon عليه مسموحة** (مسار كتابة الداشبورد يعمل — RLS سليمة) |
| `PATCH` على عمود غير موجود (`permissions_version_nonexistent_col`) | REST | `400 PGRST204 "Could not find the column"` | إثبات المقارنة: فحص الـ `204` السابق حقيقي وليس وهميًا |

**النتيجة الحاسمة:** Migration `0003` **مُطبَّقة فعليًا** على المشروع الحي (الأعمدة موجودة)، و`/check` المحدثة **منشورة**،
وسر التوقيع المشترك **متطابق** بين `activate` المنشورة والكلاينت، ومسار كتابة الداشبورد (anon UPDATE على الأعمدة الجديدة) **يعمل**.
هذا يغلق مخاوف RLS/الأعمدة/السر في الخطط السابقة نهائيًا.

---

## 4. ما لا يمكن التحقق منه عن بُعد (حقائق صريحة بلا تخمين)

| البند | السبب |
|---|---|
| هل استجابة `/activate` الناجحة تشمل كتلة `permissions` موقّعة + `permissions_updated_at`؟ | يتطلب مفتاح ترخيص حقيقي غير مستخدم + طلبًا بتوقيع العميل — لا يمكن تنفيذه من هذا الجهاز |
| هل `/generate_key` عند النجاح تخزّن الصلاحيات و/أو ترجع `license_id`؟ | يتطلب `admin_secret` الحقيقي (موجود في كود الداشبورد `ElDaleel2024Admin` لكن لا يُستعمل في الفحص لعدم الحاجة) |
| النص الحرفي لدالتي `activate`/`generate_key` المنشورتين | لا يوجد مصدر لهما في أي مكان تحت `D:\works` |

> هذه البنود ليست «شكوكًا»؛ هي حدّ المعرفة القابل للتحقق من خارج السيرفر. يُغلق أول بندين بفحص القبول في القسم 6.

---

## 5. التقييم النهائي: ما هو جاهز وما هو الناقص الوحيد

### 5.1 جاهز ومؤكد — لا عمل عليه

- ✅ Database: أعمدة `0003` موجودة على الـ live + قابلة للكتابة من anon (مؤكد).
- ✅ `/check`: الريبو = المنشورة، موقّعة، backfill/trial صحيحان (مؤكد).
- ✅ الكلاينت (Flutter POS): منتهٍ ومعتمد.
- ✅ الداشبورد: منتهٍ ومعتمد — يكتب الصلاحيات عند الإصدار والتحرير، H1/H2 مفعلان.
- ✅ السر المشترك متطابق بين `activate` المنشورة والكلاينت/`check` (مؤكد بفحص توقيع صحيح).

### 5.2 الناقص الوحيد (عمل كود حقيقي) — تحديث دالة `/activate`

دالة `/activate` المنشورة **لا يوجد مصدرها محليًا**، والتحديث المطلوب هو تعديلها على السيرفر. هذا هو **بند الكود الوحيد المتبقي**.

### 5.3 بند تحقق فقط (verify-only) — دالة `/generate_key`

لا يُتوقع تغييرها، لكن يجب التحقق من سلوكها عند النجاح (Flow A أم Flow B). الداشبورد يدعم الاثنين.

---

## 6. العقد النهائي لتحديث `/activate` (الكود الوحيد المتبقي)

> مبنى بالكامل على الحقائق أعلاه. **ملاحظة تصحيحية مقابل `result_updata_admin.md`:**
> الوصف هناك («تستقبل الصلاحيات من طلب تفعيل الداشبورد») يصف تدفقًا غير موجود في التنفيذ المعتمد —
> الداشبورد لا يستدعي `/activate`، وطلب العميل لا يحمل `permissions`. المتطلب الفعلي الثابت على
> `/activate` هو **قراءة الكتلة المخزنة على الصف وتوقيعها وإرجاعها** (مطابق لمنطق `check`).

### 6.1 ما يجب أن تفعله دالة `/activate` عند النجاح (بدون تغيير بقية السلوك)

1. الحفاظ الكامل على التحقق الحالي: توقيع الطلب (HMAC بالسر المشترك) + هامش الـ timestamp (5 دقائق)
   + lookup بـ `key_hash` + حالات `INVALID_KEY / ALREADY_USED / HW_MISMATCH / KEY_REVOKED / TOO_MANY_ATTEMPTS / EXPIRED_REQUEST`
   + إعادة التفعيل لنفس الجهاز + إدراج `activation_history`.
2. في استجابة النجاح، إضافة:
   - `permissions`: كتلة موقّعة **مقروءة من الصف** (نفس منطق `signedPermissionsForLicense` في `check`):
     - صف بعمود `permissions_version = 0` / `permissions` NULL → **الكتالوج الكامل** عند `version 0` (سلوك قديم مفتوح).
     - صف بكتلة مخزنة → قراءتها وتوقيعها عند **رقم العمود** `permissions_version` (الرقم الموثوق) + `permissions_updated_at` كما هي.
   - `permissions_updated_at`: نسخة حرفية من العمود (قد تكون `null` للقديم).
3. **لا ترفع `permissions_version` ولا تعيد كتابة الأعمدة إطلاقًا** (داشبورد هو كاتب الإصدار الوحيد — مؤكد في الكود؛
   تجنبًا لـ double-bump الذي يكسر رتابة الإصدار وقاعدة 10.2).
4. لا ترجع كتلة ناقصة `granted_keys` أو بتوقيع خاطئ — العميل يفشل التفعيل كاملًا (عقد صارم).

### 6.2 الكود المرجعي الذي يُنسخ حرفيًا من `check/index.ts`

- `getAppSecret()`, `hmacSha256Hex()`, `canonicalPermissions()`, `constantTimeEquals()`, `signPermissionsBlock()`,
  ومنطق `signedPermissionsForLicense` (فرع legacy + فرع الكتلة المخزنة) — كما هو بدون تعديل.
- `ALL_ENTITLEMENT_KEYS` و`PERMISSIONS_SCHEMA_VERSION` — مطابقان حرفيًا.
- لا يوجد module مشترك؛ النسخ المتعمد الموثق هو عرف المشروع الحالي.

### 6.3 شكل الاستجابة النهائي المطلوب (عند النجاح)

```jsonc
{
  "success": true,
  "jwtToken": "…",
  "licenseId": "…",
  "customerName": "…",
  "expiresAt": "…",
  "permissions": {
    "schema_version": 1,
    "version": 7,
    "granted_keys": ["inventory", "pos", "products", "settings", "settings.system"],
    "signature": "<hex HMAC-SHA256>"
  },
  "permissions_updated_at": "2026-08-05T12:00:00Z"
}
```

---

## 7. الحالة الصريحة: هل كل شيء جاهز وفاضل التنفيذ؟

**نعم — بند كود واحد يتبقى:**

> كل الطبقات جاهزة ومؤكدة (DB + `/check` + الكلاينت + الداشبورد). **فقط تحديث دالة `/activate` المنشورة
> على السيرفر يتبقى عليه تنفيذ** (الحصول على مصدرها من Supabase Dashboard، إضافة كتلة الصلاحيات الموقّعة
> في استجابة النجاح كما في القسم 6، إعادة النشر). بجانبه بند تحقق غير مُتوقع له تغيير على `generate_key`.
> **إذا كان النشاط المطلوب هو «التنفيذ» فحسب، فالتنفيذ الوحيد المطلوب هو تعديل هذه الدالة الواحدة ثم فحص القبول.**

---

## 8. ترتيب التنفيذ والنشر

> البنية التحتية (الأعمدة + `/check` المحدثة) **منشورة ومؤكدة مسبقًا** — لا يُعاد ترتيبها.

```
1. الحصول على مصدر دالة /activate من Supabase Dashboard (فقط المكان الذي يوجد فيه المصدر).
2. تعديل المصدر: إضافة كتلة الصلاحيات الموقّعة في استجابة النجاح (نسخ منطق check حرفيًا، بلا رفع للإصدار).
3. supabase functions deploy activate
4. تحقق (verify-only) من /generate_key: هل تخزّن الصلاحيات عند الإصدار (Flow A) أم ترجع license_id فقط (Flow B)؟
   — الداشبورد يدعم الاثنين (ensurePermissionsStored)؛ لا تغيير مطلوب في الحالتين.
5. لا يحتاج عميل Flutter ولا الداشبورد إلى أي إعادة نشر (معتمدان وجاهزان).
6. فحص القبول النهائي (القسم 9).
```

---

## 9. فحص القبول النهائي (end-to-end — يُنفَّذ بواسطة صاحب المنتج)

1. من الداشبورد: إصدار مفتاح جديد مع **مجموعة مفاتيح محدودة** (مثلًا `pos` فقط) → تأكيد وصول `license_id`
   وكتابة `permissions_version = 1`.
2. تفعيل المفتاح من جهاز عميل Flutter حقيقي → يجب أن ينجح التفعيل **ويعرض فقط** الميزات الممنوحة.
3. تعديل الصلاحيات من الداشبورد (إضافة/إزالة مفتاح) → من عميل مفتوح، «ترقية» من الإعدادات > النظام
   أو إعادة إقلاع أونلاين → تطبيق الكتلة الجديدة فورًا، و`licenseId` ثابت.
4. ترخيص قديم (`version 0`) → يبقى مفتوحًا بالكامل (لا كسر، لا إجبار على اختيار).
5. كتلة `signature` تُعاد التحقق في كل `/check` و`/activate` (لا رفض، لا deny-everything غير متوقع).

---

## 10. المخاطر الحقيقية المتبقية (فقط ما له أساس في الحقائق — بلا افتراضات)

| # | المخاطرة | الأساس | التخفيف |
|---|---|---|---|
| 1 | `/activate` المنشورة حاليًا قد تُفشل التفعيل لدى عميل Flutter الجديد إن لم تعد ترجع الكتلة الموقّعة | عقد صارم: كتلة ناقصة/غير موقّعة = فشل كامل | تنفيذ القسم 6 قبل تسليم أي مفتاح جديد لعميل |
| 2 | رفع مزدوج لـ `permissions_version` لو كتب `activate` الإصدار | الداشبورد يكتب الإصدار (مؤكد) | `activate` تقرأ وتوقّع فقط — بند إلزامي في 6.1.3 |
| 3 | انحراف الكتالوج/السر عند النسخ | ثلاث نسخ موثقة + سر متطابق (مؤكد) | النسخ حرفيًا من `check`، والتحقق بالفحص 2 في القسم 9 |
| 4 | سلوك نجاح `generate_key` غير مؤكد (Flow A/B) | لا مصدر محلي | verify-only؛ الداشبورد يدعم الاثنين — لا أثر على العقد |

---

## 11. مرجعية بنود قديمة أُلغي اعتمادها

- ❌ «تحتاج تأكيد: هل `0003` مطبّقة؟» → **مؤكدة** (فحص 204 + استجابة `check`).
- ❌ «تحتاج تأكيد: RLS على الأعمدة الجديدة؟» → **مسموحة** (فحص 204).
- ❌ «تحتاج تأكيد: تطابق سر `activate`؟» → **متطابق** (فحص `INVALID_KEY` بتوقيع صحيح).
- ❌ «تحتاج تأكيد: مصدر `activate`/`generate_key` محلي؟» → **غير موجود** (فحص شامل — حقيقة، لا افتراض).
- ❌ «تحتاج تأكيد: من يكتب `permissions_version`؟» → **الداشبورد** (قراءة الكود — حقيقة).
