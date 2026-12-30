import 'dart:convert';
import 'dart:io';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:file_picker/file_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../core/constants/app_constants.dart';
import '../models/app_user.dart';
import 'firestore_service.dart';

class BackupService {
  final FirebaseFirestore _db = FirebaseFirestore.instance;
  final FirestoreService _firestoreService = FirestoreService();

  static const List<String> _collections = [
    AppConstants.medicinesCol,
    AppConstants.batchesCol,
    AppConstants.suppliersCol,
    AppConstants.purchaseOrdersCol,
    AppConstants.salesCol,
    AppConstants.settingsCol,
    AppConstants.expensesCol,
    // Admin-only buying prices, so a restore keeps profit history.
    AppConstants.medicineCostsCol,
    AppConstants.batchCostsCol,
    AppConstants.saleCostsCol,
  ];

  /// Exports all pharmacy collections to a timestamped JSON file and opens
  /// the Android share sheet so the Admin can save it to Drive/Downloads.
  Future<File> exportBackup(AppUser actor) async {
    final Map<String, dynamic> payload = {
      'exportedAt': DateTime.now().toIso8601String(),
      'exportedBy': actor.email,
      'collections': <String, dynamic>{},
    };

    for (final col in _collections) {
      final snap = await _db.collection(col).get();
      payload['collections'][col] = {
        for (final doc in snap.docs) doc.id: _encodeFirestoreMap(doc.data()),
      };
    }

    final dir = await getTemporaryDirectory();
    final timestamp = DateTime.now().toIso8601String().replaceAll(':', '-');
    final file = File('${dir.path}/pharmacy_backup_$timestamp.json');
    await file.writeAsString(
      const JsonEncoder.withIndent('  ').convert(payload),
    );

    await _firestoreService.logAction(
      actor: actor,
      action: 'EXPORT_BACKUP',
      entityType: 'system',
      entityId: 'backup',
      details: 'Exported full JSON backup',
    );

    await Share.shareXFiles([
      XFile(file.path),
    ], subject: 'Pharmacy Backup $timestamp');

    return file;
  }

  /// Lets Admin pick a previously exported JSON backup file and restores it.
  Future<int> restoreFromBackupFile(AppUser actor) async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['json'],
    );
    if (result == null || result.files.single.path == null) {
      return 0;
    }

    final file = File(result.files.single.path!);
    final raw = await file.readAsString();
    final decoded = jsonDecode(raw) as Map<String, dynamic>;
    final collections = decoded['collections'] as Map<String, dynamic>?;

    if (collections == null) {
      throw Exception('Invalid backup file format.');
    }

    int restoredDocs = 0;
    WriteBatch batch = _db.batch();
    int opCount = 0;

    Future<void> queueSet(
      DocumentReference<Map<String, dynamic>> ref,
      Map<String, dynamic> data,
    ) async {
      batch.set(ref, data, SetOptions(merge: true));
      opCount++;
      if (opCount >= 400) {
        await batch.commit();
        batch = _db.batch();
        opCount = 0;
      }
    }

    for (final colName in _collections) {
      final docsMap = collections[colName] as Map<String, dynamic>?;
      if (docsMap == null) continue;

      for (final entry in docsMap.entries) {
        final ref = _db.collection(colName).doc(entry.key);
        final data = _decodeFirestoreMap(entry.value as Map<String, dynamic>);

        // Old backups stored buying prices inside cashier-readable
        // documents. Move them to the admin-only cost collections
        // instead of restoring them where cashiers could read them.
        if ((colName == AppConstants.medicinesCol ||
                colName == AppConstants.batchesCol) &&
            data.containsKey('costPrice')) {
          final cost = (data.remove('costPrice') as num?)?.toDouble() ?? 0.0;
          final costsCol = colName == AppConstants.medicinesCol
              ? AppConstants.medicineCostsCol
              : AppConstants.batchCostsCol;
          await queueSet(_db.collection(costsCol).doc(entry.key), {
            'costPrice': cost,
            if (data['medicineId'] != null) 'medicineId': data['medicineId'],
            'updatedAt': Timestamp.now(),
          });
        }
        if (colName == AppConstants.salesCol && data['items'] is List) {
          final items = (data['items'] as List)
              .map((e) => Map<String, dynamic>.from(e as Map))
              .toList();
          if (items.any((i) => i.containsKey('costPrice'))) {
            await queueSet(
              _db.collection(AppConstants.saleCostsCol).doc(entry.key),
              {
                'saleId': entry.key,
                'cashierId': data['cashierId'],
                'items': items
                    .map(
                      (i) => {
                        'medicineId': i['medicineId'],
                        'batchId': i['batchId'],
                        'quantity': i['quantity'],
                        'costPrice':
                            (i['costPrice'] as num?)?.toDouble() ?? 0.0,
                      },
                    )
                    .toList(),
                'createdAt': data['createdAt'] ?? Timestamp.now(),
              },
            );
            data['items'] = items
                .map((i) => {...i}..remove('costPrice'))
                .toList();
          }
        }

        await queueSet(ref, data);
        restoredDocs++;
      }
    }

    if (opCount > 0) {
      await batch.commit();
    }

    await _firestoreService.logAction(
      actor: actor,
      action: 'RESTORE_BACKUP',
      entityType: 'system',
      entityId: 'restore',
      details: 'Restored $restoredDocs documents from backup',
    );

    return restoredDocs;
  }

  Map<String, dynamic> _encodeFirestoreMap(Map<String, dynamic> input) {
    return input.map((key, value) => MapEntry(key, _encodeValue(value)));
  }

  dynamic _encodeValue(dynamic value) {
    if (value is Timestamp) {
      return {'__ts__': value.toDate().toIso8601String()};
    }
    if (value is List) {
      return value.map(_encodeValue).toList();
    }
    if (value is Map<String, dynamic>) {
      return _encodeFirestoreMap(value);
    }
    return value;
  }

  Map<String, dynamic> _decodeFirestoreMap(Map<String, dynamic> input) {
    return input.map((key, value) => MapEntry(key, _decodeValue(value)));
  }

  dynamic _decodeValue(dynamic value) {
    if (value is Map<String, dynamic>) {
      if (value.containsKey('__ts__')) {
        return Timestamp.fromDate(DateTime.parse(value['__ts__'] as String));
      }
      return _decodeFirestoreMap(value);
    }
    if (value is List) {
      return value.map(_decodeValue).toList();
    }
    return value;
  }
}
