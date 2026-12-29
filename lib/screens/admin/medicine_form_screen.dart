import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../models/medicine.dart';
import '../../providers/app_providers.dart';

/// Full page for adding a medicine (or editing an existing one).
/// Opened from the Add Medicine button and Edit Medicine menu.
class MedicineFormScreen extends ConsumerStatefulWidget {
  final Medicine? existing;

  const MedicineFormScreen({super.key, this.existing});

  @override
  ConsumerState<MedicineFormScreen> createState() => _MedicineFormScreenState();
}

class _MedicineFormScreenState extends ConsumerState<MedicineFormScreen> {
  late final TextEditingController _nameCtrl;
  late final TextEditingController _genericCtrl;
  late final TextEditingController _catCtrl;
  late final TextEditingController _unitCtrl;
  late final TextEditingController _barcodeCtrl;
  late final TextEditingController _priceCtrl;
  late final TextEditingController _costCtrl;
  late final TextEditingController _thresholdCtrl;
  late final TextEditingController _stripsPerBoxCtrl;
  late final TextEditingController _tabletsPerStripCtrl;
  late final TextEditingController _pricePerStripCtrl;
  late final TextEditingController _boughtFromCtrl;
  late bool _rxRequired;
  bool _saving = false;

  bool get _isEdit => widget.existing != null;

  @override
  void initState() {
    super.initState();
    final existing = widget.existing;
    _nameCtrl = TextEditingController(text: existing?.name ?? '');
    _genericCtrl = TextEditingController(text: existing?.genericName ?? '');
    _catCtrl = TextEditingController(text: existing?.category ?? 'General');
    _unitCtrl = TextEditingController(text: existing?.unit ?? 'Pack');
    _barcodeCtrl = TextEditingController(text: existing?.barcode ?? '');
    _priceCtrl = TextEditingController(
      text: existing != null ? existing.sellingPrice.toString() : '',
    );
    _costCtrl = TextEditingController(
      text: existing != null ? existing.costPrice.toString() : '',
    );
    _thresholdCtrl = TextEditingController(
      text: (existing?.lowStockThreshold ?? 10).toString(),
    );
    _stripsPerBoxCtrl = TextEditingController(
      text: (existing?.stripsPerBox ?? 1).toString(),
    );
    _tabletsPerStripCtrl = TextEditingController(
      text: (existing?.tabletsPerStrip ?? 0).toString(),
    );
    _pricePerStripCtrl = TextEditingController(
      text: existing != null && existing.sellingPricePerStrip > 0
          ? existing.sellingPricePerStrip.toString()
          : '',
    );
    _boughtFromCtrl = TextEditingController(text: existing?.boughtFrom ?? '');
    _rxRequired = existing?.requiresPrescription ?? false;
  }

  @override
  void dispose() {
    for (final ctrl in [
      _nameCtrl,
      _genericCtrl,
      _catCtrl,
      _unitCtrl,
      _barcodeCtrl,
      _priceCtrl,
      _costCtrl,
      _thresholdCtrl,
      _stripsPerBoxCtrl,
      _tabletsPerStripCtrl,
      _pricePerStripCtrl,
      _boughtFromCtrl,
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
    final price = double.tryParse(_priceCtrl.text.trim()) ?? 0;
    final cost = double.tryParse(_costCtrl.text.trim()) ?? 0;
    if (name.isEmpty) {
      _showMessage('Enter the Brand Name.');
      return;
    }
    if (price <= 0) {
      _showMessage('Enter the Selling Price.');
      return;
    }
    final stripsPerBox = int.tryParse(_stripsPerBoxCtrl.text.trim()) ?? 1;
    final pricePerStrip = double.tryParse(_pricePerStripCtrl.text.trim()) ?? 0;
    // Without a strip price the POS would charge the full
    // box price for a single strip, so require it here.
    if (stripsPerBox > 1 && pricePerStrip <= 0) {
      _showMessage(
        'Enter the Selling Price per Strip for a medicine sold by strip.',
      );
      return;
    }

    final med = Medicine(
      id: widget.existing?.id ?? '',
      name: name,
      genericName: _genericCtrl.text.trim(),
      category: _catCtrl.text.trim(),
      unit: _unitCtrl.text.trim(),
      barcode: _barcodeCtrl.text.trim(),
      sellingPrice: price,
      costPrice: cost,
      lowStockThreshold: int.tryParse(_thresholdCtrl.text.trim()) ?? 10,
      requiresPrescription: _rxRequired,
      updatedAt: DateTime.now(),
      stripsPerBox: stripsPerBox < 1 ? 1 : stripsPerBox,
      tabletsPerStrip: int.tryParse(_tabletsPerStripCtrl.text.trim()) ?? 0,
      sellingPricePerStrip: pricePerStrip,
      boughtFrom: _boughtFromCtrl.text.trim(),
    );

    setState(() => _saving = true);
    try {
      await ref.read(firestoreServiceProvider).saveMedicine(med, actor);
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) {
        setState(() => _saving = false);
        _showMessage('Could not save medicine: $e');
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

  @override
  Widget build(BuildContext context) {
    const decimalKeyboard = TextInputType.numberWithOptions(decimal: true);
    return Scaffold(
      appBar: AppBar(title: Text(_isEdit ? 'Edit Medicine' : 'Add Medicine')),
      body: ListView(
        padding: const EdgeInsets.all(12),
        children: [
          _section('Medicine Details', [
            TextField(
              controller: _nameCtrl,
              decoration: const InputDecoration(labelText: 'Brand Name *'),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _genericCtrl,
              decoration: const InputDecoration(labelText: 'Generic Name'),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _catCtrl,
                    decoration: const InputDecoration(labelText: 'Category'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: TextField(
                    controller: _unitCtrl,
                    decoration: const InputDecoration(labelText: 'Unit'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _barcodeCtrl,
              decoration: const InputDecoration(labelText: 'Barcode / SKU'),
            ),
            SwitchListTile(
              title: const Text('Requires Prescription (Rx)'),
              value: _rxRequired,
              onChanged: (v) => setState(() => _rxRequired = v),
              contentPadding: EdgeInsets.zero,
            ),
          ]),
          const SizedBox(height: 12),
          _section('Prices', [
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _priceCtrl,
                    keyboardType: decimalKeyboard,
                    decoration: const InputDecoration(
                      labelText: 'Selling Price *',
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: TextField(
                    controller: _costCtrl,
                    keyboardType: decimalKeyboard,
                    decoration: const InputDecoration(
                      labelText: 'Cost Price *',
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _thresholdCtrl,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                labelText: 'Low Stock Threshold',
                helperText: 'Notify admin when stock is at or below this',
              ),
            ),
          ]),
          const SizedBox(height: 12),
          _section('Register by Strip', [
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _stripsPerBoxCtrl,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: 'Strips per Box',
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
                      labelText: 'Tablets per Strip',
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _pricePerStripCtrl,
              keyboardType: decimalKeyboard,
              decoration: const InputDecoration(
                labelText: 'Selling Price per Strip',
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _boughtFromCtrl,
              decoration: const InputDecoration(
                labelText: 'Bought From (supplier / where you buy it)',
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
            label: Text(_isEdit ? 'Save Changes' : 'Save Medicine'),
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
