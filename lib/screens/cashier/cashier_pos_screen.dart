import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:uuid/uuid.dart';

import '../../core/constants/app_constants.dart';
import '../../models/batch.dart';
import '../../models/medicine.dart';
import '../../models/sale.dart';
import '../../providers/app_providers.dart';
import 'receipt_screen.dart';

class _CartLine {
  final Medicine medicine;
  final MedicineBatch batch;
  final int quantity;

  const _CartLine({
    required this.medicine,
    required this.batch,
    required this.quantity,
  });

  double get lineTotal => medicine.effectiveSellingPrice * quantity;

  _CartLine copyWith({int? quantity}) => _CartLine(
    medicine: medicine,
    batch: batch,
    quantity: quantity ?? this.quantity,
  );
}

class CashierPosScreen extends ConsumerStatefulWidget {
  const CashierPosScreen({super.key});

  @override
  ConsumerState<CashierPosScreen> createState() => _CashierPosScreenState();
}

class _CashierPosScreenState extends ConsumerState<CashierPosScreen> {
  String _search = '';
  final Map<String, _CartLine> _cart = {}; // keyed by batchId

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(appSettingsProvider).valueOrNull;
    final currency = settings?.currencySymbol ?? 'ETB ';
    final taxRate = settings?.taxRatePercent ?? 0.0;

    final medsAsync = ref.watch(medicinesProvider);
    final batches = ref.watch(effectiveBatchesProvider).valueOrNull ?? [];

