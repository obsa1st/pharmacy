import 'package:cloud_firestore/cloud_firestore.dart';

class Medicine {
  final String id;
  final String name;
  final String genericName;
  final String category;
  final String unit; // e.g., 'Tablet', 'Bottle', 'Box', 'Vial'
  final String barcode;
  final double sellingPrice;
  final double costPrice;
  final int lowStockThreshold;
  final bool requiresPrescription;
  final DateTime updatedAt;
  // Strip registration: a box contains [stripsPerBox] strips, each strip
  // has [tabletsPerStrip] tablets and sells for [sellingPricePerStrip].
  // Stock/sales quantity is counted in strips for such medicines.
  final int stripsPerBox;
  final int tabletsPerStrip;
  final double sellingPricePerStrip;
  // Selling price for one tablet, registered alongside the strip price.
  final double sellingPricePerTablet;
  final String boughtFrom; // supplier / where the drug was bought

  bool get soldByStrip => stripsPerBox > 1;
  double get effectiveSellingPrice => soldByStrip && sellingPricePerStrip > 0
      ? sellingPricePerStrip
      : sellingPrice;
  String get effectiveUnit => soldByStrip ? 'Strip' : unit;

  /// [costPrice] is the buying price per box for by-strip medicines
  /// (per unit otherwise), matching purchase orders.
  double get buyingPricePerStrip =>
      soldByStrip ? costPrice / stripsPerBox : costPrice;
  double get buyingPricePerTablet =>
      tabletsPerStrip > 0 ? buyingPricePerStrip / tabletsPerStrip : 0;
  double get effectiveSellingPricePerTablet => sellingPricePerTablet > 0
      ? sellingPricePerTablet
      : (tabletsPerStrip > 0 && sellingPricePerStrip > 0
            ? sellingPricePerStrip / tabletsPerStrip
            : 0);

  const Medicine({
    required this.id,
    required this.name,
    required this.genericName,
    required this.category,
    required this.unit,
    required this.barcode,
    required this.sellingPrice,
    required this.costPrice,
    required this.lowStockThreshold,
    required this.requiresPrescription,
    required this.updatedAt,
    this.stripsPerBox = 1,
    this.tabletsPerStrip = 0,
    this.sellingPricePerStrip = 0,
    this.sellingPricePerTablet = 0,
    this.boughtFrom = '',
  });

  factory Medicine.fromMap(Map<String, dynamic> map, String id) {
    return Medicine(
      id: id,
      name: map['name'] as String? ?? '',
      genericName: map['genericName'] as String? ?? '',
      category: map['category'] as String? ?? 'General',
      unit: map['unit'] as String? ?? 'Pack',
      barcode: map['barcode'] as String? ?? '',
      sellingPrice: (map['sellingPrice'] as num?)?.toDouble() ?? 0.0,
      costPrice: (map['costPrice'] as num?)?.toDouble() ?? 0.0,
      lowStockThreshold: (map['lowStockThreshold'] as num?)?.toInt() ?? 10,
      requiresPrescription: map['requiresPrescription'] as bool? ?? false,
      updatedAt: _parseDate(map['updatedAt']),
      stripsPerBox: (map['stripsPerBox'] as num?)?.toInt() ?? 1,
      tabletsPerStrip: (map['tabletsPerStrip'] as num?)?.toInt() ?? 0,
      sellingPricePerStrip:
          (map['sellingPricePerStrip'] as num?)?.toDouble() ?? 0.0,
      sellingPricePerTablet:
          (map['sellingPricePerTablet'] as num?)?.toDouble() ?? 0.0,
      boughtFrom: map['boughtFrom'] as String? ?? '',
    );
  }

  /// Public medicine document. [costPrice] is deliberately NOT included:
  /// cashiers can read this collection, so the buying price is stored
  /// separately in the admin-only `medicine_costs` collection and merged
  /// back in by FirestoreService for admins only.
  Map<String, dynamic> toMap() {
    return {
      'name': name,
      'genericName': genericName,
      'category': category,
      'unit': unit,
      'barcode': barcode,
      'sellingPrice': sellingPrice,
      'lowStockThreshold': lowStockThreshold,
      'requiresPrescription': requiresPrescription,
      'updatedAt': Timestamp.fromDate(updatedAt),
      'stripsPerBox': stripsPerBox,
      'tabletsPerStrip': tabletsPerStrip,
      'sellingPricePerStrip': sellingPricePerStrip,
      'sellingPricePerTablet': sellingPricePerTablet,
      'boughtFrom': boughtFrom,
    };
  }

  Map<String, dynamic> toJsonMap() {
    return {
      'id': id,
      'name': name,
      'genericName': genericName,
      'category': category,
      'unit': unit,
      'barcode': barcode,
      'sellingPrice': sellingPrice,
      'lowStockThreshold': lowStockThreshold,
      'requiresPrescription': requiresPrescription,
      'updatedAt': updatedAt.toIso8601String(),
      'stripsPerBox': stripsPerBox,
      'tabletsPerStrip': tabletsPerStrip,
      'sellingPricePerStrip': sellingPricePerStrip,
      'sellingPricePerTablet': sellingPricePerTablet,
      'boughtFrom': boughtFrom,
    };
  }

  Medicine copyWith({
    String? name,
    String? genericName,
    String? category,
    String? unit,
    String? barcode,
    double? sellingPrice,
    double? costPrice,
    int? lowStockThreshold,
    bool? requiresPrescription,
    DateTime? updatedAt,
    int? stripsPerBox,
    int? tabletsPerStrip,
    double? sellingPricePerStrip,
    double? sellingPricePerTablet,
    String? boughtFrom,
  }) {
    return Medicine(
      id: id,
      name: name ?? this.name,
      genericName: genericName ?? this.genericName,
      category: category ?? this.category,
      unit: unit ?? this.unit,
      barcode: barcode ?? this.barcode,
      sellingPrice: sellingPrice ?? this.sellingPrice,
      costPrice: costPrice ?? this.costPrice,
      lowStockThreshold: lowStockThreshold ?? this.lowStockThreshold,
      requiresPrescription: requiresPrescription ?? this.requiresPrescription,
      updatedAt: updatedAt ?? this.updatedAt,
      stripsPerBox: stripsPerBox ?? this.stripsPerBox,
      tabletsPerStrip: tabletsPerStrip ?? this.tabletsPerStrip,
      sellingPricePerStrip: sellingPricePerStrip ?? this.sellingPricePerStrip,
      sellingPricePerTablet:
          sellingPricePerTablet ?? this.sellingPricePerTablet,
      boughtFrom: boughtFrom ?? this.boughtFrom,
    );
  }

  static DateTime _parseDate(dynamic value) {
    if (value is Timestamp) return value.toDate();
    if (value is String) return DateTime.tryParse(value) ?? DateTime.now();
    return DateTime.now();
  }
}
