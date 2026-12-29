import 'package:cloud_firestore/cloud_firestore.dart';

/// Other pharmacy expenses: rent, salary, electricity, etc. (admin only)
class Expense {
  final String id;
  final String category; // Rent | Salary | Electricity | Other
  final double amount; // ETB
  final String note;
  final DateTime date;
  final String createdBy;

  const Expense({
    required this.id,
    required this.category,
    required this.amount,
    this.note = '',
    required this.date,
    this.createdBy = '',
  });

  factory Expense.fromMap(Map<String, dynamic> map, String id) {
    return Expense(
      id: id,
      category: map['category'] as String? ?? 'Other',
      amount: (map['amount'] as num?)?.toDouble() ?? 0.0,
      note: map['note'] as String? ?? '',
      date: _parseDate(map['date']),
      createdBy: map['createdBy'] as String? ?? '',
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'category': category,
      'amount': amount,
      'note': note,
      'date': Timestamp.fromDate(date),
      'createdBy': createdBy,
    };
  }

  static DateTime _parseDate(dynamic value) {
    if (value is Timestamp) return value.toDate();
    if (value is String) return DateTime.tryParse(value) ?? DateTime.now();
    return DateTime.now();
  }
}
