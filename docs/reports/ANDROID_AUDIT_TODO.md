# CineTrekker Android Audit TODO

> Follow-up checklist from the read-only Android audit. Code changes are marked complete only where implemented; device or hosted verification remains explicitly unchecked. Existing v1.1.8 results are historical evidence and are not evidence for this worktree.

## P1 — Resolve before the next public release

- [x] **Implement policy-compliant episode reminder scheduling.** Removed `USE_EXACT_ALARM`; check/request `SCHEDULE_EXACT_ALARM` and fall back to inexact scheduling. Settings displays actual notification access and scheduling results and can refresh after returning from system settings. References: `android/app/src/main/AndroidManifest.xml`, `lib/core/notifications/local_notification_service.dart`, `lib/core/reminders/episode_reminder_controller.dart`, `lib/features/settings/presentation/settings_screen.dart`.
  - [ ] **Device acceptance:** test fresh installs on Android 13+ with exact-alarm access denied, granted, and later revoked; deny notification permission; verify reboot restoration.

- [x] **Replace bearer-token password recovery through the custom URI.** Password recovery now sends a Supabase PKCE challenge, binds the callback to a stored flow state, and exchanges a one-time code; bearer tokens and non-app callbacks are rejected. OAuth remains PKCE-only. References: `lib/core/auth/auth_controller.dart`, `lib/core/auth/oauth_callback_host.dart`, `lib/features/auth/presentation/auth_screen.dart`.
  - [ ] **External/device acceptance:** add `cinetrekker://auth/callback` and `cinetrekker://auth/reset?state=*` to Supabase Auth's allowed redirects, complete the email reset flow on a physical device, and verify a competing custom-scheme handler cannot exchange the code without the app's verifier.

- [x] **Implement embedded trailer playback.** YouTube plays in the CineTrekker modal with controls, fullscreen support, an in-app main-frame network/embed error and retry, accessible player labeling, lifecycle pause behavior, and a user-initiated optional YouTube app action. Incidental subresource failures no longer replace the full player with an error. Playback failure does not automatically navigate away.
  - [ ] **Device acceptance:** verify a playable, restricted, and offline trailer; controls, captions, TalkBack, orientation/fullscreen, background pause, and resume behavior.

## P2 — Reliability, privacy, and release hardening

- [x] **Define Android backup rules for secure storage.** Cloud and device-transfer rules exclude the encrypted FlutterSecureStorage preferences while retaining app files, including the local library cache. References: `android/app/src/main/AndroidManifest.xml`, `android/app/src/main/res/xml/backup_rules.xml`, `android/app/src/main/res/xml/data_extraction_rules.xml`.
  - [ ] **Device acceptance:** verify backup/restore on supported Android versions and confirm restored data does not depend on excluded secure-storage keys.

