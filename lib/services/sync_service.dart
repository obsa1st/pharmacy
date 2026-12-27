import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/foundation.dart';

import '../core/constants/app_constants.dart';
import '../models/sale.dart';
import 'local_db_service.dart';

class SyncState {
  final bool isOnline;
  final bool isSyncing;
  final int pendingCount;
  final String? lastError;

  const SyncState({
    this.isOnline = true,
    this.isSyncing = false,
    this.pendingCount = 0,
    this.lastError,
  });

  SyncState copyWith({
    bool? isOnline,
    bool? isSyncing,
    int? pendingCount,
    String? lastError,
  }) {
    return SyncState(
      isOnline: isOnline ?? this.isOnline,
      isSyncing: isSyncing ?? this.isSyncing,
      pendingCount: pendingCount ?? this.pendingCount,
      lastError: lastError,
    );
  }
}

/// Manages offline-first sales submission and automatic background sync.
class SyncService extends ChangeNotifier {
  final LocalDbService _localDb = LocalDbService.instance;
  final FirebaseFirestore _db = FirebaseFirestore.instance;
  final FirebaseFunctions _functions = FirebaseFunctions.instance;

  SyncState _state = const SyncState();
  SyncState get state => _state;

  StreamSubscription<List<ConnectivityResult>>? _connSub;
  bool _syncLock = false;
  bool _initialized = false;

  Future<void> init() async {
    if (_initialized) return;
    _initialized = true;
    final results = await Connectivity().checkConnectivity();
    final online = _hasConnection(results);
    final pending = await _localDb.getPendingCount();

    _state = _state.copyWith(isOnline: online, pendingCount: pending);
    notifyListeners();

    _connSub = Connectivity().onConnectivityChanged.listen((results) async {
      final nowOnline = _hasConnection(results);
      final wasOffline = !_state.isOnline;
      _state = _state.copyWith(isOnline: nowOnline);
      notifyListeners();

      if (nowOnline && (wasOffline || _state.pendingCount > 0)) {
        await syncPendingSales();
      }
    });

    if (online && pending > 0) {
      await syncPendingSales();
    }
  }

  bool _hasConnection(List<ConnectivityResult> results) {
    return results.any((r) => r != ConnectivityResult.none);
  }

  /// Submits a sale. Always writes to the local SQLite outbox first so it is
  /// never lost, then immediately attempts to sync if online.
  Future<Sale> submitSale(Sale sale) async {
    await _localDb.enqueuePendingSale(sale);
    _state = _state.copyWith(pendingCount: await _localDb.getPendingCount());
    notifyListeners();

    if (_state.isOnline) {
      final synced = await _syncSingleSale(sale);
      _state = _state.copyWith(pendingCount: await _localDb.getPendingCount());
      notifyListeners();
      if (synced) {
        return Sale(
          id: sale.id,
          receiptNumber: sale.receiptNumber,
          cashierId: sale.cashierId,
          cashierName: sale.cashierName,
          items: sale.items,
          subtotal: sale.subtotal,
          taxAmount: sale.taxAmount,
          totalAmount: sale.totalAmount,
          paymentMethod: sale.paymentMethod,
          amountTendered: sale.amountTendered,
          changeDue: sale.changeDue,
          mobileMoneyProvider: sale.mobileMoneyProvider,
          mobileMoneyRef: sale.mobileMoneyRef,
          prescription: sale.prescription,
          createdAt: sale.createdAt,
          syncStatus: SyncStatus.synced,
        );
      }
    }

    return sale; // Returned with SyncStatus.pending
  }

  Future<void> syncPendingSales() async {
    if (_syncLock || !_state.isOnline) return;
    _syncLock = true;
    _state = _state.copyWith(isSyncing: true, lastError: null);
    notifyListeners();

    try {
      final pendingList = await _localDb.getPendingSales();
      for (final sale in pendingList) {
        if (!_state.isOnline) break;
        await _syncSingleSale(sale);
      }
    } finally {
      _syncLock = false;
      _state = _state.copyWith(
        isSyncing: false,
        pendingCount: await _localDb.getPendingCount(),
      );
      notifyListeners();
    }
  }

  Future<bool> _syncSingleSale(Sale sale) async {
    try {
      await _localDb.markSaleSyncing(sale.id);

      // Prefer the server-side Cloud Function `processSale` for atomic
      // idempotent stock deduction (works even though Cashiers cannot write
      // directly to `batches` in Firestore rules).
      try {
        final callable = _functions.httpsCallable('processSale');
        await callable.call(sale.toJsonMap());
      } on FirebaseFunctionsException catch (e) {
        // If functions are not deployed yet in dev, fall back to direct
        // idempotent sale write only when error is NOT_FOUND / UNIMPLEMENTED.
        if (e.code == 'not-found' || e.code == 'unimplemented') {
          await _fallbackIdempotentWrite(sale);
        } else {
          rethrow;
        }
      }

      await _localDb.markSaleSyncedAndRemove(sale.id);
      return true;
    } catch (e) {
      await _localDb.markSaleFailed(sale.id, e.toString());
      _state = _state.copyWith(lastError: e.toString());
      return false;
    }
  }

  /// Fallback idempotent write if Cloud Functions are not deployed yet.
  Future<void> _fallbackIdempotentWrite(Sale sale) async {
    final saleRef = _db.collection(AppConstants.salesCol).doc(sale.id);
    final existing = await saleRef.get();
    if (existing.exists) return; // Idempotent: already synced!
    await saleRef.set(sale.toFirestoreMap());
  }

  @override
  void dispose() {
    _connSub?.cancel();
    super.dispose();
  }
}
