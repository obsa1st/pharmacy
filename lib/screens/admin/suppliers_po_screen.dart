import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../models/medicine.dart';
import '../../models/purchase_order.dart';
import '../../models/supplier.dart';
import '../../providers/app_providers.dart';

class SuppliersPoScreen extends ConsumerWidget {
  const SuppliersPoScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return const DefaultTabController(
      length: 2,
      child: Column(
        children: [
          TabBar(
            tabs: [
              Tab(text: 'Purchase Orders'),
              Tab(text: 'Suppliers'),
            ],
          ),
          Expanded(
            child: TabBarView(
              children: [_PurchaseOrdersTab(), _SuppliersTab()],
            ),
          ),
        ],
      ),
    );
  }
}

class _SuppliersTab extends ConsumerWidget {
  const _SuppliersTab();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final suppliersAsync = ref.watch(suppliersProvider);

    return Scaffold(
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _showSupplierDialog(context, ref),
        icon: const Icon(Icons.add),
        label: const Text('Add Supplier'),
      ),
      body: suppliersAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('Error: $e')),
        data: (suppliers) {
          if (suppliers.isEmpty) {
            return const Center(child: Text('No suppliers added yet.'));
          }
          return ListView.builder(
            padding: const EdgeInsets.all(12),
            itemCount: suppliers.length,
            itemBuilder: (context, i) {
              final s = suppliers[i];
              return Card(
                child: ListTile(
                  leading: const CircleAvatar(child: Icon(Icons.business)),
                  title: Text(
                    s.name,
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                  subtitle: Text('${s.contactPerson} • ${s.phone}'),
                  trailing: IconButton(
                    icon: const Icon(Icons.edit),
                    onPressed: () =>
                        _showSupplierDialog(context, ref, existing: s),
                  ),
                ),
              );
            },
          );
        },
      ),
    );
  }

  Future<void> _showSupplierDialog(
    BuildContext context,
    WidgetRef ref, {
    Supplier? existing,
  }) async {
    final actor = ref.read(currentUserProvider).valueOrNull;
    if (actor == null) return;

    final nameCtrl = TextEditingController(text: existing?.name ?? '');
    final contactCtrl = TextEditingController(
      text: existing?.contactPerson ?? '',
    );
    final phoneCtrl = TextEditingController(text: existing?.phone ?? '');
    final emailCtrl = TextEditingController(text: existing?.email ?? '');
    final addressCtrl = TextEditingController(text: existing?.address ?? '');

    await showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(existing == null ? 'Add Supplier' : 'Edit Supplier'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: nameCtrl,
                decoration: const InputDecoration(labelText: 'Company Name *'),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: contactCtrl,
                decoration: const InputDecoration(labelText: 'Contact Person'),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: phoneCtrl,
                decoration: const InputDecoration(labelText: 'Phone'),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: emailCtrl,
                decoration: const InputDecoration(labelText: 'Email'),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: addressCtrl,
                decoration: const InputDecoration(labelText: 'Address'),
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
              if (nameCtrl.text.trim().isEmpty) return;
              final supplier = Supplier(
                id: existing?.id ?? '',
                name: nameCtrl.text.trim(),
                contactPerson: contactCtrl.text.trim(),
                phone: phoneCtrl.text.trim(),
                email: emailCtrl.text.trim(),
                address: addressCtrl.text.trim(),
              );
              await ref
                  .read(firestoreServiceProvider)
                  .saveSupplier(supplier, actor);
              if (ctx.mounted) Navigator.pop(ctx);
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );
  }
}

class _PurchaseOrdersTab extends ConsumerWidget {
  const _PurchaseOrdersTab();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final posAsync = ref.watch(purchaseOrdersProvider);
    final currency =
        ref.watch(appSettingsProvider).valueOrNull?.currencySymbol ?? 'ETB ';

