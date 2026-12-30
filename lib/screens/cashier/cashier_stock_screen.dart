import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../models/batch.dart';
import '../../providers/app_providers.dart';

/// Read-only stock & expiry check for sellers. No prices or profit shown.
class CashierStockScreen extends ConsumerStatefulWidget {
  const CashierStockScreen({super.key});

  @override
  ConsumerState<CashierStockScreen> createState() => _CashierStockScreenState();
}

class _CashierStockScreenState extends ConsumerState<CashierStockScreen> {
  String _search = '';

  @override
  Widget build(BuildContext context) {
    final medsAsync = ref.watch(medicinesProvider);
    final batches = ref.watch(effectiveBatchesProvider).valueOrNull ?? [];
    final alertDays =
        ref.watch(appSettingsProvider).valueOrNull?.expiryAlertDays ?? 30;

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
                padding: const EdgeInsets.only(bottom: 24, left: 12, right: 12),
                itemCount: filtered.length,
                itemBuilder: (context, index) {
                  final med = filtered[index];
                  final medBatches =
                      batchesByMed[med.id] ?? const <MedicineBatch>[];
                  final activeQty = medBatches
                      .where((b) => !b.isExpired)
                      .fold<int>(0, (s, b) => s + b.quantity);
                  final openTablets = medBatches
                      .where((b) => !b.isExpired)
                      .fold<int>(0, (s, b) => s + b.openTablets);
                  final unitLabel = med.soldByStrip ? 'strips' : med.unit;
                  return Card(
                    child: ExpansionTile(
                      leading: CircleAvatar(
                        backgroundColor: activeQty == 0 && openTablets == 0
                            ? Colors.red.shade100
                            : Colors.teal.shade100,
                        child: Text(
                          '$activeQty',
                          style: const TextStyle(fontWeight: FontWeight.bold),
                        ),
                      ),
                      title: Text(
                        med.name,
                        style: const TextStyle(fontWeight: FontWeight.bold),
                      ),
                      subtitle: Text(
                        '${med.genericName} • Stock: $activeQty $unitLabel${openTablets > 0 ? ' + $openTablets tablets' : ''}',
                      ),
                      children: [
                        if (medBatches.isEmpty)
                          const Padding(
                            padding: EdgeInsets.all(12),
                            child: Text('No batches recorded.'),
                          )
                        else
                          ...medBatches.map((batch) {
                            final expStr = DateFormat('yyyy-MM-dd')
                                .format(batch.expiryDate);
                            final Color badgeColor = batch.isExpired
                                ? Colors.red
                                : batch.isExpiringSoon(alertDays)
                                ? Colors.orange
                                : Colors.green;
                            return ListTile(
                              dense: true,
                              title: Text('Batch: ${batch.batchNumber}'),
                              subtitle: Text(
                                'Qty: ${batch.quantity} $unitLabel • Exp: $expStr',
                              ),
                              trailing: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 3,
                                ),
                                decoration: BoxDecoration(
                                  color: badgeColor.withValues(alpha: 0.12),
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Text(
                                  batch.isExpired
                                      ? 'EXPIRED'
                                      : batch.isExpiringSoon(alertDays)
                                      ? 'EXPIRING'
                                      : 'OK',
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.bold,
                                    color: badgeColor,
                                  ),
                                ),
                              ),
                            );
                          }),
                      ],
                    ),
                  );
                },
              );
            },
          ),
        ),
      ],
    );
  }
}
