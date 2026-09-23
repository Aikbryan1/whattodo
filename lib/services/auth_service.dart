import 'account_deletion_guard.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'google_auth_service.dart';

class AuthService {
  AuthService._();

  static final AuthService instance = AuthService._();

  final _google = GoogleAuthService();
  bool _initialized = false;
  String? configurationError;

  bool get isConfigured => _initialized;

  Stream<User?> get authStateChanges => _initialized
      ? FirebaseAuth.instance.authStateChanges()
      : Stream.value(null);

  Stream<User?> get userChanges =>
      _initialized ? FirebaseAuth.instance.userChanges() : Stream.value(null);

  User? get currentUser =>
      _initialized ? FirebaseAuth.instance.currentUser : null;

  Future<void> initialize() async {
    if (_initialized || configurationError != null) {
      return;
    }

    if (Firebase.apps.isEmpty) {
      configurationError =
          'Firebase is not configured for this app yet. '
          'Run FlutterFire configuration first.';
      return;
    }

    // Firebase email/password and Web OAuth do not depend on the native
    // Google SDK. Initialize that SDK lazily only for native Google operations.
    _initialized = true;
  }

  Future<UserCredential> signInWithEmailAndPassword(
    String email,
    String password,
  ) async {
    _requireConfiguration();
    _validateCredentials(email, password);
    return FirebaseAuth.instance.signInWithEmailAndPassword(
      email: email.trim(),
      password: password,
    );
  }

  Future<UserCredential> createUserWithEmailAndPassword(
    String email,
    String password,
    String nickname,
  ) async {
    _requireConfiguration();
    _validateCredentials(email, password);
    if (nickname.trim().length < 2) {
      throw const AuthInputException(
        'Use a nickname with at least 2 characters.',
      );
    }

    final credential = await FirebaseAuth.instance
        .createUserWithEmailAndPassword(
          email: email.trim(),
          password: password,
        );
    await credential.user?.updateDisplayName(nickname.trim());
    await credential.user?.sendEmailVerification();
    await credential.user?.reload();
    return credential;
  }

  Future<void> resendEmailVerification() async {
    _requireConfiguration();
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      throw const AuthInputException('Sign in before verifying your email.');
    }

    await user.sendEmailVerification();
  }

  Future<void> linkEmailPassword({
    required String password,
    required String confirmation,
  }) async {
    _requireConfiguration();
    if (password.length < 6) {
      throw const AuthInputException(
        'Use a password with at least 6 characters.',
      );
    }
    if (password != confirmation) {
      throw const AuthInputException('The passwords do not match.');
    }
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      throw const AuthInputException('Sign in before adding a password.');
    }
    if (user.providerData.any(
      (provider) => provider.providerId == 'password',
    )) {
      throw const AuthInputException('This account already has a password.');
    }
    final email = user.email;
    if (email == null || email.isEmpty) {
      throw const AuthInputException(
        'This account does not have an email address for password sign-in.',
      );
    }
    await user.linkWithCredential(
      EmailAuthProvider.credential(email: email, password: password),
    );
    await user.reload();
  }

  Future<bool> refreshEmailVerificationStatus() async {
    _requireConfiguration();
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return false;
    await user.reload();
    return FirebaseAuth.instance.currentUser?.emailVerified ?? false;
  }

  Future<void> sendPasswordResetEmail(String email) async {
    _requireConfiguration();
    if (email.trim().isEmpty) {
      throw const AuthInputException('Enter your email address.');
    }
    await FirebaseAuth.instance.sendPasswordResetEmail(email: email.trim());
  }

  Future<void> updateNickname(String nickname) async {
    _requireConfiguration();
    if (nickname.trim().length < 2) {
      throw const AuthInputException(
        'Use a nickname with at least 2 characters.',
      );
    }
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      throw const AuthInputException('Sign in before editing your nickname.');
    }
    await user.updateDisplayName(nickname.trim());
    await user.reload();
  }

  Future<void> reauthenticateAndUpdatePassword({
    required String currentPassword,
    required String newPassword,
  }) async {
    _requireConfiguration();
    if (currentPassword.isEmpty) {
      throw const AuthInputException('Enter your current password.');
    }
    if (newPassword.length < 6) {
      throw const AuthInputException(
        'Use a password with at least 6 characters.',
      );
    }
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      throw const AuthInputException('Sign in before changing your password.');
    }
    if (!user.providerData.any(
      (provider) => provider.providerId == 'password',
    )) {
      throw const AuthInputException(
        'Password changes are only available for email accounts.',
      );
    }
    final email = user.email;
    if (email == null || email.isEmpty) {
      throw const AuthInputException(
        'This account does not have an email password.',
      );
    }
    final credential = EmailAuthProvider.credential(
      email: email,
      password: currentPassword,
    );
    await user.reauthenticateWithCredential(credential);
    await user.updatePassword(newPassword);
  }

  Future<UserCredential> signInWithGoogle() {
    _requireConfiguration();
    return _google.signIn();
  }

  Future<void> linkGoogleAccount() async {
    _requireConfiguration();
    await _google.link();
  }

  Future<void> signOut() async {
    _requireConfiguration();
    await _google.signOut();
  }

  final _deletionGuard = AccountDeletionGuard();

  /// Intentionally login-only. Never remove local or cloud task data here.
  Future<void> deleteAccount({
    required String uid,
    required String confirmation,
    required String provider,
    String? password,
  }) async {
    _requireConfiguration();
    final user = FirebaseAuth.instance.currentUser;
    if (user == null || user.uid != uid) {
      throw const AuthInputException(
        'The signed-in account changed. Start again.',
      );
    }
    if (!user.providerData.any((item) => item.providerId == provider)) {
      throw const AuthInputException(
        'Choose a sign-in method linked to this account.',
      );
    }
    await _deletionGuard.run(
      confirmation: confirmation,
      uid: uid,
      currentUid: () => FirebaseAuth.instance.currentUser?.uid,
      reauthenticate: () async {
        if (provider == 'password') {
          final email = user.email;
          if (email == null || password == null || password.isEmpty) {
            throw const AuthInputException('Enter your current password.');
          }
          await user.reauthenticateWithCredential(
            EmailAuthProvider.credential(email: email, password: password),
          );
        } else if (provider == 'google.com') {
          await _google.reauthenticate(user);
        } else {
          throw const AuthInputException(
            'Account deletion is unavailable for this sign-in method.',
          );
        }
      },
      delete: user.delete,
    );
  }

  bool get isEmailPasswordUser =>
      FirebaseAuth.instance.currentUser?.providerData.any(
        (provider) => provider.providerId == 'password',
      ) ??
      false;

  void _requireConfiguration() {
    if (!_initialized) {
      throw StateError(
        configurationError ??
            'Firebase authentication has not been initialized.',
      );
    }
  }

  void _validateCredentials(String email, String password) {
    if (email.trim().isEmpty) {
      throw const AuthInputException('Enter your email address.');
    }

    if (password.length < 6) {
      throw const AuthInputException(
        'Use a password with at least 6 characters.',
      );
    }
  }
}

class AuthInputException implements Exception {
  const AuthInputException(this.message);

  final String message;

  @override
  String toString() => message;
}
