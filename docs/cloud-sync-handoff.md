# Cloud synchronization repair — 22 September 2026

## Root cause and evidence

The original `CloudTaskSyncService.isEnabledFor` defaulted the browser-local `cloud_sync_enabled_<uid>` preference to false. `HomeScreen._loadCloudTasks` subscribed only when cloud tasks already existed, that preference was enabled, or guest import enabled it. A fresh signed-in account with no cloud tasks never entered any of these paths. `TaskStorage` then called `uploadTasksIfEnabled`, which silently skipped uploads. Authentication success did not imply task synchronization.

Two additional data-loss paths were present: startup saved the empty local list before fetching cloud data when no local cache existed, and `uploadTasks` deleted every cloud document absent from its supplied local list. A stale browser could therefore erase another browser's tasks. Deferred writes also depended on mutable active-account state, and cloud startup failures were only printed to the debug console.

The pre-change files are retained locally under `.dart_tool/cloud-sync-baseline/` for comparison. In that snapshot, see `lib/screens/home_screen.dart` lines 150–168 and 195–224, and `lib/services/cloud_task_sync_service.dart` methods `isEnabledFor`, `uploadTasks`, and `uploadTasksIfEnabled`.

## Changes

Every signed-in UID now starts a Firestore listener for `users/<uid>/tasks`. Local persistence stores tasks and pending per-task operations together. Only explicitly changed task IDs are uploaded or deleted; an empty local list on startup never replaces the cloud collection. Acknowledgements cannot discard newer edits. Cached snapshots preserve local data until a server snapshot arrives, and pending edits are overlaid on incoming data.

Old list-format account caches remain readable. On their first server reconciliation, local IDs missing remotely are imported without replacing existing remote IDs. Existing unsynchronized tasks must be recovered by opening the updated app in the original browser; do not clear that browser's storage first. Historical caches cannot distinguish a never-uploaded task from an old remotely deleted task, so this one-time migration favors retaining missing tasks.

Account scope is captured before asynchronous writes. Home state and open task routes reset on account changes. Notification payloads carry the owning UID, allowing background completion/snooze to update that account's local cache and queue synchronization. Local writes and reminder scheduling do not wait for Firestore commits. Guest storage remains local; import requires the existing explicit choice.

Loading, offline/pending state, and cloud read/write errors are visible with Retry. Corrupt local data produces a visible load failure rather than an empty cloud upload. Concurrent edits to the same task use the last accepted document write; this does not provide field-level conflict resolution.

## Exact source files changed

- `lib/main.dart`: account-keyed home state and dismissal of prior-account routes.
- `lib/screens/home_screen.dart`: unconditional signed-in synchronization, safe local loading and delta saves, status and Retry.
- `lib/screens/edit_task_screen.dart`: capture the task editor's storage scope.
- `lib/screens/critical_alarm_screen.dart`: capture scope for snooze persistence.
- `lib/services/cloud_task_sync_service.dart`: UID-scoped listeners, explicit task operations, retries and visible failures.
- `lib/services/notification_service.dart`: task-owner payloads and scoped background actions.
- `lib/utils/task_storage.dart`: durable scoped task cache and pending operations; distinct IDs for recurring active/history records.

## Files added

- `lib/models/task_sync_state.dart`
- `test/cloud_task_sync_test.dart`
- `test/task_storage_sync_test.dart`
- `docs/cloud-sync-handoff.md`

No Android manifest/native changes, dependency changes, Firebase configuration changes, or security-rule changes were needed. Authentication and Firebase options were inspected: both platform configurations target `device-streaming-33c22405`. The checked-in rules restrict task access to `request.auth.uid == userId` and validate the document's task ID. Actual deployed rules and project configuration have not been verified or changed.

## Validation

- `dart analyze`: exit 0; two existing informational notices in untouched `lib/services/web_notification_service_web.dart` about deprecated `dart:html` and web-only library usage. No errors or warnings.
- `flutter test --no-pub`: 39 tests passed, including 14 new synchronization/storage tests. These cover two simulated clients, first upload, empty-browser safety, offline persistence, explicit deletion, stale local lists, legacy migration, revision acknowledgement, account switching, visible failures/retry, and scoped notification completion. Existing reminder/recurrence tests passed. Storage-only tests log unavailable native plugins; these are not device delivery tests.
- `flutter build web`: exit 0; generated `build/web` in 111.4 seconds. The build reported a missing CupertinoIcons font-family warning. No font/dependency changes were made as part of this repair.

The tests use a fake cloud backend. They do not establish that real Firebase access, deployed security rules, browser networking, or Android notification delivery works.

## Required manual verification

1. Serve the updated build in two separate browsers. Sign in to the same account and verify the same Firebase UID/project. Keep the original browser's local storage intact so previously local tasks can migrate. Wait for the cloud status to finish loading.
2. Create a uniquely named task in browser A. Confirm its document in `users/<uid>/tasks`, then confirm it appears in browser B without refreshing. Create a task in B and confirm A receives it.
3. Edit, favourite, complete, and delete individual tasks from each browser. Confirm the other browser updates and unrelated tasks remain. Open a third fresh browser and verify its initially empty cache does not delete anything.
4. Disconnect one browser, edit/create/delete tasks, reload while offline, then reconnect. Confirm local changes persist and synchronize. If the connection times out, confirm the visible status and Retry recover it.
5. Using a test environment or emulator, deny task reads/writes. Confirm visible failure status, intact local tasks, and recovery with Retry after restoring access. Verify deployed rules deny another UID's task path; this has not been emulator-tested here.
6. Sign out and switch accounts. Confirm task lists, editor routes, queued writes, and guest tasks remain isolated. Sign back into the original account and confirm its pending changes upload.
7. On Android, create offline reminders and test body tap, Open, Completed, snooze, and recurring history. Completed must retain the foreground app and persist locally; reopen WhatToDo online and confirm that account's change synchronizes. Existing pre-update notifications should be rescheduled by opening the updated app so they carry their owner UID.

No real two-browser Firebase test, deployment, or Android device test was performed for this repair.
