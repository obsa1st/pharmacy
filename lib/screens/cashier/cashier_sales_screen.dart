import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/sales_summary.dart';
import '../../models/sale.dart';
import '../../providers/app_providers.dart';
import '../../widgets/sales_period_widgets.dart';
import 'receipt_screen.dart';

/// The cashier's own sales, filterable by Today / This Week /
/// This Month / This Year / All, with how many of each drug they sold.
class CashierSalesScreen extends ConsumerStatefulWidget {
  const CashierSalesScreen({super.key});

  @override
  ConsumerState<CashierSalesScreen> createState() => _CashierSalesScreenState();
}

class _CashierSalesScreenState extends ConsumerState<CashierSalesScreen> {
  SalesPeriod _period = SalesPeriod.today;

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(currentUserProvider).valueOrNull;
    if (user == null) return const SizedBox.shrink();

    final currency =
        ref.watch(appSettingsProvider).valueOrNull?.currencySymbol ?? 'ETB ';
    final salesAsync = ref.watch(cashierAllSalesProvider(user.uid));

    return salesAsync.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, _) => Center(child: Text('Error: $e')),
      data: (sales) {
        final periodSales = filterSalesByPeriod(sales, _period);
        final periodTotal = periodSales.fold<double>(
          0.0,
          (s, e) => s + e.totalAmount,
        );

        return ListView(
          padding: const EdgeInsets.all(12),
          children: [
            SalesPeriodChips(
              selected: _period,
              onChanged: (period) => setState(() => _period = period),
            ),
            const SizedBox(height: 12),
            Card(
              color: Colors.teal.shade50,
              child: ListTile(
                leading: const Icon(Icons.today, color: Colors.teal),
                title: Text(
                  'My Sales — ${_period.label}',
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
                subtitle: Text('${periodSales.length} receipt(s)'),
                trailing: Text(
                  '$currency${periodTotal.toStringAsFixed(2)}',
                  style: const TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                    color: Colors.teal,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 8),
            SoldByDrugSection(sales: periodSales, currency: currency),
            const SizedBox(height: 8),
            if (periodSales.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 24),
                child: Center(child: Text('No sales in this period.')),
              )
            else
              for (final sale in periodSales)
                Card(
                  child: ListTile(
                    title: Text(
                      sale.receiptNumber,
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                    subtitle: Text(
                      '${DateFormat('yyyy-MM-dd HH:mm').format(sale.createdAt)} • ${sale.paymentMethod.toUpperCase()}',
                    ),
                    trailing: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text(
                          '$currency${sale.totalAmount.toStringAsFixed(2)}',
                          style: const TextStyle(fontWeight: FontWeight.bold),
                        ),
                        Text(
                          sale.syncStatus == SyncStatus.synced
                              ? 'Synced'
                              : 'Pending Sync',
                          style: TextStyle(
                            fontSize: 11,
                            color: sale.syncStatus == SyncStatus.synced
                                ? Colors.green
                                : Colors.orange.shade800,
                          ),
                        ),
                      ],
                    ),
                    onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => ReceiptScreen(sale: sale),
                      ),
                    ),
                  ),
                ),
          ],
        );
      },
    );
  }
}
