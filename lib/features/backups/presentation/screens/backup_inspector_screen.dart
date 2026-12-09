import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/models/backup_record_model.dart';
import '../../../../core/models/license_model.dart';
import '../cubit/backup_inspector_cubit.dart';
import '../cubit/backup_inspector_state.dart';

class BackupInspectorScreen extends StatelessWidget {
  final LicenseModel license;

  const BackupInspectorScreen({super.key, required this.license});

  @override
  Widget build(BuildContext context) {
    return BlocProvider(
      create: (_) => BackupInspectorCubit(license.id)..load(),
      child: Scaffold(
        appBar: AppBar(
          title: const Text('النسخ الاحتياطية'),
          actions: [
            IconButton(
              icon: const Icon(Icons.refresh),
              onPressed: () => context.read<BackupInspectorCubit>().load(),
            ),
          ],
        ),
        body: Column(
          children: [
            _CustomerInfoCard(license: license),
            Expanded(
              child: BlocBuilder<BackupInspectorCubit, BackupInspectorState>(
                builder: (context, state) {
                  if (state is BackupInspectorLoading ||
                      state is BackupInspectorInitial) {
                    return const Center(child: CircularProgressIndicator());
                  }

                  if (state is BackupInspectorError) {
                    return _ErrorView(message: state.message);
                  }

                  final loaded = state as BackupInspectorLoaded;
                  if (loaded.backups.isEmpty) {
                    return const _EmptyView();
                  }

                  return RefreshIndicator(
                    onRefresh: () =>
                        context.read<BackupInspectorCubit>().load(),
                    child: ListView.separated(
                      padding: const EdgeInsets.all(12),
                      itemCount: loaded.backups.length,
                      separatorBuilder: (_, __) => const SizedBox(height: 8),
                      itemBuilder: (context, index) {
                        return _BackupCard(
                          backup: loaded.backups[index],
                          index: index,
                        );
                      },
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CustomerInfoCard extends StatelessWidget {
  final LicenseModel license;

  const _CustomerInfoCard({required this.license});

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.all(12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.05),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.2),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (license.customerName != null)
            _InfoRow(
              icon: Icons.person_outline,
              label: 'العميل',
              value: license.customerName!,
            ),
          if (license.customerEmail != null)
            _InfoRow(
              icon: Icons.email_outlined,
              label: 'البريد',
              value: license.customerEmail!,
            ),
          if (license.customerPhone != null)
            _InfoRow(
              icon: Icons.phone_outlined,
              label: 'الهاتف',
              value: license.customerPhone!,
            ),
          _InfoRow(
            icon: Icons.key_outlined,
            label: 'معرف الترخيص',
            value: license.id,
            copyable: true,
          ),
          if (license.hwFingerprint != null)
            _InfoRow(
              icon: Icons.fingerprint,
              label: 'بصمة الجهاز',
              value: license.hwFingerprint!,
              copyable: true,
            ),
        ],
      ),
    );
  }
}

class _InfoRow extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;
  final bool copyable;

  const _InfoRow({
    required this.icon,
    required this.label,
    required this.value,
    this.copyable = false,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 16, color: Colors.grey.shade600),
          const SizedBox(width: 8),
          Text(
            '$label: ',
            style: TextStyle(
              fontSize: 12,
              color: Colors.grey.shade700,
              fontWeight: FontWeight.w500,
            ),
          ),
          Expanded(child: Text(value, style: const TextStyle(fontSize: 12))),
          if (copyable)
            IconButton(
              icon: const Icon(Icons.copy, size: 16),
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(),
              onPressed: () {
                Clipboard.setData(ClipboardData(text: value));
                ScaffoldMessenger.of(
                  context,
                ).showSnackBar(const SnackBar(content: Text('تم النسخ')));
              },
            ),
        ],
      ),
    );
  }
}

class _BackupCard extends StatelessWidget {
  final BackupRecordModel backup;
  final int index;

  const _BackupCard({required this.backup, required this.index});

  Color get _statusColor {
    switch (backup.status) {
      case BackupStatus.completed:
        return Colors.green;
      case BackupStatus.failed:
        return Colors.red;
      case BackupStatus.pending:
        return Colors.amber.shade800;
    }
  }

  IconData get _statusIcon {
    switch (backup.status) {
      case BackupStatus.completed:
        return Icons.check_circle_outline;
      case BackupStatus.failed:
        return Icons.error_outline;
      case BackupStatus.pending:
        return Icons.hourglass_empty;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Card(
      elevation: 2,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: _statusColor.withValues(alpha: 0.1),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(_statusIcon, color: _statusColor, size: 20),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        backup.fileName,
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                        ),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 2),
                      Text(
                        backup.statusLabel,
                        style: TextStyle(
                          fontSize: 11,
                          color: _statusColor,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const Divider(height: 16),
            _DetailRow(
              label: 'معرف الملف',
              value: backup.driveFileId ?? 'غير متوفر',
              copyable: backup.driveFileId != null,
            ),
            _DetailRow(label: 'الحجم', value: backup.formattedSize),
            _DetailRow(
              label: 'تاريخ الإنشاء',
              value: _formatDate(backup.createdAt),
            ),
            _DetailRow(
              label: 'آخر تحديث',
              value: _formatDate(backup.updatedAt),
            ),
          ],
        ),
      ),
    );
  }
}

class _DetailRow extends StatelessWidget {
  final String label;
  final String value;
  final bool copyable;

  const _DetailRow({
    required this.label,
    required this.value,
    this.copyable = false,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 80,
            child: Text(
              '$label:',
              style: TextStyle(fontSize: 11, color: Colors.grey.shade600),
            ),
          ),
          Expanded(child: Text(value, style: const TextStyle(fontSize: 11))),
          if (copyable)
            InkWell(
              onTap: () {
                Clipboard.setData(ClipboardData(text: value));
                ScaffoldMessenger.of(
                  context,
                ).showSnackBar(const SnackBar(content: Text('تم النسخ')));
              },
              child: Padding(
                padding: const EdgeInsets.all(4),
                child: Icon(Icons.copy, size: 14, color: Colors.grey.shade600),
              ),
            ),
        ],
      ),
    );
  }
}

class _EmptyView extends StatelessWidget {
  const _EmptyView();

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.backup_outlined, size: 64, color: Colors.grey.shade400),
          const SizedBox(height: 16),
          Text(
            'لا توجد نسخ احتياطية',
            style: TextStyle(fontSize: 16, color: Colors.grey.shade600),
          ),
          const SizedBox(height: 8),
          Text(
            'لم يتم إنشاء أي نسخة احتياطية بعد',
            style: TextStyle(fontSize: 13, color: Colors.grey.shade500),
          ),
        ],
      ),
    );
  }
}

class _ErrorView extends StatelessWidget {
  final String message;

  const _ErrorView({required this.message});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Icon(Icons.error_outline, size: 48, color: Colors.red),
          const SizedBox(height: 12),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24),
            child: Text(
              message,
              textAlign: TextAlign.center,
              style: const TextStyle(color: Colors.red),
            ),
          ),
        ],
      ),
    );
  }
}

String _formatDate(DateTime dt) {
  return '${dt.day}/${dt.month}/${dt.year} ${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}';
}