- [x] **Publish the Digital Asset Links association.** Website PR [#100](https://github.com/MohamedJebahi21/cinetrekker/pull/100) was merged. Verified `https://cinetrekker.vercel.app/.well-known/assetlinks.json` returns HTTP 200 with `application/json`, package `com.cinetrekker.android`, and the release certificate fingerprint matching the published v1.1.8 APK. The association supports direct GitHub APK releases:
  ```json
  [{
    "relation": ["delegate_permission/common.handle_all_urls"],
    "target": {
      "namespace": "android_app",
      "package_name": "com.cinetrekker.android",
      "sha256_cert_fingerprints": ["EB:BC:B0:2C:0D:7D:CF:FF:F7:59:FC:56:DE:02:26:6C:5B:9C:7C:5A:49:7A:13:A0:00:6A:C7:C1:B0:43:45:1B"]
    }
  }]
  ```
  If Google Play App Signing is enabled, add its app-signing certificate fingerprint as well. Keep the manifest paths aligned with movie/TV URLs. References: `android/app/src/main/AndroidManifest.xml`, `lib/features/details/presentation/details_screen.dart`.
  - [ ] **Device acceptance:** verify Android reports the host as verified and shared movie/TV links open the matching app route after install. If Google Play App Signing is enabled, add its app-signing certificate fingerprint as well. Keep manifest paths aligned with movie/TV URLs.

- [x] **Prevent accidental production configuration in debug builds.** Removed built-in endpoint/key defaults; `.env.example` uses placeholders; CI test and debug APK steps use explicit `.invalid` dummy values. The startup gate now receives no production values from the app. References: `lib/core/constants/environment.dart`, `.env.example`, `.github/config/ci-dart-defines.env`, `.github/workflows/ci.yml`.
  - [ ] **Environment acceptance:** verify a no-defines run displays the gate and CI debug builds never contact production endpoints.

- [x] **Make notification cold-start routing deterministic.** Notification taps remain queued until the post-frame GoRouter handler is installed; delivery consumes a pending route exactly once. Resume also refreshes reminder schedules.
  - [ ] **Device acceptance:** tap notifications from terminated, backgrounded, and foregrounded states and verify the expected TV route opens once.

- [x] **Reduce release-workflow token scope.** Android/iOS build jobs are read-only and use checkout with persisted credentials disabled; only the publish job has `contents: write`. Reference: `.github/workflows/release.yml`.
  - [ ] **Workflow acceptance:** verify on a future tag run that both builds upload and only the publish job can create the release.

- [x] **Fail closed for local Android release signing.** The debug signing fallback is removed; release package tasks require a valid keystore, store password, alias, and key password. CI secret and keystore checks remain. Reference: `android/app/build.gradle.kts`.
  - [x] **Build acceptance:** valid local signed APK/AAB builds and their certificate fingerprint are verified. A disposable project copy without signing files failed release packaging with the expected actionable error; the real local signing files were left untouched.

## P3 — Device-level quality checks

- [ ] **Run Android accessibility and responsive-layout checks.** Verify TalkBack labels/focus order, touch targets, text scaling, Arabic RTL, small phones, tablets, and landscape on actual devices. `adb devices -l` found no connected device. Saved `cube_test` and `cube33` AVD configs exist, but `emulator.exe` exits with Windows status `-1073741515` (DLL load failure) and their Android 33/35 system images are absent, so neither emulator can be used.
- [ ] **Profile and regression-test Android behavior on a device.** Automated checks pass: Flutter analysis (55 informational notices), all 81 tests, and a current-source debug APK; signed release APK/AAB were verified earlier in this worktree. Still exercise sign-in/recovery, offline queue sync, data export/share, update links, reminders/reboot restoration, shortcuts, deep links, and trailer playback on supported Android versions.
- [x] **Recheck Android release artifacts.** Debug/release APK and AAB built. APK identity is `com.cinetrekker.android`, CineTrekker, version 1.1.8/build 11. The branded adaptive icon resource is present. `apksigner` verifies the release APK; `jarsigner` verifies the AAB; both match the configured local release certificate. Signing material remains ignored/outside Git.

## New follow-up items from the full Android audit

### P1 — Data integrity and requested behavior

- [x] **Do not replay deleted offline changes.** App-data deletion clears the signed-in user's queued mutations; tests confirm it preserves other users' and guest mutations. Queue-clear disk errors now propagate and stop deletion instead of silently allowing stale writes to replay. Settings clarifies the Supabase Auth identity remains separate. Device re-login acceptance is still pending. References: `lib/features/settings/presentation/settings_screen.dart`, `lib/features/watchlist/data/user_library_repository.dart`, `lib/core/offline/offline_mutation_queue.dart`, `lib/core/storage/local_cache_manager.dart`.
- [x] **Preserve sessions after temporary network failures.** Startup and API-triggered refresh retain the saved session on connectivity/server failures. Stored sessions are cleared only for recognized invalid/replayed/revoked refresh-token errors. Unit tests cover terminal and transient classification. Reference: `lib/core/auth/auth_controller.dart`.
- [ ] **Deliver new-episode notifications without requiring an app launch.** Current local reminders schedule already-known episode data and refresh scheduling when the app resumes; this does not reliably discover updated episode data while the app is closed. Add dependable background discovery and push delivery (recommended: a scheduled server-side check plus Firebase Cloud Messaging for Android; do not rely on client polling alone). The app must receive a new-episode alert while backgrounded or terminated, without the user opening it to fetch updates.
  - **Blocked outside this Flutter checkout:** it has no scheduled backend/function source, Firebase project configuration, push-token API, or server-held credentials. Adding only an FCM client plugin would not discover new episodes or deliver pushes, so end-to-end implementation needs the backend/Firebase project and owner access first.
  - [ ] Define the episode-check cadence, watched/followed-show eligibility, quiet hours, notification preferences, and duplicate-suppression key (show/season/episode).
  - [ ] Bind push tokens to the authenticated user on the server; handle token rotation, multiple devices, sign-out, data deletion, and invalid-token cleanup. Keep service credentials server-side.
  - [ ] Respect Android notification permission and user opt-outs; keep notification taps routed correctly from background and cold start.
  - [ ] Verify delivery after app backgrounding and OS process termination, including Doze and network recovery. Document Android force-stop and permission restrictions instead of promising delivery when the OS blocks the app.
  - [ ] Test duplicate prevention, followed-show changes, logout/token revocation, and notification tap navigation end to end.
  - References: `lib/core/reminders/episode_reminder_service.dart`, `lib/core/reminders/episode_reminder_controller.dart`, `lib/core/notifications/local_notification_service.dart`, `lib/app.dart`.

### P2 — Correctness, security, and accessibility follow-up

- [x] **Bound authenticated REST retries.** A request is retried no more than once after 401, and concurrent refreshes with the same refresh token share one request. Unit coverage verifies the retry marker. References: `lib/core/api/supabase_rest_api.dart`, `lib/core/auth/auth_controller.dart`.
- [x] **Make data deletion schema-safe and recoverable.** A missing optional `new_episodes_cache` table is treated as absent; the RLS script applies its owner policy only when the table and `user_id` column exist. Failure copy now explains that deletion may be partial and can be retried. **The deployed Supabase schema and live delete policies remain unverified.** References: `lib/features/watchlist/data/user_library_repository.dart`, `docs/supabase_rls_apply.sql`, `lib/features/settings/presentation/settings_screen.dart`.
- [ ] **Verify live Supabase RLS and grants.** Confirm deployed policies match the checked-in script and cover every exposed user-owned table. Inspect table grants as well: enabling RLS and adding policies do not remove table privileges. Source search found no direct client read/write of `collection_items`; do not add guessed policies. Inspect the actual deployed schema, policies, and grants before release. Never rely on client-supplied user filters as authorization. A read-only catalog audit script is prepared at `docs/supabase_rls_audit.sql`; this is not a substitute for running it against the live project.
- [x] **Represent award and calendar data accurately.** The page is now labelled as curated cinema rather than awards; upcoming movie mode uses the upcoming endpoint, and show schedules disclose that they cover tracked shows only. References: `lib/features/parity/presentation/feature_parity_screen.dart`, `lib/core/api/tmdb_api_service.dart`.
- [x] **Remove fabricated library statistics.** Empty-library statistics now show empty state, and watchlist percentages use a real denominator. Reference: `lib/features/parity/presentation/feature_parity_screen.dart`.
- [x] **Protect CSV exports from formula injection.** Text fields beginning with spreadsheet formula characters are neutralized; tests cover formula prefixes, leading whitespace/tab, and numeric values. Reference: `lib/core/export/data_export_service.dart`.
- [x] **Keep raw exception details out of UI errors and crash reports.** Public-profile, library mutation, update, and follow failures use generic messages; crash reporting retains safe error types and stack traces without logging or transmitting raw exception messages. OAuth callback errors are sanitized before reporting. Home and curated-page network errors preserve their recovery categories through localized message keys. References: `lib/features/profile/presentation/public_profile_screen.dart`, `lib/features/details/presentation/details_screen.dart`, `lib/features/home/presentation/home_shell.dart`, `lib/features/parity/presentation/feature_parity_screen.dart`, `lib/core/updates/app_update_controller.dart`, `lib/core/auth/oauth_callback_host.dart`, `lib/core/utils/crash_reporting_service.dart`.
- [x] **Honor system reduced-motion settings.** Flutter's OS `MediaQuery.disableAnimations` now remains active when the in-app motion setting is enabled. Reference: `lib/app.dart`.
- [x] **Improve small-text contrast and control accessibility.** Low-opacity on-surface text was strengthened, and rating histogram rows expose button/selected semantics with a 48dp target. Check contrast and screen-reader behavior on physical light/dark/OLED devices. References: `lib/shared/widgets/app_scaffold.dart`, `lib/features/parity/presentation/feature_parity_screen.dart`.
- [ ] **Apply localization throughout the app.** Six-language UI copy now covers navigation, Home and its categorized error/retry state, Discover filtering, the curated feature page’s categorized errors and empty state, Library/Watchlist actions and exports, Search, public profiles and profile error/empty states, Profile, Collections, TV Tracking, Settings/deletion, reminder controls, backup/export, content-safety controls, account fallbacks, accessibility font-scaling preview and RTL helper text, authentication, social/people, achievement catalog, Year in Review, media/person details, trailer/story sharing, accessibility settings, feedback, About, update status/actions, and the shared error card. Translation-key and interpolation tests cover migrated copy. Remaining: privacy/terms/cookie policy body text (keep canonical legal wording until reviewed translations are supplied), other untranslated secondary widgets, dynamic server-authored notification content, and physical Arabic RTL/layout review. References: `lib/core/localization`, feature presentation screens, `lib/features/profile/presentation/public_profile_screen.dart`, `lib/features/settings/presentation/settings_screen.dart`, `lib/core/updates/app_update_modal.dart`, `lib/shared/widgets/app_error_card.dart`.
- [x] **Avoid duplicate reminder-controller initialization.** The controller reads initial TV state without watching/recreating itself, listens once for changes, and serializes notification rescheduling. Reference: `lib/core/reminders/episode_reminder_controller.dart`.
- [x] **Review backup retention for user-library cache files.** Decision: retain local cache files in Android cloud/device backup so guest and offline libraries can be restored; continue excluding FlutterSecureStorage. This means local watch-history JSON remains eligible for normal Android backup. App-data deletion also removes generated temporary exports. Physical backup/restore acceptance remains pending. References: `lib/core/storage/local_cache_manager.dart`, Android backup rules, `lib/core/export/data_export_service.dart`.
- [x] **Rebuild and verify APK launcher resources.** The current debug APK reports package `com.cinetrekker.android`, label `CineTrekker`, and adaptive `mipmap-anydpi-v26/ic_launcher.xml`; that adaptive icon resolves to the red CineTrekker CT foreground PNG. Legacy density PNGs are packaged too.
  - [ ] **Device acceptance:** install this debug APK and confirm the launcher actually displays the CT icon on the target phone; no Android device/emulator is currently available.

### P3 — Device and visual acceptance

- [x] **Add width-aware layout behavior.** Curated media grids now use 2–5 columns at width breakpoints instead of remaining fixed at two columns. Validate text scaling, tablet and landscape behavior on real hardware. Reference: `lib/features/parity/presentation/feature_parity_screen.dart`.
- [ ] **Complete an Android accessibility pass.** Test TalkBack, focus order, announcement of selected controls, contrast, touch targets, RTL, and reduced motion on a physical device.

## Current worktree verification

- `flutter pub get --enforce-lockfile`: passed earlier; no dependency upgrades allowed.
- `flutter analyze --no-fatal-infos --no-pub`: passed on 2026-12-17 with 55 informational notices after all latest changes.
- `flutter test --no-pub`: all 81 tests passed on 2026-12-17 after all latest changes. The focused localization test also passed for all six locales and interpolated placeholders.
- `flutter build apk --debug --no-pub`: passed on 2026-12-17 after the latest Settings changes, with process-only `GRADLE_OPTS` selecting Kotlin's in-process compiler and disabling incremental caches; Flutter dependency validation stayed enabled. Flutter printed upcoming Gradle/AGP/KGP support notices and plugin KGP warnings. Release APK/AAB builds were not rerun because this pass changed Dart localization only.
- Follow-on Settings/public-profile/Home/curated-page localization and error-sanitization changes were made after the above passing verification. Targeted Dart analysis of the touched code reported nine informational notices and no errors/warnings before exiting 1 on an access-denied analytics-log update under the user profile; the focused error/localization files report two informational notices and no errors/warnings. A focused Flutter test run for the error and localization suites stalled for over 35 seconds without output and was stopped; these follow-on changes are not yet covered by a passing Flutter test run.
- `dart format` completed on the edited Dart localization, Settings, Watchlist, update modal, error-card, and test files. `git diff --check` passed; Git emitted only existing line-ending notices.
- No Android device is connected, so installed icon, permissions, backup/restore, deep links, and accessibility acceptance remain open. No remote CI was triggered.
- No Android device is connected, so installed icon, permissions, backup/restore, deep links, and accessibility acceptance remain open. No remote CI was triggered.

