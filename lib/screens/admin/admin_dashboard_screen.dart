import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../providers/app_providers.dart';

class AdminDashboardScreen extends ConsumerWidget {
  final ValueChanged<int> onNavigateTab;

  const AdminDashboardScreen({super.key, required this.onNavigateTab});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(appSettingsProvider).valueOrNull;
    final currency = settings?.currencySymbol ?? 'ETB ';
    final alertDays = settings?.expiryAlertDays ?? 30;

    final medicines = ref.watch(medicinesProvider).valueOrNull ?? [];
    final batches = ref.watch(effectiveBatchesProvider).valueOrNull ?? [];
    final sales = ref.watch(allSalesProvider).valueOrNull ?? [];

    final now = DateTime.now();
    final todayStart = DateTime(now.year, now.month, now.day);
    final todaySales = sales
        .where((s) => !s.createdAt.isBefore(todayStart))
        .toList();
    final todayRevenue = todaySales.fold<double>(
      0.0,
      (sum, s) => sum + s.totalAmount,
    );
    final todayProfit = todaySales.fold<double>(
      0.0,
      (sum, s) => sum + s.grossProfit,
    );

    // Compute stock per medicine
    final stockByMed = <String, int>{};
    for (final b in batches) {
      if (!b.isExpired) {
        stockByMed[b.medicineId] = (stockByMed[b.medicineId] ?? 0) + b.quantity;
      }
    }

    final lowStockMeds = medicines
        .where((m) => (stockByMed[m.id] ?? 0) <= m.lowStockThreshold)
        .toList();

    final expiringBatches = batches
        .where(
          (b) => b.quantity > 0 && (b.isExpired || b.isExpiringSoon(alertDays)),
        )
        .toList();

    final discrepancySales = sales.where((s) => s.stockDiscrepancy).toList();

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(24),
            gradient: const LinearGradient(
              colors: [Color(0xFF0D9488), Color(0xFF0284C7)],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
          ),
          child: Row(
            children: [
              Container(
                width: 52,
                height: 52,
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.2),
                  borderRadius: BorderRadius.circular(16),
                ),
                child: const Icon(
                  Icons.local_pharmacy,
                  color: Colors.white,
                  size: 28,
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      settings?.pharmacyName ?? 'Pharmacy Overview',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 19,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      "Today: $currency${todayRevenue.toStringAsFixed(2)} sales • ${todaySales.length} receipt(s)",
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.85),
                        fontSize: 13,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        GridView.count(
          crossAxisCount: 2,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          mainAxisSpacing: 12,
          crossAxisSpacing: 12,
          childAspectRatio: 1.35,
          children: [
            _KpiCard(
              title: "Today's Sales",
              value: '$currency${todayRevenue.toStringAsFixed(2)}',
              subtitle: '${todaySales.length} receipt(s)',
              color: Colors.teal,
              icon: Icons.point_of_sale,
              onTap: () => onNavigateTab(3),
            ),
            _KpiCard(
              title: "Today's Profit",
              value: '$currency${todayProfit.toStringAsFixed(2)}',
              subtitle: 'Gross margin',
              color: Colors.blue,
              icon: Icons.trending_up,
              onTap: () => onNavigateTab(3),
            ),
            _KpiCard(
              title: 'Low Stock Items',
              value: '${lowStockMeds.length}',
              subtitle: 'Needs restock',
              color: lowStockMeds.isEmpty ? Colors.green : Colors.orange,
              icon: Icons.warning_amber_rounded,
              onTap: () => onNavigateTab(1),
            ),
            _KpiCard(
              title: 'Expiring / Expired',
              value: '${expiringBatches.length}',
              subtitle: 'Within $alertDays days',
              color: expiringBatches.isEmpty ? Colors.green : Colors.red,
              icon: Icons.event_busy,
              onTap: () => onNavigateTab(3),
            ),
          ],
        ),
        if (discrepancySales.isNotEmpty) ...[
          const SizedBox(height: 16),
          Card(
            color: Colors.red.shade50,
            child: ListTile(
              leading: const Icon(Icons.sync_problem, color: Colors.red),
              title: Text(
                '${discrepancySales.length} Offline Stock Discrepancy Alert(s)',
                style: const TextStyle(
                  fontWeight: FontWeight.bold,
                  color: Colors.red,
                ),
              ),
              subtitle: const Text(
                'Concurrent offline sales exceeded recorded batch quantity. Review inventory.',
              ),
              onTap: () => onNavigateTab(1),
            ),
          ),
        ],
        const SizedBox(height: 20),
        Text(
          'Low Stock Medicines',
          style: Theme.of(context).textTheme.titleMedium
              ?.copyWith(fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 8),
        if (lowStockMeds.isEmpty)
          const Card(
            child: Padding(
              padding: EdgeInsets.all(16),
              child: Text('All medicines are sufficiently stocked.'),
            ),
          )
        else
          ...lowStockMeds.take(6).map((m) {
            final qty = stockByMed[m.id] ?? 0;
            return Card(
              child: ListTile(
                leading: CircleAvatar(
                  backgroundColor: Colors.orange.shade100,
                  child: Text(
                    '$qty',
                    style: TextStyle(
                      color: Colors.orange.shade900,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                title: Text(m.name),
                subtitle: Text(
                  'Threshold: ${m.lowStockThreshold} • ${m.category}',
                ),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => onNavigateTab(1),
              ),
            );
          }),
      ],
    );
  }
}

class _KpiCard extends StatelessWidget {
  final String title;
  final String value;
  final String subtitle;
  final Color color;
  final IconData icon;
  final VoidCallback onTap;

  const _KpiCard({
    required this.title,
    required this.value,
    required this.subtitle,
    required this.color,
    required this.icon,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Text(
                      title,
                      style: TextStyle(
                        fontSize: 12,
                        color: Colors.grey.shade700,
                        fontWeight: FontWeight.w600,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      color: color.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Icon(icon, color: color, size: 19),
                  ),
                ],
              ),
              Text(
                value,
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                  color: color,
                ),
              ),
              Text(
                subtitle,
                style: TextStyle(fontSize: 11, color: Colors.grey.shade600),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
