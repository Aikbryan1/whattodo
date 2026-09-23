import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:google_sign_in/google_sign_in.dart';

/// Web uses Firebase's popup flow; google_sign_in.authenticate is native-only.
class GoogleAuthService {
  GoogleAuthService({
    FirebaseAuth Function()? auth,
    this.isWeb = kIsWeb,
    Future<AuthCredential> Function()? nativeCredential,
  }) : _auth = auth ?? (() => FirebaseAuth.instance),
       _nativeCredential = nativeCredential ?? _getNativeCredential;

  final FirebaseAuth Function() _auth;
  final bool isWeb;
  final Future<AuthCredential> Function() _nativeCredential;
  static Future<void>? _nativeInitialization;

  static Future<void> _initializeNative() async {
    try {
      await (_nativeInitialization ??= GoogleSignIn.instance.initialize());
    } catch (_) {
      _nativeInitialization = null;
      rethrow;
    }
  }

  static Future<AuthCredential> _getNativeCredential() async {
    await _initializeNative();
    if (!GoogleSignIn.instance.supportsAuthenticate()) {
      throw FirebaseAuthException(code: 'google-platform-unsupported');
    }
    final account = await GoogleSignIn.instance.authenticate();
    final token = account.authentication.idToken;
    if (token == null || token.isEmpty) {
      throw FirebaseAuthException(code: 'google-missing-token');
    }
    return GoogleAuthProvider.credential(idToken: token);
  }

  GoogleAuthProvider _provider() =>
      GoogleAuthProvider()..setCustomParameters({'prompt': 'select_account'});

  Future<UserCredential> signIn() {
    // Invoke popup directly from the button gesture, without native SDK awaits.
    if (isWeb) return _auth().signInWithPopup(_provider());
    return _signInNative();
  }

  Future<UserCredential> _signInNative() async =>
      _auth().signInWithCredential(await _nativeCredential());

  Future<UserCredential> link() async {
    final user = _auth().currentUser;
    if (user == null) throw FirebaseAuthException(code: 'no-current-user');
    if (user.providerData.any((p) => p.providerId == 'google.com')) {
      throw FirebaseAuthException(code: 'provider-already-linked');
    }
    // Linking requires an authenticated existing account AND proof of Google
    // ownership. Never merge task collections or link based on email equality.
    if (isWeb) return user.linkWithPopup(_provider());
    final credential = await _nativeCredential();
    if (_auth().currentUser?.uid != user.uid) {
      throw FirebaseAuthException(code: 'user-mismatch');
    }
    return user.linkWithCredential(credential);
  }

  Future<UserCredential> reauthenticate(User user) {
    if (isWeb) return user.reauthenticateWithPopup(_provider());
    return _reauthenticateNative(user);
  }

  Future<UserCredential> _reauthenticateNative(User user) async {
    final credential = await _nativeCredential();
    if (_auth().currentUser?.uid != user.uid) {
      throw FirebaseAuthException(code: 'user-mismatch');
    }
    return user.reauthenticateWithCredential(credential);
  }

  Future<void> signOut() async {
    // Google SDK failure must not leave the Firebase account signed in.
    await _auth().signOut();
    if (!isWeb && _nativeInitialization != null) {
      try {
        await GoogleSignIn.instance.signOut();
      } catch (_) {
        debugPrint('Google session cleanup failed after Firebase sign-out.');
      }
    }
  }
}
