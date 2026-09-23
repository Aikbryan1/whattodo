# WhatToDo development log

Use this file as the handoff between Codex and the ChatGPT conversation used for SIWES reports. Entries distinguish implementation, automated verification, and phone testing. Do not describe planned or untested behavior as a verified result.

## 2026-09-14 — Smart Reminders

### Implemented

- Added Hourly recurrence and custom hour intervals using the existing shared recurrence calculation. Recurring completion and undo continue to use the shared completion helper.
- Added Normal, Important, and Critical task priorities, backward-compatible JSON persistence (missing/unknown priority defaults to Normal), Add/Edit selection, Details display, and priority preservation in completed recurring history.
- Replaced the fixed destination menu with persistent Preferred Apps. Users select an Android launcher activity through the system picker; an OEM fallback lists only launcher activities. Only chosen entries are saved. Existing HTTPS app links remain usable.
- Added a persistent Protected Apps list. Without inspecting foreground activity, a nonempty list conservatively makes all Normal reminders quiet. Important and Critical reminders retain high-importance channels. Removing every protected app restores the existing Normal reminder behavior.
- Added opt-in Critical auto-open, default off. The first enabling attempt requires the Cancel / I Understand notice. Consent is saved after acceptance; subsequent app starts do not show the notice. Add/Edit shows a smaller Critical warning.
- Added a local Android Flutter plugin that registers in both foreground and background Flutter engines. It schedules one-shot optional Critical launch attempts, cancels/replaces them when reminders synchronize, and restores future attempts after reboot/app replacement/time changes.
- Kept the separately scheduled actionable notification regardless of the automatic launch result. Notification body taps still route to Task Details; Open launches the linked destination or falls back to Details; Completed remains a background action.

### Verification

- Dependency resolution: `flutter pub get --offline` passed.
- Final regression run: `flutter test --no-pub` passed all 17 tests. Coverage includes persistence, hourly/calendar recurrence, history/undo, priority policy, notification action configuration, body/Open routing, failed Open fallback, completion persistence/stale actions, native-error fallback, Preferred Apps persistence, and consent cancellation/acceptance. Native services are mocked in desktop tests.
- Final analysis: `dart analyze` passed with no issues. The initial six formatting lints and test-harness initialization/timing/teardown issues were corrected.
- Final Android build: `flutter build apk --debug --no-pub` passed. APK: `build/app/outputs/flutter-apk/app-debug.apk`.
- Merged manifest inspected: the new receivers and scoped launcher query are present; no unrestricted package visibility, usage access, overlay, or full-screen-intent permission is present.
- Android 17 emulator smoke check: APK installation and app launch passed; Settings rendered; the system app picker opened; selecting Clock added it to Preferred Apps; the temporary preference was removed; the Critical notice displayed both required buttons and Cancel left auto-open off. Due-time delivery and background behavior were not tested on the emulator.
- Real Android phone testing: pending; no real-phone reminder behavior is claimed as verified.
- Git: this folder is not a Git repository, so there is no commit ID or Git diff for this session.

See [smart-reminder-handoff.md](smart-reminder-handoff.md) for the file inventory, Android changes, restrictions, and exact phone checks.

### Paste into ChatGPT

On 14 September 2026, I implemented WhatToDo's next Smart Reminder features: hourly/custom-hour recurrence; persisted Normal/Important/Critical priorities; user-selected Preferred Apps; a conservative Protected Apps mode; and opt-in Critical auto-open with a one-time consent notice and actionable notification fallback. Existing Smart Open links and background completion were retained. The implementation uses a local Android plugin without unrestricted package visibility, foreground-app monitoring, or full-screen intents. All 17 automated tests passed, analysis found no issues, and the debug APK built successfully. An Android 17 emulator smoke check verified startup, settings, native app selection, preference add/remove, and consent cancellation. Real-phone due-time/background testing remains pending. This workspace has no Git repository.
