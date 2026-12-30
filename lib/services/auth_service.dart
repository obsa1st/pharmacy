import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';

import '../core/auth_error.dart';
import '../core/constants/app_constants.dart';
import '../firebase_options.dart';
import '../models/app_user.dart';

class AuthService {
  final FirebaseAuth _auth = FirebaseAuth.instance;
  final FirebaseFirestore _db = FirebaseFirestore.instance;

  Stream<User?> get authStateChanges => _auth.authStateChanges();

  User? get currentFirebaseUser => _auth.currentUser;

  Future<AppUser?> getUserProfile(String uid) async {
    final doc = await _db.collection(AppConstants.usersCol).doc(uid).get();
    if (!doc.exists || doc.data() == null) return null;
    return AppUser.fromMap(doc.data()!, doc.id);
  }

  Stream<AppUser?> watchUserProfile(String uid) {
    return _db.collection(AppConstants.usersCol).doc(uid).snapshots().map((
      doc,
    ) {
      if (!doc.exists || doc.data() == null) return null;
      return AppUser.fromMap(doc.data()!, doc.id);
    });
  }

  Future<AppUser> signIn({
    required String email,
    String phone = '',
    required String password,
  }) async {
    final UserCredential cred;
    try {
      cred = await _auth.signInWithEmailAndPassword(
        email: email.trim(),
        password: password,
      );
    } on FirebaseAuthException catch (e) {
      // Never show the raw Firebase error; wrong email/password gets
      // one short, clear message.
      throw Exception(friendlyAuthError(e.code));
    }
    final uid = cred.user!.uid;
    final profile = await getUserProfile(uid);
    if (profile == null) {
      await _auth.signOut();
      throw Exception('User profile not found. Contact your administrator.');
    }
    if (!profile.isActive) {
      await _auth.signOut();
      throw Exception('Your account has been disabled by the administrator.');
    }
    return profile;
  }

  Future<void> signOut() async {
    await _auth.signOut();
  }

  /// Admin-only: Creates a new Cashier Firebase Auth account using a temporary
  /// secondary FirebaseApp so the Admin stays signed in, then saves the
  /// Cashier profile in Firestore (works on Firebase Spark free plan).
  Future<void> createCashier({
    required String name,
    required String email,
    String phone = '',
    required String password,
  }) async {
    final trimmedName = name.trim();
    final trimmedEmail = email.trim();
    if (trimmedName.isEmpty || trimmedEmail.isEmpty || password.length < 6) {
      throw Exception(
        'Name, valid email, and password (min 6 chars) are required.',
      );
    }

    final adminUser = _auth.currentUser;
    FirebaseApp? secondaryApp;
    try {
      secondaryApp = await Firebase.initializeApp(
        name: 'cashier_creator_${DateTime.now().millisecondsSinceEpoch}',
        options: DefaultFirebaseOptions.currentPlatform,
      );

      final secondaryAuth = FirebaseAuth.instanceFor(app: secondaryApp);
      final cred = await secondaryAuth.createUserWithEmailAndPassword(
        email: trimmedEmail,
        password: password,
      );
      final newUid = cred.user!.uid;
      await cred.user!.updateDisplayName(trimmedName);
      await secondaryAuth.signOut();

      await _db.collection(AppConstants.usersCol).doc(newUid).set({
        'name': trimmedName,
        'email': trimmedEmail,
        'phone': phone.trim(),
        'role': AppConstants.roleCashier,
        'isActive': true,
        'createdAt': FieldValue.serverTimestamp(),
      });

      if (adminUser != null) {
        await _db.collection(AppConstants.auditLogsCol).add({
          'actorId': adminUser.uid,
          'actorName': adminUser.displayName ?? 'Admin',
          'actorRole': AppConstants.roleAdmin,
          'action': 'CREATE_CASHIER',
          'entityType': 'user',
          'entityId': newUid,
          'details': 'Created cashier account $trimmedName ($trimmedEmail)',
          'createdAt': FieldValue.serverTimestamp(),
        });
      }
    } finally {
      await secondaryApp?.delete();
    }
  }

  Future<void> toggleCashierActive({
    required String uid,
    required bool isActive,
  }) async {
    await _db.collection(AppConstants.usersCol).doc(uid).update({
      'isActive': isActive,
    });
  }

  /// Admin-only: delete a cashier account. Uses the deleteCashierUser
  /// Cloud Function when deployed (removes the Firebase Auth login too);
  /// if Functions are not deployed yet, removes the Firestore profile,
  /// which already blocks login ("User profile not found") and removes
  /// the cashier from the list. Past sales are kept either way.
  Future<void> deleteCashier({
    required String uid,
    required String name,
    required String email,
  }) async {
    final adminUser = _auth.currentUser;
    if (adminUser != null && adminUser.uid == uid) {
      throw Exception('You cannot delete your own account.');
    }
    try {
      await FirebaseFunctions.instance.httpsCallable('deleteCashierUser').call({
        'uid': uid,
      });
      return;
    } on FirebaseFunctionsException catch (e) {
      if (e.code != 'not-found' && e.code != 'unavailable') {
        throw Exception(e.message ?? 'Could not delete cashier.');
      }
      // Function not deployed: fall through to profile deletion.
    }
    await _db.collection(AppConstants.usersCol).doc(uid).delete();
    if (adminUser != null) {
      await _db.collection(AppConstants.auditLogsCol).add({
        'actorId': adminUser.uid,
        'actorName': adminUser.displayName ?? 'Admin',
        'actorRole': AppConstants.roleAdmin,
        'action': 'DELETE_CASHIER',
        'entityType': 'user',
        'entityId': uid,
        'details': 'Deleted cashier account $name ($email)',
        'createdAt': FieldValue.serverTimestamp(),
      });
    }
  }

  Future<void> sendPasswordReset(String email) async {
    await _auth.sendPasswordResetEmail(email: email.trim());
  }
}
