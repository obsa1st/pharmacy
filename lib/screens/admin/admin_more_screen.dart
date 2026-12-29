import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../models/app_settings.dart';
import '../../models/app_user.dart';
import '../../providers/app_providers.dart';

class AdminMoreScreen extends ConsumerWidget {
  const AdminMoreScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return ListView(
      padding: const EdgeInsets.all(12),
      children: [
        Card(
          child: ListTile(
            leading: const Icon(Icons.people, color: Colors.teal),
            title: const Text('Manage Cashier Accounts'),
            subtitle: const Text('Create, enable, disable, or delete cashiers'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const _CashiersScreen()),
            ),
          ),
        ),
        Card(
          child: ListTile(
            leading: const Icon(Icons.settings, color: Colors.blue),
            title: const Text('App Settings'),
            subtitle: const Text(
              'Pharmacy info, currency, tax, alert thresholds',
            ),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const _AppSettingsScreen()),
            ),
          ),
        ),
        Card(
          child: ListTile(
            leading: const Icon(Icons.history, color: Colors.indigo),
            title: const Text('Audit Log'),
            subtitle: const Text('View all inventory, user, and sale actions'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const _AuditLogScreen()),
            ),
          ),
        ),
        Card(
          child: ListTile(
            leading: const Icon(Icons.backup, color: Colors.deepPurple),
            title: const Text('Backup & Restore Data'),
            subtitle: const Text('Export JSON backup or restore from file'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const _BackupRestoreScreen()),
            ),
          ),
        ),
      ],
    );
  }
}

class _CashiersScreen extends ConsumerWidget {
  const _CashiersScreen();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cashiersAsync = ref.watch(cashiersProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('Cashier Accounts')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _showCreateCashierDialog(context, ref),
        icon: const Icon(Icons.person_add),
        label: const Text('Add Cashier'),
      ),
      body: cashiersAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('Error: $e')),
        data: (cashiers) {
          if (cashiers.isEmpty) {
            return const Center(child: Text('No cashier accounts yet.'));
          }
          return ListView.builder(
            padding: const EdgeInsets.all(12),
            itemCount: cashiers.length,
            itemBuilder: (context, i) {
              final c = cashiers[i];
              return Card(
                child: ListTile(
                  title: Text(
                    c.name,
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                  subtitle: Text(
                    '${c.email}${c.phone.isNotEmpty ? ' • ${c.phone}' : ''} • ${c.isActive ? "Active" : "Disabled"}',
                  ),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Switch(
                        value: c.isActive,
                        onChanged: (val) async {
                          await ref
                              .read(authServiceProvider)
                              .toggleCashierActive(uid: c.uid, isActive: val);
                        },
                      ),
                      IconButton(
                        icon: const Icon(Icons.delete, color: Colors.red),
                        tooltip: 'Delete Cashier',
                        onPressed: () => _confirmDeleteCashier(context, ref, c),
                      ),
                    ],
                  ),
                ),
              );
            },
          );
        },
      ),
    );
  }

  Future<void> _confirmDeleteCashier(
    BuildContext context,
    WidgetRef ref,
    AppUser cashier,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete Cashier?'),
        content: Text(
          'Delete ${cashier.name} (${cashier.email})?\n\n'
          'They will be removed from the list and cannot log in again. '
          'Their past sales stay in your reports.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true || !context.mounted) return;
    try {
      await ref
          .read(authServiceProvider)
          .deleteCashier(
            uid: cashier.uid,
            name: cashier.name,
            email: cashier.email,
          );
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Cashier ${cashier.name} deleted.')),
        );
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('Failed: $e')));
      }
    }
  }

  Future<void> _showCreateCashierDialog(
    BuildContext context,
    WidgetRef ref,
  ) async {
    final nameCtrl = TextEditingController();
    final emailCtrl = TextEditingController();
    final phoneCtrl = TextEditingController();
    final passCtrl = TextEditingController();

    await showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Create Cashier Account'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: nameCtrl,
              decoration: const InputDecoration(labelText: 'Full Name *'),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: emailCtrl,
              keyboardType: TextInputType.emailAddress,
              decoration: const InputDecoration(labelText: 'Email *'),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: phoneCtrl,
              keyboardType: TextInputType.phone,
              decoration: const InputDecoration(labelText: 'Phone'),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: passCtrl,
              obscureText: true,
              decoration: const InputDecoration(
                labelText: 'Initial Password (min 6) *',
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () async {
              try {
                await ref
                    .read(authServiceProvider)
                    .createCashier(
                      name: nameCtrl.text,
                      email: emailCtrl.text,
                      phone: phoneCtrl.text,
                      password: passCtrl.text,
                    );
                if (ctx.mounted) Navigator.pop(ctx);
              } catch (e) {
                if (ctx.mounted) {
                  ScaffoldMessenger.of(ctx)
                      .showSnackBar(SnackBar(content: Text('Failed: $e')));
                }
              }
            },
            child: const Text('Create'),
          ),
        ],
      ),
    );
  }
}

class _AppSettingsScreen extends ConsumerStatefulWidget {
  const _AppSettingsScreen();

  @override
  ConsumerState<_AppSettingsScreen> createState() => _AppSettingsScreenState();
}

