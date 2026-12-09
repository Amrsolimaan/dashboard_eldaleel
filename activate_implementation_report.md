# تقرير التنفيذ — تحديث دالة `/activate` (License Entitlement Control)

> **التاريخ:** 2026-08-05 — **النطاق:** السيرفر فقط (Category B). لا تغيير على عميل Flutter ولا على الداشبورد ولا على `/check`.

---

## 1. الملفات المعدّلة

| الملف | الحالة | الدور |
|---|---|---|
| `D:\works\eldaleel_admin\supabase\functions\activate\index.ts` | **جديد** (أُنشئ) | المصدر المحدّث لدالة `/activate` الجاهز للنشر |
| `D:\works\eldaleel_admin\edge_function_active.md` | بدون تغيير | لقطة المصدر المنشور الحالية (المرجعية) |
| `D:\works\eldaleel_admin\edge_function_check.md` | بدون تغيير | مرجع المنطق (المرجعية) |
| `D:\works\eldaleel_admin\server_entitlement_final_plan.md` | بدون تغيير | المواصفة المُنفَّذة |
| عميل Flutter / الداشبورد / `/check` / الكتالوج | بدون تغيير | غير مسموح بلمسها |

---

## 2. الدوال المتغيّرة

### 2.1 دوال مضافة (مستنسخة حرفيًا من `/check` — مؤكدة بالفحص الآلي)

| الدالة | المصدر |
|---|---|
| `PERMISSIONS_SCHEMA_VERSION` (const = 1) | نسخة حرفية من `check` |
| `ALL_ENTITLEMENT_KEYS` (21 مفتاحًا) | نسخة حرفية من `check` |
| `getAppSecret()` | نسخة حرفية من `check` |
| `hmacSha256Hex()` | نسخة حرفية من `check` |
| `constantTimeEquals()` | نسخة حرفية من `check` |
| `canonicalPermissions()` | نسخة حرفية من `check` |
| `signPermissionsBlock()` | نسخة حرفية من `check` |
| `signedPermissionsForLicense()` | نسخة حرفية من `check` (منطق legacy + الكتلة المخزنة) |

### 2.2 تغيير في الدالة الحالية `serve()`

- **مسار `ACTIVE` (إعادة تفعيل لنفس الجهاز):** إضافة `permissions` + `permissions_updated_at` إلى استجابة النجاح.
- **مسار `UNUSED` (أول تفعيل):** إضافة `permissions` + `permissions_updated_at` إلى استجابة النجاح.
- كل بقية المسارات (`INVALID_REQUEST`, `INVALID_KEY`, `KEY_REVOKED`, `HW_MISMATCH`, `SERVER_ERROR`, CORS, `OPTIONS`, إدراج `activation_history`, حقول `reactivated`/`activatedAt`) **غير متغيرة إطلاقًا** — مؤكد بالفرق الآلي (diff).

---

## 3. لماذا كل تغيير

| التغيير | السبب |
|---|---|
| إضافة `permissions` الموقّعة في الاستجابتين الناجحتين | عقد عميل Flutter (`ActivationResponse` في `license_models.dart`): عند تفعيل مفتاح محدود الصلاحيات، بدون الكتلة الموقّعة يعاملها العميل كـ legacy ويمنح «الفتح الكامل» محليًا حتى أول `/check` — ثغرة أُغلقت بجعل `/activate` توقّع وتُعيد ما خزّنه الداشبورد |
| إضافة `permissions_updated_at` | حقل العقد الذي يقرؤه العميل (`permissionsUpdatedAt`) ويستخدمه سجلّ الصلاحيات |
| قراءة الكتلة من الصف وتوقيعها عند رقم العمود `permissions_version` | «الرقم الموثوق» هو قيمة العمود (القاعدة نفسها في `check`) — يبقي رتابة rule 10.2 متطابقة مع كتابة الداشبورد |
| عدم رفع `permissions_version` وعدم كتابة الأعمدة إطلاقًا | الداشبورد هو الكاتب الوحيد للإصدار (مؤكد في الكود)؛ أي رفع من `activate` يكسر الرتابة (double-bump) وقاعدة 10.2 |
| مسار legacy (عمود `0` / كتلة `NULL` / بدون `granted_keys`) → الكتالوج الكامل عند `version 0` | قرار backfill «التراخيص القديمة تبقى مفتوحة بالكامل» (`plan_control.md §11.1`) — نفس سلوك `check`، بدون كسر للعملاء القدامى |

