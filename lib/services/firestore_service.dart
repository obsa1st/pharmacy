import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';

import '../core/constants/app_constants.dart';
import '../models/app_settings.dart';
import '../models/app_user.dart';
import '../models/audit_log.dart';
import '../models/batch.dart';
import '../models/expense.dart';
import '../models/medicine.dart';
import '../models/purchase_order.dart';
import '../models/sale.dart';
import '../models/supplier.dart';

class FirestoreService {
  final FirebaseFirestore _db = FirebaseFirestore.instance;

  /// Combines a public collection stream with its admin-only costs stream,
  /// emitting whenever either changes (once both have delivered).
  Stream<List<T>> _withCosts<T>(
    Stream<QuerySnapshot<Map<String, dynamic>>> publicStream,
    Stream<QuerySnapshot<Map<String, dynamic>>> costsStream,
    T Function(
      QueryDocumentSnapshot<Map<String, dynamic>> doc,
      Map<String, dynamic>? costData,
    )
    build,
  ) {
    late StreamController<List<T>> controller;
    QuerySnapshot<Map<String, dynamic>>? publicSnap;
    Map<String, Map<String, dynamic>>? costs;
    StreamSubscription? publicSub;
    StreamSubscription? costsSub;

    void emit() {
      if (publicSnap == null || costs == null || controller.isClosed) return;
      controller.add(
        publicSnap!.docs.map((d) => build(d, costs![d.id])).toList(),
      );
    }

    controller = StreamController<List<T>>(
      onListen: () {
        publicSub = publicStream.listen((snap) {
          publicSnap = snap;
          emit();
        }, onError: controller.addError);
        costsSub = costsStream.listen((snap) {
          costs = {for (final d in snap.docs) d.id: d.data()};
          emit();
        }, onError: controller.addError);
      },
      onCancel: () async {
        await publicSub?.cancel();
        await costsSub?.cancel();
      },
    );
    return controller.stream;
  }

  // ---------------------------------------------------------------------------
  // App Settings
  // ---------------------------------------------------------------------------
  Stream<AppSettings> watchSettings() {
    return _db
        .collection(AppConstants.settingsCol)
        .doc(AppConstants.settingsDocId)
        .snapshots()
        .map((doc) {
          if (!doc.exists || doc.data() == null) return const AppSettings();
          return AppSettings.fromMap(doc.data()!);
        });
  }

  Future<void> saveSettings(AppSettings settings, AppUser actor) async {
    await _db
        .collection(AppConstants.settingsCol)
        .doc(AppConstants.settingsDocId)
        .set(settings.toMap(), SetOptions(merge: true));
    await logAction(
      actor: actor,
      action: 'UPDATE_SETTINGS',
      entityType: 'app_settings',
      entityId: AppConstants.settingsDocId,
      details: 'Updated pharmacy settings (${settings.pharmacyName})',
    );
  }

  // ---------------------------------------------------------------------------
  // Users (Cashiers)
  // ---------------------------------------------------------------------------
  Stream<List<AppUser>> watchCashiers() {
    return _db
        .collection(AppConstants.usersCol)
        .where('role', isEqualTo: AppConstants.roleCashier)
        .snapshots()
        .map(
          (snap) =>
              snap.docs.map((d) => AppUser.fromMap(d.data(), d.id)).toList()
                ..sort((a, b) => a.name.compareTo(b.name)),
        );
  }

