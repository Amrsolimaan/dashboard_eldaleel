import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_hooks/flutter_hooks.dart';

import '../../data/tenant_menu_service.dart';
import '../cubit/tenant_menu_cubit.dart';
import '../tenant_menu_texts.dart';

const int _reasonMinLength = 3;
const int _reasonMaxLength = 500;

void menuSnack(BuildContext context, String text, Color color) {
  ScaffoldMessenger.of(
    context,
  ).showSnackBar(SnackBar(content: Text(text), backgroundColor: color));
}

/// A confirmation dialog; `true` only when the admin confirmed.
Future<bool> showMenuConfirm(
  BuildContext context, {
  required String title,
  required String text,
  required String confirmLabel,
  bool danger = false,
}) async {
  final result = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      scrollable: true,
      title: Row(
        children: [
          Icon(
            danger ? Icons.warning_amber_rounded : Icons.help_outline_rounded,
            color: danger ? Colors.red : Colors.indigo,
          ),
          const SizedBox(width: 8),
          Expanded(child: Text(title)),
        ],
      ),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 520),
        child: Text(text, style: const TextStyle(fontSize: 13, height: 1.5)),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialogContext, false),
          child: const Text(menuBack),
        ),
        ElevatedButton(
          style: ElevatedButton.styleFrom(
            backgroundColor: danger ? Colors.red : Colors.indigo,
          ),
          onPressed: () => Navigator.pop(dialogContext, true),
          child: Text(confirmLabel),
        ),
      ],
    ),
  );
  return result == true;
}

/// Asks for the required reason (3..500 characters, trimmed). `null` when
/// dismissed. An empty reason can never be submitted; the server stays the
/// authority.
Future<String?> showMenuReasonDialog(
  BuildContext context, {
  required String title,
  required String confirmLabel,
  String? note,
  bool danger = false,
}) {
  return showDialog<String>(
    context: context,
    builder: (_) => _ReasonDialog(
      title: title,
      confirmLabel: confirmLabel,
      note: note,
      danger: danger,
    ),
  );
}

class _ReasonDialog extends HookWidget {
  const _ReasonDialog({
    required this.title,
    required this.confirmLabel,
    required this.note,
    required this.danger,
  });

  final String title;
  final String confirmLabel;
  final String? note;
  final bool danger;

  @override
  Widget build(BuildContext context) {
    final controller = useTextEditingController();
    final error = useState<String?>(null);

    void submit() {
      final reason = controller.text.trim();
      if (reason.length < _reasonMinLength || reason.length > _reasonMaxLength) {
        error.value = menuReasonRequired;
        return;
      }
      Navigator.pop(context, reason);
    }

    return AlertDialog(
      scrollable: true,
      title: Text(title),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 520),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (note != null) ...[
              Text(
                note!,
                style: TextStyle(
                  fontSize: 12,
                  height: 1.5,
                  color: Colors.grey.shade800,
                ),
              ),
              const SizedBox(height: 10),
            ],
            TextField(
              controller: controller,
              autofocus: true,
              minLines: 2,
              maxLines: 5,
              inputFormatters: [
                LengthLimitingTextInputFormatter(_reasonMaxLength),
              ],
              onChanged: (_) => error.value = null,
              decoration: InputDecoration(
                hintText: menuReasonHint,
                errorText: error.value,
                prefixIcon: const Icon(Icons.edit_note_rounded),
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text(menuCancel),
        ),
        ElevatedButton(
          style: ElevatedButton.styleFrom(
            backgroundColor: danger ? Colors.red : Colors.indigo,
          ),
          onPressed: submit,
          child: Text(confirmLabel),
        ),
      ],
    );
  }
}

/// Runs one gateway action through the cubit and tells the admin how it
/// ended (success text, "nothing changed", or the mapped Arabic error).
Future<void> runMenuAction(
  BuildContext context,
  TenantMenuCubit cubit, {
  required Future<Map<String, dynamic>> Function(TenantMenuService service) run,
  required String success,
}) async {
  final outcome = await cubit.perform(run);
  if (!context.mounted) return;
  switch (outcome.kind) {
    case MenuOutcomeKind.signedOut:
      return;
    case MenuOutcomeKind.done:
      menuSnack(context, success, Colors.green);
    case MenuOutcomeKind.unchanged:
      menuSnack(context, 'لم يتغيّر شيء: الحالة كانت كذلك بالفعل.', Colors.orange);
    case MenuOutcomeKind.failed:
      menuSnack(context, outcome.message, Colors.red);
  }
}
