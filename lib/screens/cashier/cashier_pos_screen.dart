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

  /// Whole strips + single tablets. For non-strip medicines [strips]
  /// holds the plain unit quantity and [tablets] is 0.
  final int strips;
  final int tablets;

  /// Exact money when this line is part of a multi-batch allocation.
  final double amount;

  const _CartLine({
    required this.medicine,
    required this.batch,
    required this.strips,
    this.tablets = 0,
    this.amount = 0,
  });

  /// Total tablets for by-strip medicines, units otherwise.
  int get quantity => medicine.soldByStrip && medicine.tabletsPerStrip > 0
      ? strips * medicine.tabletsPerStrip + tablets
      : strips;

  double get lineTotal => amount > 0
      ? amount
      : medicine.soldByStrip
      ? strips * medicine.effectiveSellingPrice +
            tablets * medicine.effectiveSellingPricePerTablet
      : strips * medicine.effectiveSellingPrice;

  String get displayAmount {
    if (!medicine.soldByStrip) return 'x$strips';
    final s = strips > 0 ? '$strips strip${strips == 1 ? '' : 's'}' : '';
    final tb = tablets > 0 ? '$tablets tablet${tablets == 1 ? '' : 's'}' : '';
    if (s.isNotEmpty && tb.isNotEmpty) return '$s + $tb';
    return s.isNotEmpty ? s : tb;
  }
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

    final cartTotalQty = _cart.length;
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
                      .where(
                        (b) =>
                            !b.isExpired &&
                            (b.quantity > 0 || b.openTablets > 0),
                      )
                      .toList();

                  final totalStock = validBatches.fold<int>(
                    0,
                    (s, b) => s + b.quantity,
                  );
                  final totalTablets = med.tabletsPerStrip > 0
                      ? validBatches.fold<int>(
                          0,
                          (s, b) => s + b.totalTablets(med.tabletsPerStrip),
                        )
                      : 0;
                  final stockText = med.soldByStrip && med.tabletsPerStrip > 0
                      ? 'Stock: ${totalTablets ~/ med.tabletsPerStrip} strips'
                            '${totalTablets % med.tabletsPerStrip > 0 ? ' + ${totalTablets % med.tabletsPerStrip} tablets' : ''}'
                            ' ($totalTablets tablets)'
                      : 'Stock: $totalStock ${med.effectiveUnit}${med.soldByStrip ? 's' : ''}';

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
                        '${med.genericName} • $currency${med.effectiveSellingPrice.toStringAsFixed(2)} / ${med.effectiveUnit}'
                        '${med.soldByStrip && med.effectiveSellingPricePerTablet > 0 ? ' • $currency${med.effectiveSellingPricePerTablet.toStringAsFixed(2)} / Tablet' : ''}'
                        '\n$stockText',
                      ),
                      isThreeLine: true,
                      trailing: ElevatedButton(
                        onPressed: validBatches.isEmpty
                            ? null
                            : () => _openAmountSheet(
                                med,
                                validBatches,
                                currency,
                                taxRate,
                              ),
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

  /// Tablets (by-strip) or units still available in [batch] after what
  /// is already in the cart.
  int _availableInBatch(Medicine med, MedicineBatch batch) {
    final inCart = _cart[batch.id]?.quantity ?? 0;
    if (med.soldByStrip && med.tabletsPerStrip > 0) {
      return batch.totalTablets(med.tabletsPerStrip) - inCart;
    }
    return batch.quantity - inCart;
  }

  /// Splits the entered amount across batches, earliest expiry first.
  List<_CartLine> _allocate(
    Medicine med,
    List<MedicineBatch> batches,
    int strips,
    int tablets,
    double money,
  ) {
    final byTablet = med.soldByStrip && med.tabletsPerStrip > 0;
    var remaining = byTablet ? strips * med.tabletsPerStrip + tablets : strips;
    final total = remaining;
    final lines = <_CartLine>[];
    var allocatedMoney = 0.0;
    for (final batch in batches) {
      if (remaining <= 0) break;
      final available = _availableInBatch(med, batch);
      if (available <= 0) continue;
      final take = remaining < available ? remaining : available;
      final isLast = take == remaining;
      final lineMoney = isLast ? money - allocatedMoney : money * take / total;
      allocatedMoney += lineMoney;
      lines.add(
        _CartLine(
          medicine: med,
          batch: batch,
          strips: byTablet ? take ~/ med.tabletsPerStrip : take,
          tablets: byTablet ? take % med.tabletsPerStrip : 0,
          amount: lineMoney,
        ),
      );
      remaining -= take;
    }
    return lines;
  }

  void _addLinesToCart(List<_CartLine> lines) {
    setState(() {
      for (final line in lines) {
        final existing = _cart[line.batch.id];
        _cart[line.batch.id] = existing == null
            ? line
            : _CartLine(
                medicine: line.medicine,
                batch: line.batch,
                strips: existing.strips + line.strips,
                tablets: existing.tablets + line.tablets,
                amount: existing.lineTotal + line.lineTotal,
              );
      }
    });
  }

  SaleItem _saleItem(_CartLine l) {
    return SaleItem(
      medicineId: l.medicine.id,
      medicineName: l.medicine.name,
      batchId: l.batch.id,
      batchNumber: l.batch.batchNumber,
      quantity: l.quantity,
      soldByStrip: l.medicine.soldByStrip,
      unitPrice: l.quantity > 0
          ? l.lineTotal / l.quantity
          : l.medicine.effectiveSellingPrice,
      // Cashiers never see buying prices; cost is recorded admin-only.
      costPrice: 0,
      strips: l.strips,
      tablets: l.tablets,
      tabletsPerStrip: l.medicine.tabletsPerStrip,
      amount: l.lineTotal,
    );
  }

  /// Add button: ask amount by strip and tablet, show the money, then
  /// Add to Cart or Complete Sell straight away.
  Future<void> _openAmountSheet(
    Medicine med,
    List<MedicineBatch> batches,
    String currency,
    double taxRate,
  ) async {
    final byTablet = med.soldByStrip && med.tabletsPerStrip > 0;
    final stripPrice = med.effectiveSellingPrice;
    final tabletPrice = med.effectiveSellingPricePerTablet;
    final available = batches.fold<int>(
      0,
      (s, b) => s + _availableInBatch(med, b),
    );
    final stripsCtrl = TextEditingController(text: '1');
    final tabletsCtrl = TextEditingController(text: '0');
    var selling = false;

    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) {
          final strips = int.tryParse(stripsCtrl.text.trim()) ?? 0;
          final tablets = byTablet
              ? (int.tryParse(tabletsCtrl.text.trim()) ?? 0)
              : 0;
          final totalQty = byTablet
              ? strips * med.tabletsPerStrip + tablets
              : strips;
          final money = med.soldByStrip
              ? strips * stripPrice + tablets * tabletPrice
              : strips * stripPrice;
          final tax = money * (taxRate / 100.0);
          final total = money + tax;
          final valid = totalQty > 0 && totalQty <= available && !selling;

          Widget amountField({
            required String label,
            required TextEditingController ctrl,
            required String priceText,
          }) {
            return Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: ctrl,
                    keyboardType: TextInputType.number,
                    decoration: InputDecoration(
                      labelText: label,
                      helperText: priceText,
                    ),
                    onChanged: (_) => setModalState(() {}),
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.remove_circle_outline),
                  onPressed: () {
                    final v = (int.tryParse(ctrl.text.trim()) ?? 0) - 1;
                    ctrl.text = '${v < 0 ? 0 : v}';
                    setModalState(() {});
                  },
                ),
                IconButton(
                  icon: const Icon(Icons.add_circle_outline),
                  onPressed: () {
                    final v = (int.tryParse(ctrl.text.trim()) ?? 0) + 1;
                    ctrl.text = '$v';
                    setModalState(() {});
                  },
                ),
              ],
            );
          }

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
                    med.name,
                    style: Theme.of(ctx).textTheme.titleLarge
                        ?.copyWith(fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    byTablet
                        ? 'Stock: ${available ~/ med.tabletsPerStrip} strips'
                              '${available % med.tabletsPerStrip > 0 ? ' + ${available % med.tabletsPerStrip} tablets' : ''}'
                              ' ($available tablets)'
                        : 'Stock: $available ${med.effectiveUnit}',
                    style: TextStyle(color: Colors.grey.shade700),
                  ),
                  const SizedBox(height: 16),
                  amountField(
                    label: med.soldByStrip ? 'Strips' : 'Quantity',
                    ctrl: stripsCtrl,
                    priceText:
                        '$currency${stripPrice.toStringAsFixed(2)} / ${med.effectiveUnit}',
                  ),
                  if (byTablet) ...[
                    const SizedBox(height: 12),
                    amountField(
                      label: 'Tablets',
                      ctrl: tabletsCtrl,
                      priceText:
                          '$currency${tabletPrice.toStringAsFixed(2)} / Tablet',
                    ),
                  ],
                  const SizedBox(height: 16),
                  if (totalQty > available)
                    Text(
                      'Not enough stock. Maximum is $available '
                      '${byTablet ? 'tablets' : med.effectiveUnit}.',
                      style: TextStyle(
                        color: Colors.red.shade800,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: Colors.teal.shade50,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (med.soldByStrip)
                          Text(
                            '$strips strip${strips == 1 ? '' : 's'}'
                            '${byTablet ? ' + $tablets tablet${tablets == 1 ? '' : 's'}' : ''}'
                            ' = $currency${money.toStringAsFixed(2)}',
                          ),
                        if (taxRate > 0)
                          Text('Tax: $currency${tax.toStringAsFixed(2)}'),
                        Text(
                          'Money: $currency${total.toStringAsFixed(2)}',
                          style: const TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.bold,
                            color: Colors.teal,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton(
                          onPressed: valid
                              ? () {
                                  _addLinesToCart(
                                    _allocate(
                                      med,
                                      batches,
                                      strips,
                                      tablets,
                                      money,
                                    ),
                                  );
                                  Navigator.pop(ctx);
                                }
                              : null,
                          child: const Text('Add to Cart'),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: ElevatedButton(
                          onPressed: valid
                              ? () async {
                                  final lines = _allocate(
                                    med,
                                    batches,
                                    strips,
                                    tablets,
                                    money,
                                  );
                                  if (med.requiresPrescription) {
                                    // Rx details are collected at checkout.
                                    _addLinesToCart(lines);
                                    Navigator.pop(ctx);
                                    await _openCheckoutSheet(
                                      context,
                                      currency,
                                      taxRate,
                                    );
                                    return;
                                  }
                                  setModalState(() => selling = true);
                                  await _completeDirectSale(
                                    lines,
                                    money,
                                    tax,
                                    total,
                                  );
                                  if (ctx.mounted) Navigator.pop(ctx);
                                }
                              : null,
                          child: selling
                              ? const SizedBox(
                                  height: 20,
                                  width: 20,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: Colors.white,
                                  ),
                                )
                              : const Text('Complete Sell'),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
    stripsCtrl.dispose();
    tabletsCtrl.dispose();
  }

  /// Finish a sale for just these lines, cash, and show the receipt.
  Future<void> _completeDirectSale(
    List<_CartLine> lines,
    double subtotal,
    double tax,
    double total,
  ) async {
    final user = ref.read(currentUserProvider).valueOrNull;
    if (user == null) return;
    final sale = Sale(
      id: const Uuid().v4(),
      receiptNumber:
          'RCP-${DateFormat('yyMMdd-HHmmss').format(DateTime.now())}',
      cashierId: user.uid,
      cashierName: user.name,
      items: lines.map(_saleItem).toList(),
      subtotal: subtotal,
      taxAmount: tax,
      totalAmount: total,
      paymentMethod: AppConstants.paymentCash,
      amountTendered: total,
      changeDue: 0,
      createdAt: DateTime.now(),
      syncStatus: SyncStatus.pending,
    );
    final savedSale = await ref.read(syncServiceProvider).submitSale(sale);
    if (!mounted) return;
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => ReceiptScreen(sale: savedSale)),
    );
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
                        '${line.displayAmount} • Batch ${line.batch.batchNumber}',
                      ),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            '$currency${line.lineTotal.toStringAsFixed(2)}',
                            style: const TextStyle(fontWeight: FontWeight.bold),
                          ),
                          IconButton(
                            icon: const Icon(Icons.delete_outline),
                            onPressed: () {
                              setModalState(() {
                                _cart.remove(line.batch.id);
                              });
                              setState(() {});
                              if (_cart.isEmpty) Navigator.pop(ctx);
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
                        items: _cart.values.map(_saleItem).toList(),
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
                    child: const Text('Complete Sell'),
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