  // ---------------------------------------------------------------------------
  // Medicines
  // ---------------------------------------------------------------------------
  /// Medicines for any staff member. Buying prices are merged in only
  /// when [includeCosts] is true (Admin); cashiers never receive them
  /// because `medicine_costs` is admin-only in Firestore rules.
  Stream<List<Medicine>> watchMedicines({bool includeCosts = false}) {
    final publicStream = _db
        .collection(AppConstants.medicinesCol)
        .orderBy('name')
        .snapshots();
    if (!includeCosts) {
      return publicStream.map(
        (snap) => snap.docs
            .map(
              (d) => Medicine.fromMap({...d.data()}..remove('costPrice'), d.id),
            )
            .toList(),
      );
    }
    return _withCosts<Medicine>(
      publicStream,
      _db.collection(AppConstants.medicineCostsCol).snapshots(),
      (doc, costData) => Medicine.fromMap({
        ...doc.data(),
        // Admin-only cost wins; fall back to a legacy costPrice still on
        // the public document until migration removes it.
        'costPrice':
            (costData?['costPrice'] as num?)?.toDouble() ??
            (doc.data()['costPrice'] as num?)?.toDouble() ??
            0.0,
      }, doc.id),
    );
  }

  Future<String> saveMedicine(Medicine medicine, AppUser actor) async {
    final isNew = medicine.id.isEmpty;
    final ref = isNew
        ? _db.collection(AppConstants.medicinesCol).doc()
        : _db.collection(AppConstants.medicinesCol).doc(medicine.id);

    final batchWrite = _db.batch();
    batchWrite.set(ref, {
      ...medicine.toMap(),
      // Remove any legacy buying price from the cashier-readable document.
      'costPrice': FieldValue.delete(),
    }, SetOptions(merge: true));
    batchWrite.set(_db.collection(AppConstants.medicineCostsCol).doc(ref.id), {
      'medicineId': ref.id,
      'costPrice': medicine.costPrice,
      'updatedAt': Timestamp.now(),
    });
    await batchWrite.commit();
    await logAction(
      actor: actor,
      action: isNew ? 'CREATE_MEDICINE' : 'UPDATE_MEDICINE',
      entityType: 'medicine',
      entityId: ref.id,
      details: '${medicine.name} (Price: ${medicine.sellingPrice})',
    );
    return ref.id;
  }

  Future<void> deleteMedicine(Medicine medicine, AppUser actor) async {
    // Delete the medicine's batches too, otherwise they stay behind as
    // orphaned stock in dashboards and expiry reports.
    final batches = await _db
        .collection(AppConstants.batchesCol)
        .where('medicineId', isEqualTo: medicine.id)
        .get();
    final batchWrite = _db.batch();
    for (final doc in batches.docs) {
      batchWrite.delete(doc.reference);
      batchWrite.delete(_db.collection(AppConstants.batchCostsCol).doc(doc.id));
    }
    batchWrite.delete(
      _db.collection(AppConstants.medicinesCol).doc(medicine.id),
    );
    batchWrite.delete(
      _db.collection(AppConstants.medicineCostsCol).doc(medicine.id),
    );
    await batchWrite.commit();
    await logAction(
      actor: actor,
      action: 'DELETE_MEDICINE',
      entityType: 'medicine',
      entityId: medicine.id,
      details: 'Deleted medicine ${medicine.name}',
    );
  }

  // ---------------------------------------------------------------------------
  // Batches
  // ---------------------------------------------------------------------------
  /// Batches for any staff member; buying prices merged in for Admin
  /// only, exactly like [watchMedicines].
  Stream<List<MedicineBatch>> watchAllBatches({bool includeCosts = false}) {
    final publicStream = _db
        .collection(AppConstants.batchesCol)
        .orderBy('expiryDate')
        .snapshots();
    if (!includeCosts) {
      return publicStream.map(
        (snap) => snap.docs
            .map(
              (d) => MedicineBatch.fromMap(
                {...d.data()}..remove('costPrice'),
                d.id,
              ),
            )
            .toList(),
      );
    }
    return _withCosts<MedicineBatch>(
      publicStream,
      _db.collection(AppConstants.batchCostsCol).snapshots(),
      (doc, costData) => MedicineBatch.fromMap({
        ...doc.data(),
        'costPrice':
            (costData?['costPrice'] as num?)?.toDouble() ??
            (doc.data()['costPrice'] as num?)?.toDouble() ??
            0.0,
      }, doc.id),
    );
  }