    return Scaffold(
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _showCreatePoDialog(context, ref),
        icon: const Icon(Icons.add_shopping_cart),
        label: const Text('New PO'),
      ),
      body: posAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('Error: $e')),
        data: (pos) {
          if (pos.isEmpty) {
            return const Center(child: Text('No purchase orders yet.'));
          }
          return ListView.builder(
            padding: const EdgeInsets.all(12),
            itemCount: pos.length,
            itemBuilder: (context, i) {
              final po = pos[i];
              final isReceived = po.status == 'received';
              return Card(
                child: ListTile(
                  title: Text(
                    '${po.poNumber} • ${po.supplierName}',
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                  subtitle: Text(
                    '${po.items.length} item(s) • $currency${po.totalCost.toStringAsFixed(2)} • ${DateFormat('yyyy-MM-dd').format(po.createdAt)}',
                  ),
                  trailing: isReceived
                      ? const Chip(
                          label: Text('Received'),
                          backgroundColor: Color(0xFFDCFCE7),
                        )
                      : ElevatedButton(
                          onPressed: () async {
                            final actor = ref
                                .read(currentUserProvider)
                                .valueOrNull;
                            if (actor == null) return;
                            await ref
                                .read(firestoreServiceProvider)
                                .receivePurchaseOrder(po, actor);
                          },
                          child: const Text('Receive'),
                        ),
                ),
              );
            },
          );
        },
      ),
    );
  }

  Future<void> _showCreatePoDialog(BuildContext context, WidgetRef ref) async {
    final actor = ref.read(currentUserProvider).valueOrNull;
    final suppliers = ref.read(suppliersProvider).valueOrNull ?? [];
    final medicines = ref.read(medicinesProvider).valueOrNull ?? [];
    if (actor == null || suppliers.isEmpty || medicines.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Add at least one Supplier and Medicine first.'),
        ),
      );
      return;
    }

    Supplier selectedSupplier = suppliers.first;
    Medicine selectedMed = medicines.first;
    final qtyCtrl = TextEditingController(text: '20');
    final costCtrl = TextEditingController(
      text: selectedMed.costPrice.toString(),
    );
    final batchCtrl = TextEditingController(
      text: 'B-${DateTime.now().millisecondsSinceEpoch % 100000}',
    );
    DateTime expiry = DateTime.now().add(const Duration(days: 365));

    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setStateDlg) => AlertDialog(
          title: const Text('Create Purchase Order'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                DropdownButtonFormField<Supplier>(
                  initialValue: selectedSupplier,
                  decoration: const InputDecoration(labelText: 'Supplier'),
                  items: suppliers
                      .map(
                        (s) => DropdownMenuItem(value: s, child: Text(s.name)),
                      )
                      .toList(),
                  onChanged: (v) {
                    if (v != null) setStateDlg(() => selectedSupplier = v);
                  },
                ),
                const SizedBox(height: 8),
                DropdownButtonFormField<Medicine>(
                  initialValue: selectedMed,
                  decoration: const InputDecoration(labelText: 'Medicine'),
                  items: medicines
                      .map(
                        (m) => DropdownMenuItem(value: m, child: Text(m.name)),
                      )
                      .toList(),
                  onChanged: (v) {
                    if (v != null) {
                      setStateDlg(() {
                        selectedMed = v;
                        costCtrl.text = v.costPrice.toString();
                      });
                    }
                  },
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: qtyCtrl,
                        keyboardType: TextInputType.number,
                        decoration: InputDecoration(
                          labelText: selectedMed.soldByStrip
                              ? 'Qty (boxes)'
                              : 'Qty',
                          helperText: selectedMed.soldByStrip
                              ? '1 box = ${selectedMed.stripsPerBox} strips in stock'
                              : null,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextField(
                        controller: costCtrl,
                        keyboardType: TextInputType.number,
                        decoration: InputDecoration(
                          labelText: selectedMed.soldByStrip
                              ? 'Cost per Box'
                              : 'Unit Cost',
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: batchCtrl,
                  decoration: const InputDecoration(labelText: 'Batch Number'),
                ),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Batch Expiry'),
                  subtitle: Text(DateFormat('yyyy-MM-dd').format(expiry)),
                  trailing: const Icon(Icons.calendar_today),
                  onTap: () async {
                    final picked = await showDatePicker(
                      context: ctx,
                      initialDate: expiry,
                      firstDate: DateTime.now(),
                      lastDate: DateTime(2035),
                    );
                    if (picked != null) setStateDlg(() => expiry = picked);
                  },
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
                final qty = int.tryParse(qtyCtrl.text.trim()) ?? 0;
                final cost = double.tryParse(costCtrl.text.trim()) ?? 0;
                if (qty <= 0) return;

                final item = PurchaseOrderItem(
                  medicineId: selectedMed.id,
                  medicineName: selectedMed.name,
                  quantity: qty,
                  unitCost: cost,
                  batchNumber: batchCtrl.text.trim(),
                  expiryDate: expiry,
                  stripsPerBox: selectedMed.soldByStrip
                      ? selectedMed.stripsPerBox
                      : 1,
                );
                final po = PurchaseOrder(
                  id: '',
                  poNumber:
                      'PO-${DateTime.now().millisecondsSinceEpoch % 1000000}',
                  supplierId: selectedSupplier.id,
                  supplierName: selectedSupplier.name,
                  items: [item],
                  totalCost: item.lineTotal,
                  status: 'ordered',
                  createdAt: DateTime.now(),
                );
                await ref
                    .read(firestoreServiceProvider)
                    .createPurchaseOrder(po, actor);
                if (ctx.mounted) Navigator.pop(ctx);
              },
              child: const Text('Create PO'),
            ),
          ],
        ),
      ),
    );
  }
}
