import * as admin from 'firebase-admin';
import { onCall, HttpsError } from 'firebase-functions/v2/https';
import { onSchedule } from 'firebase-functions/v2/scheduler';

admin.initializeApp();
const db = admin.firestore();

/**
 * Helper to verify caller is an active Admin in Firestore.
 */
async function assertAdmin(uid: string | undefined): Promise<admin.firestore.DocumentData> {
  if (!uid) {
    throw new HttpsError('unauthenticated', 'Authentication required.');
  }
  const userSnap = await db.collection('users').doc(uid).get();
  const userData = userSnap.data();
  if (!userSnap.exists || !userData || userData.role !== 'admin' || !userData.isActive) {
    throw new HttpsError('permission-denied', 'Admin privileges required.');
  }
  return userData;
}

/**
 * Admin-only callable to create a new Cashier account in Firebase Auth
 * and Firestore without signing the Admin out on the mobile app.
 */
export const createCashierUser = onCall(async (request) => {
  const adminData = await assertAdmin(request.auth?.uid);

  const { name, email, password } = request.data as {
    name?: string;
    email?: string;
    password?: string;
  };

  if (!name || !email || !password || password.length < 6) {
    throw new HttpsError(
      'invalid-argument',
      'Name, valid email, and password (min 6 chars) are required.',
    );
  }

  const userRecord = await admin.auth().createUser({
    email: email.trim(),
    password,
    displayName: name.trim(),
  });

  await admin.auth().setCustomUserClaims(userRecord.uid, { role: 'cashier' });

  await db.collection('users').doc(userRecord.uid).set({
    name: name.trim(),
    email: email.trim(),
    role: 'cashier',
    isActive: true,
    createdAt: admin.firestore.FieldValue.serverTimestamp(),
  });

  await db.collection('audit_logs').add({
    actorId: request.auth!.uid,
    actorName: adminData.name || 'Admin',
    actorRole: 'admin',
    action: 'CREATE_CASHIER',
    entityType: 'user',
    entityId: userRecord.uid,
    details: `Created cashier account ${name} (${email})`,
    createdAt: admin.firestore.FieldValue.serverTimestamp(),
  });

  return { uid: userRecord.uid };
});

/**
 * Admin-only callable to fully delete a Cashier account: removes the
 * Firebase Auth login and the Firestore profile. Past sales are kept
 * (they store the cashier name), so reports stay correct.
 */
export const deleteCashierUser = onCall(async (request) => {
  const adminData = await assertAdmin(request.auth?.uid);
  const { uid } = request.data as { uid?: string };
  if (!uid) {
    throw new HttpsError('invalid-argument', 'Cashier uid is required.');
  }
  if (uid === request.auth!.uid) {
    throw new HttpsError('failed-precondition', 'You cannot delete yourself.');
  }
  const targetSnap = await db.collection('users').doc(uid).get();
  const target = targetSnap.data();
  if (!targetSnap.exists || !target || target.role !== 'cashier') {
    throw new HttpsError('not-found', 'Cashier account not found.');
  }

  try {
    await admin.auth().deleteUser(uid);
  } catch (e) {
    const code = (e as { code?: string }).code;
    if (code !== 'auth/user-not-found') throw e;
  }
  await db.collection('users').doc(uid).delete();
  await db.collection('audit_logs').add({
    actorId: request.auth!.uid,
    actorName: adminData.name || 'Admin',
    actorRole: 'admin',
    action: 'DELETE_CASHIER',
    entityType: 'user',
    entityId: uid,
    details: `Deleted cashier account ${target.name || ''} (${target.email || ''})`,
    createdAt: admin.firestore.FieldValue.serverTimestamp(),
  });

  return { uid };
});

/**
 * Idempotent sale processor for online & offline-synced sales.
 *
 * Guarantees:
 * - Never creates duplicate sales (uses client-generated `saleId` as doc ID).
 * - Atomically decrements batch quantities inside a Firestore transaction.
 * - Flags `stockDiscrepancy: true` if concurrent offline sales caused batch
 *   quantity to go below 0, and clamps batch stock to 0.
 * - Sends an FCM push alert to `admin_alerts` if any sold medicine hits
 *   low stock.
 */
