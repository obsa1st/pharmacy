import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../providers/app_providers.dart';
import 'medicine_form_screen.dart';

/// Admin Home: greeting hero with today's money, quick actions,
/// colorful stat cards and the low-stock list. Short text only.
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
    final stripsSoldToday = todaySales.fold<int>(
      0,
      (sum, s) =>
          sum +
          s.items
              .where((i) => i.soldByStrip)
              .fold<int>(
                0,
                (a, i) =>
                    a +
                    i.strips +
                    (i.tabletsPerStrip > 0
                        ? i.tablets ~/ i.tabletsPerStrip
                        : (i.strips == 0 && i.tablets == 0 ? i.quantity : 0)),
              ),
    );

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

    final greeting = now.hour < 12
        ? 'Good morning'
        : now.hour < 17
        ? 'Good afternoon'
        : 'Good evening';

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
      children: [
        // ---- Hero ----
        Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(28),
            gradient: const LinearGradient(
              colors: [Color(0xFF0F766E), Color(0xFF0D9488), Color(0xFF0284C7)],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            boxShadow: [
              BoxShadow(
                color: const Color(0xFF0D9488).withValues(alpha: 0.35),
                blurRadius: 20,
                offset: const Offset(0, 10),
              ),
            ],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(28),
            child: Stack(
              children: [
                Positioned(right: -30, top: -30, child: _bubble(130, 0.14)),
                Positioned(right: 40, bottom: -50, child: _bubble(110, 0.10)),
                Positioned(left: -20, bottom: -40, child: _bubble(90, 0.08)),
                Padding(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Container(
                            width: 48,
                            height: 48,
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.22),
                              borderRadius: BorderRadius.circular(16),
                            ),
                            child: const Icon(
                              Icons.local_pharmacy,
                              color: Colors.white,
                              size: 26,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  greeting,
                                  style: TextStyle(
                                    color: Colors.white.withValues(alpha: 0.85),
                                    fontSize: 13,
                                  ),
                                ),
                                Text(
                                  settings?.pharmacyName ?? 'Pharmacy',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 19,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Text(
                            DateFormat('EEE d MMM').format(now),
                            style: TextStyle(
                              color: Colors.white.withValues(alpha: 0.85),
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 20),
                      Text(
                        'TODAY SALES',
                        style: TextStyle(
                          color: Colors.white.withValues(alpha: 0.75),
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 1.4,
                        ),
                      ),
                      const SizedBox(height: 4),
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Text(
                          '$currency${todayRevenue.toStringAsFixed(2)}',
                          maxLines: 1,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 34,
                            fontWeight: FontWeight.w900,
                            letterSpacing: -0.5,
                          ),
                        ),
                      ),
                      const SizedBox(height: 14),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          _heroChip(
                            Icons.receipt_long,
                            '${todaySales.length} receipt',
                          ),
                          _heroChip(
                            Icons.trending_up,
                            'Profit $currency${todayProfit.toStringAsFixed(0)}',
                          ),
                          _heroChip(
                            Icons.medication,
                            '$stripsSoldToday strip sold',
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 18),

        // ---- Quick actions ----
        Row(
          children: [
            _QuickAction(
              icon: Icons.add_circle,
              label: 'Add Drug',
              colors: const [Color(0xFF14B8A6), Color(0xFF0D9488)],
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const MedicineFormScreen()),
              ),
            ),
            _QuickAction(
              icon: Icons.inventory_2,
              label: 'Stock',
              colors: const [Color(0xFF38BDF8), Color(0xFF0284C7)],
              onTap: () => onNavigateTab(1),
            ),
            _QuickAction(
              icon: Icons.bar_chart,
              label: 'Reports',
              colors: const [Color(0xFFA78BFA), Color(0xFF7C3AED)],
              onTap: () => onNavigateTab(3),
            ),
            _QuickAction(
              icon: Icons.people,
              label: 'Cashiers',
              colors: const [Color(0xFFFBBF24), Color(0xFFF59E0B)],
              onTap: () => onNavigateTab(4),
            ),
          ],
        ),
        const SizedBox(height: 18),

        // ---- Stat cards ----
        GridView.count(
          crossAxisCount: 2,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          mainAxisSpacing: 12,
          crossAxisSpacing: 12,
          childAspectRatio: 1.05,
          children: [
            _StatCard(
              title: 'Sales',
              value: '$currency${todayRevenue.toStringAsFixed(0)}',
              subtitle: 'Today',
              icon: Icons.point_of_sale,
              color: const Color(0xFF0D9488),
              onTap: () => onNavigateTab(3),
            ),
            _StatCard(
              title: 'Profit',
              value: '$currency${todayProfit.toStringAsFixed(0)}',
              subtitle: 'Today',
              icon: Icons.trending_up,
              color: const Color(0xFF0284C7),
              onTap: () => onNavigateTab(3),
            ),
            _StatCard(
              title: 'Low Stock',
              value: '${lowStockMeds.length}',
              subtitle: lowStockMeds.isEmpty ? 'All good' : 'Buy soon',
              icon: Icons.warning_amber_rounded,
              color: lowStockMeds.isEmpty
                  ? const Color(0xFF16A34A)
                  : const Color(0xFFF59E0B),
              onTap: () => onNavigateTab(1),
            ),
            _StatCard(
              title: 'Expiry',
              value: '${expiringBatches.length}',
              subtitle: 'In $alertDays days',
              icon: Icons.event_busy,
              color: expiringBatches.isEmpty
                  ? const Color(0xFF16A34A)
                  : const Color(0xFFDC2626),
              onTap: () => onNavigateTab(1),
            ),
          ],
        ),

        if (discrepancySales.isNotEmpty) ...[
          const SizedBox(height: 14),
          Card(
            color: Colors.red.shade50,
            child: ListTile(
              leading: const Icon(Icons.sync_problem, color: Colors.red),
              title: Text(
                '${discrepancySales.length} stock alert',
                style: const TextStyle(
                  fontWeight: FontWeight.bold,
                  color: Colors.red,
                ),
              ),
              subtitle: const Text('Check inventory'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => onNavigateTab(1),
            ),
          ),
        ],

        const SizedBox(height: 20),
        Row(
          children: [
            const Expanded(
              child: Text(
                'Low Stock',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
              ),
            ),
            const SizedBox(width: 8),
            if (lowStockMeds.isNotEmpty)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: const Color(0xFFF59E0B),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  '${lowStockMeds.length}',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            TextButton(
              onPressed: () => onNavigateTab(1),
              child: const Text('See all'),
            ),
          ],
        ),
        const SizedBox(height: 4),
        if (lowStockMeds.isEmpty)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(18),
              child: Row(
                children: [
                  Container(
                    width: 42,
                    height: 42,
                    decoration: BoxDecoration(
                      color: const Color(0xFF16A34A).withValues(alpha: 0.12),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      Icons.check_circle,
                      color: Color(0xFF16A34A),
                    ),
                  ),
                  const SizedBox(width: 12),
                  const Text(
                    'All stock good',
                    style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
                  ),
                ],
              ),
            ),
          )
        else
          ...lowStockMeds.take(6).map((m) {
            final qty = stockByMed[m.id] ?? 0;
            final urgent = qty == 0;
            final color = urgent
                ? const Color(0xFFDC2626)
                : const Color(0xFFF59E0B);
            return Card(
              child: ListTile(
                leading: Container(
                  width: 42,
                  height: 42,
                  decoration: BoxDecoration(
                    color: color.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Icon(Icons.medication, color: color),
                ),
                title: Text(
                  m.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                subtitle: Text('Low at ${m.lowStockThreshold}'),
                trailing: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: color,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    urgent ? '0 left' : '$qty left',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                onTap: () => onNavigateTab(1),
              ),
            );
          }),
      ],
    );
  }

  Widget _bubble(double size, double alpha) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: Colors.white.withValues(alpha: alpha),
      ),
    );
  }

  Widget _heroChip(IconData icon, String label) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.2),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, color: Colors.white, size: 14),
          const SizedBox(width: 5),
          Text(
            label,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 12,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}

