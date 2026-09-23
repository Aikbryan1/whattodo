# Smart Reminder implementation handoff

Date: 2026-09-14. Project: `C:\Apps\FlutterProjects\whattodo`.

## Existing files changed

| File | Change |
| --- | --- |
| `lib/models/task.dart` | Priority enum, field, backward-compatible JSON |
| `lib/screens/add_task_screen.dart` | Hourly/custom-hour recurrence and priority selection |
| `lib/screens/edit_task_screen.dart` | Hourly/custom-hour recurrence, priority change detection and saving |
| `lib/screens/home_screen.dart` | Smart Reminder settings section |
| `lib/screens/task_details_screen.dart` | Hourly recurrence label and selected priority |
| `lib/services/notification_service.dart` | Priority/quiet channels, optional native launch synchronization, preserved actions |
| `lib/utils/task_completion.dart` | Preserve priority in completed recurring history |
| `lib/utils/task_launcher.dart` | Open explicit selected Android activities; preserve legacy URLs |
| `lib/utils/task_recurrence.dart` | Hour calculations and positive interval guard |
| `lib/widgets/task_launch_picker.dart` | Persistent preferred choices and Android picker |
| `pubspec.yaml` | Local Android plugin dependency and preferences test interface |
| `pubspec.lock` | Resolved local dependency |

## Files added

- `lib/services/smart_reminder_preferences.dart`
- `lib/utils/reminder_policy.dart`
- `lib/widgets/smart_reminder_settings.dart`
- `lib/widgets/task_priority_picker.dart`
- `packages/smart_reminders/pubspec.yaml`
- `packages/smart_reminders/lib/smart_reminders.dart`
- `packages/smart_reminders/android/build.gradle`
- `packages/smart_reminders/android/src/main/AndroidManifest.xml`
- `packages/smart_reminders/android/src/main/java/com/example/whattodo/smartreminders/SmartRemindersPlugin.java`
- `packages/smart_reminders/android/src/main/java/com/example/whattodo/smartreminders/CriticalAlarms.java`
- `packages/smart_reminders/android/src/main/java/com/example/whattodo/smartreminders/CriticalReminderReceiver.java`
- `packages/smart_reminders/android/src/main/java/com/example/whattodo/smartreminders/RestoreCriticalRemindersReceiver.java`
- `test/smart_reminders_test.dart`
- `test/smart_reminder_flows_test.dart`
- `docs/development-log.md`
- `docs/smart-reminder-handoff.md`

Flutter also refreshed `android/app/src/main/java/io/flutter/plugins/GeneratedPluginRegistrant.java` to register the plugin, `.flutter-plugins-dependencies`, `.dart_tool/package_config.json`, and generated package/build caches. Those are generated artifacts, not hand-maintained source changes.

## Verification results

- `flutter pub get --offline`: passed.
- `dart analyze`: passed, no issues.
- `flutter test --no-pub`: passed, 17 tests. Android platform behavior is mocked in these tests.
- `flutter build apk --debug --no-pub`: passed. Installable debug APK: `build/app/outputs/flutter-apk/app-debug.apk`.
- Merged manifest: required receiver declarations and scoped launcher query verified; broad/sensitive permissions excluded.
- Android 17 emulator: install/launch, Settings rendering, native system picker, adding/removing a Clock preference, and Critical consent cancellation verified. The smoke installation preceded the final rebuild of the ordinary-notification fallback error handling; that final change was verified by a flow test and APK rebuild.
- Real phone: pending. Due-time/background delivery is not established by these checks.

The build emitted an existing `flutter_timezone` Kotlin Gradle Plugin migration warning. During emulator use, the existing theme/launcher-icon retry message also appeared: MainActivity still references launcher aliases absent from the main manifest. These pre-existing branding files were not edited in this Smart Reminder pass.

## Android/native changes

The new local plugin contributes its manifest through normal Android manifest merging. The app's existing main manifest and MainActivity are retained.

- Adds a scoped `MAIN` / `LAUNCHER` query for app labels and the chooser fallback. It does not request `QUERY_ALL_PACKAGES`.
- Adds non-exported Critical delivery and restoration receivers; restoration listens for boot, app replacement, and clock changes.
- Reuses the existing exact-alarm and reboot permissions. No usage-access permission, accessibility service, overlay, foreground service, full-screen intent, or background-launch bypass is added.
- Persists native auto-open authorization/consent and the pending launch schedule in private preferences so receivers do not need a running Flutter activity.
- Uses the system `ACTION_PICK_ACTIVITY` picker first. If absent, presents a one-time launcher-activity list. The fallback does not run continuously and does not save the inventory.

## Real Android phone checks

Install a fresh debug build over the current app **without clearing its data**, then do these checks. A full rebuild/install is necessary for the new plugin; hot reload is insufficient.

