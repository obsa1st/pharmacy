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
  Stream<List<Medicine>> watchMedicines() {
    return _db
        .collection(AppConstants.medicinesCol)
        .orderBy('name')
        .snapshots()
        .map(
          (snap) =>
              snap.docs.map((d) => Medicine.fromMap(d.data(), d.id)).toList(),
        );
  }

  Future<String> saveMedicine(Medicine medicine, AppUser actor) async {
    final isNew = medicine.id.isEmpty;
    final ref = isNew
        ? _db.collection(AppConstants.medicinesCol).doc()
        : _db.collection(AppConstants.medicinesCol).doc(medicine.id);

    await ref.set(medicine.toMap(), SetOptions(merge: true));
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
    }
    batchWrite.delete(
      _db.collection(AppConstants.medicinesCol).doc(medicine.id),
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
  Stream<List<MedicineBatch>> watchAllBatches() {
    return _db
        .collection(AppConstants.batchesCol)
        .orderBy('expiryDate')
        .snapshots()
        .map(
          (snap) => snap.docs
              .map((d) => MedicineBatch.fromMap(d.data(), d.id))
              .toList(),
        );
  }

  Future<void> saveBatch(MedicineBatch batch, AppUser actor) async {
    final isNew = batch.id.isEmpty;
    final ref = isNew
        ? _db.collection(AppConstants.batchesCol).doc()
        : _db.collection(AppConstants.batchesCol).doc(batch.id);
    await ref.set(batch.toMap(), SetOptions(merge: true));
    await logAction(
      actor: actor,
      action: isNew ? 'ADD_BATCH' : 'UPDATE_BATCH',
      entityType: 'batch',
      entityId: ref.id,
      details: 'Batch ${batch.batchNumber}, Qty: ${batch.quantity}',
    );
  }

  Future<void> deleteBatch(MedicineBatch batch, AppUser actor) async {
    await _db.collection(AppConstants.batchesCol).doc(batch.id).delete();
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
        'costPrice': item.stockUnitCost,
        'supplierId': po.supplierId,
        'boughtFrom': po.supplierName,
        'receivedAt': Timestamp.now(),
      });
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
  Stream<List<Sale>> watchAllSales({int limit = 200}) {
    return _db
        .collection(AppConstants.salesCol)
        .orderBy('createdAt', descending: true)
        .limit(limit)
        .snapshots()
        .map(
          (snap) => snap.docs.map((d) => Sale.fromMap(d.data(), d.id)).toList(),
        );
  }

  Stream<List<Sale>> watchCashierSales(String cashierId) {
    return _db
        .collection(AppConstants.salesCol)
        .where('cashierId', isEqualTo: cashierId)
        .orderBy('createdAt', descending: true)
        .limit(100)
        .snapshots()
        .map(
          (snap) => snap.docs.map((d) => Sale.fromMap(d.data(), d.id)).toList(),
        );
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
