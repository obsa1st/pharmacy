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

  // Tabs are built on first visit and kept alive after that, so switching
  // back is instant while startup still only loads the Sell tab. This
  // also keeps the POS cart/search when checking Stock mid-sale.
  final Map<int, Widget> _builtTabs = {};

  Widget _tab(int index) {
    return _builtTabs.putIfAbsent(index, () {
      switch (index) {
        case 1:
          return const CashierStockScreen();
        case 2:
          return const CashierSalesScreen();
        default:
          return const CashierPosScreen();
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(currentUserProvider).valueOrNull;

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
          Expanded(
            child: IndexedStack(
              index: _tabIndex,
              children: [
                for (var i = 0; i < 3; i++)
                  if (_builtTabs.containsKey(i) || i == _tabIndex)
                    _tab(i)
                  else
                    const SizedBox.shrink(),
              ],
            ),
          ),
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
