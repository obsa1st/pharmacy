import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pharmacey_app/core/theme/app_theme.dart';
import 'package:pharmacey_app/widgets/app_nav_bar.dart';

void main() {
  testWidgets('admin navbar fits a narrow phone without overflow', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    var selected = 0;
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.lightTheme,
        home: StatefulBuilder(
          builder: (context, setState) => Scaffold(
            appBar: PharmacyAppBar(
              title: 'Medicines & Batches',
              userLabel: 'Admin: A Very Long Administrator Name',
              onSignOut: () {},
            ),
            body: const Center(child: Text('Body')),
            bottomNavigationBar: PharmacyBottomNavBar(
              selectedIndex: selected,
              onDestinationSelected: (i) => setState(() => selected = i),
              destinations: const [
                PharmacyNavDestination(
                  icon: Icons.dashboard_outlined,
                  selectedIcon: Icons.dashboard,
                  label: 'Home',
                ),
                PharmacyNavDestination(
                  icon: Icons.medication_outlined,
                  selectedIcon: Icons.medication,
                  label: 'Inventory',
                ),
                PharmacyNavDestination(
                  icon: Icons.local_shipping_outlined,
                  selectedIcon: Icons.local_shipping,
                  label: 'Suppliers',
                ),
                PharmacyNavDestination(
                  icon: Icons.bar_chart_outlined,
                  selectedIcon: Icons.bar_chart,
                  label: 'Reports',
                ),
                PharmacyNavDestination(
                  icon: Icons.admin_panel_settings_outlined,
                  selectedIcon: Icons.admin_panel_settings,
                  label: 'More',
                ),
              ],
            ),
          ),
        ),
      ),
    );

    expect(tester.takeException(), isNull);
    await tester.tap(find.text('Inventory'));
    await tester.pump();
    expect(selected, 1);
    expect(tester.takeException(), isNull);
  });

  testWidgets('cashier navbar fits a narrow phone without overflow', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.lightTheme,
        home: Scaffold(
          appBar: PharmacyAppBar(
            title: 'Stock & Expiry',
            userLabel: 'A Very Long Cashier Name',
            onSignOut: () {},
          ),
          body: const Center(child: Text('Body')),
          bottomNavigationBar: PharmacyBottomNavBar(
            selectedIndex: 0,
            onDestinationSelected: (_) {},
            destinations: const [
              PharmacyNavDestination(
                icon: Icons.point_of_sale_outlined,
                selectedIcon: Icons.point_of_sale,
                label: 'Sell / Search',
              ),
              PharmacyNavDestination(
                icon: Icons.inventory_2_outlined,
                selectedIcon: Icons.inventory_2,
                label: 'Stock',
              ),
              PharmacyNavDestination(
                icon: Icons.receipt_long_outlined,
                selectedIcon: Icons.receipt_long,
                label: 'My Sales',
              ),
            ],
          ),
        ),
      ),
    );

    expect(tester.takeException(), isNull);
  });
}
