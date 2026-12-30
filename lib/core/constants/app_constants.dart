class AppConstants {
  AppConstants._();

  // Firestore collections
  static const String usersCol = 'users';
  static const String medicinesCol = 'medicines';
  static const String batchesCol = 'batches';
  static const String salesCol = 'sales';
  static const String suppliersCol = 'suppliers';
  static const String purchaseOrdersCol = 'purchase_orders';
  static const String auditLogsCol = 'audit_logs';
  static const String expensesCol = 'expenses';
  // Buying prices live in admin-only collections so cashiers, who can read
  // medicines/batches/sales, can never read what the pharmacy paid.
  static const String medicineCostsCol = 'medicine_costs';
  static const String batchCostsCol = 'batch_costs';
  static const String saleCostsCol = 'sale_costs';
  static const String settingsCol = 'app_settings';
  static const String settingsDocId = 'pharmacy_config';

  // User roles
  static const String roleAdmin = 'admin';
  static const String roleCashier = 'cashier';

  // FCM topics
  static const String adminAlertsTopic = 'admin_alerts';
  static const String notificationChannelId = 'pharmacy_alerts';
  static const String notificationChannelName =
      'Pharmacy Stock & Expiry Alerts';

  // Payment methods
  static const String paymentCash = 'cash';
  static const String paymentMobileMoney = 'mobile_money';
}