  Future<void> saveBatch(MedicineBatch batch, AppUser actor) async {
    final isNew = batch.id.isEmpty;
    final ref = isNew
        ? _db.collection(AppConstants.batchesCol).doc()
        : _db.collection(AppConstants.batchesCol).doc(batch.id);
    final batchWrite = _db.batch();
    batchWrite.set(ref, {
      ...batch.toMap(),
      'costPrice': FieldValue.delete(),
    }, SetOptions(merge: true));
    batchWrite.set(_db.collection(AppConstants.batchCostsCol).doc(ref.id), {
      'batchId': ref.id,
      'medicineId': batch.medicineId,
      'costPrice': batch.costPrice,
      'updatedAt': Timestamp.now(),
    });
    await batchWrite.commit();
    await logAction(
      actor: actor,
      action: isNew ? 'ADD_BATCH' : 'UPDATE_BATCH',
      entityType: 'batch',
      entityId: ref.id,
      details: 'Batch ${batch.batchNumber}, Qty: ${batch.quantity}',
    );
  }

  Future<void> deleteBatch(MedicineBatch batch, AppUser actor) async {
    final batchWrite = _db.batch();
    batchWrite.delete(_db.collection(AppConstants.batchesCol).doc(batch.id));
    batchWrite.delete(_db.collection(AppConstants.batchCostsCol).doc(batch.id));
    await batchWrite.commit();
    await logAction(
      actor: actor,
      action: 'DELETE_BATCH',
      entityType: 'batch',
      entityId: batch.id,
      details: 'Deleted batch ${batch.batchNumber}',
    );
  }

  // ---------------------------------------------------------------------------
  // Suppliers & Purchase Orders
  // ---------------------------------------------------------------------------
  Stream<List<Supplier>> watchSuppliers() {
    return _db
        .collection(AppConstants.suppliersCol)
        .orderBy('name')
        .snapshots()
        .map(
          (snap) =>
              snap.docs.map((d) => Supplier.fromMap(d.data(), d.id)).toList(),
        );
  }

  Future<void> saveSupplier(Supplier supplier, AppUser actor) async {
    final isNew = supplier.id.isEmpty;
    final ref = isNew
        ? _db.collection(AppConstants.suppliersCol).doc()
        : _db.collection(AppConstants.suppliersCol).doc(supplier.id);
    await ref.set(supplier.toMap(), SetOptions(merge: true));
    await logAction(
      actor: actor,
      action: isNew ? 'CREATE_SUPPLIER' : 'UPDATE_SUPPLIER',
      entityType: 'supplier',
      entityId: ref.id,
      details: supplier.name,
    );
  }

  Stream<List<PurchaseOrder>> watchPurchaseOrders() {
    return _db
        .collection(AppConstants.purchaseOrdersCol)
        .orderBy('createdAt', descending: true)
        .snapshots()
        .map(
          (snap) => snap.docs
              .map((d) => PurchaseOrder.fromMap(d.data(), d.id))
              .toList(),
        );
  }

  Future<void> createPurchaseOrder(PurchaseOrder po, AppUser actor) async {
    final ref = _db.collection(AppConstants.purchaseOrdersCol).doc();
    await ref.set(po.toMap());
    await logAction(
      actor: actor,
      action: 'CREATE_PURCHASE_ORDER',
      entityType: 'purchase_order',
      entityId: ref.id,
      details: 'PO ${po.poNumber} for ${po.supplierName}',
    );
  }

