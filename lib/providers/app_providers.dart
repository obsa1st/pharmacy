import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/app_settings.dart';
import '../models/app_user.dart';
import '../models/audit_log.dart';
import '../models/batch.dart';
import '../models/expense.dart';
import '../models/medicine.dart';
import '../models/purchase_order.dart';
import '../models/sale.dart';
import '../models/supplier.dart';
import '../services/auth_service.dart';
import '../services/backup_service.dart';
import '../services/firestore_service.dart';
import '../services/local_db_service.dart';
import '../services/sync_service.dart';

final authServiceProvider = Provider<AuthService>((ref) => AuthService());
final firestoreServiceProvider = Provider<FirestoreService>(
  (ref) => FirestoreService(),
);
final backupServiceProvider = Provider<BackupService>((ref) => BackupService());

final syncServiceProvider = ChangeNotifierProvider<SyncService>((ref) {
  final service = SyncService();
  service.init();
  return service;
});

final authStateProvider = StreamProvider((ref) {
  return ref.watch(authServiceProvider).authStateChanges;
});

final currentUserProvider = StreamProvider<AppUser?>((ref) {
  final authAsync = ref.watch(authStateProvider);
  if (authAsync.isLoading) return const Stream.empty();
  if (authAsync.hasError) {
    return Stream.error(authAsync.error!, authAsync.stackTrace);
  }
  final authUser = authAsync.valueOrNull;
  if (authUser == null) return Stream.value(null);
  // A signed-in Firebase user without a Firestore profile must not fall
  // through to the login screen (they are still authenticated); surface it
  // as an error so the app can offer sign-out instead of looping.
  return ref.watch(authServiceProvider).watchUserProfile(authUser.uid).map((
    profile,
  ) {
    if (profile == null) {
      throw StateError('User profile not found. Contact your administrator.');
    }
    return profile;
  });
});

final appSettingsProvider = StreamProvider<AppSettings>((ref) {
  return ref.watch(firestoreServiceProvider).watchSettings();
});

// Buying prices are merged in only for Admin. Cashiers get the same
// medicines/batches/sales with costPrice 0, and Firestore rules block
// them from the admin-only cost collections entirely.
// select() on the role only: watching the whole profile would tear down
// and resubscribe these Firestore listeners on every profile emission.
final _isAdminProvider = Provider<bool>((ref) {
  return ref.watch(
    currentUserProvider.select((u) => u.valueOrNull?.isAdmin ?? false),
  );
});

final medicinesProvider = StreamProvider<List<Medicine>>((ref) {
  return ref
      .watch(firestoreServiceProvider)
      .watchMedicines(includeCosts: ref.watch(_isAdminProvider));
});

final batchesProvider = StreamProvider<List<MedicineBatch>>((ref) {
  return ref
      .watch(firestoreServiceProvider)
      .watchAllBatches(includeCosts: ref.watch(_isAdminProvider));
});

/// Combines Firestore batches with local offline SQLite reservations so
/// available quantities are immediately accurate even before sync completes.
final effectiveBatchesProvider = FutureProvider<List<MedicineBatch>>((
  ref,
) async {
  final batches = ref.watch(batchesProvider).valueOrNull ?? [];
  // Recompute only when the queued-sale count changes, not on every
  // sync notification (online/offline toggles, syncing flag, ...).
  ref.watch(syncServiceProvider.select((s) => s.state.pendingCount));
  final reserved = await LocalDbService.instance.getReservedQuantitiesByBatch();
  // Reserved quantity is tablets for by-strip medicines, units otherwise.
  final meds = ref.watch(medicinesProvider).valueOrNull ?? [];
  final tabletsPerStripByMed = {
    for (final m in meds)
      if (m.soldByStrip && m.tabletsPerStrip > 0) m.id: m.tabletsPerStrip,
  };

  return batches.map((b) {
    final resQty = reserved[b.id] ?? 0;
    if (resQty == 0) return b;
    final tps = tabletsPerStripByMed[b.medicineId];
    if (tps == null) {
      final adjusted = (b.quantity - resQty).clamp(0, b.quantity);
      return b.copyWith(quantity: adjusted);
    }
    final remaining = (b.totalTablets(tps) - resQty).clamp(
      0,
      b.totalTablets(tps),
    );
    return b.copyWith(quantity: remaining ~/ tps, openTablets: remaining % tps);
  }).toList();
});

final suppliersProvider = StreamProvider<List<Supplier>>((ref) {
  return ref.watch(firestoreServiceProvider).watchSuppliers();
});

final purchaseOrdersProvider = StreamProvider<List<PurchaseOrder>>((ref) {
  return ref.watch(firestoreServiceProvider).watchPurchaseOrders();
});

final expensesProvider = StreamProvider<List<Expense>>((ref) {
  return ref.watch(firestoreServiceProvider).watchExpenses();
});

final allSalesProvider = StreamProvider<List<Sale>>((ref) {
  return ref
      .watch(firestoreServiceProvider)
      .watchAllSales(includeCosts: ref.watch(_isAdminProvider));
});

final cashierSyncedSalesProvider = StreamProvider.family<List<Sale>, String>((
  ref,
  cashierId,
) {
  return ref.watch(firestoreServiceProvider).watchCashierSales(cashierId);
});

/// Merges synced Firestore sales + local pending/failed offline sales for a
/// cashier so their daily sales list is always up to date offline and online.
final cashierAllSalesProvider = FutureProvider.family<List<Sale>, String>((
  ref,
  cashierId,
) async {
  final synced =
      ref.watch(cashierSyncedSalesProvider(cashierId)).valueOrNull ?? [];
  ref.watch(syncServiceProvider.select((s) => s.state.pendingCount));
  final pending = await LocalDbService.instance.getPendingSales(
    cashierId: cashierId,
  );

  final syncedIds = synced.map((s) => s.id).toSet();
  final combined = [
    ...pending.where((p) => !syncedIds.contains(p.id)),
    ...synced,
  ];
  combined.sort((a, b) => b.createdAt.compareTo(a.createdAt));
  return combined;
});

final cashiersProvider = StreamProvider<List<AppUser>>((ref) {
  return ref.watch(firestoreServiceProvider).watchCashiers();
});

final auditLogsProvider = StreamProvider<List<AuditLog>>((ref) {
  return ref.watch(firestoreServiceProvider).watchAuditLogs();
});
