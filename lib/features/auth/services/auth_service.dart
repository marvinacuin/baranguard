import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';

class AuthService {
  final FirebaseAuth _auth = FirebaseAuth.instance;
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;

  // =========================
  // LOGIN
  // =========================

  Future<UserCredential> login({
    required String email,
    required String password,
  }) async {
    final credential = await _auth.signInWithEmailAndPassword(
      email: email,
      password: password,
    );

    final user = credential.user;

    if (user == null) {
      throw Exception("User account not found.");
    }

    await user.reload();

    final refreshedUser = _auth.currentUser;

    if (refreshedUser == null) {
      throw Exception("Unable to load user account.");
    }

    // Check the user's role in Firestore.
    final userDoc = await _firestore
        .collection("users")
        .doc(refreshedUser.uid)
        .get();

    final role = userDoc.data()?["role"];

    // Admin accounts do NOT need email verification.
    if (role == "Admin") {
      return credential;
    }

    // Citizens MUST verify their email.
    if (!refreshedUser.emailVerified) {
      await _auth.signOut();

      throw FirebaseAuthException(
        code: 'email-not-verified',
        message: 'Please verify your email before logging in.',
      );
    }

    return credential;
  }

  // =========================
  // REGISTER
  // =========================

  Future<UserCredential> register({
    required String fullName,
    required String address,
    required String contactNumber,
    required String birthDate,
    required int age,
    required String email,
    required String password,
  }) async {
    // 1. Create Firebase Authentication account
    late final UserCredential credential;

    try {
      credential = await _auth.createUserWithEmailAndPassword(
        email: email,
        password: password,
      );
    } on FirebaseAuthException catch (error) {
      if (error.code != 'email-already-in-use') rethrow;

      final recoveryCredential = await _auth.signInWithEmailAndPassword(
        email: email,
        password: password,
      );
      final recoveryUser = recoveryCredential.user;

      if (recoveryUser == null) {
        throw FirebaseAuthException(code: 'user-not-found');
      }

      final profileReference = _firestore
          .collection('users')
          .doc(recoveryUser.uid);

      final existingProfile = await profileReference.get();

      if (existingProfile.exists) {
        await _auth.signOut();
        throw error;
      }

      if (!recoveryUser.emailVerified) {
        await recoveryUser.sendEmailVerification();
      }

      final profileCreated = await _firestore.runTransaction<bool>((
        transaction,
      ) async {
        final profileSnapshot = await transaction.get(profileReference);

        if (profileSnapshot.exists) return false;

        transaction.set(profileReference, {
          'uid': recoveryUser.uid,
          'fullName': fullName,
          'address': address,
          'contactNumber': contactNumber,
          'birthDate': birthDate,
          'age': age,
          'email': email,
          'role': 'Citizen',
          'isVerified': false,
          'createdAt': FieldValue.serverTimestamp(),
        });

        return true;
      });

      if (!profileCreated) {
        await _auth.signOut();
        throw error;
      }

      return recoveryCredential;
    }

    final user = credential.user;

    if (user == null) {
      throw Exception("Firebase user was not created.");
    }

    final uid = user.uid;

    // 2. Send email verification
    await user.sendEmailVerification();

    debugPrint('REGISTER: verification email completed');

    // 3. Create Firestore user document
    debugPrint('REGISTER: before Firestore profile write');
    debugPrint(
      'REGISTER: auth present before profile write: ${_auth.currentUser != null}',
    );
    await _firestore.collection("users").doc(uid).set({
      "uid": uid,
      "fullName": fullName,
      "address": address,
      "contactNumber": contactNumber,
      "birthDate": birthDate,
      "age": age,
      "email": email,
      "role": "Citizen",
      "isVerified": false,
      "createdAt": FieldValue.serverTimestamp(),
    });

    debugPrint('REGISTER: Firestore profile write completed');

    return credential;
  }

  // =========================
  // EMAIL VERIFICATION
  // =========================

  Future<bool> isEmailVerified() async {
    final user = _auth.currentUser;

    if (user == null) return false;

    await user.reload();

    return _auth.currentUser!.emailVerified;
  }

  // =========================
  // LOGOUT
  // =========================

  Future<void> logout() async {
    await _auth.signOut();
  }

  // =========================
  // PASSWORD RESET
  // =========================

  Future<void> resetPassword({required String email}) async {
    await _auth.sendPasswordResetEmail(email: email);
  }

  Future<void> changePassword({
    required String currentPassword,
    required String newPassword,
  }) async {
    final user = _auth.currentUser;
    if (user == null) {
      throw FirebaseAuthException(code: 'user-not-found');
    }

    final email = user.email;
    if (email == null || email.trim().isEmpty) {
      throw FirebaseAuthException(code: 'missing-email');
    }

    final credential = EmailAuthProvider.credential(
      email: email,
      password: currentPassword,
    );
    await user.reauthenticateWithCredential(credential);
    await user.updatePassword(newPassword);
  }
}
