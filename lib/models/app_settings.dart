class AppSettings {
  final String pharmacyName;
  final String address;
  final String phone;
  final String currencySymbol;
  final double taxRatePercent;
  final int defaultLowStockThreshold;
  final int expiryAlertDays;

  const AppSettings({
    this.pharmacyName = 'CarePlus Pharmacy',
    this.address = 'Main Street, Suite 100',
    this.phone = '+251 900 000 000',
    this.currencySymbol = 'ETB ',
    this.taxRatePercent = 0.0,
    this.defaultLowStockThreshold = 10,
    this.expiryAlertDays = 30,
  });

  factory AppSettings.fromMap(Map<String, dynamic> map) {
    return AppSettings(
      pharmacyName: map['pharmacyName'] as String? ?? 'CarePlus Pharmacy',
      address: map['address'] as String? ?? '',
      phone: map['phone'] as String? ?? '',
      currencySymbol: _normalizeCurrencySymbol(
        map['currencySymbol'] as String? ?? 'ETB ',
      ),
      taxRatePercent: (map['taxRatePercent'] as num?)?.toDouble() ?? 0.0,
      defaultLowStockThreshold:
          (map['defaultLowStockThreshold'] as num?)?.toInt() ?? 10,
      expiryAlertDays: (map['expiryAlertDays'] as num?)?.toInt() ?? 30,
    );
  }

  // Word-like symbols ('ETB', 'Br') need a separating space before amounts;
  // the settings form trims it off, which produced 'ETB100.00'.
  static String _normalizeCurrencySymbol(String symbol) {
    final trimmed = symbol.trim();
    if (trimmed.isEmpty) return 'ETB ';
    final last = trimmed[trimmed.length - 1];
    final isWordChar = RegExp(r'[A-Za-z0-9]').hasMatch(last);
    return isWordChar ? '$trimmed ' : trimmed;
  }

  Map<String, dynamic> toMap() {
    return {
      'pharmacyName': pharmacyName,
      'address': address,
      'phone': phone,
      'currencySymbol': currencySymbol,
      'taxRatePercent': taxRatePercent,
      'defaultLowStockThreshold': defaultLowStockThreshold,
      'expiryAlertDays': expiryAlertDays,
    };
  }

  AppSettings copyWith({
    String? pharmacyName,
    String? address,
    String? phone,
    String? currencySymbol,
    double? taxRatePercent,
    int? defaultLowStockThreshold,
    int? expiryAlertDays,
  }) {
    return AppSettings(
      pharmacyName: pharmacyName ?? this.pharmacyName,
      address: address ?? this.address,
      phone: phone ?? this.phone,
      currencySymbol: currencySymbol ?? this.currencySymbol,
      taxRatePercent: taxRatePercent ?? this.taxRatePercent,
      defaultLowStockThreshold:
          defaultLowStockThreshold ?? this.defaultLowStockThreshold,
      expiryAlertDays: expiryAlertDays ?? this.expiryAlertDays,
    );
  }
}