    final cartTotalQty = _cart.values.fold<int>(
      0,
      (sum, l) => sum + l.quantity,
    );
    final cartSubtotal = _cart.values.fold<double>(
      0.0,
      (sum, l) => sum + l.lineTotal,
    );
    final cartTax = cartSubtotal * (taxRate / 100.0);
    final cartTotal = cartSubtotal + cartTax;

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.all(12),
          child: TextField(
            decoration: const InputDecoration(
              hintText: 'Search medicine, generic name, or barcode...',
              prefixIcon: Icon(Icons.search),
            ),
            onChanged: (v) => setState(() => _search = v.toLowerCase().trim()),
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

              // Group batches by medicine once, instead of scanning every
              // batch again for each medicine row.
              final batchesByMed = <String, List<MedicineBatch>>{};
              for (final b in batches) {
                batchesByMed.putIfAbsent(b.medicineId, () => []).add(b);
              }
              for (final list in batchesByMed.values) {
                list.sort((a, b) => a.expiryDate.compareTo(b.expiryDate));
              }

              return ListView.builder(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                itemCount: filtered.length,
                itemBuilder: (context, i) {
                  final med = filtered[i];
                  // FEFO: batches are pre-sorted by expiry above.
                  final validBatches = (batchesByMed[med.id] ?? const [])
                      .where((b) => !b.isExpired && b.quantity > 0)
                      .toList();

                  final totalStock = validBatches.fold<int>(
                    0,
                    (s, b) => s + b.quantity,
                  );

                  return Card(
                    child: ListTile(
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
                                  fontWeight: FontWeight.bold,
                                  color: Colors.purple.shade800,
                                ),
                              ),
                            ),
                        ],
                      ),
                      subtitle: Text(
                        '${med.genericName} • $currency${med.effectiveSellingPrice.toStringAsFixed(2)} / ${med.effectiveUnit}\nStock: $totalStock ${med.effectiveUnit}${med.soldByStrip ? 's' : ''}',
                      ),
                      isThreeLine: true,
                      trailing: ElevatedButton(
                        onPressed: validBatches.isEmpty
                            ? null
                            : () => _addToCart(med, validBatches.first),
                        child: Text(validBatches.isEmpty ? 'Out' : 'Add'),
                      ),
                    ),
                  );
                },
              );
            },
          ),
        ),
        if (_cart.isNotEmpty)
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Colors.white,
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.08),
                  blurRadius: 8,
                  offset: const Offset(0, -2),
                ),
              ],
            ),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '$cartTotalQty item(s) in cart',
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                      Text(
                        'Total: $currency${cartTotal.toStringAsFixed(2)}',
                        style: const TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                          color: Colors.teal,
                        ),
                      ),
                    ],
                  ),
                ),
                ElevatedButton.icon(
                  onPressed: () =>
                      _openCheckoutSheet(context, currency, taxRate),
                  icon: const Icon(Icons.shopping_cart_checkout),
                  label: const Text('Checkout'),
                ),
              ],
            ),
          ),
      ],
    );
  }

  void _addToCart(Medicine med, MedicineBatch batch) {
    final existing = _cart[batch.id];
    final currentQty = existing?.quantity ?? 0;
    if (currentQty >= batch.quantity) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Maximum available stock (${batch.quantity}) reached for batch ${batch.batchNumber}.',
          ),
        ),
      );
      return;
    }

    setState(() {
      _cart[batch.id] = _CartLine(
        medicine: med,
        batch: batch,
        quantity: currentQty + 1,
      );
    });
  }

  Future<void> _openCheckoutSheet(
    BuildContext context,
    String currency,
    double taxRate,
  ) async {
    final user = ref.read(currentUserProvider).valueOrNull;
    if (user == null) return;

    final requiresRx = _cart.values.any((l) => l.medicine.requiresPrescription);
    String paymentMethod = AppConstants.paymentCash;
    final tenderedCtrl = TextEditingController();
    final mmProviderCtrl = TextEditingController(text: 'telebirr');
    final mmRefCtrl = TextEditingController();

    final patientNameCtrl = TextEditingController();
    final patientPhoneCtrl = TextEditingController();
    final doctorCtrl = TextEditingController();
    final rxNumCtrl = TextEditingController();
    final notesCtrl = TextEditingController();

    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) {
          final subtotal = _cart.values.fold<double>(
            0.0,
            (s, l) => s + l.lineTotal,
          );
          final tax = subtotal * (taxRate / 100.0);
          final total = subtotal + tax;
          final tendered = double.tryParse(tenderedCtrl.text.trim()) ?? 0.0;
          final changeDue = (tendered - total).clamp(0.0, double.infinity);

          return Padding(
            padding: EdgeInsets.only(
              left: 16,
              right: 16,
              top: 16,
              bottom: MediaQuery.of(ctx).viewInsets.bottom + 16,
            ),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'Checkout',
                    style: Theme.of(ctx).textTheme.titleLarge
                        ?.copyWith(fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 8),
                  ..._cart.values.map(
                    (line) => ListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      title: Text(line.medicine.name),
                      subtitle: Text(
                        'Batch ${line.batch.batchNumber} • $currency${line.medicine.effectiveSellingPrice.toStringAsFixed(2)}${line.medicine.soldByStrip ? ' / strip' : ''}',
                      ),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          IconButton(
                            icon: const Icon(Icons.remove_circle_outline),
                            onPressed: () {
                              setModalState(() {
                                if (line.quantity <= 1) {
                                  _cart.remove(line.batch.id);
                                } else {
                                  _cart[line.batch.id] = line.copyWith(
                                    quantity: line.quantity - 1,
                                  );
                                }
                              });
                              setState(() {});
                              if (_cart.isEmpty) Navigator.pop(ctx);
                            },
                          ),
                          Text(
                            '${line.quantity}',
                            style: const TextStyle(fontWeight: FontWeight.bold),
                          ),
                          IconButton(
                            icon: const Icon(Icons.add_circle_outline),
                            onPressed: () {
                              if (line.quantity < line.batch.quantity) {
                                setModalState(() {
                                  _cart[line.batch.id] = line.copyWith(
                                    quantity: line.quantity + 1,
                                  );
                                });
                                setState(() {});
                              }
                            },
                          ),
                        ],
                      ),
                    ),
                  ),
                  const Divider(),
                  Text(
                    'Total: $currency${total.toStringAsFixed(2)} (Tax: $currency${tax.toStringAsFixed(2)})',
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    requiresRx
                        ? 'Prescription & Patient Details (Required for Rx)'
                        : 'Patient / Prescription Details (Optional)',
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: patientNameCtrl,
                          decoration: const InputDecoration(
                            labelText: 'Patient Name',
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: TextField(
                          controller: patientPhoneCtrl,
                          keyboardType: TextInputType.phone,
                          decoration: const InputDecoration(labelText: 'Phone'),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: doctorCtrl,
                          decoration: const InputDecoration(
                            labelText: 'Doctor Name',
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: TextField(
                          controller: rxNumCtrl,
                          decoration: const InputDecoration(
                            labelText: 'Rx Number',
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  const Text(
                    'Payment Method',
                    style: TextStyle(fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 6),
                  SegmentedButton<String>(
                    segments: const [
                      ButtonSegment(
                        value: AppConstants.paymentCash,
                        label: Text('Cash'),
                        icon: Icon(Icons.payments),
                      ),
                      ButtonSegment(
                        value: AppConstants.paymentMobileMoney,
                        label: Text('Mobile Money'),
                        icon: Icon(Icons.phone_android),
                      ),
                    ],
                    selected: {paymentMethod},
                    onSelectionChanged: (s) =>
                        setModalState(() => paymentMethod = s.first),
                  ),
                  const SizedBox(height: 10),
                  if (paymentMethod == AppConstants.paymentCash) ...[
                    TextField(
                      controller: tenderedCtrl,
                      keyboardType: TextInputType.number,
                      decoration: InputDecoration(
                        labelText: 'Cash Tendered ($currency)',
                      ),
                      onChanged: (_) => setModalState(() {}),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Change Due: $currency${changeDue.toStringAsFixed(2)}',
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        color: Colors.teal,
                      ),
                    ),
                  ] else ...[
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: mmProviderCtrl,
                            decoration: const InputDecoration(
                              labelText: 'Provider',
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: TextField(
                            controller: mmRefCtrl,
                            decoration: const InputDecoration(
                              labelText: 'Transaction Ref *',
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                  const SizedBox(height: 16),
                  ElevatedButton(
                    onPressed: () async {
                      if (requiresRx &&
                          (patientNameCtrl.text.trim().isEmpty ||
                              rxNumCtrl.text.trim().isEmpty)) {
                        ScaffoldMessenger.of(ctx).showSnackBar(
                          const SnackBar(
                            content: Text(
                              'Patient Name and Rx Number are required for prescription medicines.',
                            ),
                          ),
                        );
                        return;
                      }
                      if (paymentMethod == AppConstants.paymentMobileMoney &&
                          mmRefCtrl.text.trim().isEmpty) {
                        ScaffoldMessenger.of(ctx).showSnackBar(
                          const SnackBar(
                            content: Text(
                              'Enter the Mobile Money transaction reference.',
                            ),
                          ),
                        );
                        return;
                      }

                      final saleId = const Uuid().v4();
                      final receiptNo =
                          'RCP-${DateFormat('yyMMdd-HHmmss').format(DateTime.now())}';
                      final rxDetails = PrescriptionDetails(
                        patientName: patientNameCtrl.text.trim(),
                        patientPhone: patientPhoneCtrl.text.trim(),
                        doctorName: doctorCtrl.text.trim(),
                        prescriptionNumber: rxNumCtrl.text.trim(),
                        notes: notesCtrl.text.trim(),
                      );

                      final sale = Sale(
                        id: saleId,
                        receiptNumber: receiptNo,
                        cashierId: user.uid,
                        cashierName: user.name,
                        items: _cart.values
                            .map(
                              (l) => SaleItem(
                                medicineId: l.medicine.id,
                                medicineName: l.medicine.name,
                                batchId: l.batch.id,
                                batchNumber: l.batch.batchNumber,
                                quantity: l.quantity,
                                soldByStrip: l.medicine.soldByStrip,
                                unitPrice: l.medicine.effectiveSellingPrice,
                                // Cashiers never see buying prices; the
                                // server records cost in admin-only
                                // sale_costs when the sale syncs.
                                costPrice: 0,
                              ),
                            )
                            .toList(),
                        subtotal: subtotal,
                        taxAmount: tax,
                        totalAmount: total,
                        paymentMethod: paymentMethod,
                        amountTendered:
                            paymentMethod == AppConstants.paymentCash
                            ? (tendered > 0 ? tendered : total)
                            : total,
                        changeDue: paymentMethod == AppConstants.paymentCash
                            ? changeDue
                            : 0.0,
                        mobileMoneyProvider:
                            paymentMethod == AppConstants.paymentMobileMoney
                            ? mmProviderCtrl.text.trim()
                            : '',
                        mobileMoneyRef:
                            paymentMethod == AppConstants.paymentMobileMoney
                            ? mmRefCtrl.text.trim()
                            : '',
                        prescription: rxDetails.hasAnyInfo ? rxDetails : null,
                        createdAt: DateTime.now(),
                        syncStatus: SyncStatus.pending,
                      );

                      final savedSale = await ref
                          .read(syncServiceProvider)
                          .submitSale(sale);

                      if (!mounted || !context.mounted) return;
                      setState(() => _cart.clear());
                      if (ctx.mounted) Navigator.pop(ctx);
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => ReceiptScreen(sale: savedSale),
                        ),
                      );
                    },
                    child: const Text('Complete Sale & Issue Receipt'),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}
