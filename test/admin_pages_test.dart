import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pharmacey_app/core/theme/app_theme.dart';
import 'package:pharmacey_app/models/app_settings.dart';
import 'package:pharmacey_app/models/app_user.dart';
import 'package:pharmacey_app/models/audit_log.dart';
import 'package:pharmacey_app/models/batch.dart';
import 'package:pharmacey_app/models/expense.dart';
import 'package:pharmacey_app/models/medicine.dart';
import 'package:pharmacey_app/models/purchase_order.dart';
import 'package:pharmacey_app/models/sale.dart';
import 'package:pharmacey_app/models/supplier.dart';
import 'package:pharmacey_app/providers/app_providers.dart';
import 'package:pharmacey_app/screens/admin/admin_dashboard_screen.dart';
import 'package:pharmacey_app/screens/admin/admin_more_screen.dart';
import 'package:pharmacey_app/screens/admin/medicine_form_screen.dart';
import 'package:pharmacey_app/screens/admin/medicines_inventory_screen.dart';
import 'package:pharmacey_app/screens/admin/reports_screen.dart';
import 'package:pharmacey_app/screens/admin/suppliers_po_screen.dart';

final _now = DateTime.now();

final _med = Medicine(
  id: 'm1',
  name: 'Amoxicillin 500mg Capsules Very Long Medicine Name',
  genericName: 'Amoxicillin Trihydrate',
  category: 'Antibiotic',
  unit: 'Box',
  barcode: '123456789',
  sellingPrice: 3000,
  costPrice: 2000,
  lowStockThreshold: 50,
  requiresPrescription: true,
  updatedAt: _now,
  stripsPerBox: 10,
  tabletsPerStrip: 10,
  sellingPricePerStrip: 300,
  boughtFrom: 'Very Long Supplier Company Name PLC',
);

final _batch = MedicineBatch(
  id: 'b1',
  medicineId: 'm1',
  batchNumber: 'BATCH-2026-0001-LONG',
  quantity: 3,
  expiryDate: _now.add(const Duration(days: 10)),
  costPrice: 200,
  supplierId: 's1',
  boughtFrom: 'Very Long Supplier Company Name PLC',
  receivedAt: _now,
  openTablets: 5,
);

final _admin = AppUser(
  uid: 'a1',
  name: 'Obsa Kumera Administrator',
  email: 'admin@example.com',
  role: 'admin',
  isActive: true,
  createdAt: _now,
);

final _sale = Sale(
  id: 'sale1',
  receiptNumber: 'RCP-261230-123456',
  cashierId: 'u1',
  cashierName: 'Seller With A Long Name',
  items: const [
    SaleItem(
      medicineId: 'm1',
      medicineName: 'Amoxicillin 500mg Capsules Very Long Medicine Name',
      batchId: 'b1',
      batchNumber: 'BATCH-2026-0001-LONG',
      quantity: 25,
      soldByStrip: true,
      unitPrice: 26,
      costPrice: 20,
      strips: 2,
      tablets: 5,
      tabletsPerStrip: 10,
      amount: 650,
    ),
  ],
  subtotal: 123456.78,
  taxAmount: 0,
  totalAmount: 123456.78,
  paymentMethod: 'cash',
  amountTendered: 123456.78,
  changeDue: 0,
  createdAt: _now,
);

Widget _app(Widget home) {
  return ProviderScope(
    overrides: [
      medicinesProvider.overrideWith((ref) => Stream.value([_med])),
      effectiveBatchesProvider.overrideWith((ref) async => [_batch]),
      appSettingsProvider.overrideWith(
        (ref) => Stream.value(
          const AppSettings(pharmacyName: 'Very Long Pharmacy Name'),
        ),
      ),
      currentUserProvider.overrideWith((ref) => Stream.value(_admin)),
      allSalesProvider.overrideWith((ref) => Stream.value([_sale])),
      expensesProvider.overrideWith(
        (ref) => Stream.value([
          Expense(
            id: 'e1',
            category: 'Electricity',
            amount: 12345.67,
            note: 'Monthly electricity bill payment note',
            date: _now,
          ),
        ]),
      ),
      suppliersProvider.overrideWith(
        (ref) => Stream.value([
          const Supplier(
            id: 's1',
            name: 'Very Long Supplier Company Name PLC',
            contactPerson: 'Contact Person Long Name',
            phone: '+251 911 234 567',
            email: 'supplier@example.com',
            address: 'Long address street name, Dire Dawa',
          ),
        ]),
      ),
      purchaseOrdersProvider.overrideWith(
        (ref) => Stream.value([
          PurchaseOrder(
            id: 'po1',
            poNumber: 'PO-2026-0001',
            supplierId: 's1',
            supplierName: 'Very Long Supplier Company Name PLC',
            items: [
              PurchaseOrderItem(
                medicineId: 'm1',
                medicineName:
                    'Amoxicillin 500mg Capsules Very Long Medicine Name',
                quantity: 100,
                unitCost: 2000,
                batchNumber: 'BATCH-2026-0001-LONG',
                expiryDate: _now.add(const Duration(days: 365)),
                stripsPerBox: 10,
              ),
            ],
            totalCost: 200000,
            status: 'ordered',
            createdAt: _now,
          ),
        ]),
      ),
      cashiersProvider.overrideWith(
        (ref) => Stream.value([
          AppUser(
            uid: 'u1',
            name: 'Seller With A Long Name',
            email: 'seller.long.name@example.com',
            phone: '+251 911 234 567',
            role: 'cashier',
            isActive: true,
            createdAt: _now,
          ),
        ]),
      ),
      auditLogsProvider.overrideWith(
        (ref) => Stream.value([
          AuditLog(
            id: 'log1',
            actorId: 'a1',
            actorName: 'Obsa Kumera Administrator',
            actorRole: 'admin',
            action: 'CREATE_CASHIER',
            entityType: 'user',
            entityId: 'u1',
            details: 'Created cashier account with a long detail message',
            createdAt: _now,
          ),
        ]),
      ),
    ],
    child: MaterialApp(theme: AppTheme.lightTheme, home: home),
  );
}

void main() {
  Future<void> pumpAdminPage(WidgetTester tester, Widget page) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(_app(Scaffold(body: page)));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    // Scroll to the bottom so lower sections render too.
    final scrollable = find.byType(Scrollable);
    if (scrollable.evaluate().isNotEmpty) {
      await tester.drag(scrollable.first, const Offset(0, -800));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    }
  }

  testWidgets('admin Home has no overflow on narrow phone', (tester) async {
    await pumpAdminPage(tester, AdminDashboardScreen(onNavigateTab: (_) {}));
  });

  testWidgets('admin Inventory has no overflow on narrow phone', (
    tester,
  ) async {
    await pumpAdminPage(tester, const MedicinesInventoryScreen());
  });

  testWidgets('admin Suppliers has no overflow on narrow phone', (
    tester,
  ) async {
    await pumpAdminPage(tester, const SuppliersPoScreen());
    await tester.tap(find.text('Suppliers'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('admin Reports has no overflow on narrow phone', (tester) async {
    await pumpAdminPage(tester, const ReportsScreen());
  });

  testWidgets('admin More has no overflow on narrow phone', (tester) async {
    await pumpAdminPage(tester, const AdminMoreScreen());
  });

  testWidgets('admin Register Drug has no overflow on narrow phone', (
    tester,
  ) async {
    await pumpAdminPage(tester, const MedicineFormScreen());
  });
}
