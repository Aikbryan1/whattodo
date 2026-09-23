import 'dart:async';
import 'package:flutter_test/flutter_test.dart';
import 'package:whattodo/services/account_deletion_guard.dart';

void main() {
  test('only exact DELETE permits reauthentication then deletion', () async {
    final guard = AccountDeletionGuard();
    final events = <String>[];
    Future<void> run(String text) => guard.run(
      confirmation: text,
      uid: 'a',
      currentUid: () => 'a',
      reauthenticate: () async => events.add('reauth'),
      delete: () async => events.add('delete'),
    );
    for (final text in ['', 'delete', ' DELETE', 'DELETE ']) {
      await expectLater(run(text), throwsStateError);
    }
    expect(events, isEmpty);
    await run('DELETE');
    expect(events, ['reauth', 'delete']);
  });

  test('cancelled or failed reauthentication never deletes', () async {
    var deleted = false;
    await expectLater(
      AccountDeletionGuard().run(
        confirmation: 'DELETE',
        uid: 'a',
        currentUid: () => 'a',
        reauthenticate: () async => throw StateError('cancelled'),
        delete: () async => deleted = true,
      ),
      throwsStateError,
    );
    expect(deleted, false);
  });

  test('account switch during reauthentication prevents deletion', () async {
    var uid = 'a';
    var deleted = false;
    await expectLater(
      AccountDeletionGuard().run(
        confirmation: 'DELETE',
        uid: uid,
        currentUid: () => uid,
        reauthenticate: () async => uid = 'b',
        delete: () async => deleted = true,
      ),
      throwsStateError,
    );
    expect(deleted, false);
  });

  test('deletion failure propagates and a new attempt is possible', () async {
    final guard = AccountDeletionGuard();
    var attempts = 0;
    Future<void> run() => guard.run(
      confirmation: 'DELETE',
      uid: 'a',
      currentUid: () => 'a',
      reauthenticate: () async {},
      delete: () async {
        if (++attempts == 1) throw StateError('network failure');
      },
    );
    await expectLater(run(), throwsStateError);
    await run();
    expect(attempts, 2);
  });

  test('duplicate submissions cannot run two deletions', () async {
    final guard = AccountDeletionGuard();
    final gate = Completer<void>();
    var deletes = 0;
    Future<void> run() => guard.run(
      confirmation: 'DELETE',
      uid: 'a',
      currentUid: () => 'a',
      reauthenticate: () => gate.future,
      delete: () async => deletes++,
    );
    final first = run();
    await expectLater(run(), throwsStateError);
    gate.complete();
    await first;
    expect(deletes, 1);
  });
}
