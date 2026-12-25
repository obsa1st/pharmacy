import 'dart:convert';
import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';
import '../models/sale.dart';

/// Local SQLite database for offline-first sales outbox and optimistic
/// stock reservations.
///
/// Why we use a separate outbox instead of relying only on Firestore's cache:
/// Firestore `runTransaction` fails when offline. By storing offline sales in
/// SQLite with a client-generated UUID (`sale.id`) and tracking local
/// reservations per batch, we:
/// 1. Prevent overselling the same batch while offline.
/// 2. Guarantee zero duplicate sales when syncing (via idempotent `sale.id`).
/// 3. Avoid overwriting concurrent stock updates from other devices.
class LocalDbService {
  LocalDbService._();
  static final LocalDbService instance = LocalDbService._();

  Database? _db;

  Future<Database> get database async {
    if (_db != null) return _db!;
    final dbPath = await getDatabasesPath();
    final fullPath = p.join(dbPath, 'pharmacy_offline.db');
    _db = await openDatabase(
      fullPath,
      version: 1,
      onCreate: (db, version) async {
        await db.execute('''
          CREATE TABLE pending_sales (
            id TEXT PRIMARY KEY,
            cashier_id TEXT NOT NULL,
            payload_json TEXT NOT NULL,
            status TEXT NOT NULL,
            error_message TEXT,
            created_at TEXT NOT NULL
          )
        ''');

        await db.execute('''
          CREATE TABLE local_stock_reservations (
            sale_id TEXT NOT NULL,
            batch_id TEXT NOT NULL,
            quantity INTEGER NOT NULL,
            PRIMARY KEY (sale_id, batch_id)
          )
        ''');
      },
    );
    return _db!;
  }

  /// Enqueues a sale locally and reserves its batch quantities in SQLite.
  Future<void> enqueuePendingSale(Sale sale) async {
    final db = await database;
    await db.transaction((txn) async {
      await txn.insert(
        'pending_sales',
        {
          'id': sale.id,
          'cashier_id': sale.cashierId,
          'payload_json': jsonEncode(sale.toJsonMap()),
          'status': SyncStatus.pending.name,
          'error_message': null,
          'created_at': sale.createdAt.toIso8601String(),
        },
        conflictAlgorithm: ConflictAlgorithm.ignore,
      );

      for (final item in sale.items) {
        await txn.insert(
          'local_stock_reservations',
          {
            'sale_id': sale.id,
            'batch_id': item.batchId,
            'quantity': item.quantity,
          },
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }
    });
  }

  Future<List<Sale>> getPendingSales({String? cashierId}) async {
    final db = await database;
    final rows = await db.query(
      'pending_sales',
      where: cashierId != null ? 'cashier_id = ?' : null,
      whereArgs: cashierId != null ? [cashierId] : null,
      orderBy: 'created_at ASC',
    );
    return rows.map((row) {
      final map = jsonDecode(row['payload_json'] as String) as Map<String, dynamic>;
      map['syncStatus'] = row['status'] as String;
      return Sale.fromMap(map, row['id'] as String);
    }).toList();
  }

  Future<int> getPendingCount() async {
    final db = await database;
    final result = await db.rawQuery(
      "SELECT COUNT(*) as cnt FROM pending_sales WHERE status != 'synced'",
    );
    return Sqflite.firstIntValue(result) ?? 0;
  }

  /// Returns total locally reserved (unsynced) quantity per batchId.
  Future<Map<String, int>> getReservedQuantitiesByBatch() async {
    final db = await database;
    final rows = await db.rawQuery('''
      SELECT batch_id, SUM(quantity) as total_qty
      FROM local_stock_reservations
      GROUP BY batch_id
    ''');
    final map = <String, int>{};
    for (final row in rows) {
      map[row['batch_id'] as String] = (row['total_qty'] as num?)?.toInt() ?? 0;
    }
    return map;
  }

  Future<void> markSaleSyncing(String saleId) async {
    final db = await database;
    await db.update(
      'pending_sales',
      {'status': SyncStatus.syncing.name, 'error_message': null},
      where: 'id = ?',
      whereArgs: [saleId],
    );
  }

  Future<void> markSaleSyncedAndRemove(String saleId) async {
    final db = await database;
    await db.transaction((txn) async {
      await txn.delete('pending_sales', where: 'id = ?', whereArgs: [saleId]);
      await txn.delete(
        'local_stock_reservations',
        where: 'sale_id = ?',
        whereArgs: [saleId],
      );
    });
  }

  Future<void> markSaleFailed(String saleId, String error) async {
    final db = await database;
    await db.update(
      'pending_sales',
      {'status': SyncStatus.failed.name, 'error_message': error},
      where: 'id = ?',
      whereArgs: [saleId],
    );
  }
}