export const processSale = onCall(async (request) => {
  const uid = request.auth?.uid;
  if (!uid) {
    throw new HttpsError('unauthenticated', 'Authentication required.');
  }

  const callerSnap = await db.collection('users').doc(uid).get();
  const caller = callerSnap.data();
  if (!callerSnap.exists || !caller || !caller.isActive) {
    throw new HttpsError('permission-denied', 'Account is disabled or missing.');
  }

  const sale = request.data as Record<string, any>;
  const saleId = sale.id as string;
  if (!saleId || !Array.isArray(sale.items) || sale.items.length === 0) {
    throw new HttpsError('invalid-argument', 'Valid sale ID and items are required.');
  }

  // Cashiers can only submit sales for themselves
  if (caller.role === 'cashier' && sale.cashierId !== uid) {
    throw new HttpsError('permission-denied', 'Cannot submit sales for another user.');
  }

  const saleRef = db.collection('sales').doc(saleId);
  const lowStockMedicineIds = new Set<string>();

  const saleCostRef = db.collection('sale_costs').doc(saleId);

  const result = await db.runTransaction(async (txn) => {
    const existingSale = await txn.get(saleRef);
    if (existingSale.exists) {
      // Idempotency: already processed in an earlier sync attempt.
      // Still clean up a legacy sale whose items carry buying prices
      // cashiers could read: move them to admin-only sale_costs.
      const existingCost = await txn.get(saleCostRef);
      const existingItems = (existingSale.data()?.items || []) as any[];
      if (existingItems.some((i) => 'costPrice' in i)) {
        if (!existingCost.exists) {
          txn.set(saleCostRef, {
            saleId,
            cashierId: existingSale.data()?.cashierId || sale.cashierId,
            items: existingItems.map((i) => ({
              medicineId: i.medicineId,
              batchId: i.batchId,
              quantity: i.quantity,
              costPrice: Number(i.costPrice || 0),
            })),
            totalCost: existingItems.reduce(
              (sum, i) => sum + Number(i.costPrice || 0) * Number(i.quantity || 0),
              0,
            ),
            createdAt: existingSale.data()?.createdAt ||
              admin.firestore.FieldValue.serverTimestamp(),
          });
        }
        txn.update(saleRef, {
          items: existingItems.map(({ costPrice, ...rest }) => rest),
        });
      }
      return { alreadySynced: true, stockDiscrepancy: false };
    }

    let stockDiscrepancy = false;

    // Aggregate quantities per batch first: if the same batch appears on
    // multiple sale lines, updating it once per line from the same snapshot
    // would overwrite the earlier deduction and under-decrement stock.
    const qtyByBatch = new Map<string, number>();
    // By-strip sales count quantity in tablets; tabletsPerStrip lets the
    // server convert back to whole strips + opened-strip remainder.
    const tabletsPerStripByBatch = new Map<string, number>();
    for (const item of sale.items) {
      const batchId = item.batchId as string;
      const qtySold = Number(item.quantity);
      if (!batchId || !Number.isInteger(qtySold) || qtySold <= 0) {
        throw new HttpsError(
          'invalid-argument',
          'Each sale item needs a batchId and a positive integer quantity.',
        );
      }
      qtyByBatch.set(batchId, (qtyByBatch.get(batchId) || 0) + qtySold);
      if (item.soldByStrip && Number(item.tabletsPerStrip) > 0) {
        tabletsPerStripByBatch.set(batchId, Number(item.tabletsPerStrip));
      }
      if (item.medicineId) {
        lowStockMedicineIds.add(item.medicineId as string);
      }
    }

    // Firestore transactions require all reads before any writes.
    const batchSnapshots = new Map<string, admin.firestore.DocumentSnapshot>();
    const batchCostSnapshots = new Map<string, admin.firestore.DocumentSnapshot>();
    for (const batchId of qtyByBatch.keys()) {
      batchSnapshots.set(
        batchId,
        await txn.get(db.collection('batches').doc(batchId)),
      );
      // Buying prices are admin-only; the server reads them here so the
      // cashier's device never has to know (or send) what stock cost.
      batchCostSnapshots.set(
        batchId,
        await txn.get(db.collection('batch_costs').doc(batchId)),
      );
    }

    const costByBatch = new Map<string, number>();
    for (const [batchId, qtySold] of qtyByBatch) {
      const bSnap = batchSnapshots.get(batchId);
      const costSnap = batchCostSnapshots.get(batchId);
      const legacyCost = Number(bSnap?.data()?.costPrice || 0);
      const batchCostPerStrip = costSnap?.exists
        ? Number(costSnap.data()?.costPrice || 0)
        : legacyCost;
      const tps = tabletsPerStripByBatch.get(batchId) || 0;
      // Sale quantity is tablets for by-strip sales, so the recorded
      // cost is per tablet; whole-strip legacy sales keep per-strip.
      costByBatch.set(batchId, tps > 0 ? batchCostPerStrip / tps : batchCostPerStrip);

      if (bSnap && bSnap.exists) {
        const currentQty = Number(bSnap.data()?.quantity || 0);
        const batchUpdate: Record<string, any> = {};
        if (tps > 0) {
          const available =
            currentQty * tps + Number(bSnap.data()?.openTablets || 0);
          const remaining = available - qtySold;
          if (remaining < 0) {
            stockDiscrepancy = true;
          }
          const clamped = Math.max(0, remaining);
          batchUpdate.quantity = Math.floor(clamped / tps);
          batchUpdate.openTablets = clamped % tps;
        } else {
          const newQty = currentQty - qtySold;
          if (newQty < 0) {
            stockDiscrepancy = true;
          }
          batchUpdate.quantity = Math.max(0, newQty);
        }
        // Clean a legacy buying price off the cashier-readable batch
        // document, preserving it in admin-only batch_costs.
        if ('costPrice' in (bSnap.data() || {})) {
          batchUpdate.costPrice = admin.firestore.FieldValue.delete();
          if (!costSnap?.exists) {
            txn.set(db.collection('batch_costs').doc(batchId), {
              batchId,
              medicineId: bSnap.data()?.medicineId,
              costPrice: legacyCost,
              updatedAt: admin.firestore.FieldValue.serverTimestamp(),
            });
          }
        }
        txn.update(bSnap.ref, batchUpdate);
      } else {
        stockDiscrepancy = true;
      }
    }

    // The sale document itself carries no buying prices (cashiers can
    // read their own sales); costs go to admin-only sale_costs.
    const cleanItems = (sale.items as any[]).map(
      ({ costPrice, ...rest }) => rest,
    );
    txn.set(saleRef, {
      ...sale,
      items: cleanItems,
      createdAt: sale.createdAt
        ? admin.firestore.Timestamp.fromDate(new Date(sale.createdAt))
        : admin.firestore.FieldValue.serverTimestamp(),
      syncStatus: 'synced',
      stockDiscrepancy,
    });
    txn.set(saleCostRef, {
      saleId,
      cashierId: sale.cashierId,
      items: (sale.items as any[]).map((i) => ({
        medicineId: i.medicineId,
        batchId: i.batchId,
        quantity: i.quantity,
        costPrice: costByBatch.get(i.batchId) || 0,
      })),
      totalCost: (sale.items as any[]).reduce(
        (sum, i) =>
          sum + (costByBatch.get(i.batchId) || 0) * Number(i.quantity || 0),
        0,
      ),
      createdAt: sale.createdAt
        ? admin.firestore.Timestamp.fromDate(new Date(sale.createdAt))
        : admin.firestore.FieldValue.serverTimestamp(),
    });

    const auditRef = db.collection('audit_logs').doc();
    txn.set(auditRef, {
      actorId: uid,
      actorName: caller.name || sale.cashierName || 'Cashier',
      actorRole: caller.role || 'cashier',
      action: 'COMPLETE_SALE',
      entityType: 'sale',
      entityId: saleId,
      details: `Receipt ${sale.receiptNumber} • Total ${sale.totalAmount}${
        stockDiscrepancy ? ' [STOCK DISCREPANCY]' : ''
      }`,
      createdAt: admin.firestore.FieldValue.serverTimestamp(),
    });

    return { alreadySynced: false, stockDiscrepancy };
  });

  // Check if any sold medicine is now low on stock and notify Admin
  if (!result.alreadySynced && lowStockMedicineIds.size > 0) {
    await checkAndNotifyLowStockForMedicines(Array.from(lowStockMedicineIds));
  }

  return result;
});

