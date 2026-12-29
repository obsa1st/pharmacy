import 'package:material_ui/material_ui.dart';

/// Shared top navigation bar for the Admin and Cashier shells.
///
/// The title shrinks with an ellipsis and the user chip is hidden on
/// narrow phones, so the bar never overflows (no yellow/black stripes)
/// whatever the page title or user name length is.
class PharmacyAppBar extends StatelessWidget implements PreferredSizeWidget {
  final String title;
  final String? userLabel;
  final VoidCallback onSignOut;

  const PharmacyAppBar({
    super.key,
    required this.title,
    required this.userLabel,
    required this.onSignOut,
  });

  @override
  Size get preferredSize => const Size.fromHeight(kToolbarHeight);

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    final showUserChip = userLabel != null && width >= 420;
    return AppBar(
      title: Row(
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(12),
              gradient: const LinearGradient(
                colors: [Color(0xFF14B8A6), Color(0xFF0284C7)],
              ),
            ),
            child: const Icon(
              Icons.local_pharmacy,
              color: Colors.white,
              size: 20,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis),
          ),
        ],
      ),
      actions: [
        if (showUserChip)
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 140),
                child: Chip(
                  label: Text(
                    userLabel!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 12),
                  ),
                  backgroundColor: const Color(0xFFE0F2EF),
                ),
              ),
            ),
          ),
        IconButton(
          tooltip: 'Sign Out',
          icon: const Icon(Icons.logout),
          onPressed: onSignOut,
        ),
      ],
    );
  }
}

class PharmacyNavDestination {
  final IconData icon;
  final IconData selectedIcon;
  final String label;

  const PharmacyNavDestination({
    required this.icon,
    required this.selectedIcon,
    required this.label,
  });
}

/// Shared bottom navigation bar. Labels use a slightly smaller font so
/// five tabs (Home, Inventory, Suppliers, Reports, More) fit on narrow
/// phones without overflowing or being cut off.
class PharmacyBottomNavBar extends StatelessWidget {
  final int selectedIndex;
  final ValueChanged<int> onDestinationSelected;
  final List<PharmacyNavDestination> destinations;

  const PharmacyBottomNavBar({
    super.key,
    required this.selectedIndex,
    required this.onDestinationSelected,
    required this.destinations,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Theme(
      data: theme.copyWith(
        navigationBarTheme: theme.navigationBarTheme.copyWith(
          labelTextStyle: WidgetStateProperty.resolveWith(
            (states) => TextStyle(
              fontSize: 11,
              fontWeight: states.contains(WidgetState.selected)
                  ? FontWeight.w800
                  : FontWeight.w500,
              color: states.contains(WidgetState.selected)
                  ? const Color(0xFF0F766E)
                  : const Color(0xFF5B7370),
            ),
          ),
        ),
      ),
      child: NavigationBar(
        height: 72,
        labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
        selectedIndex: selectedIndex,
        onDestinationSelected: onDestinationSelected,
        destinations: [
          for (final d in destinations)
            NavigationDestination(
              icon: Icon(d.icon),
              selectedIcon: Icon(d.selectedIcon),
              label: d.label,
            ),
        ],
      ),
    );
  }
}
