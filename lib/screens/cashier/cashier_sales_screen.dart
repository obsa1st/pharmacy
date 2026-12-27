import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../models/sale.dart';
import '../../providers/app_providers.dart';
import 'receipt_screen.dart';

class CashierSalesScreen extends ConsumerWidget {
  const CashierSalesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(currentUserProvider).valueOrNull;
    if (user == null) return const SizedBox.shrink();

    final currency =
        ref.watch(appSettingsProvider).valueOrNull?.currencySymbol ?? 'ETB ';
    final salesAsync = ref.watch(cashierAllSalesProvider(user.uid));

    return salesAsync.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, _) => Center(child: Text('Error: $e')),
      data: (sales) {
        final now = DateTime.now();
        final todayStart = DateTime(now.year, now.month, now.day);
        final todaySales = sales
            .where((s) => !s.createdAt.isBefore(todayStart))
            .toList();
        final todayTotal = todaySales.fold<double>(
          0.0,
          (s, e) => s + e.totalAmount,
        );

        return Column(
          children: [
            Card(
              margin: const EdgeInsets.all(12),
              color: Colors.teal.shade50,
              child: ListTile(
                leading: const Icon(Icons.today, color: Colors.teal),
                title: const Text(
                  "My Today's Sales",
                  style: TextStyle(fontWeight: FontWeight.bold),
                ),
                subtitle: Text('${todaySales.length} receipt(s) today'),
                trailing: Text(
                  '$currency${todayTotal.toStringAsFixed(2)}',
                  style: const TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                    color: Colors.teal,
                  ),
                ),
              ),
            ),
            Expanded(
              child: sales.isEmpty
                  ? const Center(child: Text('No sales recorded yet.'))
                  : ListView.builder(
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      itemCount: sales.length,
                      itemBuilder: (context, i) {
                        final sale = sales[i];
                        final isSynced = sale.syncStatus == SyncStatus.synced;
                        return Card(
                          child: ListTile(
                            title: Text(
                              sale.receiptNumber,
                              style: const TextStyle(
                                fontWeight: FontWeight.bold,
                              ),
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
                                  style: const TextStyle(
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                                Text(
                                  isSynced ? 'Synced' : 'Pending Sync',
                                  style: TextStyle(
                                    fontSize: 11,
                                    color: isSynced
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
                        );
                      },
                    ),
            ),
          ],
        );
      },
    );
  }
}