  /// Marks a Purchase Order as received and atomically creates batches for all
  /// its line items.
  Future<void> receivePurchaseOrder(PurchaseOrder po, AppUser actor) async {
    if (po.status == 'received') return;

    final batchWrite = _db.batch();
    final poRef = _db.collection(AppConstants.purchaseOrdersCol).doc(po.id);
    batchWrite.update(poRef, {
      'status': 'received',
      'receivedAt': Timestamp.now(),
    });

    for (final item in po.items) {
      final batchRef = _db.collection(AppConstants.batchesCol).doc();
      batchWrite.set(batchRef, {
        'medicineId': item.medicineId,
        'batchNumber': item.batchNumber,
        // By-strip medicines are bought in boxes but stocked/sold in
        // strips, so convert quantity and cost to strips here.
        'quantity': item.stockQuantity,
        'expiryDate': Timestamp.fromDate(item.expiryDate),
        'supplierId': po.supplierId,
        'boughtFrom': po.supplierName,
        'receivedAt': Timestamp.now(),
      });
      // Buying price goes to the admin-only collection, never the
      // cashier-readable batch document.
      batchWrite.set(
        _db.collection(AppConstants.batchCostsCol).doc(batchRef.id),
        {
          'batchId': batchRef.id,
          'medicineId': item.medicineId,
          'costPrice': item.stockUnitCost,
          'updatedAt': Timestamp.now(),
        },
      );
    }

    await batchWrite.commit();
    await logAction(
      actor: actor,
      action: 'RECEIVE_PURCHASE_ORDER',
      entityType: 'purchase_order',
      entityId: po.id,
      details: 'Received PO ${po.poNumber} (${po.items.length} batches added)',
    );
  }

  // ---------------------------------------------------------------------------
  // Expenses (admin only: rent, salary, electricity, ...)
  // ---------------------------------------------------------------------------
  Stream<List<Expense>> watchExpenses() {
    return _db
        .collection(AppConstants.expensesCol)
        .orderBy('date', descending: true)
        .snapshots()
        .map(
          (snap) =>
              snap.docs.map((d) => Expense.fromMap(d.data(), d.id)).toList(),
        );
  }

  Future<void> saveExpense(Expense expense, AppUser actor) async {
    final col = _db.collection(AppConstants.expensesCol);
    final ref = expense.id.isEmpty ? col.doc() : col.doc(expense.id);
    await ref.set(expense.toMap());
    await logAction(
      actor: actor,
      action: expense.id.isEmpty ? 'CREATE_EXPENSE' : 'UPDATE_EXPENSE',
      entityType: 'expense',
      entityId: ref.id,
      details: '${expense.category}: ${expense.amount}',
    );
  }

  Future<void> deleteExpense(Expense expense, AppUser actor) async {
    await _db.collection(AppConstants.expensesCol).doc(expense.id).delete();
    await logAction(
      actor: actor,
      action: 'DELETE_EXPENSE',
      entityType: 'expense',
      entityId: expense.id,
      details: '${expense.category}: ${expense.amount}',
    );
  }

  // ---------------------------------------------------------------------------
  // Sales
  // ---------------------------------------------------------------------------
  /// All sales (Admin screens). Item buying prices are merged in from
  /// the admin-only `sale_costs` collection when [includeCosts] is true,
  /// so profit reports keep working without exposing costs to cashiers.
  Stream<List<Sale>> watchAllSales({
    int limit = 200,
    bool includeCosts = false,
  }) {
    final publicStream = _db
        .collection(AppConstants.salesCol)
        .orderBy('createdAt', descending: true)
        .limit(limit)
        .snapshots();
    if (!includeCosts) {
      return publicStream.map(
        (snap) => snap.docs.map((d) => _saleWithoutCosts(d)).toList(),
      );
    }
    return _withCosts<Sale>(
      publicStream,
      // Same window as the sales query; streaming every sale cost ever
      // recorded gets slower with every sale.
      _db
          .collection(AppConstants.saleCostsCol)
          .orderBy('createdAt', descending: true)
          .limit(limit)
          .snapshots(),
      (doc, costData) {
        final data = {...doc.data()};
        final costItems = (costData?['items'] as List<dynamic>? ?? [])
            .map((e) => Map<String, dynamic>.from(e as Map))
            .toList();
        final items = (data['items'] as List<dynamic>? ?? []).map((e) {
          final item = Map<String, dynamic>.from(e as Map);
          // Match by batch; fall back to a legacy costPrice on the item.
          final match = costItems.where(
            (c) =>
                c['batchId'] == item['batchId'] &&
                c['medicineId'] == item['medicineId'],
          );
          item['costPrice'] = match.isNotEmpty
              ? (match.first['costPrice'] as num?)?.toDouble() ?? 0.0
              : (item['costPrice'] as num?)?.toDouble() ?? 0.0;
          return item;
        }).toList();
        data['items'] = items;
        return Sale.fromMap(data, doc.id);
      },
    );
  }

