import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_hooks/flutter_hooks.dart';

import '../../data/tenant_menu_models.dart';
import '../tenant_menu_texts.dart';

/// Result of the activate dialog.
class MenuActivateForm {
  const MenuActivateForm({
    this.months,
    this.expiresAt,
    this.startsAt,
    required this.graceDays,
    required this.customDomainsAllowed,
    this.maxMenus,
    required this.notes,
    required this.allowedTemplates,
  });

  final int? months;
  final String? expiresAt;
  final String? startsAt;
  final int graceDays;
  final bool customDomainsAllowed;
  final int? maxMenus;
  final String notes;
  final List<String> allowedTemplates;
}

/// Result of the renew dialog (months OR an exact date) + the reason.
class MenuRenewForm {
  const MenuRenewForm({this.months, this.expiresAt, required this.reason});

  final int? months;
  final String? expiresAt;
  final String reason;
}

/// Result of the expiry dialog.
class MenuExpiryForm {
  const MenuExpiryForm({required this.expiresAt, required this.reason});

  final String expiresAt;
  final String reason;
}

/// Result of the options dialog.
class MenuOptionsForm {
  const MenuOptionsForm({
    required this.customDomainsAllowed,
    required this.maxMenus,
    required this.graceDays,
    required this.notes,
    required this.allowedTemplates,
  });

  final bool customDomainsAllowed;
  final int? maxMenus;
  final int graceDays;
  final String notes;
  final List<String> allowedTemplates;
}

Future<MenuActivateForm?> showMenuActivateDialog(
  BuildContext context,
  MenuDetail detail,
) {
  return showDialog<MenuActivateForm>(
    context: context,
    builder: (_) => _ActivateDialog(detail: detail),
  );
}

Future<MenuRenewForm?> showMenuRenewDialog(BuildContext context) {
  return showDialog<MenuRenewForm>(
    context: context,
    builder: (_) => const _RenewDialog(),
  );
}

Future<MenuExpiryForm?> showMenuExpiryDialog(
  BuildContext context,
  DateTime? current,
) {
  return showDialog<MenuExpiryForm>(
    context: context,
    builder: (_) => _ExpiryDialog(current: current),
  );
}

Future<MenuOptionsForm?> showMenuOptionsDialog(
  BuildContext context,
  MenuDetail detail,
) {
  return showDialog<MenuOptionsForm>(
    context: context,
    builder: (_) => _OptionsDialog(detail: detail),
  );
}

Future<DateTime?> _pickDate(BuildContext context, DateTime? initial) {
  final now = DateTime.now();
  final start = initial ?? now.add(const Duration(days: 30));
  return showDatePicker(
    context: context,
    initialDate: start.isBefore(now) ? now : start,
    firstDate: DateTime(now.year - 1),
    lastDate: DateTime(now.year + 10),
    helpText: menuDatePickerHelp,
  );
}

/// A button showing the picked date (or [label]) that opens the date picker.
class _DateField extends StatelessWidget {
  const _DateField({
    required this.label,
    required this.value,
    required this.onPick,
    this.onClear,
  });

  final String label;
  final DateTime? value;
  final VoidCallback onPick;
  final VoidCallback? onClear;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: OutlinedButton.icon(
            onPressed: onPick,
            icon: const Icon(Icons.event_rounded),
            label: Align(
              alignment: AlignmentDirectional.centerStart,
              child: Text(value == null ? label : '$label: ${menuDate(value)}'),
            ),
          ),
        ),
        if (value != null && onClear != null)
          IconButton(
            tooltip: 'مسح',
            onPressed: onClear,
            icon: const Icon(Icons.clear_rounded),
          ),
      ],
    );
  }
}

const Widget _gap = SizedBox(height: 12);

/// The allowed-templates control (plan_menu_web.md §2.6, Phase X4): one chip
/// per template, any number selected (one, several or all). The chips wrap
/// to the dialog's width, so nothing overflows on a narrow window.
class _TemplatesField extends StatelessWidget {
  const _TemplatesField({required this.selected, required this.onChanged});

