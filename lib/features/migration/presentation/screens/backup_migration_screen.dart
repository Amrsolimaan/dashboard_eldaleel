import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/models/license_model.dart';
import '../cubit/migration_cubit.dart';
import '../cubit/migration_state.dart';

class BackupMigrationScreen extends StatelessWidget {
  const BackupMigrationScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return BlocProvider(
      create: (_) => MigrationCubit()..loadLicenses(),
      child: Scaffold(
        appBar: AppBar(title: const Text('نقل النسخ الاحتياطية')),
        body: BlocConsumer<MigrationCubit, MigrationState>(
          listener: (context, state) {
            if (state is MigrationSuccess) {
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text(
                    'تم نقل ${state.migratedCount} نسخة احتياطية بنجاح من ${state.sourceLicenseName} إلى ${state.destinationLicenseName}',
                  ),
                  backgroundColor: Colors.green,
                ),
              );
            } else if (state is MigrationError) {
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text(state.message),
                  backgroundColor: Colors.red,
                ),
              );
            }
          },
          builder: (context, state) {
            if (state is MigrationLoading) {
              return const Center(child: CircularProgressIndicator());
            }

            if (state is MigrationError) {
              return _ErrorView(
                message: state.message,
                onRetry: () => context.read<MigrationCubit>().loadLicenses(),
              );
            }

            if (state is MigrationInitial) {
              return _LicenseSelectionView(licenses: state.licenses);
            }

            if (state is MigrationValidating) {
              return _MigrationValidationView(state: state);
            }

            if (state is MigrationSuccess) {
              return _SuccessView(state: state);
            }

            return const SizedBox.shrink();
          },
        ),
      ),
    );
  }
}

class _LicenseSelectionView extends StatefulWidget {
  final List<LicenseModel> licenses;

  const _LicenseSelectionView({required this.licenses});

  @override
  State<_LicenseSelectionView> createState() => _LicenseSelectionViewState();
}

class _LicenseSelectionViewState extends State<_LicenseSelectionView> {
  String? sourceLicenseId;
  String? destinationLicenseId;

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Card(
            color: Colors.blue.shade50,
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                children: [
                  Icon(Icons.info_outline, color: Colors.blue.shade700),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      'اختر الترخيص المصدر والوجهة لنقل النسخ الاحتياطية بينهما',
                      style: TextStyle(
                        fontSize: 13,
                        color: Colors.blue.shade900,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 24),
          Text(
            'الترخيص المصدر (نقل من)',
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w600,
              color: Colors.grey.shade700,
            ),
          ),
          const SizedBox(height: 8),
          _LicenseDropdown(
            value: sourceLicenseId,
            licenses: widget.licenses,
            hint: 'اختر الترخيص المصدر',
            onChanged: (value) => setState(() => sourceLicenseId = value),
          ),
          const SizedBox(height: 24),
          Text(
            'الترخيص الوجهة (نقل إلى)',
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w600,
              color: Colors.grey.shade700,
            ),
          ),
          const SizedBox(height: 8),
          _LicenseDropdown(
            value: destinationLicenseId,
            licenses: widget.licenses,
            hint: 'اختر الترخيص الوجهة',
            onChanged: (value) => setState(() => destinationLicenseId = value),
          ),
          const SizedBox(height: 32),
          ElevatedButton(
            onPressed: sourceLicenseId != null && destinationLicenseId != null
                ? () {
                    context.read<MigrationCubit>().selectLicenses(
                      sourceLicenseId: sourceLicenseId!,
                      destinationLicenseId: destinationLicenseId!,
                    );
                  }
                : null,
            style: ElevatedButton.styleFrom(
              padding: const EdgeInsets.symmetric(vertical: 16),
            ),
            child: const Text('التالي'),
          ),
        ],
      ),
    );
  }
}

class _LicenseDropdown extends StatelessWidget {
  final String? value;
  final List<LicenseModel> licenses;
  final String hint;
  final ValueChanged<String?> onChanged;

  const _LicenseDropdown({
    required this.value,
    required this.licenses,
    required this.hint,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return DropdownButtonFormField<String>(
      value: value,
      decoration: InputDecoration(
        hintText: hint,
        border: const OutlineInputBorder(),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 12,
          vertical: 12,
        ),
      ),
      isExpanded: true,
      items: licenses.map((license) {
        return DropdownMenuItem<String>(
          value: license.id,
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      license.customerName ??
                          license.customerPhone ??
                          'بدون اسم',
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w500,
                      ),
                      overflow: TextOverflow.ellipsis,
                      maxLines: 1,
                    ),
                    Text(
                      'UUID: ${license.id.substring(0, 8)}...',
                      style: TextStyle(
                        fontSize: 11,
                        color: Colors.grey.shade600,
                      ),
                      overflow: TextOverflow.ellipsis,
                      maxLines: 1,
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      }).toList(),
      onChanged: onChanged,
    );
  }
}

class _MigrationValidationView extends StatelessWidget {
  final MigrationValidating state;