async function checkAndNotifyLowStockForMedicines(medicineIds: string[]) {
  const alerts: string[] = [];

  for (const medId of medicineIds) {
    const medSnap = await db.collection('medicines').doc(medId).get();
    if (!medSnap.exists) continue;
    const med = medSnap.data()!;
    const threshold = Number(med.lowStockThreshold ?? 10);

    const batchesSnap = await db
      .collection('batches')
      .where('medicineId', '==', medId)
      .get();

    // Expired stock cannot be sold, so it must not mask a low-stock alert.
    // Expiry dates are calendar dates; allow a day of grace for timezones.
    const expiredBefore = Date.now() - 86400 * 1000;
    const totalStock = batchesSnap.docs.reduce((sum, doc) => {
      const data = doc.data();
      const exp: Date | undefined = data.expiryDate?.toDate?.();
      if (exp && exp.getTime() < expiredBefore) return sum;
      return sum + Number(data.quantity || 0);
    }, 0);

    if (totalStock <= threshold) {
      alerts.push(`${med.name} (${totalStock} left)`);
    }
  }

  if (alerts.length > 0) {
    await admin.messaging().send({
      topic: 'admin_alerts',
      notification: {
        title: 'Low Stock Alert',
        body: alerts.slice(0, 3).join(', ') + (alerts.length > 3 ? '...' : ''),
      },
    });
  }
}

