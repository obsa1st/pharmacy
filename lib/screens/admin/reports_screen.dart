import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../models/batch.dart';
import '../../models/medicine.dart';
import '../../models/sale.dart';
import '../../providers/app_providers.dart';

class ReportsScreen extends ConsumerStatefulWidget {
  const ReportsScreen({super.key});

  @override
  ConsumerState<ReportsScreen> createState() => _ReportsScreenState();
}

class _ReportsScreenState extends ConsumerState<ReportsScreen> {
  String _period = 'today'; // today | week | month | all

  DateTime? get _cutoff {
    final now = DateTime.now();
    switch (_period) {
      case 'today':
        return DateTime(now.year, now.month, now.day);
      case 'week':
        return now.subtract(const Duration(days: 7));
      case 'month':
        return DateTime(now.year, now.month, 1);
      default:
        return null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(appSettingsProvider).valueOrNull;
    final currency = settings?.currencySymbol ?? 'ETB ';
    final alertDays = settings?.expiryAlertDays ?? 30;

    final allSales = ref.watch(allSalesProvider).valueOrNull ?? [];
    final medicines = ref.watch(medicinesProvider).valueOrNull ?? [];
    final batches = ref.watch(effectiveBatchesProvider).valueOrNull ?? [];

    final cutoff = _cutoff;
    final filteredSales = cutoff == null
        ? allSales
        : allSales.where((s) => !s.createdAt.isBefore(cutoff)).toList();

    return DefaultTabController(
      length: 4,
      child: Column(
        children: [
          const TabBar(
            isScrollable: true,
            tabs: [
              Tab(text: 'Sales'),
              Tab(text: 'Stock'),
              Tab(text: 'Expiring'),
              Tab(text: 'Profit'),
            ],
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            child: SegmentedButton<String>(
              segments: const [
                ButtonSegment(value: 'today', label: Text('Today')),
                ButtonSegment(value: 'week', label: Text('7 Days')),
                ButtonSegment(value: 'month', label: Text('Month')),
                ButtonSegment(value: 'all', label: Text('All')),
              ],
              selected: {_period},
              onSelectionChanged: (s) => setState(() => _period = s.first),
            ),
          ),
          Expanded(
            child: TabBarView(
              children: [
                // 1. Sales Report
                _SalesReportTab(sales: filteredSales, currency: currency),
                // 2. Stock Report
                _StockReportTab(medicines: medicines, batches: batches),
                // 3. Expiring Report
                _ExpiringReportTab(
                  medicines: medicines,
                  batches: batches,
                  alertDays: alertDays,
                ),
                // 4. Profit Report
                _ProfitReportTab(sales: filteredSales, currency: currency),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _SalesReportTab extends StatelessWidget {
  final List<Sale> sales;
  final String currency;

  const _SalesReportTab({required this.sales, required this.currency});

  @override
  Widget build(BuildContext context) {
    final total = sales.fold<double>(0.0, (s, e) => s + e.totalAmount);
    final cashTotal = sales
        .where((e) => e.paymentMethod == 'cash')
        .fold<double>(0.0, (s, e) => s + e.totalAmount);
    final mmTotal = sales
        .where((e) => e.paymentMethod == 'mobile_money')
        .fold<double>(0.0, (s, e) => s + e.totalAmount);

    return ListView(
      padding: const EdgeInsets.all(12),
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Total Sales (${sales.length} receipts)',
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 6),
                Text(
                  '$currency${total.toStringAsFixed(2)}',
                  style: const TextStyle(
                    fontSize: 24,
                    fontWeight: FontWeight.bold,
                    color: Colors.teal,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  'Cash: $currency${cashTotal.toStringAsFixed(2)}  •  Mobile Money: $currency${mmTotal.toStringAsFixed(2)}',
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 8),
        ...sales.map(
          (s) => Card(
            child: ListTile(
              title: Text('${s.receiptNumber} • ${s.cashierName}'),
              subtitle: Text(
                '${DateFormat('yyyy-MM-dd HH:mm').format(s.createdAt)} • ${s.paymentMethod.toUpperCase()}',
              ),
              trailing: Text(
                '$currency${s.totalAmount.toStringAsFixed(2)}',
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _StockReportTab extends StatelessWidget {
  final List<Medicine> medicines;
  final List<MedicineBatch> batches;

  const _StockReportTab({required this.medicines, required this.batches});

  @override
  Widget build(BuildContext context) {
    final stockByMed = <String, int>{};
    for (final b in batches) {
      if (!b.isExpired) {
        stockByMed[b.medicineId] = (stockByMed[b.medicineId] ?? 0) + b.quantity;
      }
    }

    return ListView.builder(
      padding: const EdgeInsets.all(12),
      itemCount: medicines.length,
      itemBuilder: (context, i) {
        final m = medicines[i];
        final qty = stockByMed[m.id] ?? 0;
        final isLow = qty <= m.lowStockThreshold;
        return Card(
          child: ListTile(
            title: Text(m.name),
            subtitle: Text('${m.category} • Threshold: ${m.lowStockThreshold}'),
            trailing: Chip(
              label: Text('$qty ${m.unit}'),
              backgroundColor: isLow
                  ? Colors.orange.shade100
                  : Colors.green.shade100,
            ),
          ),
        );
      },
    );
  }
}

class _ExpiringReportTab extends StatelessWidget {
  final List<Medicine> medicines;
  final List<MedicineBatch> batches;
  final int alertDays;

  const _ExpiringReportTab({
    required this.medicines,
    required this.batches,
    required this.alertDays,
  });

  @override
  Widget build(BuildContext context) {
    final medNames = {for (final m in medicines) m.id: m.name};
    final flagged = batches
        .where(
          (b) => b.quantity > 0 && (b.isExpired || b.isExpiringSoon(alertDays)),
        )
        .toList();

    if (flagged.isEmpty) {
      return const Center(
        child: Text('No expired or near-expiry batches found.'),
      );
    }

    return ListView.builder(
      padding: const EdgeInsets.all(12),
      itemCount: flagged.length,
      itemBuilder: (context, i) {
        final b = flagged[i];
        return Card(
          child: ListTile(
            leading: Icon(
              Icons.event_busy,
              color: b.isExpired ? Colors.red : Colors.orange,
            ),
            title: Text(medNames[b.medicineId] ?? 'Unknown Medicine'),
            subtitle: Text(
              'Batch ${b.batchNumber} • Qty: ${b.quantity} • Exp: ${DateFormat('yyyy-MM-dd').format(b.expiryDate)}',
            ),
            trailing: Text(
              b.isExpired ? 'EXPIRED' : '${b.daysUntilExpiry}d left',
              style: TextStyle(
                fontWeight: FontWeight.bold,
                color: b.isExpired ? Colors.red : Colors.orange.shade800,
              ),
            ),
          ),
        );
      },
    );
  }
}

class _ProfitReportTab extends StatelessWidget {
  final List<Sale> sales;
  final String currency;

  const _ProfitReportTab({required this.sales, required this.currency});

  @override
  Widget build(BuildContext context) {
    final revenue = sales.fold<double>(0.0, (s, e) => s + e.subtotal);
    final cost = sales.fold<double>(0.0, (s, e) => s + e.totalCost);
    final profit = revenue - cost;
    final margin = revenue > 0 ? (profit / revenue) * 100 : 0.0;

    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        children: [
          Card(
            child: ListTile(
              title: const Text('Revenue (excl. tax)'),
              trailing: Text(
                '$currency${revenue.toStringAsFixed(2)}',
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
            ),
          ),
          Card(
            child: ListTile(
              title: const Text('Cost of Goods Sold (COGS)'),
              trailing: Text(
                '$currency${cost.toStringAsFixed(2)}',
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
            ),
          ),
          Card(
            color: Colors.teal.shade50,
            child: ListTile(
              title: const Text(
                'Gross Profit',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
              subtitle: Text('Margin: ${margin.toStringAsFixed(1)}%'),
              trailing: Text(
                '$currency${profit.toStringAsFixed(2)}',
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                  color: Colors.teal,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
