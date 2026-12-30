import '../models/sale.dart';

/// Periods both the admin reports and the cashier's own-sales screen
/// can filter by.
enum SalesPeriod { today, week, month, year, all }

extension SalesPeriodX on SalesPeriod {
  String get label {
    switch (this) {
      case SalesPeriod.today:
        return 'Today';
      case SalesPeriod.week:
        return 'This Week';
      case SalesPeriod.month:
        return 'This Month';
      case SalesPeriod.year:
        return 'This Year';
      case SalesPeriod.all:
        return 'All';
    }
  }

  /// Start of the period, or null for [SalesPeriod.all].
  /// Week is the last 7 days, matching the Money Dashboard behaviour
  /// that was already in the app.
  DateTime? cutoff(DateTime now) {
    switch (this) {
      case SalesPeriod.today:
        return DateTime(now.year, now.month, now.day);
      case SalesPeriod.week:
        return now.subtract(const Duration(days: 7));
      case SalesPeriod.month:
        return DateTime(now.year, now.month, 1);
      case SalesPeriod.year:
        return DateTime(now.year, 1, 1);
      case SalesPeriod.all:
        return null;
    }
  }

  bool includes(DateTime date, DateTime now) {
    final start = cutoff(now);
    return start == null || !date.isBefore(start);
  }
}

List<Sale> filterSalesByPeriod(
  List<Sale> sales,
  SalesPeriod period, {
  DateTime? now,
}) {
  final reference = now ?? DateTime.now();
  return sales.where((s) => period.includes(s.createdAt, reference)).toList();
}

/// How much of one drug was sold in a set of sales.
class DrugSalesSummary {
  final String medicineId;
  final String medicineName;
  final bool soldByStrip;
  final int quantity;
  final double amount;

  const DrugSalesSummary({
    required this.medicineId,
    required this.medicineName,
    required this.soldByStrip,
    required this.quantity,
    required this.amount,
  });

  String get unitLabel => soldByStrip ? 'tablets' : 'units';
}

/// Adds up quantity (tablets for by-strip medicines) and amount per drug,
/// most-sold first.
List<DrugSalesSummary> summarizeDrugSales(List<Sale> sales) {
  final byKey = <String, DrugSalesSummary>{};
  for (final sale in sales) {
    for (final item in sale.items) {
      // A drug sold both by strip and by unit keeps separate rows so
      // strip counts are never mixed with unit counts.
      final key = '${item.medicineId}|${item.soldByStrip}';
      final existing = byKey[key];
      byKey[key] = DrugSalesSummary(
        medicineId: item.medicineId,
        medicineName: item.medicineName,
        soldByStrip: item.soldByStrip,
        quantity: (existing?.quantity ?? 0) + item.quantity,
        amount: (existing?.amount ?? 0) + item.lineTotal,
      );
    }
  }
  final summaries = byKey.values.toList()
    ..sort((a, b) {
      final byQuantity = b.quantity.compareTo(a.quantity);
      return byQuantity != 0
          ? byQuantity
          : a.medicineName.compareTo(b.medicineName);
    });
  return summaries;
}