  final Set<String> selected;
  final ValueChanged<Set<String>> onChanged;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(menuTemplatesLabel, style: TextStyle(fontWeight: FontWeight.w600)),
        const SizedBox(height: 6),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final id in MenuTemplateId.all)
              FilterChip(
                label: Text(menuTemplateName(id)),
                selected: selected.contains(id),
                onSelected: (on) => onChanged(
                  on ? {...selected, id} : ({...selected}..remove(id)),
                ),
              ),
          ],
        ),
        const SizedBox(height: 4),
        const Text(menuTemplatesHint, style: _hintStyle),
      ],
    );
  }
}

/// [ids] in the server's canonical order.
List<String> _orderedTemplates(Set<String> ids) =>
    MenuTemplateId.all.where(ids.contains).toList();

class _ActivateDialog extends HookWidget {
  const _ActivateDialog({required this.detail});

  final MenuDetail detail;

  @override
  Widget build(BuildContext context) {
    final byMonths = useState(true);
    final months = useTextEditingController(text: '12');
    final grace = useTextEditingController(text: '${detail.state.graceDays == 0 ? 7 : detail.state.graceDays}');
    final maxMenus = useTextEditingController(text: detail.state.maxMenus?.toString() ?? '');
    final notes = useTextEditingController(text: detail.notes);
    final expiry = useState<DateTime?>(null);
    final starts = useState<DateTime?>(null);
    final domains = useState(detail.state.customDomainsAllowed);
    final templates = useState<Set<String>>(detail.state.allowedTemplates.toSet());
    final error = useState<String?>(null);

    void submit() {
      final g = int.tryParse(grace.text.trim());
      final m = maxMenus.text.trim().isEmpty ? null : int.tryParse(maxMenus.text.trim());
      final mo = int.tryParse(months.text.trim());
      if (templates.value.isEmpty) {
        error.value = menuTemplatesRequired;
        return;
      }
      if (g == null || g < 0 || (maxMenus.text.trim().isNotEmpty && (m == null || m < 1))) {
        error.value = 'راجع قيم فترة السماح وعدد المنيوهات.';
        return;
      }
      if (byMonths.value && (mo == null || mo < 1 || mo > 120)) {
        error.value = 'عدد الأشهر بين 1 و120.';
        return;
      }
      if (!byMonths.value && expiry.value == null) {
        error.value = 'اختر تاريخ الانتهاء.';
        return;
      }
      Navigator.pop(
        context,
        MenuActivateForm(
          months: byMonths.value ? mo : null,
          expiresAt: byMonths.value ? null : menuIsoDate(expiry.value!),
          startsAt: starts.value == null ? null : menuIsoDate(starts.value!),
          graceDays: g,
          customDomainsAllowed: domains.value,
          maxMenus: m,
          notes: notes.text.trim(),
          allowedTemplates: _orderedTemplates(templates.value),
        ),
      );
    }

    return AlertDialog(
      scrollable: true,
      title: const Text('تفعيل المنيو الإلكتروني'),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 520),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SegmentedButton<bool>(
              segments: const [
                ButtonSegment(value: true, label: Text('عدد أشهر')),
                ButtonSegment(value: false, label: Text('تاريخ انتهاء')),
              ],
              selected: {byMonths.value},
              onSelectionChanged: (s) => byMonths.value = s.first,
            ),
            _gap,
            if (byMonths.value)
              TextField(
                controller: months,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                decoration: const InputDecoration(labelText: 'عدد الأشهر'),
              )
            else ...[
              _DateField(
                label: 'تاريخ الانتهاء',
                value: expiry.value,
                onPick: () async {
                  final d = await _pickDate(context, expiry.value);
                  if (d != null) expiry.value = d;
                },
              ),
              const SizedBox(height: 4),
              Text(menuDateOnlyHint, style: _hintStyle),
            ],
            _gap,
            _DateField(
              label: 'تاريخ البداية (اختياري)',
              value: starts.value,
              onPick: () async {
                final d = await _pickDate(context, starts.value ?? DateTime.now());
                if (d != null) starts.value = d;
              },
              onClear: () => starts.value = null,
            ),
            _gap,
            TextField(
              controller: grace,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              decoration: const InputDecoration(labelText: 'أيام فترة السماح'),
            ),
            _gap,
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('السماح بالنطاقات الخاصة'),
              value: domains.value,
              onChanged: (v) => domains.value = v,
            ),
            TextField(
              controller: maxMenus,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              decoration: const InputDecoration(
                labelText: 'أقصى عدد منيوهات',
                helperText: 'اتركه فارغًا لبلا حد.',
              ),
            ),
            _gap,
            _TemplatesField(
              selected: templates.value,
              onChanged: (v) => templates.value = v,
            ),
            _gap,
            TextField(
              controller: notes,
              minLines: 1,
              maxLines: 3,
              decoration: const InputDecoration(labelText: 'ملاحظات'),
            ),
            if (error.value != null) ...[
              const SizedBox(height: 8),
              Text(error.value!, style: const TextStyle(color: Colors.red, fontSize: 12)),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text(menuCancel)),
        ElevatedButton(
          style: ElevatedButton.styleFrom(backgroundColor: Colors.indigo),
          onPressed: submit,
          child: const Text('تفعيل'),
        ),
      ],
    );
  }
}