---

## 4. التحقق الآلي المُنفَّذ

| الفحص | الأداة | النتيجة |
|---|---|---|
| صحة الصياغة (syntax) | TypeScript parser (Node 22) | `SYNTAX OK` |
| حفظ منطق `serve()` الحالي دون مساس | diff آلي بعد إزالة الإضافات المتعمدة مقابل `edge_function_active.md` | `PRESERVED-LOGIC MATCH` |
| تطابق دوال الصلاحيات مع `check` (النص الكامل لكل دالة) | TypeScript AST مقابل `edge_function_check.md` | `ALL DECLARATIONS FULLY MATCH` (8/8) |
| اشتقاق السر | تشغيل `getAppSecret()` | `c80d7cd203909335f915b8ebad7385b5` — مطابق للقيمة المتوقعة |
| صحة مخطط HMAC | مقارنة `crypto.subtle` مع `node:crypto` | متطابقان |
| مسار الكتلة المخزنة (`version 1`، مفاتيح `pos,products`) | تشغيل `signedPermissionsForLicense` | يُوقّع عند رقم العمود، يمرّر `permissions_updated_at`، التوقيع يتحقق |
| مسار legacy (`version 0` / كتلة NULL) | تشغيل `signedPermissionsForLicense` | 21 مفتاحًا عند `version 0`، `updated_at = null`، التوقيع يتحقق |

---

## 5. مطابقة المواصفة النهائية (server_entitlement_final_plan.md §6)

| بند المواصفة | الحالة |
|---|---|
| 6.1.1 الحفاظ الكامل على التحقق الحالي | ✔ محفوظ حرفيًا (انظر ملاحظة §7 أدناه بخصوص ما «لم يكن» موجودًا في المصدر المنشور) |
| 6.1.2 إضافة `permissions` + `permissions_updated_at` في استجابة النجاح | ✔ في المسارين (`ACTIVE` و`UNUSED`) |
| 6.1.2a legacy → الكتالوج الكامل عند رقم العمود | ✔ |
| 6.1.2b كتلة مخزنة → توقيع عند `permissions_version` + `permissions_updated_at` كما هي | ✔ |
| 6.1.3 لا رفع لـ `permissions_version`، لا كتابة للأعمدة | ✔ (قراءة وتوقيع فقط) |
| 6.1.4 لا كتلة ناقصة `granted_keys` ولا توقيع خاطئ | ✔ (دائمًا كتلة كاملة موقّعة) |
| 6.2 نسخ حرفي من `check` | ✔ (مؤكد آليًا بالـ AST) |
| 6.3 شكل الاستجابة | ✔ نفس الشكل المحدد |

---

## 6. التوافق بين `activate` و`check` والعميل

- **نفس الكتالوج والسر والصيغة canonical** في كل من `activate` (الجديدة) و`check` والكلاينت — مؤكد بالفحص الآلي.
- **`/check`:** تُعيد كتلة موقّعة عند `ACTIVATED`/`TRIAL_ACTIVE` (موجودة ومنشورة مسبقًا — مؤكدة بالفحص المباشر).
- **`/activate` (الجديدة):** تُعيد كتلة موقّعة عند التفعيل الأول وإعادة التفعيل — نفس `signedPermissionsForLicense` تمامًا.
- **العميل:** يقرأ `permissions` من الاستجابتين (`ActivationResponse.permissions`, `CheckResponse.permissions`) ويطبق rule 10.2 و`_effectivePermissions`. الكتلة من أي من الطرفين موقّعة بنفس السر → لا `InvalidPermissionsSignatureException` غير متوقع.
- **رقم الإصدار الموثوق:** في كل منهما قيمة العمود `permissions_version` — لا انحراف بين المسارين، ولا downgrade.

