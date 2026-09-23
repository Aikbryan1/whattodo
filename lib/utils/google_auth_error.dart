import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/services.dart';
import 'package:google_sign_in/google_sign_in.dart';

String googleAuthError(Object error) {
  if (error is GoogleSignInException) {
    return error.code == GoogleSignInExceptionCode.canceled
        ? 'Google sign-in cancelled. No accounts were linked.'
        : 'Google verification failed (${error.code.name}). Check this app’s Google sign-in configuration.';
  }
  if (error is FirebaseAuthException) {
    return switch (error.code) {
      'popup-closed-by-user' || 'cancelled-popup-request' =>
        'Google sign-in cancelled. No accounts were linked.',
      'popup-blocked' =>
        'Allow popups for WhatToDo, then try Google sign-in again.',
      'unauthorized-domain' =>
        'Google sign-in is not configured for this website (unauthorized-domain). Contact the app owner.',
      'operation-not-allowed' =>
        'Google sign-in is disabled in this Firebase project (operation-not-allowed).',
      'account-exists-with-different-credential' =>
        'Sign in with your existing account method first. Then choose Link Google account in your profile.',
      'credential-already-in-use' || 'email-already-in-use' =>
        'This Google account belongs to another WhatToDo account. No accounts or tasks were merged.',
      'provider-already-linked' => 'Google is already linked to this account.',
      'user-mismatch' =>
        'The account changed or Google account did not match. Start again.',
      'no-current-user' =>
        'Sign in to your existing account before linking Google.',
      'network-request-failed' =>
        'Could not connect to Google sign-in. Check your connection and try again.',
      'google-platform-unsupported' =>
        'Google sign-in is unavailable on this platform.',
      _ => 'Google authentication failed (${error.code}). Please try again.',
    };
  }
  if (error is PlatformException) {
    if (error.code == 'channel-error' ||
        error.message?.contains('FirebaseAuthHostApi') == true) {
      return 'Firebase could not connect to the authentication plugin. '
          'Fully close and reopen the app, then try again.';
    }
    return 'Google sign-in is unavailable on this device right now. '
        'Check your connection and try again.';
  }
  // Never display tokens or raw provider error details.
  return 'Google sign-in was not completed. Please try again.';
}
