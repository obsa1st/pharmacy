import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../models/batch.dart';
import '../../models/medicine.dart';
import '../../providers/app_providers.dart';

/// Full page to register a drug: name, amount, by strip / by tablet,
/// where it is bought, how it is bought (price per box) and how it is
/// sold (price per strip and per tablet). Also used to edit a drug.
class MedicineFormScreen extends ConsumerStatefulWidget {
  final Medicine? existing;

  const MedicineFormScreen({super.key, this.existing});

  @override
  ConsumerState<MedicineFormScreen> createState() => _MedicineFormScreenState();
}

class _MedicineFormScreenState extends ConsumerState<MedicineFormScreen> {
  late final TextEditingController _nameCtrl;
  late final TextEditingController _amountCtrl;
  late final TextEditingController _batchCtrl;
  late final TextEditingController _stripsPerBoxCtrl;
  late final TextEditingController _tabletsPerStripCtrl;
  late final TextEditingController _boughtFromCtrl;
  late final TextEditingController _buyingPriceCtrl;
  late final TextEditingController _sellingPriceCtrl;
  late final TextEditingController _pricePerStripCtrl;
  late final TextEditingController _pricePerTabletCtrl;
  late final TextEditingController _thresholdCtrl;
  DateTime _expiryDate = DateTime.now().add(const Duration(days: 365));
  bool _saving = false;