1. Open existing saved tasks. Check title, icon, favourites, completed status, recurrence/history, themes and filters. Existing tasks should show Normal priority and their existing destinations should still open.
2. In Settings, enable reminders and allow notifications. For precise timing, allow Alarms & reminders. Send the existing test reminder and wait at least 10 seconds.
3. Under Preferred Apps, choose two installed apps, including one absent from the old fixed list. Cancel the picker once and confirm nothing is added. Select an existing app again and confirm it is not duplicated. Restart WhatToDo and confirm both choices persist.
4. Add a task with a preferred app. Edit it to choose the other app. Remove that app from Preferred Apps and confirm the existing task retains its link. Add a website task using `example.com`; verify it saves as an HTTPS destination.
5. Add an Hourly task due in two minutes. Mark it Completed in the app. Its next due time should be exactly one hour later, with a completed history entry. Undo that entry and confirm the original due time returns. Repeat using Custom → Every 2 hours and Every 3 hours.
6. Edit a task from Daily to Hourly, save, reopen, and confirm Hourly. Edit it to Custom → Every 3 hours; save and reopen. Verify existing daily, weekly, month-end, and leap-year behavior as applicable.
7. Create or edit a task for each priority. Save and restart the app. Check each priority in Task Details. Changing only the priority must enable Save Changes. A Critical task must show the small interruption warning.
8. Turn Critical auto-open on. In the first dialog tap Cancel; confirm it remains off. Enable again and tap I Understand. Restart WhatToDo: the big dialog must not appear. Turn the setting off/on again: previous consent should persist.
9. With auto-open off, create three separate reminders due a few minutes apart. Test a body tap (Task Details), Open (chosen app/website), and Completed while another app is visible (that app stays on screen). Reopen WhatToDo and confirm completion persisted.
10. Repeat Completed with WhatToDo removed from Recents, using an hourly task. It should complete one occurrence and schedule the next. Do not force-stop the app: that prevents Android background execution. Check that the next occurrence retains its priority and link.
11. For Open fallback, create a task with no destination and tap Open. Then link a removable test app, uninstall that destination app, and tap Open on its reminder. Both should lead to Task Details. Do not uninstall WhatToDo or clear its data.
12. Add a game/video app to Protected Apps. Schedule Normal, Important, and Critical tasks a few minutes apart and use another app. Normal should be quiet; Important/Critical may alert according to Android channel settings. Repeat Normal while a different app is visible: it should also be quiet, matching the stated conservative policy. Remove all protected apps and check Normal returns to its usual channel.
13. With auto-open enabled, schedule a linked Critical task due in two minutes and use another app. Android may open the destination or block the attempt. In both cases, confirm the Critical notification offers Open and Completed. Repeat with a Protected App selected: protection must not downgrade Critical.
14. Schedule a Critical task, then turn auto-open off before it is due. Confirm no automatic launch. Repeat by changing the task to Normal, removing its destination, deleting it, and completing it before due. Old automatic attempts should be cancelled.
15. Schedule a future Critical task and reboot before it is due. Unlock the phone and wait. The notification should be restored; the optional launch remains subject to Android restrictions. Repeat recurring background completion followed by a later due occurrence.
16. Disable WhatToDo notifications or its Critical channel before a Critical task is due. It must not automatically open without an enabled fallback channel. Re-enable notifications and reopen WhatToDo to synchronize reminders.

Record phone model, Android version, permission state, expected versus actual results, and errors here or in the development log. Until those results exist, runtime verification is pending.

## Known limits and design decisions

- Android may silently block background launches; returning from `startActivity` does not prove a destination opened. The actionable Critical notification stays scheduled in every case. See [Android background activity restrictions](https://developer.android.com/guide/components/activities/secure-bal).
- Critical auto-open is Android-only and best effort. Attempts more than two minutes late are skipped to avoid unexpected interruption. Exact-alarm denial, Doze, OEM battery management, force-stop, and channel/notification settings can affect delivery. No attempt is made to override these restrictions.
- Protected Apps uses a conservative global policy while its list is nonempty. WhatToDo cannot reliably identify the foreground app without sensitive monitoring, so it does not promise per-app interruption detection.
- Priorities do not override Android's user-controlled notification channel settings or Do Not Disturb. The existing Normal channel remains high importance; Important and Critical receive separate channels and labelled titles.
- A preferred choice is a launcher activity. Some non-launchable apps/work-profile apps may not appear. A removed app or renamed activity may require selecting the app again. Old app URLs may open a browser, as before.
- Recurrence advances when a task is completed, preserving the app's existing workflow. Hourly does not create an unattended series of notifications while an occurrence remains incomplete.
- Existing task persistence remains SharedPreferences-based. This change does not introduce a transactional database for simultaneous writes from multiple Flutter engines.
- No Git repository was found in this folder. The source inventory and development log serve as the session handoff; no commit or Git diff is available.
