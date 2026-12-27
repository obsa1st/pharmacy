import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../providers/app_providers.dart';

class SyncStatusBanner extends ConsumerWidget {
  const SyncStatusBanner({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final sync = ref.watch(syncServiceProvider).state;

    if (sync.isOnline && sync.pendingCount == 0 && !sync.isSyncing) {
      return const SizedBox.shrink();
    }

    final Color bgColor;
    final IconData icon;
    final String text;

    if (!sync.isOnline) {
      bgColor = Colors.orange.shade800;
      icon = Icons.cloud_off;
      text = sync.pendingCount > 0
          ? 'Offline Mode • ${sync.pendingCount} sale(s) queued for sync'
          : 'Offline Mode • Sales will sync when internet returns';
    } else if (sync.isSyncing) {
      bgColor = Colors.blue.shade700;
      icon = Icons.sync;
      text = 'Syncing ${sync.pendingCount} pending sale(s)...';
    } else {
      bgColor = Colors.amber.shade800;
      icon = Icons.cloud_upload;
      text = '${sync.pendingCount} pending sale(s) waiting to sync';
    }

    return Material(
      color: bgColor,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        child: Row(
          children: [
            Icon(icon, color: Colors.white, size: 18),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                text,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            if (sync.isOnline && sync.pendingCount > 0 && !sync.isSyncing)
              TextButton(
                onPressed: () =>
                    ref.read(syncServiceProvider).syncPendingSales(),
                style: TextButton.styleFrom(
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  minimumSize: const Size(0, 28),
                ),
                child: const Text('Sync Now'),
              ),
          ],
        ),
      ),
    );
  }
}
