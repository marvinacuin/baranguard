import 'dart:io';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/services.dart';

String appErrorMessage(
  Object error, {
  String fallback = 'Something went wrong. Please try again.',
}) {
  if (error is FirebaseAuthException) {
    switch (error.code) {
      case 'invalid-credential':
      case 'user-not-found':
      case 'wrong-password':
        return 'Incorrect email or password.';
      case 'invalid-email':
        return 'Please enter a valid email address.';
      case 'email-already-in-use':
        return 'An account already exists with this email.';
      case 'weak-password':
        return 'Please use a stronger password.';
      case 'too-many-requests':
        return 'Too many attempts. Please try again later.';
      case 'network-request-failed':
        return 'No internet connection. Please connect to the internet and try again.';
      case 'email-not-verified':
        return 'Please verify your email before logging in.';
      case 'user-disabled':
        return 'This account has been disabled. Please contact the administrator.';
    }
  }

  if (error is SocketException ||
      (error is FirebaseException &&
          (error.code == 'network-request-failed' ||
              error.code == 'unavailable'))) {
    return 'No internet connection. Please connect to the internet and try again.';
  }

  if (error is PlatformException && error.code == 'network_error') {
    return 'No internet connection. Please connect to the internet and try again.';
  }

  return fallback;
}
