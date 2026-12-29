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

/// Shared bottom navigation bar: a floating rounded bar with a soft
/// shadow. The selected button is a teal-to-blue gradient pill with a
/// white icon and label; the others are quiet grey. Animated when the
/// selection moves, and labels always show so five tabs
/// (Home, Inventory, Suppliers, Reports, More) stay clear on narrow
/// phones without overflowing.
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
    final bottomInset = MediaQuery.viewPaddingOf(context).bottom;
    return Container(
      margin: EdgeInsets.fromLTRB(12, 6, 12, 10 + bottomInset),
      padding: const EdgeInsets.all(7),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(28),
        border: Border.all(color: const Color(0xFFDDEBE8)),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF0F766E).withValues(alpha: 0.16),
            blurRadius: 22,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Row(
        children: [
          for (var i = 0; i < destinations.length; i++)
            Expanded(child: _button(i)),
        ],
      ),
    );
  }

  Widget _button(int i) {
    final d = destinations[i];
    final selected = i == selectedIndex;
    return InkWell(
      borderRadius: BorderRadius.circular(21),
      onTap: () => onDestinationSelected(i),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 240),
        curve: Curves.easeOut,
        padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 2),
        decoration: BoxDecoration(
          gradient: selected
              ? const LinearGradient(
                  colors: [Color(0xFF14B8A6), Color(0xFF0284C7)],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                )
              : null,
          borderRadius: BorderRadius.circular(21),
          boxShadow: selected
              ? [
                  BoxShadow(
                    color: const Color(0xFF0D9488).withValues(alpha: 0.4),
                    blurRadius: 12,
                    offset: const Offset(0, 5),
                  ),
                ]
              : null,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              selected ? d.selectedIcon : d.icon,
              size: selected ? 24 : 22,
              color: selected ? Colors.white : const Color(0xFF5B7370),
            ),
            const SizedBox(height: 3),
            Text(
              d.label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 10.5,
                fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                color: selected ? Colors.white : const Color(0xFF5B7370),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