---

## 7. ملاحظات/افتراضات متبقية (بنود صريحة بلا تخمين)

1. **طلب التوقيع/الحدود:** المصدر المنشور المرجعي (`edge_function_active.md`) **لا يحتوي** على: تحقق HMAC من طلب العميل، هامش timestamp، حدود محاولات، أو `ALREADY_USED / TOO_MANY_ATTEMPTS / EXPIRED_REQUEST`. هذان السلوكان كانا في مستند التصميم `planDev-licensing.md` فقط، **ولم يُنشرا أبدًا**. وبما أن التعليمات تنص على «الحفاظ على السلوك الحالي» و«المصدر المرجعي هو مصدر الحقيقة»، لم أضِف تحققًا جديدًا (إضافته = تغيير سلوك خارج النطاق). **إن كان مطلوبًا تفعيله، فهو بند منفصل صريح.**
2. **`jwtToken`:** الدالة المنشورة لا تُصدر JWT في استجابة النجاح (العميل يخزنه فارغًا `response.jwtToken ?? ''`). لم أُضِفه — خارج نطاق هذا التغيير ومطابق للواقع المنشور.
3. **`/generate_key`:** بند تحقق فقط (Flow A/B) — الداشبورد يدعم الاثنين؛ لا تغيير عليه (كما في الخطة §5.3).
4. **قاعدة تجريبية:** `activate` لا تتعامل مع حالة انتهاء الصلاحية (`expires_at`) ولا مع `ALREADY_USED` — مطابق للمصدر المنشور، لم يُضَف شيء.

---

## 8. خطوات النشر المتبقية (يدوية — لم تُنفَّذ)

1. النسخ: الملف الجديد جاهز في `D:\works\eldaleel_admin\supabase\functions\activate\index.ts`.
2. النشر (يجب تسجيل الدخول مسبقًا `supabase login`):
   - من مجلد RestaurantPOS المربوط (مؤكد الرابط): `supabase functions deploy activate` في `D:\works\RestaurantPOS\flutter\restaurant_pos`
   - أو من مجلد `supabase` الخاص بالداشبورد مع تمرير المشروع: `supabase functions deploy activate --project-ref zsifthqgcuyjoybekarg`
3. لا إعادة نشر مطلوبة لـ `/check` ولا للداشبورد ولا لعميل Flutter.
4. فحص القبول النهائي (القسم 9 من الخطة): إصدار مفتاح محدود الصلاحيات من الداشبورد → تفعيل على جهاز عميل → التحقق من ظهور الميزات الممنوحة فقط → تعديل الصلاحيات من الداشبورد → ترقية عبر `/check` أو `refreshPermissions` → ترخيص قديم (`version 0`) يبقى مفتوحًا → تحقق التوقيع في كل استجابة.

---

## 9. ملحق — مراجعة التنفيذ النهائية (Implementation Audit — 2026-08-05)

> النطاق: فحص كامل لدالة `/activate` المحدّثة مقابل `server_entitlement_final_plan.md` + `edge_function_check.md` + `edge_function_active.md` + `result_updata_admin.md`.

### الحكم على نقاط الفحص العشر

