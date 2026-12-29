import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../providers/app_providers.dart';
import '../../widgets/app_nav_bar.dart';
import '../../widgets/sync_status_banner.dart';
import 'cashier_pos_screen.dart';
import 'cashier_sales_screen.dart';
import 'cashier_stock_screen.dart';

class CashierShell extends ConsumerStatefulWidget {
  const CashierShell({super.key});

  @override
  ConsumerState<CashierShell> createState() => _CashierShellState();
}

class _CashierShellState extends ConsumerState<CashierShell> {
  int _tabIndex = 0;

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(currentUserProvider).valueOrNull;

    final screens = const [
      CashierPosScreen(),
      CashierStockScreen(),
      CashierSalesScreen(),
    ];

    return Scaffold(
      appBar: PharmacyAppBar(
        title: _tabIndex == 0
            ? 'Cashier POS'
            : _tabIndex == 1
            ? 'Stock & Expiry'
            : 'My Daily Sales',
        userLabel: user?.name,
        onSignOut: () => ref.read(authServiceProvider).signOut(),
      ),
      body: Column(
        children: [
          const SyncStatusBanner(),
          Expanded(child: screens[_tabIndex]),
        ],
      ),
      bottomNavigationBar: PharmacyBottomNavBar(
        selectedIndex: _tabIndex,
        onDestinationSelected: (i) => setState(() => _tabIndex = i),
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
    );
  }
}
