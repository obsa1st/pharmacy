import 'package:material_ui/material_ui.dart';

import '../core/sales_summary.dart';
import '../models/sale.dart';

/// Today / This Week / This Month / This Year / All selector shared by
/// the admin reports and the cashier's own-sales screen.
class SalesPeriodChips extends StatelessWidget {
  final SalesPeriod selected;
  final ValueChanged<SalesPeriod> onChanged;

  const SalesPeriodChips({
    super.key,
    required this.selected,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 8,
      runSpacing: 4,
      children: [
        for (final period in SalesPeriod.values)
          ChoiceChip(
            label: Text(period.label),
            selected: period == selected,
            onSelected: (_) => onChanged(period),
          ),
      ],
    );
  }
}

/// "How many of each drug were sold" list for the given sales.
class SoldByDrugSection extends StatelessWidget {
  final List<Sale> sales;
  final String currency;

  const SoldByDrugSection({
    super.key,
    required this.sales,
    required this.currency,
  });

  @override
  Widget build(BuildContext context) {
    final summaries = summarizeDrugSales(sales);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Drugs Sold',
              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
            ),
            const SizedBox(height: 8),
            if (summaries.isEmpty)
              const Text('No drugs sold in this period.')
            else
              for (final summary in summaries)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Row(
                    children: [
                      Expanded(child: Text(summary.medicineName)),
                      Text(
                        '${summary.quantity} ${summary.unitLabel}',
                        style: const TextStyle(fontWeight: FontWeight.bold),
                      ),
                      const SizedBox(width: 12),
                      Text('$currency${summary.amount.toStringAsFixed(2)}'),
                    ],
                  ),
                ),
          ],
        ),
      ),
    );
  }
}
