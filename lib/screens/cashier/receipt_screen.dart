import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:share_plus/share_plus.dart';

import '../../models/sale.dart';
import '../../providers/app_providers.dart';

class ReceiptScreen extends ConsumerWidget {
  final Sale sale;

  const ReceiptScreen({super.key, required this.sale});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(appSettingsProvider).valueOrNull;
    final currency = settings?.currencySymbol ?? 'ETB ';
    final pharmacyName = settings?.pharmacyName ?? 'CarePlus Pharmacy';
    final address = settings?.address ?? '';
    final phone = settings?.phone ?? '';

    final isSynced = sale.syncStatus == SyncStatus.synced;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Receipt'),
        actions: [
          IconButton(
            icon: const Icon(Icons.print),
            tooltip: 'Print receipt',
            onPressed: () => _printReceipt(pharmacyName, currency),
          ),
          IconButton(
            icon: const Icon(Icons.share),
            onPressed: () => _shareReceipt(pharmacyName, currency),
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Card(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  pharmacyName,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                if (address.isNotEmpty)
                  Text(address, textAlign: TextAlign.center),
                if (phone.isNotEmpty) Text(phone, textAlign: TextAlign.center),
                const SizedBox(height: 8),
                Center(
                  child: Chip(
                    label: Text(
                      isSynced ? 'Synced' : 'Saved Offline (Pending Sync)',
                    ),
                    backgroundColor: isSynced
                        ? Colors.green.shade100
                        : Colors.orange.shade100,
                  ),
                ),
                const Divider(height: 24),
                Text('Receipt #: ${sale.receiptNumber}'),
                Text(
                  'Date: ${DateFormat('yyyy-MM-dd HH:mm').format(sale.createdAt)}',
                ),
                Text('Cashier: ${sale.cashierName}'),
                if (sale.prescription != null &&
                    sale.prescription!.hasAnyInfo) ...[
                  const SizedBox(height: 8),
                  const Text(
                    'Patient / Prescription:',
                    style: TextStyle(fontWeight: FontWeight.bold),
                  ),
                  if (sale.prescription!.patientName.isNotEmpty)
                    Text('Patient: ${sale.prescription!.patientName}'),
                  if (sale.prescription!.patientPhone.isNotEmpty)
                    Text('Phone: ${sale.prescription!.patientPhone}'),
                  if (sale.prescription!.doctorName.isNotEmpty)
                    Text('Doctor: ${sale.prescription!.doctorName}'),
                  if (sale.prescription!.prescriptionNumber.isNotEmpty)
                    Text('Rx #: ${sale.prescription!.prescriptionNumber}'),
                ],
                const Divider(height: 24),
                ...sale.items.map(
                  (item) => Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            '${item.medicineName} x${item.quantity}${item.soldByStrip ? ' strips' : ''} (B:${item.batchNumber})',
                          ),
                        ),
                        Text('$currency${item.lineTotal.toStringAsFixed(2)}'),
                      ],
                    ),
                  ),
                ),
                const Divider(height: 24),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text('Subtotal'),
                    Text('$currency${sale.subtotal.toStringAsFixed(2)}'),
                  ],
                ),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text('Tax'),
                    Text('$currency${sale.taxAmount.toStringAsFixed(2)}'),
                  ],
                ),
                const SizedBox(height: 6),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text(
                      'TOTAL',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    Text(
                      '$currency${sale.totalAmount.toStringAsFixed(2)}',
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text('Payment: ${sale.paymentMethod.toUpperCase()}'),
                if (sale.paymentMethod == 'cash')
                  Text(
                    'Tendered: $currency${sale.amountTendered.toStringAsFixed(2)} • Change: $currency${sale.changeDue.toStringAsFixed(2)}',
                  )
                else
                  Text(
                    'Provider: ${sale.mobileMoneyProvider} • Ref: ${sale.mobileMoneyRef}',
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _printReceipt(String pharmacyName, String currency) async {
    final doc = pw.Document();
    doc.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.roll80,
        build: (ctx) => pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.stretch,
          children: [
            pw.Text(
              pharmacyName,
              textAlign: pw.TextAlign.center,
              style: const pw.TextStyle(fontSize: 16, fontWeight: pw.FontWeight.bold),
            ),
            pw.Text('Receipt: ${sale.receiptNumber}'),
            pw.Text(
              'Date: ${DateFormat('yyyy-MM-dd HH:mm').format(sale.createdAt)}',
            ),
            pw.Text('Cashier: ${sale.cashierName}'),
            pw.Divider(),
            for (final item in sale.items)
              pw.Row(
                mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                children: [
                  pw.Expanded(
                    child: pw.Text(
                      '${item.medicineName} x${item.quantity}${item.soldByStrip ? ' strips' : ''}',
                    ),
                  ),
                  pw.Text('$currency${item.lineTotal.toStringAsFixed(2)}'),
                ],
              ),
            pw.Divider(),
            pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              children: [
                pw.Text(
                  'TOTAL',
                  style: const pw.TextStyle(fontWeight: pw.FontWeight.bold),
                ),
                pw.Text(
                  '$currency${sale.totalAmount.toStringAsFixed(2)}',
                  style: const pw.TextStyle(fontWeight: pw.FontWeight.bold),
                ),
              ],
            ),
            pw.Text('Payment: ${sale.paymentMethod.toUpperCase()}'),
          ],
        ),
      ),
    );
    await Printing.layoutPdf(
      onLayout: (_) => doc.save(),
      name: 'Receipt ${sale.receiptNumber}',
    );
  }

  void _shareReceipt(String pharmacyName, String currency) {
    final buffer = StringBuffer()
      ..writeln(pharmacyName)
      ..writeln('Receipt: ${sale.receiptNumber}')
      ..writeln(
        'Date: ${DateFormat('yyyy-MM-dd HH:mm').format(sale.createdAt)}',
      )
      ..writeln('Cashier: ${sale.cashierName}')
      ..writeln('---');
    for (final item in sale.items) {
      buffer.writeln(
        '${item.medicineName} x${item.quantity}${item.soldByStrip ? ' strips' : ''} = $currency${item.lineTotal.toStringAsFixed(2)}',
      );
    }
    buffer
      ..writeln('---')
      ..writeln('TOTAL: $currency${sale.totalAmount.toStringAsFixed(2)}')
      ..writeln('Payment: ${sale.paymentMethod.toUpperCase()}');

    Share.share(buffer.toString(), subject: 'Receipt ${sale.receiptNumber}');
  }
}