const TextStyle _hintStyle = TextStyle(fontSize: 12, color: Colors.black54, height: 1.4);

/// The reason field shared by the renew / expiry dialogs.
class _ReasonField extends StatelessWidget {
  const _ReasonField({required this.controller, required this.error});

  final TextEditingController controller;
  final String? error;

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: controller,
      minLines: 2,
      maxLines: 4,
      inputFormatters: [LengthLimitingTextInputFormatter(500)],
      decoration: InputDecoration(
        hintText: menuReasonHint,
        errorText: error,
        prefixIcon: const Icon(Icons.edit_note_rounded),
      ),
    );
  }
}

class _RenewDialog extends HookWidget {
  const _RenewDialog();

  @override
  Widget build(BuildContext context) {
    final byMonths = useState(true);
    final months = useTextEditingController(text: '12');
    final reason = useTextEditingController();
    final expiry = useState<DateTime?>(null);
    final error = useState<String?>(null);
    final reasonError = useState<String?>(null);

    void submit() {
      final r = reason.text.trim();
      final mo = int.tryParse(months.text.trim());
      if (byMonths.value && (mo == null || mo < 1 || mo > 120)) {
        error.value = 'عدد الأشهر بين 1 و120.';
        return;
      }
      if (!byMonths.value && expiry.value == null) {
        error.value = 'اختر تاريخ الانتهاء.';
        return;
      }
      if (r.length < 3) {
        reasonError.value = menuReasonRequired;
        return;
      }
      Navigator.pop(
        context,
        MenuRenewForm(
          months: byMonths.value ? mo : null,
          expiresAt: byMonths.value ? null : menuIsoDate(expiry.value!),
          reason: r,
        ),
      );
    }

    return AlertDialog(
      scrollable: true,
      title: const Text('تجديد المنيو الإلكتروني'),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 520),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'التجديد بالأشهر يُضاف إلى الأبعد من (الآن، تاريخ الانتهاء الحالي).',
              style: _hintStyle,
            ),
            _gap,
            SegmentedButton<bool>(
              segments: const [
                ButtonSegment(value: true, label: Text('عدد أشهر')),
                ButtonSegment(value: false, label: Text('تاريخ انتهاء')),
              ],
              selected: {byMonths.value},
              onSelectionChanged: (s) => byMonths.value = s.first,
            ),
            _gap,
            if (byMonths.value)
              TextField(
                controller: months,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                decoration: const InputDecoration(labelText: 'عدد الأشهر'),
              )
            else ...[
              _DateField(
                label: 'تاريخ الانتهاء',
                value: expiry.value,
                onPick: () async {
                  final d = await _pickDate(context, expiry.value);
                  if (d != null) expiry.value = d;
                },
              ),
              const SizedBox(height: 4),
              Text(menuDateOnlyHint, style: _hintStyle),
            ],
            _gap,
            _ReasonField(controller: reason, error: reasonError.value),
            if (error.value != null) ...[
              const SizedBox(height: 8),
              Text(error.value!, style: const TextStyle(color: Colors.red, fontSize: 12)),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text(menuCancel)),
        ElevatedButton(
          style: ElevatedButton.styleFrom(backgroundColor: Colors.indigo),
          onPressed: submit,
          child: const Text('تجديد'),
        ),
      ],
    );
  }
}

