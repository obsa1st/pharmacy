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
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'name': name,
      'genericName': genericName,
      'category': category,
      'unit': unit,
      'barcode': barcode,
      'sellingPrice': sellingPrice,
      'costPrice': costPrice,
      'lowStockThreshold': lowStockThreshold,
      'requiresPrescription': requiresPrescription,
      'updatedAt': Timestamp.fromDate(updatedAt),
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
      'costPrice': costPrice,
      'lowStockThreshold': lowStockThreshold,
      'requiresPrescription': requiresPrescription,
      'updatedAt': updatedAt.toIso8601String(),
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
    );
  }

  static DateTime _parseDate(dynamic value) {
    if (value is Timestamp) return value.toDate();
    if (value is String) return DateTime.tryParse(value) ?? DateTime.now();
    return DateTime.now();
  }
}
