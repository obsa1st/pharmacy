import 'package:cloud_firestore/cloud_firestore.dart';

class SaleItem {
  final String medicineId;
  final String medicineName;
  final String batchId;
  final String batchNumber;

  /// Total tablets for by-strip medicines (strips x tabletsPerStrip +
  /// tablets), plain units otherwise. Legacy sales recorded strips here.
  final int quantity;
  final bool soldByStrip;
  final double unitPrice;
  final double costPrice;

  /// How the amount was entered: whole strips + single tablets.
  final int strips;
  final int tablets;
  final int tabletsPerStrip;

  /// Exact money for this line (strips x strip price + tablets x tablet
  /// price). 0 on legacy sales, where unitPrice x quantity is used.
  final double amount;

  const SaleItem({
    required this.medicineId,
    required this.medicineName,
    required this.batchId,
    required this.batchNumber,
    required this.quantity,
    this.soldByStrip = false,
    required this.unitPrice,
    required this.costPrice,
    this.strips = 0,
    this.tablets = 0,
    this.tabletsPerStrip = 0,
    this.amount = 0,
  });

  double get lineTotal => amount > 0 ? amount : unitPrice * quantity;

  /// "2 strips + 5 tablets", "3 strips", "5 tablets", or "x3" for units.
  String get displayAmount {
    if (!soldByStrip) return 'x$quantity';
    final s = strips > 0 ? '$strips strip${strips == 1 ? '' : 's'}' : '';
    final tb = tablets > 0 ? '$tablets tablet${tablets == 1 ? '' : 's'}' : '';
    if (s.isNotEmpty && tb.isNotEmpty) return '$s + $tb';
    if (s.isNotEmpty) return s;
    if (tb.isNotEmpty) return tb;
    return 'x$quantity strips'; // legacy sale
  }

  double get lineCost => costPrice * quantity;
  double get lineProfit => lineTotal - lineCost;

  factory SaleItem.fromMap(Map<String, dynamic> map) {
    return SaleItem(
      medicineId: map['medicineId'] as String? ?? '',
      medicineName: map['medicineName'] as String? ?? '',
      batchId: map['batchId'] as String? ?? '',
      batchNumber: map['batchNumber'] as String? ?? '',
      quantity: (map['quantity'] as num?)?.toInt() ?? 0,
      soldByStrip: map['soldByStrip'] as bool? ?? false,
      unitPrice: (map['unitPrice'] as num?)?.toDouble() ?? 0.0,
      costPrice: (map['costPrice'] as num?)?.toDouble() ?? 0.0,
      strips: (map['strips'] as num?)?.toInt() ?? 0,
      tablets: (map['tablets'] as num?)?.toInt() ?? 0,
      tabletsPerStrip: (map['tabletsPerStrip'] as num?)?.toInt() ?? 0,
      amount: (map['amount'] as num?)?.toDouble() ?? 0.0,
    );
  }

  /// Sale item as stored in the `sales` collection, which cashiers can
  /// read for their own sales. [costPrice] is deliberately NOT included:
  /// the buying price is recorded server-side in the admin-only
  /// `sale_costs` collection and merged back in for admins only.
  Map<String, dynamic> toMap() {
    return {
      'medicineId': medicineId,
      'medicineName': medicineName,
      'batchId': batchId,
      'batchNumber': batchNumber,
      'quantity': quantity,
      'soldByStrip': soldByStrip,
      'unitPrice': unitPrice,
      'strips': strips,
      'tablets': tablets,
      'tabletsPerStrip': tabletsPerStrip,
      'amount': amount,
    };
  }
}

class PrescriptionDetails {
  final String patientName;
  final String patientPhone;
  final String doctorName;
  final String prescriptionNumber;
  final String notes;

  const PrescriptionDetails({
    this.patientName = '',
    this.patientPhone = '',
    this.doctorName = '',
    this.prescriptionNumber = '',
    this.notes = '',
  });

  bool get hasAnyInfo =>
      patientName.isNotEmpty ||
      patientPhone.isNotEmpty ||
      doctorName.isNotEmpty ||
      prescriptionNumber.isNotEmpty ||
      notes.isNotEmpty;

  factory PrescriptionDetails.fromMap(Map<String, dynamic> map) {
    return PrescriptionDetails(
      patientName: map['patientName'] as String? ?? '',
      patientPhone: map['patientPhone'] as String? ?? '',
      doctorName: map['doctorName'] as String? ?? '',
      prescriptionNumber: map['prescriptionNumber'] as String? ?? '',
      notes: map['notes'] as String? ?? '',
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'patientName': patientName,
      'patientPhone': patientPhone,
      'doctorName': doctorName,
      'prescriptionNumber': prescriptionNumber,
      'notes': notes,
    };
  }
}

enum SyncStatus { pending, syncing, synced, failed }

