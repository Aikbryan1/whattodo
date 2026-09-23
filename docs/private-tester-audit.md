# Private tester audit and staged work

Audit date: 22 September 2026. Status below distinguishes code inspection, automated tests, user-reported runtime evidence, and live checks not performed. Work is intentionally staged: this pass changes Google authentication only.

| Request | Audit status and evidence | Remaining work |
| --- | --- | --- |
| 1, 7 Google authentication | Confirmed Web bug: AuthService called native `authenticate`; installed google_sign_in_web 1.1.3 explicitly throws for that API. Generic UI catch hid the cause. Android OAuth clients exist and the current debug SHA-1 matches the checked-in client. | Stage 1 repairs Web routing, native initialization, error messages and explicit linking. Real OAuth/Console checks pending. |
| 2 Website notification clicks/duplicates | User-confirmed failure. Web service calls window.open from notification click; timers have no stable notification tag or cross-tab ownership. | Diagnose actual click/popup result and duplicate source in a browser before changing it. |
| 3 Active tasks before completed | Confirmed ordering gap: HomeScreen filters the existing list without an active-first partition. | Focused ordering fix preserving filter boundaries. |
| 4 Recurring Critical auto-open | User reports first-only behavior. Native CriticalAlarms consumes an attempt with cancel; subsequent arming depends on Dart sync and fallback-notification confirmation. | Trace the second occurrence with device logs; preserve fallback and OS restrictions. |
| 5 Web analyzer notices | Confirmed dart:html import in web notification service. | Migrate with click behavior in its own stage. |
| 6 Cupertino font warning | Reproduced in the stage 1 Web build; no explicit CupertinoIcons references found in app source. | Identify source before changing dependencies/fonts. |
| 8 Email verification | Signup sends email; profile has unverified status, resend, refresh. No cooldown or persistent main-screen reminder found. | Add remaining UX and verify delivery/status using disposable accounts. |
| 9 Signup review | Password confirmation exists; no review step. | Add deliberate review without another password confirmation. |
| 10 Password visibility | Implemented; existing password widget test passes. | Manually exercise all login/add/change/delete fields on Web/Android. |
| 11 Account deletion | Exact confirmation/reauthentication/UID guard implemented; callback tests pass. Login-only retention is the user's choice. | Disposable-account Firebase verification only; never delete real data. See account-deletion-safety.md. |
| 12 Username login | Missing; nicknames are display labels. No server lookup implementation. | Design authenticated server-mediated credential exchange, uniqueness and abuse protection. No public username/email mapping. Requires backend deployment. |
| 13 Email editing | Missing. | Verified email change with reauthentication, provider limitations and pending state. |
| 14 Full-size avatar | Missing; avatar/change controls present. | Add viewer with account-safe photo loading. |
| 15 Photo crop | ImagePicker resize exists, no interactive crop/zoom/reposition. | Web/Android crop UI. |
| 16 Web loading | Branded light/dark splash markup/assets already present. | Observe startup/removal and improve only if necessary; no artificial delay. |
| 17 Samples/test controls | No hard-coded sample tasks or developer Test Reminder controls found in production UI searches. | Runtime release sweep; do not remove useful reminder settings. |
| 18 Help | Basic About section exists. | Add practical priorities/recurrence/actions/platform help. |
| 19 Cross-browser sync | Already repaired; live create/edit success reported by user. Existing sync tests pass. | Preserve implementation. |
| 20 Remaining sync verification | Fake-backend tests cover opposite direction/delete/offline/isolation. Checked-in rules enforce UID. | Real offline/reconnect/deletion and deployed-rule verification pending. |
| 21 Android reminder regression | Local/UID-scoped tests exist and pass. | Real device actions, snooze, recurrence, background completion and delivery pending. |
| 22 Full Web Push | Missing; current timers depend on a running tab. | Future service-worker/FCM/server scheduling design and deployment; do not claim closed-tab delivery. |
| 23 Windows installed apps | Platform-limited in Web; Windows scaffold exists. | Future native desktop build and Windows integration; not a Web release blocker. |

## Stage 1: Google authentication

Root cause verified against the installed package, not inferred from a passing build: `google_sign_in_web` implements `supportsAuthenticate() => false` and `authenticate()` throws `UnimplementedError`. The old app unconditionally called it. The user confirmed this failure occurred on Web and showed only “not completed”. The fixed Web path uses Firebase `signInWithPopup(GoogleAuthProvider())`, invoked without a native initialization await before opening the popup.