class _QuickAction extends StatelessWidget {
  final IconData icon;
  final String label;
  final List<Color> colors;
  final VoidCallback onTap;

  const _QuickAction({
    required this.icon,
    required this.label,
    required this.colors,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Column(
            children: [
              Container(
                width: 56,
                height: 56,
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: colors,
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  borderRadius: BorderRadius.circular(20),
                  boxShadow: [
                    BoxShadow(
                      color: colors.last.withValues(alpha: 0.35),
                      blurRadius: 12,
                      offset: const Offset(0, 6),
                    ),
                  ],
                ),
                child: Icon(icon, color: Colors.white, size: 26),
              ),
              const SizedBox(height: 7),
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _StatCard extends StatelessWidget {
  final String title;
  final String value;
  final String subtitle;
  final IconData icon;
  final Color color;
  final VoidCallback onTap;

  const _StatCard({
    required this.title,
    required this.value,
    required this.subtitle,
    required this.icon,
    required this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [color.withValues(alpha: 0.14), Colors.white],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: color.withValues(alpha: 0.18)),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(24),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(14),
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
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: Color(0xFF5B7370),
                      ),
                    ),
                  ),
                  Container(
                    width: 34,
                    height: 34,
                    decoration: BoxDecoration(
                      color: color,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Icon(icon, color: Colors.white, size: 18),
                  ),
                ],
              ),
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(
                  value,
                  maxLines: 1,
                  style: TextStyle(
                    fontSize: 23,
                    fontWeight: FontWeight.w900,
                    color: color,
                  ),
                ),
              ),
              Text(
                subtitle,
                style: const TextStyle(
                  fontSize: 11,
                  color: Color(0xFF5B7370),
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