class Sale {
  final String id; // Client-generated UUID v4 (idempotency key)
  final String receiptNumber;
  final String cashierId;
  final String cashierName;
  final List<SaleItem> items;
  final double subtotal;
  final double taxAmount;
  final double totalAmount;
  final String paymentMethod; // 'cash' | 'mobile_money'
  final double amountTendered;
  final double changeDue;
  final String mobileMoneyProvider;
  final String mobileMoneyRef;
  final PrescriptionDetails? prescription;
  final DateTime createdAt;
  final SyncStatus syncStatus;
  final bool stockDiscrepancy;

  const Sale({
    required this.id,
    required this.receiptNumber,
    required this.cashierId,
    required this.cashierName,
    required this.items,
    required this.subtotal,
    required this.taxAmount,
    required this.totalAmount,
    required this.paymentMethod,
    required this.amountTendered,
    required this.changeDue,
    this.mobileMoneyProvider = '',
    this.mobileMoneyRef = '',
    this.prescription,
    required this.createdAt,
    this.syncStatus = SyncStatus.synced,
    this.stockDiscrepancy = false,
  });

  double get totalCost => items.fold(0.0, (total, i) => total + i.lineCost);
  double get grossProfit => subtotal - totalCost;

  factory Sale.fromMap(Map<String, dynamic> map, String id) {
    final rawItems = (map['items'] as List<dynamic>? ?? [])
        .map((e) => SaleItem.fromMap(Map<String, dynamic>.from(e as Map)))
        .toList();

    return Sale(
      id: id,
      receiptNumber: map['receiptNumber'] as String? ?? '',
      cashierId: map['cashierId'] as String? ?? '',
      cashierName: map['cashierName'] as String? ?? '',
      items: rawItems,
      subtotal: (map['subtotal'] as num?)?.toDouble() ?? 0.0,
      taxAmount: (map['taxAmount'] as num?)?.toDouble() ?? 0.0,
      totalAmount: (map['totalAmount'] as num?)?.toDouble() ?? 0.0,
      paymentMethod: map['paymentMethod'] as String? ?? 'cash',
      amountTendered: (map['amountTendered'] as num?)?.toDouble() ?? 0.0,
      changeDue: (map['changeDue'] as num?)?.toDouble() ?? 0.0,
      mobileMoneyProvider: map['mobileMoneyProvider'] as String? ?? '',
      mobileMoneyRef: map['mobileMoneyRef'] as String? ?? '',
      prescription: map['prescription'] != null
          ? PrescriptionDetails.fromMap(
              Map<String, dynamic>.from(map['prescription'] as Map),
            )
          : null,
      createdAt: _parseDate(map['createdAt']),
      syncStatus: _parseSyncStatus(map['syncStatus'] as String?),
      stockDiscrepancy: map['stockDiscrepancy'] as bool? ?? false,
    );
  }

  Map<String, dynamic> toFirestoreMap() {
    return {
      'id': id,
      'receiptNumber': receiptNumber,
      'cashierId': cashierId,
      'cashierName': cashierName,
      'items': items.map((e) => e.toMap()).toList(),
      'subtotal': subtotal,
      'taxAmount': taxAmount,
      'totalAmount': totalAmount,
      'paymentMethod': paymentMethod,
      'amountTendered': amountTendered,
      'changeDue': changeDue,
      'mobileMoneyProvider': mobileMoneyProvider,
      'mobileMoneyRef': mobileMoneyRef,
      'prescription': prescription?.toMap(),
      'createdAt': Timestamp.fromDate(createdAt),
      'syncStatus': 'synced',
      'stockDiscrepancy': stockDiscrepancy,
    };
  }

  Map<String, dynamic> toJsonMap() {
    return {
      'id': id,
      'receiptNumber': receiptNumber,
      'cashierId': cashierId,
      'cashierName': cashierName,
      'items': items.map((e) => e.toMap()).toList(),
      'subtotal': subtotal,
      'taxAmount': taxAmount,
      'totalAmount': totalAmount,
      'paymentMethod': paymentMethod,
      'amountTendered': amountTendered,
      'changeDue': changeDue,
      'mobileMoneyProvider': mobileMoneyProvider,
      'mobileMoneyRef': mobileMoneyRef,
      'prescription': prescription?.toMap(),
      'createdAt': createdAt.toIso8601String(),
      'syncStatus': syncStatus.name,
      'stockDiscrepancy': stockDiscrepancy,
    };
  }

  static DateTime _parseDate(dynamic value) {
    if (value is Timestamp) return value.toDate();
    if (value is String) return DateTime.tryParse(value) ?? DateTime.now();
    return DateTime.now();
  }

  static SyncStatus _parseSyncStatus(String? status) {
    return SyncStatus.values.firstWhere(
      (e) => e.name == status,
      orElse: () => SyncStatus.synced,
    );
  }
}
