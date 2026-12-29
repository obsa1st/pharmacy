import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../models/batch.dart';
import '../../models/expense.dart';
import '../../models/purchase_order.dart';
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
    final allExpenses = ref.watch(expensesProvider).valueOrNull ?? [];
    final filteredExpenses = cutoff == null
        ? allExpenses
        : allExpenses.where((e) => !e.date.isBefore(cutoff)).toList();
    final allPurchases = ref.watch(purchaseOrdersProvider).valueOrNull ?? [];
    final filteredPurchases = allPurchases.where((po) {
      if (po.status != 'received') return false;
      final when = po.receivedAt ?? po.createdAt;
      return cutoff == null || !when.isBefore(cutoff);
    }).toList();

    return DefaultTabController(
      length: 5,
      child: Column(
        children: [
          const TabBar(
            isScrollable: true,
            tabs: [
              Tab(text: 'Money'),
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
                ButtonSegment(value: 'week', label: Text('This Week')),
                ButtonSegment(value: 'month', label: Text('This Month')),
                ButtonSegment(value: 'all', label: Text('All')),
              ],
              selected: {_period},
              onSelectionChanged: (s) => setState(() => _period = s.first),
            ),
          ),
          Expanded(
            child: TabBarView(
              children: [
                // Money Dashboard (admin only)
                _MoneyDashboardTab(
                  sales: filteredSales,
                  purchases: filteredPurchases,
                  expenses: filteredExpenses,
                  currency: currency,
                ),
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

/// Money Dashboard (admin only): Income, Outcome, Balance, Profit,
/// daily income/outcome bar chart, and expense recording.
class _MoneyDashboardTab extends ConsumerWidget {
  final List<Sale> sales;
  final List<PurchaseOrder> purchases;
  final List<Expense> expenses;
  final String currency;

  const _MoneyDashboardTab({
    required this.sales,
    required this.purchases,
    required this.expenses,
    required this.currency,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final income = sales.fold<double>(0.0, (s, e) => s + e.totalAmount);
    final purchaseTotal = purchases.fold<double>(
      0.0,
      (s, e) => s + e.totalCost,
    );
    final expenseTotal = expenses.fold<double>(0.0, (s, e) => s + e.amount);
    final outcome = purchaseTotal + expenseTotal;
    final balance = income - outcome;
    final buyingCostSold = sales.fold<double>(0.0, (s, e) => s + e.totalCost);
    final profit = income - buyingCostSold - expenseTotal;

    // Daily income/outcome for the bar chart (last 7 days in period).
    final days = <DateTime, ({double income, double outcome})>{};
    DateTime dayOf(DateTime d) => DateTime(d.year, d.month, d.day);
    for (final s in sales) {
      final d = dayOf(s.createdAt);
      final cur = days[d] ?? (income: 0.0, outcome: 0.0);
      days[d] = (income: cur.income + s.totalAmount, outcome: cur.outcome);
    }
    for (final po in purchases) {
      final d = dayOf(po.receivedAt ?? po.createdAt);
      final cur = days[d] ?? (income: 0.0, outcome: 0.0);
      days[d] = (income: cur.income, outcome: cur.outcome + po.totalCost);
    }
    for (final e in expenses) {
      final d = dayOf(e.date);
      final cur = days[d] ?? (income: 0.0, outcome: 0.0);
      days[d] = (income: cur.income, outcome: cur.outcome + e.amount);
    }
    final sortedDays = days.keys.toList()..sort();
    final chartDays = sortedDays.length > 7
        ? sortedDays.sublist(sortedDays.length - 7)
        : sortedDays;
    final maxValue = chartDays.fold<double>(0.0, (m, d) {
      final v = days[d]!;
      final peak = v.income > v.outcome ? v.income : v.outcome;
      return peak > m ? peak : m;
    });

    Widget moneyCard(String title, double value, Color color, IconData icon) {
      return Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 34,
                    height: 34,
                    decoration: BoxDecoration(
                      color: color.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(11),
                    ),
                    child: Icon(icon, color: color, size: 18),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      title,
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Text(
                '$currency${value.toStringAsFixed(2)}',
                style: TextStyle(
                  fontSize: 19,
                  fontWeight: FontWeight.w800,
                  color: color,
                ),
              ),
            ],
          ),
        ),
      );
    }

    return ListView(
      padding: const EdgeInsets.all(12),
      children: [
        GridView.count(
          crossAxisCount: 2,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          mainAxisSpacing: 4,
          crossAxisSpacing: 4,
          childAspectRatio: 1.45,
          children: [
            moneyCard('Income (Sales)', income, Colors.teal, Icons.trending_up),
            moneyCard(
              'Outcome',
              outcome,
              Colors.red.shade700,
              Icons.trending_down,
            ),
            moneyCard(
              'Balance',
              balance,
              balance >= 0 ? Colors.blue.shade700 : Colors.red.shade700,
              Icons.account_balance_wallet,
            ),
            moneyCard(
              'Profit',
              profit,
              profit >= 0 ? Colors.green.shade700 : Colors.red.shade700,
              Icons.savings,
            ),
          ],
        ),
        const SizedBox(height: 8),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Daily Income vs Outcome',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                ),
                const SizedBox(height: 4),
                const Row(
                  children: [
                    _LegendDot(color: Colors.teal, label: 'Income'),
                    SizedBox(width: 16),
                    _LegendDot(color: Colors.red, label: 'Outcome'),
                  ],
                ),
                const SizedBox(height: 16),
                if (chartDays.isEmpty)
                  const Text('No money movement in this period yet.')
                else
                  SizedBox(
                    height: 170,
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        for (final d in chartDays)
                          Expanded(
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.end,
                              children: [
                                Row(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  crossAxisAlignment: CrossAxisAlignment.end,
                                  children: [
                                    _Bar(
                                      value: days[d]!.income,
                                      max: maxValue,
                                      color: Colors.teal,
                                    ),
                                    const SizedBox(width: 3),
                                    _Bar(
                                      value: days[d]!.outcome,
                                      max: maxValue,
                                      color: Colors.red.shade400,
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  DateFormat('EEE').format(d),
                                  style: const TextStyle(fontSize: 11),
                                ),
                                Text(
                                  DateFormat('d/M').format(d),
                                  style: TextStyle(
                                    fontSize: 10,
                                    color: Colors.grey.shade600,
                                  ),
                                ),
                              ],
                            ),
                          ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 8),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Outcome breakdown: Purchases $currency${purchaseTotal.toStringAsFixed(2)} • '
                  'Expenses $currency${expenseTotal.toStringAsFixed(2)}',
                ),
                const SizedBox(height: 4),
                Text(
                  'Buying cost of medicines sold: $currency${buyingCostSold.toStringAsFixed(2)}',
                  style: TextStyle(color: Colors.grey.shade700),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),
        Row(
          children: [
            const Expanded(
              child: Text(
                'Expenses',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
              ),
            ),
            ElevatedButton.icon(
              onPressed: () => _showExpenseDialog(context, ref),
              icon: const Icon(Icons.add),
              label: const Text('Add Expense'),
            ),
          ],
        ),
        const SizedBox(height: 8),
        if (expenses.isEmpty)
          const Card(
            child: Padding(
              padding: EdgeInsets.all(16),
              child: Text(
                'No expenses in this period. Add rent, salary, electricity...',
              ),
            ),
          )
        else
          ...expenses.map(
            (e) => Card(
              child: ListTile(
                leading: CircleAvatar(
                  backgroundColor: Colors.red.shade50,
                  child: Icon(
                    _expenseIcon(e.category),
                    color: Colors.red.shade700,
                    size: 19,
                  ),
                ),
                title: Text(e.category),
                subtitle: Text(
                  '${DateFormat('yyyy-MM-dd').format(e.date)}${e.note.isNotEmpty ? ' • ${e.note}' : ''}',
                ),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      '$currency${e.amount.toStringAsFixed(2)}',
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                    IconButton(
                      icon: const Icon(Icons.delete_outline, size: 19),
                      onPressed: () async {
                        final actor = ref.read(currentUserProvider).valueOrNull;
                        if (actor == null) return;
                        await ref
                            .read(firestoreServiceProvider)
                            .deleteExpense(e, actor);
                      },
                    ),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }

  IconData _expenseIcon(String category) {
    switch (category.toLowerCase()) {
      case 'rent':
        return Icons.home_work_outlined;
      case 'salary':
        return Icons.people_outline;
      case 'electricity':
        return Icons.bolt_outlined;
      default:
        return Icons.receipt_long_outlined;
    }
  }

  Future<void> _showExpenseDialog(BuildContext context, WidgetRef ref) async {
    final actor = ref.read(currentUserProvider).valueOrNull;
    if (actor == null) return;
    String category = 'Rent';
    final amountCtrl = TextEditingController();
    final noteCtrl = TextEditingController();
    DateTime date = DateTime.now();

    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setStateDlg) => AlertDialog(
          title: const Text('Add Expense'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              DropdownButtonFormField<String>(
                initialValue: category,
                decoration: const InputDecoration(labelText: 'Category'),
                items: const [
                  DropdownMenuItem(value: 'Rent', child: Text('Rent')),
                  DropdownMenuItem(value: 'Salary', child: Text('Salary')),
                  DropdownMenuItem(
                    value: 'Electricity',
                    child: Text('Electricity'),
                  ),
                  DropdownMenuItem(value: 'Other', child: Text('Other')),
                ],
                onChanged: (v) => setStateDlg(() => category = v ?? 'Other'),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: amountCtrl,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: 'Amount (ETB) *'),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: noteCtrl,
                decoration: const InputDecoration(labelText: 'Note'),
              ),
              const SizedBox(height: 10),
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Date'),
                subtitle: Text(DateFormat('yyyy-MM-dd').format(date)),
                trailing: const Icon(Icons.calendar_today),
                onTap: () async {
                  final picked = await showDatePicker(
                    context: ctx,
                    initialDate: date,
                    firstDate: DateTime(2020),
                    lastDate: DateTime(2035),
                  );
                  if (picked != null) setStateDlg(() => date = picked);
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
                final amount = double.tryParse(amountCtrl.text.trim()) ?? 0;
                if (amount <= 0) return;
                await ref
                    .read(firestoreServiceProvider)
                    .saveExpense(
                      Expense(
                        id: '',
                        category: category,
                        amount: amount,
                        note: noteCtrl.text.trim(),
                        date: date,
                        createdBy: actor.uid,
                      ),
                      actor,
                    );
                if (ctx.mounted) Navigator.pop(ctx);
              },
              child: const Text('Save Expense'),
            ),
          ],
        ),
      ),
    );
  }
}

class _LegendDot extends StatelessWidget {
  final Color color;
  final String label;
  const _LegendDot({required this.color, required this.label});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 12,
          height: 12,
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(3),
          ),
        ),
        const SizedBox(width: 5),
        Text(label, style: const TextStyle(fontSize: 12)),
      ],
    );
  }
}

class _Bar extends StatelessWidget {
  final double value;
  final double max;
  final Color color;
  const _Bar({required this.value, required this.max, required this.color});

  @override
  Widget build(BuildContext context) {
    final height = max <= 0 ? 2.0 : (value / max * 130).clamp(2.0, 130.0);
    return Container(
      width: 14,
      height: height,
      decoration: BoxDecoration(
        color: color,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(5)),
      ),
    );
  }
}
