import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../providers/app_providers.dart';
import '../../widgets/app_nav_bar.dart';
import '../../widgets/sync_status_banner.dart';
import 'admin_dashboard_screen.dart';
import 'admin_more_screen.dart';
import 'medicines_inventory_screen.dart';
import 'reports_screen.dart';
import 'suppliers_po_screen.dart';

class AdminShell extends ConsumerStatefulWidget {
  const AdminShell({super.key});

  @override
  ConsumerState<AdminShell> createState() => _AdminShellState();
}

class _AdminShellState extends ConsumerState<AdminShell> {
  int _tabIndex = 0;

  // Tabs are built on first visit and kept alive after that, so switching
  // back is instant (no stream resubscribe / list rebuild) while startup
  // still only loads the Home tab.
  final Map<int, Widget> _builtTabs = {};

  Widget _tab(int index) {
    return _builtTabs.putIfAbsent(index, () {
      switch (index) {
        case 1:
          return const MedicinesInventoryScreen();
        case 2:
          return const SuppliersPoScreen();
        case 3:
          return const ReportsScreen();
        case 4:
          return const AdminMoreScreen();
        default:
          return AdminDashboardScreen(
            onNavigateTab: (i) => setState(() => _tabIndex = i),
          );
      }
    });
  }

  @override
  void initState() {
    super.initState();
    // One-time cleanup (safe to repeat): move any buying prices still in
    // cashier-readable documents into the admin-only cost collections.
    // Failures (e.g. new Firestore rules not deployed yet) are ignored
    // and retried next time Admin opens the app.
    Future.microtask(() async {
      try {
        await ref.read(firestoreServiceProvider).migrateLegacyCosts();
      } catch (_) {}
    });
  }

  static const _titles = [
    'Admin Dashboard',
    'Medicines & Batches',
    'Suppliers & POs',
    'Reports',
    'Settings & Audit',
  ];

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(currentUserProvider).valueOrNull;

    return Scaffold(
      appBar: PharmacyAppBar(
        title: _titles[_tabIndex],
        userLabel: user == null ? null : 'Admin: ${user.name}',
        onSignOut: () => ref.read(authServiceProvider).signOut(),
      ),
      body: Column(
        children: [
          const SyncStatusBanner(),
          Expanded(
            child: IndexedStack(
              index: _tabIndex,
              children: [
                for (var i = 0; i < _titles.length; i++)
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
    );
  }
}
