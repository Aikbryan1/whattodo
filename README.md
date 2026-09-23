# WhatToDo

Flutter task manager with local persistence, recurring tasks, favourites, and mobile reminders.

## Run and validate

```sh
flutter pub get
flutter analyze
flutter run
```

For realistic startup performance, use `flutter run --profile` on a physical phone.
An Android debug APK can be built with `flutter build apk --debug`.
Release signing is still configured with the debug key; configure your own signing key before publishing.

## Branding

Only `assets/images/app_icon.png` and `assets/images/app_icon_dark.png` are source artwork.

```sh
dart run flutter_launcher_icons
dart run flutter_native_splash:create
```

Android uses `WhatToDoLaunchTheme`, which inherits the generated launch theme.
The separate `whattodo_splash.xml` and `whattodo_*background/icon.xml` resources
keep the original artwork inside the native splash safe area. Android 12+
uses proportional insets so the artwork scales with the system's icon bounds.
These files
are not overwritten by the generators. Do not change the manifest theme back
to `LaunchTheme`.

On Android, the saved Light/Dark/System preference also controls the launcher
icon. On Android 12+ (including the Android 13 test phone), it controls the
native splash through the OS's persisted per-app night mode. System clears that
override, so the next native splash follows the device even if the app was closed.
On older Android versions the native splash still follows the device theme.
The initial launch after upgrading can still show the previous native theme;
opening the app synchronizes the existing saved preference.

LauncherLight and LauncherDark are alternate aliases for an invisible native
LauncherActivity that forwards immediately to MainActivity. It creates no
Flutter engine or visible splash screen. Keeping the running activity separate
prevents disabling an old launcher alias from closing the user's current screen.
Only one is enabled at a time. Selection is refreshed at startup, on resume,
and on configuration changes. Launchers may cache icons; a device-theme change
while the app is stopped is reconciled on the next open. Existing pinned
shortcuts from before this upgrade may need to be removed and re-added.
MainActivity keeps a stable MAIN/INFO entry so notification taps are not tied
to a launcher alias that can be disabled by a subsequent theme change.

Gradle copies the two originals unchanged into build-only Android resources.
No extra source PNGs or monochrome launcher layer are created. The dark splash
background remains black to match the original artwork. No Flutter splash or
custom exit animation is added. Other platforms retain their existing branding.
See [Android adaptive icons](https://developer.android.com/develop/ui/compose/system/icon_design_adaptive)
and [native splash requirements](https://developer.android.com/develop/ui/views/launch/splash-screen).

## Reminders

Saving tasks reconciles pending reminders. Creating/editing schedules future
active tasks; completing/deleting cancels them; completing a recurring task
schedules its next occurrence. Old completed occurrences never schedule a second
reminder for the same series. iOS queues the nearest 63 tasks because its pending
notification limit is 64, reserving one slot for the test.

In **Settings → Reminders**, review the live notification and exact-alarm
status. Use the relevant Android settings button when access is missing.
Permission denial does not prevent tasks from being saved.

Tapping a task reminder opens Task Details, including from a cold start.
Android's Completed action opens the app to use the existing completion and
recurrence logic; it does not run a separate background database writer.
Payloads include the due date so an old notification cannot complete the next
recurring occurrence.

On Xiaomi/MIUI, check notification settings, background/autostart access, and
battery restrictions if delivery is delayed. Force-stopping an app prevents
reminders until it is reopened. See the
[notification plugin's device limitations](https://pub.dev/packages/flutter_local_notifications).

## Phone smoke test

- Cold-launch from the launcher in both system themes, not just hot reload.
- Add a task with a blank title, then a valid task due two minutes ahead.
- Check icon selection at narrow widths and with the keyboard visible.
- Edit a starter task and a new task; check their cards and restart persistence.
- Test a scheduled reminder with the app backgrounded; tap Open and Completed.
- Complete a recurring task and verify the next due date and pending reminder.
- Delete a scheduled task and ensure its notification does not arrive.
- Check favourites, completed tasks, and discard-unsaved-changes navigation.

## Validation notes

The Web build, debug APK, analysis, and Flutter tests pass in the current
workspace. Automatic Critical full-screen presentation and background linked-app
opening remain Android/OEM-dependent; notifications and manual Open remain the
supported fallback.

Physical-device lock-screen delivery, notification actions, Critical sound, and
account-provider flows still require a phone smoke test.

The build currently reports a future Kotlin-plugin compatibility warning from
`flutter_timezone`; it does not prevent the debug build from succeeding.