class _ExpiryDialog extends HookWidget {
  const _ExpiryDialog({required this.current});

  final DateTime? current;

  @override
  Widget build(BuildContext context) {
    final expiry = useState<DateTime?>(current);
    final reason = useTextEditingController();
    final error = useState<String?>(null);
    final reasonError = useState<String?>(null);

    void submit() {
      if (expiry.value == null) {
        error.value = 'اختر تاريخ الانتهاء.';
        return;
      }
      final r = reason.text.trim();
      if (r.length < 3) {
        reasonError.value = menuReasonRequired;
        return;
      }
      Navigator.pop(
        context,
        MenuExpiryForm(expiresAt: menuIsoDate(expiry.value!), reason: r),
      );
    }

    return AlertDialog(
      scrollable: true,
      title: const Text('تعديل تاريخ الانتهاء'),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 520),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _DateField(
              label: 'تاريخ الانتهاء',
              value: expiry.value,
              onPick: () async {
                final d = await _pickDate(context, expiry.value);
                if (d != null) expiry.value = d;
              },
            ),
            const SizedBox(height: 4),
            Text(menuDateOnlyHint, style: _hintStyle),
            _gap,
            _ReasonField(controller: reason, error: reasonError.value),
            if (error.value != null) ...[
              const SizedBox(height: 8),
              Text(error.value!, style: const TextStyle(color: Colors.red, fontSize: 12)),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text(menuCancel)),
        ElevatedButton(
          style: ElevatedButton.styleFrom(backgroundColor: Colors.indigo),
          onPressed: submit,
          child: const Text(menuSave),
        ),
      ],
    );
  }
}

class _OptionsDialog extends HookWidget {
  const _OptionsDialog({required this.detail});

  final MenuDetail detail;

  @override
  Widget build(BuildContext context) {
    final domains = useState(detail.state.customDomainsAllowed);
    final maxMenus = useTextEditingController(text: detail.state.maxMenus?.toString() ?? '');
    final grace = useTextEditingController(text: '${detail.state.graceDays}');
    final notes = useTextEditingController(text: detail.notes);
    final templates = useState<Set<String>>(detail.state.allowedTemplates.toSet());
    final error = useState<String?>(null);

    void submit() {
      final g = int.tryParse(grace.text.trim());
      final m = maxMenus.text.trim().isEmpty ? null : int.tryParse(maxMenus.text.trim());
      if (templates.value.isEmpty) {
        error.value = menuTemplatesRequired;
        return;
      }
      if (g == null || g < 0 || (maxMenus.text.trim().isNotEmpty && (m == null || m < 1))) {
        error.value = 'راجع قيم فترة السماح وعدد المنيوهات.';
        return;
      }
      Navigator.pop(
        context,
        MenuOptionsForm(
          customDomainsAllowed: domains.value,
          maxMenus: m,
          graceDays: g,
          notes: notes.text.trim(),
          allowedTemplates: _orderedTemplates(templates.value),
        ),
      );
    }

    return AlertDialog(
      scrollable: true,
      title: const Text('خيارات المنيو الإلكتروني'),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 520),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('السماح بالنطاقات الخاصة'),
              value: domains.value,
              onChanged: (v) => domains.value = v,
            ),
            TextField(
              controller: maxMenus,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              decoration: const InputDecoration(
                labelText: 'أقصى عدد منيوهات',
                helperText: 'اتركه فارغًا لبلا حد.',
              ),
            ),
            _gap,
            TextField(
              controller: grace,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              decoration: const InputDecoration(labelText: 'أيام فترة السماح'),
            ),
            _gap,
            _TemplatesField(
              selected: templates.value,
              onChanged: (v) => templates.value = v,
            ),
            _gap,
            TextField(
              controller: notes,
              minLines: 1,
              maxLines: 3,
              decoration: const InputDecoration(labelText: 'ملاحظات'),
            ),
            if (error.value != null) ...[
              const SizedBox(height: 8),
              Text(error.value!, style: const TextStyle(color: Colors.red, fontSize: 12)),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text(menuCancel)),
        ElevatedButton(
          style: ElevatedButton.styleFrom(backgroundColor: Colors.indigo),
          onPressed: submit,
          child: const Text(menuSave),
        ),
      ],
    );
  }
}
