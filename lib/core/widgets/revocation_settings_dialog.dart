import 'package:flutter/material.dart';

/// plan_online_migration.md P23 — the exact three values, read directly
/// from the POS client (`licensing_cubit.dart`/`license_models.dart`), not
/// invented here. Matches `licenses.revocation_mode` (POS migration 0009)
/// and `tenants.revocation_mode` (0011)'s own CHECK constraints exactly.
const List<String> revocationModes = [
  'SHOW_ACTIVATION',
  'LOCK_CURRENT_STATE',
  'FORCE_CLOSE',
];

const String defaultSupportContact = 'eldaleelpos@gmail.com';

String revocationModeLabel(String mode) {
  switch (mode) {
    case 'SHOW_ACTIVATION':
      return 'إظهار شاشة التفعيل (الافتراضي)';
    case 'LOCK_CURRENT_STATE':
      return 'قفل الوضع الحالي (قراءة فقط)';
    case 'FORCE_CLOSE':
      return 'إغلاق التطبيق تماماً';
    default:
      return mode;
  }
}

/// The result of [showRevocationSettingsDialog] — `null` means the admin
/// cancelled.
class RevocationSettingsResult {
  final String mode;
  final String? message;
  final String? supportContact;

  const RevocationSettingsResult({
    required this.mode,
    this.message,
    this.supportContact,
  });
}

/// Shared revocation-settings editor — reused as-is for BOTH targets
/// (legacy `licenses` rows and ONLINE `tenants` rows, plan_online_migration.md
/// P23), the same "one widget, caller supplies primitives" shape P7/Phase 19
/// already established for `EntitlementEditorDialog`. Neither target's own
/// data model is referenced here — callers pass the current values and
/// receive a plain result back.
///
/// Explains the `LOCK_CURRENT_STATE` read-only revocation behavior when
/// selected: the POS client handles `LOCK_CURRENT_STATE` in both Legacy
/// `/check` and ONLINE `device-check` by emitting `LicensingLockedReadOnly`
/// with `EntitlementKeys.pos` excluded while preserving other locally cached
/// entitlements for display. Older client versions that do not support this
/// mode may behave differently, and a disconnected device receives the decision
/// only on its next check.
Future<RevocationSettingsResult?> showRevocationSettingsDialog(
  BuildContext context, {
  required String title,
  String? currentMode,
  String? currentMessage,
  String? currentSupportContact,
}) {
  final messageCtrl = TextEditingController(text: currentMessage ?? '');
  final contactCtrl = TextEditingController(
    text: currentSupportContact ?? defaultSupportContact,
  );
  final selectedMode = ValueNotifier<String>(
    revocationModes.contains(currentMode) ? currentMode! : 'SHOW_ACTIVATION',
  );

  return showDialog<RevocationSettingsResult>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: Text(title),
      content: SingleChildScrollView(
        child: ValueListenableBuilder<String>(
          valueListenable: selectedMode,
          builder: (context, mode, _) {
            return Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'وضع الإلغاء',
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 4),
                // Plain selectable rows, not RadioListTile — that widget's
                // own groupValue/onChanged are deprecated in this SDK
                // (superseded by RadioGroup), so this avoids introducing a
                // new deprecation warning for one dialog.
                ...revocationModes.map(
                  (m) => InkWell(
                    onTap: () => selectedMode.value = m,
                    borderRadius: BorderRadius.circular(6),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      child: Row(
                        children: [
                          Icon(
                            mode == m
                                ? Icons.radio_button_checked
                                : Icons.radio_button_unchecked,
                            size: 18,
                            color: mode == m
                                ? Theme.of(context).colorScheme.primary
                                : Colors.grey.shade500,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              revocationModeLabel(m),
                              style: const TextStyle(fontSize: 13),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                if (mode == 'LOCK_CURRENT_STATE')
                  Container(
                    width: double.infinity,
                    margin: const EdgeInsets.only(bottom: 8),
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: Colors.amber.shade50,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: Colors.amber.shade300),
                    ),
                    child: Text(
                      'قفل الوضع الحالي (قراءة فقط): عند وصول قرار الإلغاء '
                      'إلى إصدار يدعم هذا الوضع، يتم منع الوصول إلى نقطة البيع، '
                      'مع إبقاء الأقسام الأخرى المتاحة وفق الصلاحيات المحفوظة '
                      'على الجهاز قابلة للعرض. قد يختلف السلوك في الإصدارات '
                      'القديمة التي لا تدعم هذا الوضع.',
                      style: TextStyle(
                        fontSize: 11,
                        color: Colors.amber.shade900,
                        height: 1.4,
                      ),
                    ),
                  ),
                const SizedBox(height: 8),
                TextField(
                  controller: messageCtrl,
                  minLines: 2,
                  maxLines: 4,
                  decoration: const InputDecoration(
                    labelText: 'رسالة مخصصة (اختياري)',
                    hintText: 'تظهر للعميل عند الإلغاء',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: contactCtrl,
                  decoration: const InputDecoration(
                    labelText: 'جهة اتصال الدعم الفني',
                    border: OutlineInputBorder(),
                  ),
                ),
              ],
            );
          },
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialogContext),
          child: const Text('إلغاء'),
        ),
        ElevatedButton(
          onPressed: () {
            Navigator.pop(
              dialogContext,
              RevocationSettingsResult(
                mode: selectedMode.value,
                message: messageCtrl.text.trim().isEmpty
                    ? null
                    : messageCtrl.text.trim(),
                supportContact: contactCtrl.text.trim().isEmpty
                    ? null
                    : contactCtrl.text.trim(),
              ),
            );
          },
          child: const Text('حفظ'),
        ),
      ],
    ),
  );
}
