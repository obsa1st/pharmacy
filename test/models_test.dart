import 'package:flutter_test/flutter_test.dart';
import 'package:pharmacey_app/core/auth_error.dart';
import 'package:pharmacey_app/core/sales_summary.dart';
import 'package:pharmacey_app/models/batch.dart';
import 'package:pharmacey_app/models/medicine.dart';
import 'package:pharmacey_app/models/purchase_order.dart';
import 'package:pharmacey_app/models/sale.dart';

void main() {
  group('MedicineBatch expiry helpers', () {
    test('detects expired and near-expiry batches', () {
      final expired = MedicineBatch(
        id: 'b1',
        medicineId: 'm1',
        batchNumber: 'EXP-01',
        quantity: 10,
        expiryDate: DateTime.now().subtract(const Duration(days: 2)),
        costPrice: 5.0,
        supplierId: 's1',
        receivedAt: DateTime.now().subtract(const Duration(days: 100)),
      );

      final soon = MedicineBatch(
        id: 'b2',
        medicineId: 'm1',
        batchNumber: 'SOON-01',
        quantity: 10,
        expiryDate: DateTime.now().add(const Duration(days: 10)),
        costPrice: 5.0,
        supplierId: 's1',
        receivedAt: DateTime.now(),
      );

      expect(expired.isExpired, isTrue);
      expect(expired.isExpiringSoon(30), isFalse);
      expect(soon.isExpired, isFalse);
      expect(soon.isExpiringSoon(30), isTrue);
      expect(soon.isExpiringSoon(5), isFalse);
    });
  });

  group('Sale profit and totals', () {
    test('computes totalCost and grossProfit accurately', () {
      final sale = Sale(
        id: 'uuid-1234',
        receiptNumber: 'RCP-001',
        cashierId: 'c1',
        cashierName: 'Alice',
        items: const [
          SaleItem(
            medicineId: 'm1',
            medicineName: 'Amoxicillin',
            batchId: 'b1',
            batchNumber: 'B1',
            quantity: 3,
            unitPrice: 10.0,
            costPrice: 6.0,
          ),
        ],
        subtotal: 30.0,
        taxAmount: 0.0,
        totalAmount: 30.0,
        paymentMethod: 'cash',
        amountTendered: 50.0,
        changeDue: 20.0,
        createdAt: DateTime.now(),
      );

      expect(sale.totalCost, 18.0);
      expect(sale.grossProfit, 12.0);
    });
  });

  group('Purchase order strip conversion', () {
    test('boxes bought become strips in stock at per-strip cost', () {
      final item = PurchaseOrderItem(
        medicineId: 'm1',
        medicineName: 'Amoxicillin',
        quantity: 20,
        unitCost: 100,
        batchNumber: 'B1',
        expiryDate: DateTime(2027),
        stripsPerBox: 10,
      );
      expect(item.stockQuantity, 200);
      expect(item.stockUnitCost, 10);
      expect(item.lineTotal, 2000);
    });

    test('orders without strip info keep quantity and cost unchanged', () {
      final item = PurchaseOrderItem.fromMap({
        'medicineId': 'm1',
        'medicineName': 'Syrup',
        'quantity': 5,
        'unitCost': 40,
        'batchNumber': 'B2',
      });
      expect(item.stockQuantity, 5);
      expect(item.stockUnitCost, 40);
    });
  });

  group('Sales period and drugs-sold summary', () {
    Sale saleAt(DateTime when, List<SaleItem> items) => Sale(
      id: 's-${when.microsecondsSinceEpoch}',
      receiptNumber: 'RCP',
      cashierId: 'c1',
      cashierName: 'Alice',
      items: items,
      subtotal: 0,
      taxAmount: 0,
      totalAmount: 0,
      paymentMethod: 'cash',
      amountTendered: 0,
      changeDue: 0,
      createdAt: when,
    );

    // 2 strips + 5 tablets of a 10-tablet strip = 25 tablets,
    // money = 2 x 25 + 5 x 3 = 65.
    const stripItem = SaleItem(
      medicineId: 'm1',
      medicineName: 'Amoxicillin',
      batchId: 'b1',
      batchNumber: 'B1',
      quantity: 25,
      soldByStrip: true,
      unitPrice: 2.6,
      costPrice: 1,
      strips: 2,
      tablets: 5,
      tabletsPerStrip: 10,
      amount: 65,
    );

    test('year filter keeps this year and drops last year', () {
      final now = DateTime(2026, 12, 29);
      final sales = [
        saleAt(DateTime(2026, 1, 5), [stripItem]),
        saleAt(DateTime(2025, 12, 31), [stripItem]),
        saleAt(DateTime(2026, 12, 29), [stripItem]),
      ];
      expect(filterSalesByPeriod(sales, SalesPeriod.year, now: now).length, 2);
      expect(filterSalesByPeriod(sales, SalesPeriod.today, now: now).length, 1);
      expect(filterSalesByPeriod(sales, SalesPeriod.month, now: now).length, 1);
    });

    test('summarizes tablets sold per drug, most-sold first', () {
      final sales = [
        saleAt(DateTime(2026, 12, 29), [stripItem]),
        saleAt(DateTime(2026, 12, 29), [
          stripItem,
          const SaleItem(
            medicineId: 'm2',
            medicineName: 'Syrup',
            batchId: 'b2',
            batchNumber: 'B2',
            quantity: 1,
            unitPrice: 80,
            costPrice: 50,
          ),
        ]),
      ];
      final summary = summarizeDrugSales(sales);
      expect(summary.first.medicineName, 'Amoxicillin');
      expect(summary.first.quantity, 50);
      expect(summary.first.unitLabel, 'tablets');
      expect(summary.first.amount, 130);
      expect(summary.last.quantity, 1);
      expect(summary.last.unitLabel, 'units');
    });
  });

  group('Drug registration by strip and tablet', () {
    test('buying per box and selling per strip give per-tablet prices', () {
      final med = Medicine(
        id: 'm1',
        name: 'Amoxicillin',
        genericName: 'Amoxicillin',
        category: 'Antibiotic',
        unit: 'Box',
        barcode: '',
        sellingPrice: 300,
        costPrice: 200, // buying price per box
        lowStockThreshold: 10,
        requiresPrescription: false,
        updatedAt: DateTime(2026, 12, 29),
        stripsPerBox: 10,
        tabletsPerStrip: 10,
        sellingPricePerStrip: 30,
        boughtFrom: 'Supplier A',
      );
      expect(med.buyingPricePerStrip, 20);
      expect(med.buyingPricePerTablet, 2);
      // No tablet price registered: strip price / tablets per strip.
      expect(med.effectiveSellingPricePerTablet, 3);
      expect(med.toMap()['boughtFrom'], 'Supplier A');
    });
  });

  group('Sell by strip and tablet', () {
    test('amount text and money for strips + tablets', () {
      const item = SaleItem(
        medicineId: 'm1',
        medicineName: 'Amoxicillin',
        batchId: 'b1',
        batchNumber: 'B1',
        quantity: 25,
        soldByStrip: true,
        unitPrice: 2.6,
        costPrice: 0,
        strips: 2,
        tablets: 5,
        tabletsPerStrip: 10,
        amount: 65,
      );
      expect(item.displayAmount, '2 strips + 5 tablets');
      expect(item.lineTotal, 65);
      final map = item.toMap();
      expect(map['strips'], 2);
      expect(map['tablets'], 5);
      expect(map.containsKey('costPrice'), isFalse);
      final back = SaleItem.fromMap(map);
      expect(back.displayAmount, '2 strips + 5 tablets');
      expect(back.lineTotal, 65);
    });

    test('opened strip keeps remaining tablets in stock', () {
      final batch = MedicineBatch(
        id: 'b1',
        medicineId: 'm1',
        batchNumber: 'B1',
        quantity: 9,
        expiryDate: DateTime(2027),
        costPrice: 10,
        supplierId: 's1',
        receivedAt: DateTime(2026, 12, 30),
        openTablets: 5,
      );
      expect(batch.totalTablets(10), 95);
      expect(batch.toMap()['openTablets'], 5);
    });
  });

  group('Login error message', () {
    test('wrong email or password shows one clear message', () {
      const expected = 'Invalid email or password. Please check and try again.';
      expect(friendlyAuthError('invalid-credential'), expected);
      expect(friendlyAuthError('wrong-password'), expected);
      expect(friendlyAuthError('user-not-found'), expected);
      expect(friendlyAuthError('invalid-email'), expected);
      expect(
        friendlyAuthError('network-request-failed'),
        contains('No internet'),
      );
      expect(friendlyAuthError('too-many-requests'), contains('Too many'));
    });
  });

  group('Buying prices stay out of cashier-readable documents', () {
    test('medicine, batch and sale item maps carry no costPrice', () {
      final med = Medicine(
        id: 'm1',
        name: 'Amoxicillin',
        genericName: '',
        category: 'Antibiotic',
        unit: 'Box',
        barcode: '',
        sellingPrice: 300,
        costPrice: 200,
        lowStockThreshold: 10,
        requiresPrescription: false,
        updatedAt: DateTime(2026, 12, 30),
      );
      expect(med.toMap().containsKey('costPrice'), isFalse);
      expect(med.toJsonMap().containsKey('costPrice'), isFalse);

      final batch = MedicineBatch(
        id: 'b1',
        medicineId: 'm1',
        batchNumber: 'B1',
        quantity: 100,
        expiryDate: DateTime(2027),
        costPrice: 20,
        supplierId: 's1',
        receivedAt: DateTime(2026, 12, 30),
      );
      expect(batch.toMap().containsKey('costPrice'), isFalse);
      expect(batch.toJsonMap().containsKey('costPrice'), isFalse);

      const item = SaleItem(
        medicineId: 'm1',
        medicineName: 'Amoxicillin',
        batchId: 'b1',
        batchNumber: 'B1',
        quantity: 2,
        unitPrice: 30,
        costPrice: 20,
      );
      expect(item.toMap().containsKey('costPrice'), isFalse);
    });

    test('legacy costPrice still parses for Admin migration', () {
      final med = Medicine.fromMap({
        'name': 'Amoxicillin',
        'sellingPrice': 300,
        'costPrice': 200,
      }, 'm1');
      expect(med.costPrice, 200);
      final item = SaleItem.fromMap({
        'medicineId': 'm1',
        'batchId': 'b1',
        'quantity': 2,
        'unitPrice': 30,
        'costPrice': 20,
      });
      expect(item.costPrice, 20);
    });
  });
}