/**
 * Scheduled daily check (every day at 08:00 UTC) for low-stock and
 * near-expiry medicines. Sends push notifications to `admin_alerts`.
 */
export const dailyStockAndExpiryCheck = onSchedule('0 8 * * *', async () => {
  const settingsSnap = await db
    .collection('app_settings')
    .doc('pharmacy_config')
    .get();
  const expiryAlertDays = Number(settingsSnap.data()?.expiryAlertDays ?? 30);

  const [medsSnap, batchesSnap] = await Promise.all([
    db.collection('medicines').get(),
    db.collection('batches').get(),
  ]);

  const now = new Date();
  const cutoff = new Date(now.getTime() + expiryAlertDays * 86400 * 1000);

  const stockByMed = new Map<string, number>();
  let expiringCount = 0;

  for (const bDoc of batchesSnap.docs) {
    const b = bDoc.data();
    const qty = Number(b.quantity || 0);
    const medId = b.medicineId as string;
    const exp: Date | undefined = b.expiryDate?.toDate?.();

    // Expired stock cannot be sold; don't count it towards low-stock.
    const isExpired = exp != null && exp.getTime() < now.getTime() - 86400 * 1000;
    if (!isExpired) {
      stockByMed.set(medId, (stockByMed.get(medId) || 0) + qty);
    }

    if (qty > 0 && exp && exp <= cutoff) {
      expiringCount++;
    }
  }

  let lowStockCount = 0;
  for (const mDoc of medsSnap.docs) {
    const m = mDoc.data();
    const threshold = Number(m.lowStockThreshold ?? 10);
    const total = stockByMed.get(mDoc.id) || 0;
    if (total <= threshold) {
      lowStockCount++;
    }
  }

  if (lowStockCount > 0 || expiringCount > 0) {
    await admin.messaging().send({
      topic: 'admin_alerts',
      notification: {
        title: 'Daily Pharmacy Inventory Alert',
        body: `${lowStockCount} low-stock item(s), ${expiringCount} expiring/expired batch(es).`,
      },
    });
  }
});