  Sale _saleWithoutCosts(QueryDocumentSnapshot<Map<String, dynamic>> doc) {
    final data = {...doc.data()};
    data['items'] = (data['items'] as List<dynamic>? ?? []).map((e) {
      return Map<String, dynamic>.from(e as Map)..remove('costPrice');
    }).toList();
    return Sale.fromMap(data, doc.id);
  }

  Stream<List<Sale>> watchCashierSales(String cashierId) {
    return _db
        .collection(AppConstants.salesCol)
        .where('cashierId', isEqualTo: cashierId)
        .orderBy('createdAt', descending: true)
        .limit(100)
        .snapshots()
        .map((snap) => snap.docs.map((d) => _saleWithoutCosts(d)).toList());
  }

  // ---------------------------------------------------------------------------
  // Buying-price migration (Admin only)
  // ---------------------------------------------------------------------------

  /// Moves any legacy `costPrice` still sitting in cashier-readable
  /// documents (medicines, batches, sale items) into the admin-only cost
  /// collections and deletes it from the public document. Also backfills
  /// `sale_costs` for sales synced without the Cloud Function, using the
  /// batch buying price. Safe to run repeatedly; returns how many public
  /// documents were cleaned. Called when Admin opens the app.
  Future<int> migrateLegacyCosts() async {
    var cleaned = 0;

    Future<void> moveCosts(
      String publicCol,
      String costsCol,
      String idField,
    ) async {
      // Only documents still carrying a legacy buying price. After the
      // first cleanup this returns nothing, so opening the app as Admin
      // no longer re-reads every medicine/batch document.
      final snap = await _db
          .collection(publicCol)
          .where('costPrice', isGreaterThanOrEqualTo: 0)
          .get();
      if (snap.docs.isEmpty) return;
      final existingCosts = await _db.collection(costsCol).get();
      final haveCost = existingCosts.docs.map((d) => d.id).toSet();
      var batchWrite = _db.batch();
      var ops = 0;
      Future<void> flush() async {
        if (ops == 0) return;
        await batchWrite.commit();
        batchWrite = _db.batch();
        ops = 0;
      }

      for (final doc in snap.docs) {
        final legacy = (doc.data()['costPrice'] as num?)?.toDouble();
        if (legacy == null) continue;
        if (!haveCost.contains(doc.id)) {
          batchWrite.set(_db.collection(costsCol).doc(doc.id), {
            idField: doc.id,
            if (doc.data()['medicineId'] != null)
              'medicineId': doc.data()['medicineId'],
            'costPrice': legacy,
            'updatedAt': Timestamp.now(),
          });
          ops++;
        }
        batchWrite.update(doc.reference, {'costPrice': FieldValue.delete()});
        ops++;
        cleaned++;
        if (ops >= 400) await flush();
      }
      await flush();
    }

    await moveCosts(
      AppConstants.medicinesCol,
      AppConstants.medicineCostsCol,
      'medicineId',
    );
    await moveCosts(
      AppConstants.batchesCol,
      AppConstants.batchCostsCol,
      'batchId',
    );

    // Sales: strip legacy item costs into sale_costs, and backfill
    // sale_costs for sales that have none (fallback sync without the
    // Cloud Function) from the batch buying price. Two cheap count
    // queries first: when every sale already has a cost record there
    // is nothing to do, so skip reading every sale on each Admin open.
    final counts = await Future.wait([
      _db.collection(AppConstants.salesCol).count().get(),
      _db.collection(AppConstants.saleCostsCol).count().get(),
    ]);
    if ((counts[1].count ?? 0) >= (counts[0].count ?? 0)) {
      return cleaned;
    }
    final batchCostsSnap = await _db
        .collection(AppConstants.batchCostsCol)
        .get();
    final batchCostById = {
      for (final d in batchCostsSnap.docs)
        d.id: (d.data()['costPrice'] as num?)?.toDouble() ?? 0.0,
    };
    final saleCostsSnap = await _db.collection(AppConstants.saleCostsCol).get();
    final haveSaleCost = saleCostsSnap.docs.map((d) => d.id).toSet();
    final salesSnap = await _db.collection(AppConstants.salesCol).get();

    var batchWrite = _db.batch();
    var ops = 0;
    Future<void> flushSales() async {
      if (ops == 0) return;
      await batchWrite.commit();
      batchWrite = _db.batch();
      ops = 0;
    }

    for (final doc in salesSnap.docs) {
      final rawItems = (doc.data()['items'] as List<dynamic>? ?? [])
          .map((e) => Map<String, dynamic>.from(e as Map))
          .toList();
      final hasLegacyCost = rawItems.any((i) => i.containsKey('costPrice'));
      if (!hasLegacyCost && haveSaleCost.contains(doc.id)) continue;

      if (!haveSaleCost.contains(doc.id)) {
        final costItems = rawItems.map((item) {
          // New by-strip sales count quantity in tablets, so their cost
          // is per tablet; legacy sales already carry per-strip cost.
          final tps = (item['tabletsPerStrip'] as num?)?.toInt() ?? 0;
          final batchCost = batchCostById[item['batchId']] ?? 0.0;
          final cost =
              (item['costPrice'] as num?)?.toDouble() ??
              (item['soldByStrip'] == true && tps > 0
                  ? batchCost / tps
                  : batchCost);
          return {
            'medicineId': item['medicineId'],
            'batchId': item['batchId'],
            'quantity': item['quantity'],
            'costPrice': cost,
          };
        }).toList();
        batchWrite.set(_db.collection(AppConstants.saleCostsCol).doc(doc.id), {
          'saleId': doc.id,
          'cashierId': doc.data()['cashierId'],
          'items': costItems,
          'totalCost': costItems.fold<double>(
            0.0,
            (total, i) =>
                total +
                (i['costPrice'] as double) *
                    ((i['quantity'] as num?)?.toDouble() ?? 0),
          ),
          'createdAt': doc.data()['createdAt'] ?? Timestamp.now(),
        });
        ops++;
      }
      if (hasLegacyCost) {
        batchWrite.update(doc.reference, {
          'items': rawItems.map((i) => {...i}..remove('costPrice')).toList(),
        });
        ops++;
        cleaned++;
      }
      if (ops >= 400) await flushSales();
    }
    await flushSales();
    return cleaned;
  }

  // ---------------------------------------------------------------------------
  // Audit Logs
  // ---------------------------------------------------------------------------
  Stream<List<AuditLog>> watchAuditLogs({int limit = 150}) {
    return _db
        .collection(AppConstants.auditLogsCol)
        .orderBy('createdAt', descending: true)
        .limit(limit)
        .snapshots()
        .map(
          (snap) =>
              snap.docs.map((d) => AuditLog.fromMap(d.data(), d.id)).toList(),
        );
  }

  Future<void> logAction({
    required AppUser actor,
    required String action,
    required String entityType,
    required String entityId,
    required String details,
  }) async {
    await _db.collection(AppConstants.auditLogsCol).add({
      'actorId': actor.uid,
      'actorName': actor.name,
      'actorRole': actor.role,
      'action': action,
      'entityType': entityType,
      'entityId': entityId,
      'details': details,
      'createdAt': Timestamp.now(),
    });
  }
}