Google SDK initialization is now lazy and native-only. Its failure cannot disable email/password authentication. Native Google reauthentication reuses the same initialized helper. Firebase sign-out completes before optional native Google cleanup so a cleanup failure cannot leave Firebase signed in.

Explicit linking is available in the signed-in profile. Linking means proving ownership of an existing Firebase session plus a Google identity while retaining the existing UID. It does not copy tasks, merge two accounts, infer ownership from matching emails, or expose an email lookup. A provider conflict tells the user to sign in using their existing method first and then link. Firebase's own trusted-provider behavior may also resolve matching identities; this app does not override it.

References: [Firebase Flutter Google authentication](https://firebase.google.com/docs/auth/flutter/federated-auth), [installed plugin's documented Web limitation](https://pub.dev/documentation/google_sign_in_web/latest/), [Firebase account linking](https://firebase.google.com/docs/auth/web/account-linking).

### Exact files changed in stage 1

- Changed `lib/services/auth_service.dart`: decouple initialization and delegate Google flows.
- Changed `lib/screens/auth_screen.dart`: explicit linking, mounted-safe error handling, clearer errors.
- Added `lib/services/google_auth_service.dart`: Web/native sign-in/link/reauth/sign-out routing.
- Added `lib/utils/google_auth_error.dart`: safe actionable messages without raw credentials.
- Added `test/google_auth_service_test.dart`: six focused tests.
- Added `docs/private-tester-audit.md`: this audit and handoff.

No Firebase options, OAuth credentials, Android manifest/native source, task data/storage, sync logic, notification logic, or dependencies were changed.

### Checks

- `dart analyze`: exit 0, no errors/warnings; the two existing Web notification infos remain for stage 5.
- `flutter test --no-pub`: 54 tests passed. Six new tests cover Web bypass of native APIs, native cancellation/credential exchange, account switch while linking, conflict propagation without automatic merging, and safe error messages. These use fake Firebase interfaces; they are not live OAuth tests.
- `flutter build web`: exit 0; built `build/web` in 101.0 seconds. The CupertinoIcons font warning reproduced; it is tracked separately and was not hidden or changed in this Google-authentication patch.
- Android debug build: result pending below.
- Local Android configuration: package matches `com.example.whattodo`; Android and Web/server OAuth clients are present; current debug keystore SHA-1 matches the configured Android OAuth client. The current release build uses debug signing; a differently signed distribution requires its own registered fingerprint.

### Firebase Console checks the owner must perform

These settings cannot be confirmed from checked-in files. No Console access or deployment was performed here.

1. Open Firebase project `device-streaming-33c22405` → Authentication → Sign-in method → Google. Enable it if disabled, select the project's support email and save. Do not change working credentials unnecessarily.
2. Authentication → Settings → Authorized domains: ensure the exact hostname serving WhatToDo is listed. Add your tester hostname if absent. For local tests, add `localhost` if absent. Use hostnames, not full URL paths or ports. An `unauthorized-domain` error specifically points here.
3. Project settings → Your apps → Android `com.example.whattodo`: ensure SHA-1 and SHA-256 for the certificate signing the actual tester APK are registered. For Play distribution use the Play app-signing certificate as well. After changes, download the updated google-services.json into android/app and rebuild. The current debug SHA-1 already matches local configuration; do not assume a fingerprint mismatch caused the reported Web bug.
4. If Google reports OAuth audience/test-user restrictions, inspect Google Cloud → Google Auth Platform → Audience for this project. When the consent app is in testing and requires test users, add the disposable tester account. For OAuth client configuration errors, inspect Clients and verify the Firebase auth handler redirect URI matches the app's configured authDomain (`https://<authDomain>/__/auth/handler`). Do not publish tokens or client secrets.

### Manual verification before marking stage 1 complete

Use the updated build in a separate tester browser profile without clearing the original browser's storage. Click Continue with Google: verify the popup appears, selecting a disposable Google account signs in, and refresh preserves the same UID/task scope. Cancel the popup, block it, and disconnect the network to verify accurate messages and no false success.

With a disposable password account, sign in normally, choose Link Google account, and verify the UID and tasks remain unchanged. Sign out and sign in using the linked Google identity. Test a Google credential already attached to a different disposable account: no task collections may be merged. Retest password login, Firebase sign-out, and Google deletion reauthentication cancellation. Actual deletion is optional and only for disposable accounts with explicit tester consent; no real account was deleted here.

Repeat native Google sign-in/link/cancel on Android using the exact APK/signing identity intended for testers. Builds and fake-backend tests cannot verify Google OAuth configuration, browser popup behavior, or alarm delivery.
