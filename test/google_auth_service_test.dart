import 'dart:async';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:whattodo/services/google_auth_service.dart';
import 'package:whattodo/utils/google_auth_error.dart';

class FakeResult implements UserCredential {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class FakeUser implements User {
  FakeUser(this.uid);
  @override
  final String uid;
  final calls = <String>[];
  @override
  List<UserInfo> get providerData => [];
  @override
  Future<UserCredential> linkWithPopup(AuthProvider provider) async {
    calls.add('linkPopup');
    return FakeResult();
  }

  @override
  Future<UserCredential> linkWithCredential(AuthCredential credential) async {
    calls.add('linkCredential');
    return FakeResult();
  }

  @override
  Future<UserCredential> reauthenticateWithPopup(AuthProvider provider) async {
    calls.add('reauthPopup');
    return FakeResult();
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class FakeAuth implements FirebaseAuth {
  @override
  User? currentUser;
  final calls = <String>[];
  Object? failure;
  @override
  Future<UserCredential> signInWithPopup(AuthProvider provider) async {
    calls.add('popup');
    expect(provider.providerId, 'google.com');
    if (failure != null) throw failure!;
    return FakeResult();
  }

  @override
  Future<UserCredential> signInWithCredential(AuthCredential credential) async {
    calls.add('credential');
    return FakeResult();
  }

  @override
  Future<void> signOut() async {
    calls.add('signOut');
    currentUser = null;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  test(
    'web sign-in, linking, reauthentication and sign-out never invoke native Google',
    () async {
      final auth = FakeAuth();
      final user = FakeUser('existing');
      final service = GoogleAuthService(
        auth: () => auth,
        isWeb: true,
        nativeCredential: () async => throw StateError('unsupported Web API'),
      );
      await service.signIn();
      auth.currentUser = user;
      await service.link();
      await service.reauthenticate(user);
      expect(user.calls, ['linkPopup', 'reauthPopup']);
      expect(auth.currentUser?.uid, 'existing');
      await service.signOut();
      expect(auth.calls, ['popup', 'signOut']);
      expect(auth.currentUser, isNull);
    },
  );
  test(
    'native credential failure or cancellation never signs into Firebase',
    () async {
      final auth = FakeAuth();
      final service = GoogleAuthService(
        auth: () => auth,
        isWeb: false,
        nativeCredential: () async => throw StateError('cancelled'),
      );
      await expectLater(service.signIn(), throwsStateError);
      expect(auth.calls, isEmpty);
    },
  );
  test('native sign-in exchanges credentials with Firebase', () async {
    final auth = FakeAuth();
    final service = GoogleAuthService(
      auth: () => auth,
      isWeb: false,
      nativeCredential: () async =>
          GoogleAuthProvider.credential(idToken: 'test-only'),
    );
    await service.signIn();
    expect(auth.calls, ['credential']);
  });
  test(
    'linking stops if the account changes during native verification',
    () async {
      final auth = FakeAuth()..currentUser = FakeUser('a');
      final original = auth.currentUser! as FakeUser;
      final gate = Completer<AuthCredential>();
      final service = GoogleAuthService(
        auth: () => auth,
        isWeb: false,
        nativeCredential: () => gate.future,
      );
      final attempt = service.link();
      auth.currentUser = FakeUser('b');
      gate.complete(GoogleAuthProvider.credential(idToken: 'test-only'));
      await expectLater(
        attempt,
        throwsA(
          isA<FirebaseAuthException>().having(
            (e) => e.code,
            'code',
            'user-mismatch',
          ),
        ),
      );
      expect(original.calls, isEmpty);
      expect(auth.calls, isEmpty);
    },
  );
  test(
    'existing-account conflict propagates without automatic linking',
    () async {
      final auth = FakeAuth()
        ..failure = FirebaseAuthException(
          code: 'account-exists-with-different-credential',
        );
      final service = GoogleAuthService(auth: () => auth, isWeb: true);
      await expectLater(
        service.signIn(),
        throwsA(isA<FirebaseAuthException>()),
      );
      expect(auth.calls, ['popup']);
      expect(
        googleAuthError(auth.failure!),
        contains('existing account method'),
      );
    },
  );
  test(
    'Google errors distinguish popup, domain and provider failures without exposing details',
    () {
      for (final code in [
        'popup-blocked',
        'unauthorized-domain',
        'operation-not-allowed',
      ]) {
        final message = googleAuthError(
          FirebaseAuthException(code: code, message: 'secret-token'),
        );
        expect(message, isNot(contains('secret-token')));
        expect(message, isNot(contains('not completed')));
      }
      expect(
        googleAuthError(FirebaseAuthException(code: 'popup-closed-by-user')),
        contains('cancelled'),
      );
    },
  );
}
