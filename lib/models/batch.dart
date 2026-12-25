import 'package:cloud_firestore/cloud_firestore.dart';

class MedicineBatch {
  final String id;
  final String medicineId;
  final String batchNumber;
  final int quantity;
  final DateTime expiryDate;
  final double costPrice;
  final String supplierId;
  final DateTime receivedAt;

  const MedicineBatch({
    required this.id,
    required this.medicineId,
    required this.batchNumber,
    required this.quantity,
    required this.expiryDate,
    required this.costPrice,
    required this.supplierId,
    required this.receivedAt,
  });

  bool get isExpired => expiryDate.isBefore(DateTime.now());

  bool isExpiringSoon(int alertDays) {
    if (isExpired) return false;
    final cutoff = DateTime.now().add(Duration(days: alertDays));
    return expiryDate.isBefore(cutoff);
  }

  int get daysUntilExpiry => expiryDate.difference(DateTime.now()).inDays;

  factory MedicineBatch.fromMap(Map<String, dynamic> map, String id) {
    return MedicineBatch(
      id: id,
      medicineId: map['medicineId'] as String? ?? '',
      batchNumber: map['batchNumber'] as String? ?? '',
      quantity: (map['quantity'] as num?)?.toInt() ?? 0,
      expiryDate: _parseDate(map['expiryDate']),
      costPrice: (map['costPrice'] as num?)?.toDouble() ?? 0.0,
      supplierId: map['supplierId'] as String? ?? '',
      receivedAt: _parseDate(map['receivedAt']),
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'medicineId': medicineId,
      'batchNumber': batchNumber,
      'quantity': quantity,
      'expiryDate': Timestamp.fromDate(expiryDate),
      'costPrice': costPrice,
      'supplierId': supplierId,
      'receivedAt': Timestamp.fromDate(receivedAt),
    };
  }

  Map<String, dynamic> toJsonMap() {
    return {
      'id': id,
      'medicineId': medicineId,
      'batchNumber': batchNumber,
      'quantity': quantity,
      'expiryDate': expiryDate.toIso8601String(),
      'costPrice': costPrice,
      'supplierId': supplierId,
      'receivedAt': receivedAt.toIso8601String(),
    };
  }

  MedicineBatch copyWith({
    String? batchNumber,
    int? quantity,
    DateTime? expiryDate,
    double? costPrice,
    String? supplierId,
  }) {
    return MedicineBatch(
      id: id,
      medicineId: medicineId,
      batchNumber: batchNumber ?? this.batchNumber,
      quantity: quantity ?? this.quantity,
      expiryDate: expiryDate ?? this.expiryDate,
      costPrice: costPrice ?? this.costPrice,
      supplierId: supplierId ?? this.supplierId,
      receivedAt: receivedAt,
    );
  }

  static DateTime _parseDate(dynamic value) {
    if (value is Timestamp) return value.toDate();
    if (value is String) return DateTime.tryParse(value) ?? DateTime.now();
    return DateTime.now();
  }
}
