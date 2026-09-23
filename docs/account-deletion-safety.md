# Account deletion safety

Scope confirmed by the user: delete the Firebase login only. Do not delete cloud or local task data. The warning explicitly says cloud tasks remain stored but cannot be accessed through the deleted account, and reusing the email does not restore the former UID's data. Guest tasks and device settings remain intact. The Google account itself is not deleted.

Previously, the app called `user.delete()` after a yes/no dialog, then requested a password only on `requires-recent-login`. This omitted Google-only reauthentication, exact typed confirmation, and an explanation of retained cloud data.

The new flow requires exact `DELETE`, reauthenticates the captured Firebase user with a linked password or Google provider, checks that the active UID has not changed, and only then calls `user.delete()`. Google uses Firebase popup reauthentication on web and a Google ID token with Firebase credential reauthentication on supported native platforms. It never signs in as a different Firebase user to perform deletion. Linked accounts can choose either provider. Firebase's recent-login requirements still apply: https://firebase.google.com/docs/auth/flutter/manage-users

The dialog disables duplicate submissions and dismissal during the operation. Provider cancellation, credential errors, unsupported providers, and failures are visible. A network error is reported as unconfirmed deletion, because a lost response cannot prove whether the server committed it. No task cleanup or success message runs after a failed operation. Normal auth-state navigation handles a successful deletion. Existing Firebase project-side deletion triggers, if any, were not inspected; none were added here.

Password visibility is available for login, registration confirmation, add-password fields, change-password fields, and deletion reauthentication. Each field has its own show/hide control.

## Exact files

Changed:
- `lib/services/auth_service.dart`
- `lib/screens/auth_screen.dart`

Added:
- `lib/services/account_deletion_guard.dart`
- `lib/widgets/delete_account_dialog.dart`
- `lib/widgets/password_input.dart`
- `test/account_deletion_guard_test.dart`
- `test/delete_account_dialog_test.dart`
- `test/password_input_test.dart`
- `docs/account-deletion-safety.md`

No task storage, synchronization, recurrence, Android native, security rules, dependency, or Firebase configuration changes were made for this task.

## Validation

- `dart analyze`: exit 0; no errors or warnings. Two existing informational notices about `dart:html` in `web_notification_service_web.dart` remain.
- `flutter test --no-pub`: 48 passed, including nine new tests. Coverage includes exact confirmation, cancellation/reauthentication failure preventing deletion, account switching, duplicate submission, propagated deletion failure and retry, visible dialog errors, and independent password visibility.
- Tests use injected callbacks; live Firebase deletion and Google provider behavior were not tested. No live accounts were deleted.

## Manual checks with disposable accounts

1. Email/password account: verify the warning; confirm lowercase, whitespace, and empty confirmation do not enable deletion. Cancel and verify login/tasks remain. Enter `DELETE` with a wrong password: failure stays visible. Retry with the correct password: verify the Firebase Auth record is gone, while Firestore task documents and local caches remain.
2. Google-only account on web and Android: cancel Google verification, choose a different Google account, and block the browser popup. Each must stop deletion with a visible explanation. Verify successful deletion using the linked account. Check a linked Google/password account can choose either method.
3. Test offline/network failure and stale login. No task data should be removed and no success should be claimed on failure. For an uncertain network response, inspect Firebase Auth or try signing in before retrying. Confirm no duplicate deletion operation starts from repeated taps.
4. Toggle visibility in every password field: sign-in, registration confirmation, add password and confirmation, change current/new/confirmation, and deletion current password. Confirm toggling preserves text and does not reveal another field.
5. Confirm guest task access and normal account-change behavior after deletion. Retained signed-in task caches belong to the former UID and are not silently converted to guest tasks. Check existing reminders and ordinary task operations still behave normally.
