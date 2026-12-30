import 'package:cloud_firestore/cloud_firestore.dart';

class MedicineBatch {
  final String id;
  final String medicineId;
  final String batchNumber;
  final int quantity;
  final DateTime expiryDate;
  final double costPrice;
  final String supplierId;
  final String boughtFrom; // where this batch was bought (supplier name)
  final DateTime receivedAt;

  /// Tablets left in one opened strip (selling single tablets opens a
  /// strip; the rest stays sellable). [quantity] counts whole strips.
  final int openTablets;

  const MedicineBatch({
    required this.id,
    required this.medicineId,
    required this.batchNumber,
    required this.quantity,
    required this.expiryDate,
    required this.costPrice,
    required this.supplierId,
    this.boughtFrom = '',
    required this.receivedAt,
    this.openTablets = 0,
  });

  /// All sellable tablets in this batch for a by-strip medicine.
  int totalTablets(int tabletsPerStrip) =>
      quantity * tabletsPerStrip + openTablets;

  // Expiry dates are picked as calendar dates (midnight), so compare by
  // date: a batch expiring today is still usable today.
  bool get isExpired {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final expiryDay = DateTime(
      expiryDate.year,
      expiryDate.month,
      expiryDate.day,
    );
    return expiryDay.isBefore(today);
  }

  bool isExpiringSoon(int alertDays) {
    if (isExpired) return false;
    return daysUntilExpiry <= alertDays;
  }

  int get daysUntilExpiry {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final expiryDay = DateTime(
      expiryDate.year,
      expiryDate.month,
      expiryDate.day,
    );
    return expiryDay.difference(today).inDays;
  }

  factory MedicineBatch.fromMap(Map<String, dynamic> map, String id) {
    return MedicineBatch(
      id: id,
      medicineId: map['medicineId'] as String? ?? '',
      batchNumber: map['batchNumber'] as String? ?? '',
      quantity: (map['quantity'] as num?)?.toInt() ?? 0,
      expiryDate: _parseDate(map['expiryDate']),
      costPrice: (map['costPrice'] as num?)?.toDouble() ?? 0.0,
      supplierId: map['supplierId'] as String? ?? '',
      boughtFrom: map['boughtFrom'] as String? ?? '',
      receivedAt: _parseDate(map['receivedAt']),
      openTablets: (map['openTablets'] as num?)?.toInt() ?? 0,
    );
  }

  /// Public batch document. [costPrice] is deliberately NOT included:
  /// cashiers can read this collection, so the buying price is stored
  /// separately in the admin-only `batch_costs` collection and merged
  /// back in by FirestoreService for admins only.
  Map<String, dynamic> toMap() {
    return {
      'medicineId': medicineId,
      'batchNumber': batchNumber,
      'quantity': quantity,
      'expiryDate': Timestamp.fromDate(expiryDate),
      'supplierId': supplierId,
      'boughtFrom': boughtFrom,
      'receivedAt': Timestamp.fromDate(receivedAt),
      'openTablets': openTablets,
    };
  }

  Map<String, dynamic> toJsonMap() {
    return {
      'id': id,
      'medicineId': medicineId,
      'batchNumber': batchNumber,
      'quantity': quantity,
      'expiryDate': expiryDate.toIso8601String(),
      'supplierId': supplierId,
      'boughtFrom': boughtFrom,
      'receivedAt': receivedAt.toIso8601String(),
      'openTablets': openTablets,
    };
  }

  MedicineBatch copyWith({
    String? batchNumber,
    int? quantity,
    DateTime? expiryDate,
    double? costPrice,
    String? supplierId,
    String? boughtFrom,
    int? openTablets,
  }) {
    return MedicineBatch(
      id: id,
      medicineId: medicineId,
      batchNumber: batchNumber ?? this.batchNumber,
      quantity: quantity ?? this.quantity,
      expiryDate: expiryDate ?? this.expiryDate,
      costPrice: costPrice ?? this.costPrice,
      supplierId: supplierId ?? this.supplierId,
      boughtFrom: boughtFrom ?? this.boughtFrom,
      receivedAt: receivedAt,
      openTablets: openTablets ?? this.openTablets,
    );
  }

  static DateTime _parseDate(dynamic value) {
    if (value is Timestamp) return value.toDate();
    if (value is String) return DateTime.tryParse(value) ?? DateTime.now();
    return DateTime.now();
  }
}