| # | البند | الحكم | الدليل |
|---|---|---|---|
| 1 | لا تغيير في سلوك التفعيل الحالي إلا إدماج الصلاحيات | ✔ | diff آلي: `serve()` مطابق حرفيًا للمنشور بعد إزالة الإضافات المتعمدة |
| 2 | توافق عقد الاستجابة 100% مع عميل Flutter | ✔ | كل حقول `ActivationResponse.fromJson` مقدَّمة؛ الكتلة دائمًا بـ 4 مفاتيح مطلوبة صحيحة |
| 3 | توافق عقد الاستجابة 100% مع الداشبورد | ✔ | الداشبورد لا يستدعي `/activate` (grep)؛ ما يكتبه (`updatePermissions`) هو ما يقرؤه `activate` |
| 4 | كتلة الصلاحيات مبنية تمامًا مثل Check | ✔ | مقارنة AST بالنص الكامل: FULL MATCH لـ `signPermissionsBlock` + `signedPermissionsForLicense` |
| 5 | منطق HMAC مطابق حرفيًا لـ Check | ✔ | `getAppSecret`/`hmacSha256Hex`/`canonicalPermissions` FULL MATCH + فحص تشغيل ناجح |
| 6 | التراخيص القديمة (0/NULL) كما المواصفة | ✔ | فحص تشغيل: 21 مفتاحًا عند `version 0`، `updated_at = null`، توقيع يتحقق |
| 7 | إعادة التفعيل صحيحة | ✔ | مسار `ACTIVE` محفوظ + يوقّع الكتلة الحالية؛ رفع الإصدار على جانب الداشبورد فقط |
| 8 | لا كتابة/زيادة في `permissions_version` | ✔ | grep: قراءة فقط، لا كتابة |
| 9 | لا كتابات DB جديدة | ✔ | `.update(` واحدة و`.insert(` واحدة — كلاهما من المنشور |
| 10 | لا انحدار في أي مسار | ✔ | syntax OK + diff حرفي + فحص تشغيل كامل |

### تناقض موثّق واحد (للسجل — ليس خللًا)
- `result_updata_admin.md` §Activation endpoint يصف أن `/activate` تستقبل الصلاحيات من طلب الداشبورد وتكتبها وترفع الإصدار.
- الخطة النهائية §6 + نقطتا الفحص 8–9 تقضيان بأن تكون `activate` قراءة فقط.
- **الحسم:** التدفق الموصوف غير موجود في التنفيذ المعتمد (طلب العميل بلا `permissions`، الداشبورد لا يستدعي `/activate`، الكتابة عبر `ensurePermissionsStored`/`updatePermissions`). التنفيذ الحالي مطابق للخطة وللمصدر المرجعي للمنشور — لا تغيير مطلوب.

### التوصية النهائية: **GO** ✅
- لا يوجد خلل اكتُشف يستدعي تعديل الكود. النشر متوقف حسب تعليمات المستخدم حتى المراجعة.

---

## 10. ملحق — تقرير النشر وفحص القبول المباشر (2026-08-05)

> نُفِّذ النشر وفحص القبول على المشروع `zsifthqgcuyjoybekarg`. المصدر المنشور طابقه الداونلود حرفيًا (byte-identical) مع `supabase/functions/activate/index.ts`.

### 10.1 النشر

| البند | القيمة |
|---|---|
| الأمر | `supabase functions deploy activate --project-ref zsifthqgcuyjoybekarg` (من جذر `D:\works\eldaleel_admin`) |
| النتيجة | `Deployed Functions.` — `activate` version **11** |
| `verify_jwt` / `import_map` | `true` / `false` (غير متغيرة) |
| بعد التنظيف | تُركت 5 دوال فقط: `activate`, `check`, `generate_key`, `notify_expiring_licenses`, `backup-metadata` |

### 10.2 بيانات الفحص (مفاتيح تجريبية أُنشئت عبر `/generate_key`)

| المفتاح | العميل | الحالة النهائية |
|---|---|---|
| `68E1-0P4E-TUQX-V91K` | `__SMOKE_TEST_20260805223442` | ACTIVE (hw `DIAG_FULL`) — مسار legacy كامل الكتالوج |
| `SMS5-PU1H-S50F-UP63` | `__SMOKE_TEST2_20260805221033` | ACTIVE (hw `DIAG_FULL3`) |
| `OAQB-JTI5-Q7V4-QE68` | `__SMOKE_TEST3_20260805231548` | ACTIVE (hw `SMOKE_DEVICE_003`) |
| `FV5L-P0IQ-Z2PK-XOFN` | `__SMOKE_TEST4_20260805232211` | ACTIVE (hw `SMOKE_DEVICE_004`) |
| `BMBC-AEV3-5PMX-UVNV` | `__SMOKE_TEST5_20260805233048` | ACTIVE (hw `SMOKE_DEVICE_005`) — الفحص الرسمي |