  bool get _isEdit => widget.existing != null;
  int get _stripsPerBox => int.tryParse(_stripsPerBoxCtrl.text.trim()) ?? 1;
  int get _tabletsPerStrip =>
      int.tryParse(_tabletsPerStripCtrl.text.trim()) ?? 0;
  int get _amount => int.tryParse(_amountCtrl.text.trim()) ?? 0;
  bool get _byStrip => _stripsPerBox > 1;
  int get _totalStrips => _byStrip ? _amount * _stripsPerBox : _amount;
  int get _totalTablets => _totalStrips * _tabletsPerStrip;
  double get _buyingPrice => double.tryParse(_buyingPriceCtrl.text.trim()) ?? 0;
  double get _pricePerStrip =>
      double.tryParse(_pricePerStripCtrl.text.trim()) ?? 0;

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    _nameCtrl = TextEditingController(text: e?.name ?? '');
    _amountCtrl = TextEditingController(text: '');
    _batchCtrl = TextEditingController(text: '');
    _stripsPerBoxCtrl = TextEditingController(
      text: (e?.stripsPerBox ?? 1).toString(),
    );
    _tabletsPerStripCtrl = TextEditingController(
      text: (e?.tabletsPerStrip ?? 0).toString(),
    );
    _boughtFromCtrl = TextEditingController(text: e?.boughtFrom ?? '');
    _buyingPriceCtrl = TextEditingController(
      text: e != null && e.costPrice > 0 ? e.costPrice.toString() : '',
    );
    _sellingPriceCtrl = TextEditingController(
      text: e != null && e.sellingPrice > 0 ? e.sellingPrice.toString() : '',
    );
    _pricePerStripCtrl = TextEditingController(
      text: e != null && e.sellingPricePerStrip > 0
          ? e.sellingPricePerStrip.toString()
          : '',
    );
    _pricePerTabletCtrl = TextEditingController(
      text: e != null && e.sellingPricePerTablet > 0
          ? e.sellingPricePerTablet.toString()
          : '',
    );
    _thresholdCtrl = TextEditingController(
      text: (e?.lowStockThreshold ?? 10).toString(),
    );
    // Live totals (boxes -> strips -> tablets, prices) as admin types.
    for (final ctrl in [
      _amountCtrl,
      _stripsPerBoxCtrl,
      _tabletsPerStripCtrl,
      _buyingPriceCtrl,
      _pricePerStripCtrl,
    ]) {
      ctrl.addListener(() {
        if (mounted) setState(() {});
      });
    }
  }

  @override
  void dispose() {
    for (final ctrl in [
      _nameCtrl,
      _amountCtrl,
      _batchCtrl,
      _stripsPerBoxCtrl,
      _tabletsPerStripCtrl,
      _boughtFromCtrl,
      _buyingPriceCtrl,
      _sellingPriceCtrl,
      _pricePerStripCtrl,
      _pricePerTabletCtrl,
      _thresholdCtrl,
    ]) {
      ctrl.dispose();
    }
    super.dispose();
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _save() async {
    final actor = ref.read(currentUserProvider).valueOrNull;
    if (actor == null) return;

    final name = _nameCtrl.text.trim();
    if (name.isEmpty) {
      _showMessage('Enter the Drug Name.');
      return;
    }
    if (_stripsPerBox < 1) {
      _showMessage('Strips per Box must be at least 1.');
      return;
    }
    if (_byStrip && _tabletsPerStrip <= 0) {
      _showMessage('Enter Tablets per Strip — register the strip by tablet.');
      return;
    }
    if (_byStrip && _pricePerStrip <= 0) {
      _showMessage('Enter How You Sell: Selling Price per Strip.');
      return;
    }
    if (_buyingPrice <= 0) {
      _showMessage(
        _byStrip
            ? 'Enter How You Buy: Buying Price per Box.'
            : 'Enter How You Buy: Buying Price.',
      );
      return;
    }
    var sellingPrice = double.tryParse(_sellingPriceCtrl.text.trim()) ?? 0;
    if (sellingPrice <= 0 && _byStrip) {
      // Box selling price from the strip price.
      sellingPrice = _pricePerStrip * _stripsPerBox;
    }
    if (sellingPrice <= 0) {
      _showMessage('Enter How You Sell: Selling Price.');
      return;
    }
    var pricePerTablet = double.tryParse(_pricePerTabletCtrl.text.trim()) ?? 0;
    if (pricePerTablet <= 0 && _tabletsPerStrip > 0 && _pricePerStrip > 0) {
      pricePerTablet = _pricePerStrip / _tabletsPerStrip;
    }
    final boughtFrom = _boughtFromCtrl.text.trim();
    if (!_isEdit && _amount > 0) {
      if (boughtFrom.isEmpty) {
        _showMessage('Enter Where You Buy it (supplier).');
        return;
      }
      if (_batchCtrl.text.trim().isEmpty) {
        _showMessage('Enter the Batch Number for this amount.');
        return;
      }
    }

    final med = Medicine(
      id: widget.existing?.id ?? '',
      name: name,
      // Name only is asked on the form; keep old values when editing.
      genericName: (widget.existing?.genericName.isNotEmpty ?? false)
          ? widget.existing!.genericName
          : name,
      category: widget.existing?.category ?? 'General',
      unit: widget.existing?.unit ?? 'Pack',
      barcode: widget.existing?.barcode ?? '',
      sellingPrice: sellingPrice,
      // Buying price per box for by-strip drugs, per unit otherwise.
      costPrice: _buyingPrice,
      lowStockThreshold: int.tryParse(_thresholdCtrl.text.trim()) ?? 10,
      requiresPrescription: widget.existing?.requiresPrescription ?? false,
      updatedAt: DateTime.now(),
      stripsPerBox: _stripsPerBox,
      tabletsPerStrip: _tabletsPerStrip,
      sellingPricePerStrip: _pricePerStrip,
      sellingPricePerTablet: pricePerTablet,
      boughtFrom: boughtFrom,
    );

    setState(() => _saving = true);
    try {
      final service = ref.read(firestoreServiceProvider);
      final medicineId = await service.saveMedicine(med, actor);
      // Registering a new drug with an amount also puts that amount
      // into stock as its first batch (boxes counted as strips).
      if (!_isEdit && _amount > 0) {
        await service.saveBatch(
          MedicineBatch(
            id: '',
            medicineId: medicineId,
            batchNumber: _batchCtrl.text.trim(),
            quantity: _totalStrips,
            expiryDate: _expiryDate,
            costPrice: _byStrip ? _buyingPrice / _stripsPerBox : _buyingPrice,
            supplierId: '',
            boughtFrom: boughtFrom,
            receivedAt: DateTime.now(),
          ),
          actor,
        );
      }
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) {
        setState(() => _saving = false);
        _showMessage('Could not save drug: $e');
      }
    }
  }

  Widget _section(String title, List<Widget> children) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title,
              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
            ),
            const SizedBox(height: 12),
            ...children,
          ],
        ),
      ),
    );
  }

  String _money(double value) => value.toStringAsFixed(2);

  @override
  Widget build(BuildContext context) {
    const decimalKeyboard = TextInputType.numberWithOptions(decimal: true);
    final buyingPerStrip = _byStrip
        ? _buyingPrice / _stripsPerBox
        : _buyingPrice;
    final buyingPerTablet = _tabletsPerStrip > 0
        ? buyingPerStrip / _tabletsPerStrip
        : 0.0;
    final autoPricePerTablet = _tabletsPerStrip > 0 && _pricePerStrip > 0
        ? _pricePerStrip / _tabletsPerStrip
        : 0.0;

    return Scaffold(
      appBar: AppBar(title: Text(_isEdit ? 'Edit Drug' : 'Register Drug')),
      body: ListView(
        padding: const EdgeInsets.all(12),
        children: [
          _section('1. Drug Name', [
            TextField(
              controller: _nameCtrl,
              decoration: const InputDecoration(labelText: 'Drug Name *'),
            ),
          ]),
          const SizedBox(height: 12),
          _section('2. Drug Amount — by Strip, by Tablet', [
            if (!_isEdit) ...[
              TextField(
                controller: _amountCtrl,
                keyboardType: TextInputType.number,
                decoration: InputDecoration(
                  labelText: _byStrip
                      ? 'Drug Amount Bought (boxes)'
                      : 'Drug Amount Bought (units)',
                  helperText: 'Amount you are putting into stock now',
                ),
              ),
              const SizedBox(height: 12),
            ],
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _stripsPerBoxCtrl,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: 'Strips per Box *',
                      helperText: '1 = not sold by strip',
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: TextField(
                    controller: _tabletsPerStripCtrl,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: 'Tablets per Strip *',
                      helperText: 'Register the strip by tablet',
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.teal.shade50,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                _isEdit
                    ? '1 box = $_stripsPerBox strips = '
                          '${_stripsPerBox * _tabletsPerStrip} tablets'
                    : _byStrip
                    ? '$_amount boxes = $_totalStrips strips = '
                          '$_totalTablets tablets in stock'
                    : '$_amount units in stock'
                          '${_tabletsPerStrip > 0 ? ' = $_totalTablets tablets' : ''}',
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
            ),
            if (!_isEdit) ...[
              const SizedBox(height: 12),
              TextField(
                controller: _batchCtrl,
                decoration: const InputDecoration(
                  labelText: 'Batch Number',
                  helperText: 'Required when amount is more than 0',
                ),
              ),
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Expiry Date'),
                subtitle: Text(DateFormat('yyyy-MM-dd').format(_expiryDate)),
                trailing: const Icon(Icons.calendar_today),
                onTap: () async {
                  final picked = await showDatePicker(
                    context: context,
                    initialDate: _expiryDate,
                    firstDate: DateTime(2020),
                    lastDate: DateTime(2035),
                  );
                  if (picked != null) setState(() => _expiryDate = picked);
                },
              ),
            ],
            TextField(
              controller: _thresholdCtrl,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                labelText: 'Low Stock Threshold (strips)',
                helperText: 'Notify admin when stock is at or below this',
              ),
            ),
          ]),
          const SizedBox(height: 12),
          _section('3. Where You Buy & How You Buy', [
            TextField(
              controller: _boughtFromCtrl,
              decoration: const InputDecoration(
                labelText: 'Where You Buy (supplier) *',
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _buyingPriceCtrl,
              keyboardType: decimalKeyboard,
              decoration: InputDecoration(
                labelText: _byStrip
                    ? 'How You Buy — Buying Price per Box (ETB) *'
                    : 'How You Buy — Buying Price (ETB) *',
              ),
            ),
            if (_buyingPrice > 0 && _byStrip) ...[
              const SizedBox(height: 8),
              Text(
                'Buying: ETB ${_money(buyingPerStrip)} per strip'
                '${buyingPerTablet > 0 ? ' • ETB ${_money(buyingPerTablet)} per tablet' : ''}',
              ),
            ],
          ]),
          const SizedBox(height: 12),
          _section('4. How You Sell — by Strip, by Tablet', [
            if (_byStrip) ...[
              TextField(
                controller: _pricePerStripCtrl,
                keyboardType: decimalKeyboard,
                decoration: const InputDecoration(
                  labelText: 'Selling Price per Strip (ETB) *',
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _pricePerTabletCtrl,
                keyboardType: decimalKeyboard,
                decoration: InputDecoration(
                  labelText: 'Selling Price per Tablet (ETB)',
                  helperText: autoPricePerTablet > 0
                      ? 'Leave empty to use ETB ${_money(autoPricePerTablet)} '
                            '(strip price ÷ tablets)'
                      : 'Price for one tablet',
                ),
              ),
              const SizedBox(height: 12),
            ],
            TextField(
              controller: _sellingPriceCtrl,
              keyboardType: decimalKeyboard,
              decoration: InputDecoration(
                labelText: _byStrip
                    ? 'Selling Price per Box (ETB)'
                    : 'Selling Price (ETB) *',
                helperText: _byStrip
                    ? 'Leave empty to use strip price × strips per box'
                    : null,
              ),
            ),
          ]),
          const SizedBox(height: 20),
          FilledButton.icon(
            onPressed: _saving ? null : _save,
            icon: _saving
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.save),
            label: Text(_isEdit ? 'Save Changes' : 'Register Drug'),
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(52),
            ),
          ),
          const SizedBox(height: 12),
          OutlinedButton(
            onPressed: _saving ? null : () => Navigator.pop(context),
            style: OutlinedButton.styleFrom(
              minimumSize: const Size.fromHeight(48),
            ),
            child: const Text('Cancel'),
          ),
        ],
      ),
    );
  }
}
