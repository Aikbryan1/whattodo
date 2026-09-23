/// No destructive action runs until explicit confirmation and reauthentication
/// succeed for the same account. Exceptions/cancellation propagate to the UI.
class AccountDeletionGuard {
  bool _running = false;

  Future<void> run({
    required String confirmation,
    required String uid,
    required String? Function() currentUid,
    required Future<void> Function() reauthenticate,
    required Future<void> Function() delete,
  }) async {
    if (confirmation != 'DELETE') {
      throw StateError('Type DELETE exactly to confirm account deletion.');
    }
    if (_running) throw StateError('Account deletion is already running.');
    void checkAccount() {
      if (currentUid() != uid) {
        throw StateError('The signed-in account changed. Start again.');
      }
    }

    _running = true;
    try {
      checkAccount();
      await reauthenticate();
      checkAccount();
      await delete();
    } finally {
      _running = false;
    }
  }
}
