import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pharmacey_app/core/theme/app_theme.dart';
import 'package:pharmacey_app/models/app_settings.dart';
import 'package:pharmacey_app/models/app_user.dart';
import 'package:pharmacey_app/models/batch.dart';
import 'package:pharmacey_app/models/medicine.dart';
import 'package:pharmacey_app/models/sale.dart';
import 'package:pharmacey_app/providers/app_providers.dart';
import 'package:pharmacey_app/screens/cashier/cashier_pos_screen.dart';
import 'package:pharmacey_app/screens/cashier/cashier_sales_screen.dart';
import 'package:pharmacey_app/screens/cashier/cashier_stock_screen.dart';

final _med = Medicine(
  id: 'm1',
  name: 'Amoxicillin 500mg Capsules Long Name',
  genericName: 'Amoxicillin',
  category: 'Antibiotic',
  unit: 'Box',
  barcode: '123',
  sellingPrice: 300,
  costPrice: 0,
  lowStockThreshold: 5,
  requiresPrescription: false,
  updatedAt: DateTime(2026, 12, 30),
  stripsPerBox: 10,
  tabletsPerStrip: 10,
  sellingPricePerStrip: 30,
);

final _batch = MedicineBatch(
  id: 'b1',
  medicineId: 'm1',
  batchNumber: 'B1',
  quantity: 20,
  expiryDate: DateTime(2027, 6, 1),
  costPrice: 0,
  supplierId: '',
  receivedAt: DateTime(2026, 12, 30),
  openTablets: 5,
);

final _seller = AppUser(
  uid: 'u1',
  name: 'Seller One',
  email: 'seller@example.com',
  role: 'cashier',
  isActive: true,
  createdAt: DateTime(2026, 12, 30),
);

Widget _app(Widget home) {
  return ProviderScope(
    overrides: [
      medicinesProvider.overrideWith((ref) => Stream.value([_med])),
      effectiveBatchesProvider.overrideWith((ref) async => [_batch]),
      appSettingsProvider.overrideWith(
        (ref) => Stream.value(const AppSettings()),
      ),
      currentUserProvider.overrideWith((ref) => Stream.value(_seller)),
      cashierAllSalesProvider.overrideWith((ref, uid) async => <Sale>[]),
    ],
    child: MaterialApp(theme: AppTheme.lightTheme, home: home),
  );
}

void main() {
  void narrowPhone(WidgetTester tester) {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
  }

  testWidgets('seller Sell page, amount sheet and checkout render', (
    tester,
  ) async {
    narrowPhone(tester);
    await tester.pumpWidget(_app(const Scaffold(body: CashierPosScreen())));
    await tester.pumpAndSettle();

    expect(find.text('Amoxicillin 500mg Capsules Long Name'), findsOneWidget);
    await tester.tap(find.text('Add'));
    await tester.pumpAndSettle();

    // Amount sheet: strips + tablets, live money, both finish buttons.
    expect(find.text('Strips'), findsOneWidget);
    expect(find.text('Tablets'), findsOneWidget);
    expect(find.textContaining('Money:'), findsOneWidget);
    expect(find.text('Complete Sell'), findsOneWidget);

    await tester.tap(find.text('Add to Cart'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Checkout'));
    await tester.pumpAndSettle();

    // Checkout has no patient/prescription fields.
    expect(find.textContaining('Patient'), findsNothing);
    expect(find.textContaining('Prescription'), findsNothing);
    await tester.scrollUntilVisible(
      find.text('Complete Sell'),
      200,
      scrollable: find.byType(Scrollable).last,
    );
    expect(find.text('Complete Sell'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('seller Stock and My Sales pages render', (tester) async {
    narrowPhone(tester);
    await tester.pumpWidget(_app(const Scaffold(body: CashierStockScreen())));
    await tester.pumpAndSettle();
    expect(find.textContaining('Amoxicillin'), findsWidgets);
    expect(tester.takeException(), isNull);

    await tester.pumpWidget(_app(const Scaffold(body: CashierSalesScreen())));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}
