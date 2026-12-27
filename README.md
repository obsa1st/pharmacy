# Pharmacy POS & Inventory (Android • Flutter + Firebase)

An offline-first Android Pharmacy Management & Point-of-Sale app built with **Flutter**, **Riverpod**, **SQLite (`sqflite`)**, and **Firebase** (Auth, Cloud Firestore, Cloud Functions, and FCM Push Notifications).

---

## Features

### Admin Role
- **Cashier Accounts & App Settings**: Create cashiers (without signing out), enable/disable accounts, configure pharmacy info, currency, tax rate, and alert thresholds.
- **Medicines & Prices**: Add, edit, and delete medicines, set selling/cost prices, low-stock thresholds, and prescription (`Rx`) flags.
- **Inventory, Batches & Expiry**: Track batch numbers, quantities, and expiry dates with FEFO (First-Expired, First-Out) ordering and status badges.
- **Suppliers & Purchase Orders**: Manage suppliers, create POs, and receive stock directly into inventory batches.
- **Reports**: Sales (Cash vs Mobile Money), Stock levels, Expiring/Expired medicines, and Gross Profit & Margin.
- **Audit Log & Backup/Restore**: View immutable audit logs and export/restore full JSON backups.
- **Push Notifications**: Receives FCM alerts when stock runs low or batches are near expiry.

### Cashier Role
- **Search Medicines**: Fast search by name, generic name, or barcode; view price & available stock (read-only).
- **POS & Payments**: Sell medicines using FEFO batch selection, accept **Cash** (with change calculation) or **Mobile Money** (provider + transaction ref), and issue/share receipts.
- **Prescriptions & Patient Details**: Capture patient name, phone, doctor, and Rx number (enforced when selling `Rx` medicines).
- **My Daily Sales**: View only the logged-in cashier's own sales and sync status.
- **Restricted Access**: Enforced in both the UI and `firestore.rules` (cannot edit prices, stock, or users).

### Offline-First Sync (Zero Duplicate Sales / Accurate Stock)
1. Every sale is assigned a client-generated **UUID v4** (`sale.id`) before saving.
2. Offline sales are stored in a local **SQLite outbox** (`pending_sales`) and batch quantities are locally reserved (`local_stock_reservations`) so the cashier cannot oversell the same batch while offline.
3. When internet returns, `SyncService` calls the idempotent `processSale` Cloud Function:
   - If `sales/{saleId}` already exists, it returns immediately (no duplicate sale).
   - Otherwise it atomically decrements batch quantities in a Firestore transaction and flags `stockDiscrepancy: true` if concurrent offline devices exceeded available stock.

---

## Setup Guide

### 1. Prerequisites
- Install **Flutter SDK 3.47+** (verified with 3.50.4 / Dart 3.14.4) & Android Studio / Android SDK.
- Install **Node.js 20+** and **Firebase CLI**:
  ```bash
  npm install -g firebase-tools
  firebase login
  ```
- Install **FlutterFire CLI**:
  ```bash
  dart pub global activate flutterfire_cli
  ```

### 2. Connect Your Firebase Project
1. Create a project in the [Firebase Console](https://console.firebase.google.com/).
2. Enable **Authentication** (Email/Password provider), **Cloud Firestore**, and **Cloud Messaging**.
3. Run in this project folder:
   ```bash
   flutterfire configure
   ```
   This replaces `lib/firebase_options.dart` and generates `android/app/google-services.json`.

### 3. Deploy Firestore Rules, Indexes & Cloud Functions
```bash
firebase deploy --only firestore:rules,firestore:indexes
cd functions
npm install
npm run build
cd ..
firebase deploy --only functions
```
> Note: Scheduled Cloud Functions (`dailyStockAndExpiryCheck`) require the Firebase **Blaze** (pay-as-you-go) plan.

### 4. Create the First Admin User
1. In **Firebase Console → Authentication → Users**, click **Add user** and create your Admin email & password. Copy the generated **User UID**.
2. In **Cloud Firestore**, create a document at `users/<ADMIN_UID>`:
   ```json
   {
     "name": "Pharmacy Admin",
     "email": "admin@yourpharmacy.com",
     "role": "admin",
     "isActive": true,
     "createdAt": "<Server Timestamp>"
   }
   ```
3. Sign in with this account on the Android app, then create Cashier accounts from **More → Manage Cashier Accounts**.

### 5. Run the App
```bash
flutter pub get
flutter run
```
