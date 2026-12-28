import 'package:flutter_test/flutter_test.dart';
import 'package:pharmacey_app/models/batch.dart';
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
}