class _AppSettingsScreenState extends ConsumerState<_AppSettingsScreen> {
  final _nameCtrl = TextEditingController();
  final _addrCtrl = TextEditingController();
  final _phoneCtrl = TextEditingController();
  final _currencyCtrl = TextEditingController();
  final _taxCtrl = TextEditingController();
  final _lowStockCtrl = TextEditingController();
  final _expiryDaysCtrl = TextEditingController();
  bool _loaded = false;

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(appSettingsProvider).valueOrNull;
    if (settings != null && !_loaded) {
      _nameCtrl.text = settings.pharmacyName;
      _addrCtrl.text = settings.address;
      _phoneCtrl.text = settings.phone;
      _currencyCtrl.text = settings.currencySymbol;
      _taxCtrl.text = settings.taxRatePercent.toString();
      _lowStockCtrl.text = settings.defaultLowStockThreshold.toString();
      _expiryDaysCtrl.text = settings.expiryAlertDays.toString();
      _loaded = true;
    }

    return Scaffold(
      appBar: AppBar(title: const Text('App Settings')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          TextField(
            controller: _nameCtrl,
            decoration: const InputDecoration(labelText: 'Pharmacy Name'),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _addrCtrl,
            decoration: const InputDecoration(labelText: 'Address'),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _phoneCtrl,
            decoration: const InputDecoration(labelText: 'Phone'),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _currencyCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Currency Symbol',
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: TextField(
                  controller: _taxCtrl,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(labelText: 'Tax Rate %'),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _lowStockCtrl,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'Default Low Stock Alert',
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: TextField(
                  controller: _expiryDaysCtrl,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'Expiry Alert (Days)',
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),
          ElevatedButton(
            onPressed: () async {
              final actor = ref.read(currentUserProvider).valueOrNull;
              if (actor == null) return;
              final updated = AppSettings(
                pharmacyName: _nameCtrl.text.trim(),
                address: _addrCtrl.text.trim(),
                phone: _phoneCtrl.text.trim(),
                currencySymbol: _currencyCtrl.text.trim(),
                taxRatePercent: double.tryParse(_taxCtrl.text.trim()) ?? 0.0,
                defaultLowStockThreshold:
                    int.tryParse(_lowStockCtrl.text.trim()) ?? 10,
                expiryAlertDays:
                    int.tryParse(_expiryDaysCtrl.text.trim()) ?? 30,
              );
              await ref
                  .read(firestoreServiceProvider)
                  .saveSettings(updated, actor);
              if (context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Settings saved.')),
                );
              }
            },
            child: const Text('Save Settings'),
          ),
        ],
      ),
    );
  }
}

class _AuditLogScreen extends ConsumerWidget {
  const _AuditLogScreen();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final logsAsync = ref.watch(auditLogsProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Audit Log')),
      body: logsAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('Error: $e')),
        data: (logs) {
          if (logs.isEmpty) {
            return const Center(child: Text('No audit entries yet.'));
          }
          return ListView.builder(
            padding: const EdgeInsets.all(12),
            itemCount: logs.length,
            itemBuilder: (context, i) {
              final log = logs[i];
              return Card(
                child: ListTile(
                  title: Text('${log.action} • ${log.actorName}'),
                  subtitle: Text(
                    '${log.details}\n${DateFormat('yyyy-MM-dd HH:mm:ss').format(log.createdAt)}',
                  ),
                  isThreeLine: true,
                ),
              );
            },
          );
        },
      ),
    );
  }
}

class _BackupRestoreScreen extends ConsumerStatefulWidget {
  const _BackupRestoreScreen();

  @override
  ConsumerState<_BackupRestoreScreen> createState() =>
      _BackupRestoreScreenState();
}

class _BackupRestoreScreenState extends ConsumerState<_BackupRestoreScreen> {
  bool _busy = false;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Backup & Restore')),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Export Full Backup',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 6),
                    const Text(
                      'Exports medicines, batches, suppliers, purchase orders, sales, and settings into a JSON file you can save or share.',
                    ),
                    const SizedBox(height: 12),
                    ElevatedButton.icon(
                      onPressed: _busy ? null : _export,
                      icon: const Icon(Icons.download),
                      label: const Text('Export JSON Backup'),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Restore From Backup',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 6),
                    const Text(
                      'Select a previously exported JSON backup file to merge/restore records into Firestore.',
                    ),
                    const SizedBox(height: 12),
                    OutlinedButton.icon(
                      onPressed: _busy ? null : _restore,
                      icon: const Icon(Icons.upload_file),
                      label: const Text('Select Backup & Restore'),
                    ),
                  ],
                ),
              ),
            ),
            if (_busy) ...[
              const SizedBox(height: 20),
              const Center(child: CircularProgressIndicator()),
            ],
          ],
        ),
      ),
    );
  }

  Future<void> _export() async {
    final actor = ref.read(currentUserProvider).valueOrNull;
    if (actor == null) return;
    setState(() => _busy = true);
    try {
      await ref.read(backupServiceProvider).exportBackup(actor);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _restore() async {
    final actor = ref.read(currentUserProvider).valueOrNull;
    if (actor == null) return;
    setState(() => _busy = true);
    try {
      final count = await ref
          .read(backupServiceProvider)
          .restoreFromBackupFile(actor);
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Restored $count document(s).')));
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('Restore failed: $e')));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }
}
