import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../models/batch.dart';
import '../../models/medicine.dart';
import '../../providers/app_providers.dart';

class MedicinesInventoryScreen extends ConsumerStatefulWidget {
  const MedicinesInventoryScreen({super.key});

  @override
  ConsumerState<MedicinesInventoryScreen> createState() =>
      _MedicinesInventoryScreenState();
}

class _MedicinesInventoryScreenState
    extends ConsumerState<MedicinesInventoryScreen> {
  String _search = '';

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(appSettingsProvider).valueOrNull;
    final currency = settings?.currencySymbol ?? 'ETB ';
    final alertDays = settings?.expiryAlertDays ?? 30;

    final medsAsync = ref.watch(medicinesProvider);
    final batches = ref.watch(effectiveBatchesProvider).valueOrNull ?? [];

    return Scaffold(
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _showMedicineDialog(context),
        icon: const Icon(Icons.add),
        label: const Text('Add Medicine'),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(12),
            child: TextField(
              decoration: const InputDecoration(
                hintText: 'Search medicine, generic name, or barcode...',
                prefixIcon: Icon(Icons.search),
              ),
              onChanged: (v) =>
                  setState(() => _search = v.toLowerCase().trim()),
            ),
          ),
          Expanded(
            child: medsAsync.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (e, _) => Center(child: Text('Error: $e')),
              data: (meds) {
                final filtered = meds.where((m) {
                  if (_search.isEmpty) return true;
                  return m.name.toLowerCase().contains(_search) ||
                      m.genericName.toLowerCase().contains(_search) ||
                      m.barcode.toLowerCase().contains(_search);
                }).toList();

                if (filtered.isEmpty) {
                  return const Center(child: Text('No medicines found.'));
                }

                return ListView.builder(
                  padding: const EdgeInsets.only(
                    bottom: 84,
                    left: 12,
                    right: 12,
                  ),
                  itemCount: filtered.length,
                  itemBuilder: (context, index) {
                    final med = filtered[index];
                    final medBatches =
                        batches.where((b) => b.medicineId == med.id).toList()
                          ..sort(
                            (a, b) => a.expiryDate.compareTo(b.expiryDate),
                          );
                    final activeQty = medBatches
                        .where((b) => !b.isExpired)
                        .fold<int>(0, (s, b) => s + b.quantity);
                    final isLow = activeQty <= med.lowStockThreshold;

                    return Card(
                      child: ExpansionTile(
                        leading: CircleAvatar(
                          backgroundColor: isLow
                              ? Colors.orange.shade100
                              : Colors.teal.shade100,
                          child: Text(
                            '$activeQty',
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              color: isLow
                                  ? Colors.orange.shade900
                                  : Colors.teal.shade900,
                            ),
                          ),
                        ),
                        title: Row(
                          children: [
                            Expanded(
                              child: Text(
                                med.name,
                                style: const TextStyle(
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                            if (med.requiresPrescription)
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 6,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: Colors.purple.shade50,
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: Text(
                                  'Rx',
                                  style: TextStyle(
                                    fontSize: 11,
                                    color: Colors.purple.shade800,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ),
                          ],
                        ),
                        subtitle: Text(
                          med.soldByStrip
                              ? '${med.genericName} • $currency${med.effectiveSellingPrice.toStringAsFixed(2)} / Strip • ${med.stripsPerBox} strips/box${med.tabletsPerStrip > 0 ? ' • ${med.tabletsPerStrip} tabs/strip' : ''}${med.boughtFrom.isNotEmpty ? '\nBought from: ${med.boughtFrom}' : ''}\nStock: $activeQty strips (${(activeQty / med.stripsPerBox).toStringAsFixed(1)} boxes)'
                              : '${med.genericName} • $currency${med.sellingPrice.toStringAsFixed(2)} / ${med.unit}${med.boughtFrom.isNotEmpty ? '\nBought from: ${med.boughtFrom}' : ''}',
                        ),
                        trailing: PopupMenuButton<String>(
                          onSelected: (action) {
                            if (action == 'edit') {
                              _showMedicineDialog(context, existing: med);
                            } else if (action == 'add_batch') {
                              _showBatchDialog(context, med);
                            } else if (action == 'delete') {
                              _confirmDeleteMedicine(context, med);
                            }
                          },
                          itemBuilder: (_) => const [
                            PopupMenuItem(
                              value: 'add_batch',
                              child: Text('Add Batch'),
                            ),
                            PopupMenuItem(
                              value: 'edit',
                              child: Text('Edit Medicine'),
                            ),
                            PopupMenuItem(
                              value: 'delete',
                              child: Text(
                                'Delete Medicine',
                                style: TextStyle(color: Colors.red),
                              ),
                            ),
                          ],
                        ),
                        children: [
                          if (medBatches.isEmpty)
                            const Padding(
                              padding: EdgeInsets.all(12),
                              child: Text('No batches recorded yet.'),
                            )
                          else
                            ...medBatches.map((batch) {
                              final expStr = DateFormat('yyyy-MM-dd')
                                  .format(batch.expiryDate);
                              final Color badgeColor = batch.isExpired
                                  ? Colors.red
                                  : batch.isExpiringSoon(alertDays)
                                  ? Colors.orange
                                  : Colors.green;
                              return ListTile(
                                dense: true,
                                title: Text('Batch: ${batch.batchNumber}'),
                                subtitle: Text(
                                  '${med.soldByStrip ? 'Qty: ${batch.quantity} strips' : 'Qty: ${batch.quantity}'} • Exp: $expStr${batch.boughtFrom.isNotEmpty ? '\nBought from: ${batch.boughtFrom}' : ''}',
                                ),
                                trailing: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 8,
                                        vertical: 3,
                                      ),
                                      decoration: BoxDecoration(
                                        color: badgeColor.withValues(
                                          alpha: 0.12,
                                        ),
                                        borderRadius: BorderRadius.circular(8),
                                      ),
                                      child: Text(
                                        batch.isExpired
                                            ? 'EXPIRED'
                                            : batch.isExpiringSoon(alertDays)
                                            ? 'EXPIRING'
                                            : 'OK',
                                        style: TextStyle(
                                          fontSize: 11,
                                          fontWeight: FontWeight.bold,
                                          color: badgeColor,
                                        ),
                                      ),
                                    ),
                                    IconButton(
                                      icon: const Icon(Icons.edit, size: 18),
                                      onPressed: () => _showBatchDialog(
                                        context,
                                        med,
                                        existing: batch,
                                      ),
                                    ),
                                  ],
                                ),
                              );
                            }),
                          Padding(
                            padding: const EdgeInsets.only(bottom: 8),
                            child: TextButton.icon(
                              onPressed: () => _showBatchDialog(context, med),
                              icon: const Icon(Icons.add),
                              label: const Text('Add New Batch'),
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _showMedicineDialog(
    BuildContext context, {
    Medicine? existing,
  }) async {
    final actor = ref.read(currentUserProvider).valueOrNull;
    if (actor == null) return;

    final nameCtrl = TextEditingController(text: existing?.name ?? '');
    final genericCtrl = TextEditingController(
      text: existing?.genericName ?? '',
    );
    final catCtrl = TextEditingController(
      text: existing?.category ?? 'General',
    );
    final unitCtrl = TextEditingController(text: existing?.unit ?? 'Pack');
    final barcodeCtrl = TextEditingController(text: existing?.barcode ?? '');
    final priceCtrl = TextEditingController(
      text: existing != null ? existing.sellingPrice.toString() : '',
    );
    final costCtrl = TextEditingController(
      text: existing != null ? existing.costPrice.toString() : '',
    );
    final thresholdCtrl = TextEditingController(
      text: (existing?.lowStockThreshold ?? 10).toString(),
    );
    bool rxRequired = existing?.requiresPrescription ?? false;
    final stripsPerBoxCtrl = TextEditingController(
      text: (existing?.stripsPerBox ?? 1).toString(),
    );
    final tabletsPerStripCtrl = TextEditingController(
      text: (existing?.tabletsPerStrip ?? 0).toString(),
    );
    final pricePerStripCtrl = TextEditingController(
      text: existing != null && existing.sellingPricePerStrip > 0
          ? existing.sellingPricePerStrip.toString()
          : '',
    );
    final boughtFromCtrl = TextEditingController(
      text: existing?.boughtFrom ?? '',
    );

    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setStateDlg) => AlertDialog(
          title: Text(existing == null ? 'Add Medicine' : 'Edit Medicine'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: nameCtrl,
                  decoration: const InputDecoration(labelText: 'Brand Name *'),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: genericCtrl,
                  decoration: const InputDecoration(labelText: 'Generic Name'),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: catCtrl,
                        decoration: const InputDecoration(
                          labelText: 'Category',
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextField(
                        controller: unitCtrl,
                        decoration: const InputDecoration(labelText: 'Unit'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: barcodeCtrl,
                  decoration: const InputDecoration(labelText: 'Barcode / SKU'),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: priceCtrl,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                          labelText: 'Selling Price *',
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextField(
                        controller: costCtrl,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                          labelText: 'Cost Price *',
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: thresholdCtrl,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'Low Stock Threshold',
                  ),
                ),
                const SizedBox(height: 12),
                const Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    'Register by Strip',
                    style: TextStyle(fontWeight: FontWeight.bold),
                  ),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: stripsPerBoxCtrl,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                          labelText: 'Strips per Box',
                          helperText: '1 = not sold by strip',
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextField(
                        controller: tabletsPerStripCtrl,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                          labelText: 'Tablets per Strip',
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: pricePerStripCtrl,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'Selling Price per Strip',
                  ),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: boughtFromCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Bought From (supplier / where you buy it)',
                  ),
                ),
                SwitchListTile(
                  title: const Text('Requires Prescription (Rx)'),
                  value: rxRequired,
                  onChanged: (v) => setStateDlg(() => rxRequired = v),
                  contentPadding: EdgeInsets.zero,
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              onPressed: () async {
                final name = nameCtrl.text.trim();
                final price = double.tryParse(priceCtrl.text.trim()) ?? 0;
                final cost = double.tryParse(costCtrl.text.trim()) ?? 0;
                if (name.isEmpty || price <= 0) return;
                final stripsPerBox =
                    int.tryParse(stripsPerBoxCtrl.text.trim()) ?? 1;
                final pricePerStrip =
                    double.tryParse(pricePerStripCtrl.text.trim()) ?? 0;
                // Without a strip price the POS would charge the full
                // box price for a single strip, so require it here.
                if (stripsPerBox > 1 && pricePerStrip <= 0) {
                  ScaffoldMessenger.of(ctx).showSnackBar(
                    const SnackBar(
                      content: Text(
                        'Enter the Selling Price per Strip for a medicine sold by strip.',
                      ),
                    ),
                  );
                  return;
                }

                final med = Medicine(
                  id: existing?.id ?? '',
                  name: name,
                  genericName: genericCtrl.text.trim(),
                  category: catCtrl.text.trim(),
                  unit: unitCtrl.text.trim(),
                  barcode: barcodeCtrl.text.trim(),
                  sellingPrice: price,
                  costPrice: cost,
                  lowStockThreshold:
                      int.tryParse(thresholdCtrl.text.trim()) ?? 10,
                  requiresPrescription: rxRequired,
                  updatedAt: DateTime.now(),
                  stripsPerBox: stripsPerBox < 1 ? 1 : stripsPerBox,
                  tabletsPerStrip:
                      int.tryParse(tabletsPerStripCtrl.text.trim()) ?? 0,
                  sellingPricePerStrip: pricePerStrip,
                  boughtFrom: boughtFromCtrl.text.trim(),
                );
                await ref
                    .read(firestoreServiceProvider)
                    .saveMedicine(med, actor);
                if (ctx.mounted) Navigator.pop(ctx);
              },
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _showBatchDialog(
    BuildContext context,
    Medicine med, {
    MedicineBatch? existing,
  }) async {
    final actor = ref.read(currentUserProvider).valueOrNull;
    if (actor == null) return;

    final batchNumCtrl = TextEditingController(
      text: existing?.batchNumber ?? '',
    );
    final qtyCtrl = TextEditingController(
      text: existing != null ? existing.quantity.toString() : '',
    );
    final costCtrl = TextEditingController(
      text: (existing?.costPrice ?? med.costPrice).toString(),
    );
    DateTime expiryDate =
        existing?.expiryDate ?? DateTime.now().add(const Duration(days: 365));
    final boxesCtrl = TextEditingController(text: '');
    final boughtFromCtrl = TextEditingController(
      text: existing?.boughtFrom ?? med.boughtFrom,
    );

    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setStateDlg) => AlertDialog(
          title: Text(
            existing == null
                ? 'Add Batch: ${med.name}'
                : 'Edit Batch: ${existing.batchNumber}',
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: batchNumCtrl,
                decoration: const InputDecoration(labelText: 'Batch Number *'),
              ),
              const SizedBox(height: 8),
              if (med.soldByStrip) ...[
                TextField(
                  controller: boxesCtrl,
                  keyboardType: TextInputType.number,
                  decoration: InputDecoration(
                    labelText: 'Boxes Received',
                    helperText:
                        '1 box = ${med.stripsPerBox} strips. Leave quantity empty to auto-fill strips.',
                  ),
                ),
                const SizedBox(height: 8),
              ],
              TextField(
                controller: qtyCtrl,
                keyboardType: TextInputType.number,
                decoration: InputDecoration(
                  labelText: med.soldByStrip
                      ? 'Quantity (strips) *'
                      : 'Quantity *',
                ),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: boughtFromCtrl,
                decoration: const InputDecoration(
                  labelText: 'Bought From (supplier / where you buy it)',
                ),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: costCtrl,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: 'Unit Cost'),
              ),
              const SizedBox(height: 12),
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Expiry Date'),
                subtitle: Text(DateFormat('yyyy-MM-dd').format(expiryDate)),
                trailing: const Icon(Icons.calendar_today),
                onTap: () async {
                  final picked = await showDatePicker(
                    context: ctx,
                    initialDate: expiryDate,
                    firstDate: DateTime(2020),
                    lastDate: DateTime(2035),
                  );
                  if (picked != null) {
                    setStateDlg(() => expiryDate = picked);
                  }
                },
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
                final bNum = batchNumCtrl.text.trim();
                var qty = int.tryParse(qtyCtrl.text.trim()) ?? -1;
                final boxes = int.tryParse(boxesCtrl.text.trim()) ?? 0;
                if (qty < 0 && med.soldByStrip && boxes > 0) {
                  qty = boxes * med.stripsPerBox;
                }
                if (bNum.isEmpty || qty < 0) return;

                final batch = MedicineBatch(
                  id: existing?.id ?? '',
                  medicineId: med.id,
                  batchNumber: bNum,
                  quantity: qty,
                  expiryDate: expiryDate,
                  costPrice:
                      double.tryParse(costCtrl.text.trim()) ?? med.costPrice,
                  supplierId: existing?.supplierId ?? '',
                  boughtFrom: boughtFromCtrl.text.trim(),
                  receivedAt: existing?.receivedAt ?? DateTime.now(),
                );
                await ref
                    .read(firestoreServiceProvider)
                    .saveBatch(batch, actor);
                if (ctx.mounted) Navigator.pop(ctx);
              },
              child: const Text('Save Batch'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _confirmDeleteMedicine(
    BuildContext context,
    Medicine med,
  ) async {
    final actor = ref.read(currentUserProvider).valueOrNull;
    if (actor == null) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete Medicine?'),
        content: Text('Are you sure you want to delete "${med.name}"?'),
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
    if (confirmed == true) {
      await ref.read(firestoreServiceProvider).deleteMedicine(med, actor);
    }
  }
}