  const _MigrationValidationView({required this.state});

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Card(
            color: Colors.amber.shade50,
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                children: [
                  Icon(Icons.warning_amber, color: Colors.amber.shade700),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      'تأكد من صحة البيانات قبل تنفيذ عملية النقل',
                      style: TextStyle(
                        fontSize: 13,
                        color: Colors.amber.shade900,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 24),
          _LicenseInfoCard(
            title: 'الترخيص المصدر (نقل من)',
            license: state.sourceLicense,
            color: Colors.red,
          ),
          const SizedBox(height: 16),
          Center(
            child: Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Theme.of(
                  context,
                ).colorScheme.primary.withValues(alpha: 0.1),
                shape: BoxShape.circle,
              ),
              child: Icon(
                Icons.arrow_downward,
                color: Theme.of(context).colorScheme.primary,
                size: 32,
              ),
            ),
          ),
          const SizedBox(height: 16),
          _LicenseInfoCard(
            title: 'الترخيص الوجهة (نقل إلى)',
            license: state.destinationLicense,
            color: Colors.green,
          ),
          const SizedBox(height: 24),
          Card(
            color: Colors.blue.shade50,
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(Icons.backup, color: Colors.blue.shade700),
                      const SizedBox(width: 8),
                      Text(
                        'عدد النسخ الاحتياطية',
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: Colors.blue.shade900,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(
                    '${state.backupCount} نسخة احتياطية',
                    style: TextStyle(
                      fontSize: 24,
                      fontWeight: FontWeight.bold,
                      color: Colors.blue.shade900,
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 32),
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: state.isLoading
                      ? null
                      : () => context.read<MigrationCubit>().reset(),
                  child: const Text('إلغاء'),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                flex: 2,
                child: ElevatedButton(
                  onPressed: state.isLoading
                      ? null
                      : () => _confirmMigration(context),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.orange,
                    padding: const EdgeInsets.symmetric(vertical: 16),
                  ),
                  child: state.isLoading
                      ? const SizedBox(
                          height: 20,
                          width: 20,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Text('تنفيذ النقل'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  void _confirmMigration(BuildContext context) {
    showDialog(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('تأكيد عملية النقل'),
        content: Text(
          'هل أنت متأكد من نقل ${state.backupCount} نسخة احتياطية؟\n\n'
          'سيتم تحديث ارتباط جميع النسخ الاحتياطية بالترخيص الجديد.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('إلغاء'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.orange),
            onPressed: () {
              Navigator.pop(dialogContext);
              context.read<MigrationCubit>().executeMigration();
            },
            child: const Text('تأكيد'),
          ),
        ],
      ),
    );
  }
}

class _LicenseInfoCard extends StatelessWidget {
  final String title;
  final LicenseModel license;
  final Color color;

  const _LicenseInfoCard({
    required this.title,
    required this.license,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      elevation: 2,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: color.withValues(alpha: 0.3), width: 2),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 4,
                  height: 20,
                  decoration: BoxDecoration(
                    color: color,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  title,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: color,
                  ),
                ),
              ],
            ),
            const Divider(height: 16),
            if (license.customerName != null)
              _InfoRow(label: 'الاسم', value: license.customerName!),
            if (license.customerEmail != null)
              _InfoRow(label: 'البريد', value: license.customerEmail!),
            if (license.customerPhone != null)
              _InfoRow(label: 'الهاتف', value: license.customerPhone!),
            _InfoRow(
              label: 'معرف الترخيص',
              value: '${license.id.substring(0, 13)}...',
            ),
            _InfoRow(label: 'الحالة', value: license.statusLabel),
          ],
        ),
      ),
    );
  }
}

class _InfoRow extends StatelessWidget {
  final String label;
  final String value;

  const _InfoRow({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 100,
            child: Text(
              '$label:',
              style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w500),
            ),
          ),
        ],
      ),
    );
  }
}

class _SuccessView extends StatelessWidget {
  final MigrationSuccess state;

  const _SuccessView({required this.state});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              padding: const EdgeInsets.all(24),
              decoration: const BoxDecoration(
                color: Colors.green,
                shape: BoxShape.circle,
              ),
              child: const Icon(Icons.check, color: Colors.white, size: 64),
            ),
            const SizedBox(height: 24),
            const Text(
              'تمت العملية بنجاح',
              style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 12),
            Text(
              'تم نقل ${state.migratedCount} نسخة احتياطية',
              style: TextStyle(fontSize: 16, color: Colors.grey.shade700),
            ),
            const SizedBox(height: 8),
            Text(
              'من: ${state.sourceLicenseName}',
              style: TextStyle(fontSize: 14, color: Colors.grey.shade600),
            ),
            Text(
              'إلى: ${state.destinationLicenseName}',
              style: TextStyle(fontSize: 14, color: Colors.grey.shade600),
            ),
            const SizedBox(height: 32),
            ElevatedButton(
              onPressed: () => context.read<MigrationCubit>().reset(),
              child: const Text('عملية جديدة'),
            ),
          ],
        ),
      ),
    );
  }
}

class _ErrorView extends StatelessWidget {
  final String message;
  final VoidCallback onRetry;

  const _ErrorView({required this.message, required this.onRetry});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.error_outline, size: 64, color: Colors.red),
            const SizedBox(height: 16),
            Text(
              message,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 16, color: Colors.red),
            ),
            const SizedBox(height: 24),
            ElevatedButton(
              onPressed: onRetry,
              child: const Text('حاول مرة أخرى'),
            ),
          ],
        ),
      ),
    );
  }
}
