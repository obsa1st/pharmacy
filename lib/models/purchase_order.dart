import 'package:cloud_firestore/cloud_firestore.dart';

class PurchaseOrderItem {
  final String medicineId;
  final String medicineName;
  final int quantity;
  final double unitCost;
  final String batchNumber;
  final DateTime expiryDate;
  // For medicines sold by strip, [quantity] is boxes bought from the
  // supplier and each box contains this many strips. 1 = not by strip
  // (also the default for purchase orders created before strip support).
  final int stripsPerBox;

  const PurchaseOrderItem({
    required this.medicineId,
    required this.medicineName,
    required this.quantity,
    required this.unitCost,
    required this.batchNumber,
    required this.expiryDate,
    this.stripsPerBox = 1,
  });

  double get lineTotal => quantity * unitCost;

  bool get boughtByBox => stripsPerBox > 1;

  /// Stock quantity added when this order is received: strips for
  /// by-strip medicines, otherwise the ordered quantity itself.
  int get stockQuantity => quantity * (boughtByBox ? stripsPerBox : 1);

  /// Cost per stock unit (per strip for by-strip medicines), so sale
  /// profit is not calculated against a whole box's cost per strip.
  double get stockUnitCost => boughtByBox ? unitCost / stripsPerBox : unitCost;

  factory PurchaseOrderItem.fromMap(Map<String, dynamic> map) {
    return PurchaseOrderItem(
      medicineId: map['medicineId'] as String? ?? '',
      medicineName: map['medicineName'] as String? ?? '',
      quantity: (map['quantity'] as num?)?.toInt() ?? 0,
      unitCost: (map['unitCost'] as num?)?.toDouble() ?? 0.0,
      batchNumber: map['batchNumber'] as String? ?? '',
      expiryDate: _parseDate(map['expiryDate']),
      stripsPerBox: (map['stripsPerBox'] as num?)?.toInt() ?? 1,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'medicineId': medicineId,
      'medicineName': medicineName,
      'quantity': quantity,
      'unitCost': unitCost,
      'batchNumber': batchNumber,
      'expiryDate': Timestamp.fromDate(expiryDate),
      'stripsPerBox': stripsPerBox,
    };
  }

  Map<String, dynamic> toJsonMap() {
    return {
      'medicineId': medicineId,
      'medicineName': medicineName,
      'quantity': quantity,
      'unitCost': unitCost,
      'batchNumber': batchNumber,
      'expiryDate': expiryDate.toIso8601String(),
      'stripsPerBox': stripsPerBox,
    };
  }

  static DateTime _parseDate(dynamic value) {
    if (value is Timestamp) return value.toDate();
    if (value is String) return DateTime.tryParse(value) ?? DateTime.now();
    return DateTime.now();
  }
}

class PurchaseOrder {
  final String id;
  final String poNumber;
  final String supplierId;
  final String supplierName;
  final List<PurchaseOrderItem> items;
  final double totalCost;
  final String status; // 'draft' | 'ordered' | 'received'
  final DateTime createdAt;
  final DateTime? receivedAt;

  const PurchaseOrder({
    required this.id,
    required this.poNumber,
    required this.supplierId,
    required this.supplierName,
    required this.items,
    required this.totalCost,
    required this.status,
    required this.createdAt,
    this.receivedAt,
  });

  factory PurchaseOrder.fromMap(Map<String, dynamic> map, String id) {
    final items = (map['items'] as List<dynamic>? ?? [])
        .map(
          (e) => PurchaseOrderItem.fromMap(Map<String, dynamic>.from(e as Map)),
        )
        .toList();

    return PurchaseOrder(
      id: id,
      poNumber: map['poNumber'] as String? ?? '',
      supplierId: map['supplierId'] as String? ?? '',
      supplierName: map['supplierName'] as String? ?? '',
      items: items,
      totalCost: (map['totalCost'] as num?)?.toDouble() ?? 0.0,
      status: map['status'] as String? ?? 'ordered',
      createdAt: PurchaseOrderItem._parseDate(map['createdAt']),
      receivedAt: map['receivedAt'] != null
          ? PurchaseOrderItem._parseDate(map['receivedAt'])
          : null,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'poNumber': poNumber,
      'supplierId': supplierId,
      'supplierName': supplierName,
      'items': items.map((e) => e.toMap()).toList(),
      'totalCost': totalCost,
      'status': status,
      'createdAt': Timestamp.fromDate(createdAt),
      'receivedAt': receivedAt != null ? Timestamp.fromDate(receivedAt!) : null,
    };
  }

  Map<String, dynamic> toJsonMap() {
    return {
      'id': id,
      'poNumber': poNumber,
      'supplierId': supplierId,
      'supplierName': supplierName,
      'items': items.map((e) => e.toJsonMap()).toList(),
      'totalCost': totalCost,
      'status': status,
      'createdAt': createdAt.toIso8601String(),
      'receivedAt': receivedAt?.toIso8601String(),
    };
  }
}