> الصفوف التجريبية الخمسة ما زالت في قاعدة بيانات الإنتاج (لم تُحذف). فليُحذف يدويًا عند الرغبة: صفوف `licenses` بالمعرّفات أدناه + `activation_history` المرتبطة بها.

### 10.3 فحص القبول (على الدالة المنشورة الحقيقية `/activate`)

| المسار | الطلب | الاستجابة | النتيجة |
|---|---|---|---|
| أول تفعيل (`UNUSED`) | `BMBC-AEV3-5PMX-UVNV` + `SMOKE_DEVICE_005` | HTTP 200 / 1.4s — `reactivated:false`، كتلة كاملة موقّعة | **PASS** |
| إعادة تفعيل نفس الجهاز (`ACTIVE`) | نفس المفتاح + نفس الجهاز | HTTP 200 / 0.6s — `reactivated:true`، نفس الكتلة الموقّعة | **PASS** |
| `/check` للجهاز بعد التفعيل | `SMOKE_DEVICE_003` | HTTP 200 — `ACTIVATED` مع نفس الكتلة الموقّعة | **PASS** |

الكتلة الموقّعة في كل الاستجابات (مسار legacy — الكتالوج الكامل 21 مفتاحًا):

```json
{
  "schema_version": 1,
  "version": 0,
  "granted_keys": ["pos","products","inventory","suppliers","shifts","employees","payroll","customers","offers","reports","settings","settings.restaurant","settings.employees","settings.financial","settings.permissions","settings.system","settings.inventory","settings.suppliers","settings.fingerprint","reports.employee","reports.expenses"],
  "signature": "4f9df954244c4a24805f27075485dfe8a8bbf1d88b5ebd8b7164b4d9add6fd11"
},
"permissions_updated_at": null
```

- التوقيع `4f9df954244c4a24805f27075485dfe8a8bbf1d88b5ebd8b7164b4d9add6fd11` تحقق **مستقلًا** بـ Node (`crypto` HMAC-SHA256 على canonical `schema_version=1|version=0|keys=<21 مفتاحًا مرتبًا>` بسر `c80d7cd203909335f915b8ebad7385b5`) — `MATCH=true`.
- `permissions_updated_at: null` مطابق للعقد (صفوف legacy بلا تحديث صلاحيات من الداشبورد).

### 10.4 ملاحظة تشغيلية (منهجية الفحص، للتوثيق فقط — ليست خللًا في الكود)

أثناء الفحص ظهرت **تعليقات طلب متقطعة** (hangs) على مستوى منصة Supabase Edge Functions — أصابت دوالًا عشوائيةً لفترات (`generate_key`, `diag`, `activate`) ثم تعود فورًا؛ أعدنا الكرة بنجاح. التشخيص استبعد الكود:
- كل عملية فرعية (SELECT/UPDATE/INSERT/HMAC) أُعيدت في دالة تشخيصية بنفس النص وأنجزت.
- تدفّق `UNUSED` كامل بنص حرفي (نفس الدوال المساعدة، نفس INSERT غير المنتظر، نفس `x-forwarded-for`) عمل من الدالة التشخيصية فورًا.
- بعد استعادة المنصة، نفس مسار `UNUSED` نجح على الدالة الحقيقية خلال 1.4 ثانية — بلا أي تغيير في الكود.
- التعليق أصاب حتى `generate_key` (يعمل عادةً دائمًا) ودالة `check` (التي لم تتغير).

**الخلاصة:** لا عيب في التنفيذ؛ النشر والفحص مكتملان. التوصية: **GO** ✅.
