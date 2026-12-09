import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_hooks/flutter_hooks.dart';

import '../cubit/tenant_suspension_cubit.dart';
import '../tenant_suspension_texts.dart';

const int _reasonMinLength = 3;
const int _reasonMaxLength = 500;

/// One suspend / restore the admin asked for.
class SuspensionRequest {
  const SuspensionRequest({
    required this.restore,
    required this.objectType,
    required this.objectId,
    required this.name,
    required this.isBranch,
  });

  final bool restore;
  final String objectType;
  final String objectId;
  final String name;
  final bool isBranch;
}

/// The full flow of one action: confirmation (with the object name) → reason
/// dialog → the cubit call → a short message. A success reloads the list (the
/// cubit does it); `changed:false` shows that the state had already changed.
Future<void> runSuspensionAction(
  BuildContext context,
  TenantSuspensionCubit cubit,
  SuspensionRequest request,
) async {
  final confirmed = await _showConfirm(context, request);
  if (confirmed != true || !context.mounted) return;
  final reason = await showSuspensionReasonDialog(
    context,
    restore: request.restore,
  );
  if (reason == null || !context.mounted) return;

  final outcome = await cubit.perform(
    suspend: !request.restore,
    objectType: request.objectType,
    objectId: request.objectId,
    reason: reason,
  );
  if (!context.mounted) return;
  switch (outcome.kind) {
    case SuspensionOutcomeKind.signedOut:
      return;
    case SuspensionOutcomeKind.done:
      _snack(
        context,
        suspensionDoneMessage(restore: request.restore, name: request.name),
        Colors.green,
      );
    case SuspensionOutcomeKind.alreadyChanged:
      _snack(context, suspensionAlreadyChanged, Colors.orange);
    case SuspensionOutcomeKind.failed:
      _snack(context, outcome.message, Colors.red);
  }
}

void _snack(BuildContext context, String text, Color color) {
  ScaffoldMessenger.of(
    context,
  ).showSnackBar(SnackBar(content: Text(text), backgroundColor: color));
}

Future<bool?> _showConfirm(BuildContext context, SuspensionRequest request) {
  final restore = request.restore;
  final text = restore
      ? restoreConfirmText(name: request.name, isBranch: request.isBranch)
      : suspendConfirmText(name: request.name, isBranch: request.isBranch);
  return showDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      scrollable: true,
      title: Row(
        children: [
          Icon(
            restore ? Icons.play_circle_outline_rounded : Icons.pause_circle,
            color: restore ? Colors.green : Colors.orange,
          ),
          const SizedBox(width: 8),
          Expanded(child: Text(restore ? 'تأكيد الاستعادة' : 'تأكيد الإيقاف')),
        ],
      ),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 520),
        child: Text(text, style: const TextStyle(fontSize: 13, height: 1.5)),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialogContext, false),
          child: const Text('رجوع'),
        ),
        ElevatedButton(
          style: ElevatedButton.styleFrom(
            backgroundColor: restore ? Colors.green : Colors.red,
          ),
          onPressed: () => Navigator.pop(dialogContext, true),
          child: Text(restore ? restoreLabel : suspendLabel),
        ),
      ],
    ),
  );
}

/// Asks for the required reason. Returns the trimmed text (3..500 characters)
/// or `null` when dismissed. The server stays the authority.
Future<String?> showSuspensionReasonDialog(
  BuildContext context, {
  required bool restore,
}) {
  return showDialog<String>(
    context: context,
    builder: (_) => _ReasonDialog(restore: restore),
  );
}

class _ReasonDialog extends HookWidget {
  const _ReasonDialog({required this.restore});

  final bool restore;

  @override
  Widget build(BuildContext context) {
    final controller = useTextEditingController();
    final error = useState<String?>(null);

    void submit() {
      final reason = controller.text.trim();
      if (reason.length < _reasonMinLength ||
          reason.length > _reasonMaxLength) {
        error.value = reasonRequiredError;
        return;
      }
      Navigator.pop(context, reason);
    }

    return AlertDialog(
      scrollable: true,
      title: Text(restore ? restoreReasonTitle : suspendReasonTitle),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 520),
        child: TextField(
          controller: controller,
          autofocus: true,
          minLines: 2,
          maxLines: 5,
          inputFormatters: [LengthLimitingTextInputFormatter(_reasonMaxLength)],
          onChanged: (_) => error.value = null,
          decoration: InputDecoration(
            hintText: reasonHint,
            errorText: error.value,
            prefixIcon: const Icon(Icons.edit_note_rounded),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('إلغاء'),
        ),
        ElevatedButton(
          style: ElevatedButton.styleFrom(
            backgroundColor: restore ? Colors.green : Colors.red,
          ),
          onPressed: submit,
          child: Text(restore ? restoreLabel : suspendLabel),
        ),
      ],
    );
  }
}
