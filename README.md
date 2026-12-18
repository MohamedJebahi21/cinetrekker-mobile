<div align="center">

<img src="play-store/play-icon-512.png" alt="CineTrekker Logo" width="120" height="120" style="border-radius:24px"/>

# CineTrekker

**Premium Cinema Companion for Android and iOS**

[![Flutter](https://img.shields.io/badge/Flutter-3.x-02569B?logo=flutter&logoColor=white)](https://flutter.dev)
[![Dart](https://img.shields.io/badge/Dart-3.10%2B-0175C2?logo=dart&logoColor=white)](https://dart.dev)
[![Android](https://img.shields.io/badge/Android-7.0%2B-3DDC84?logo=android)](https://developer.android.com)
[![iOS](https://img.shields.io/badge/iOS-15.0%2B-000000?logo=apple)](https://developer.apple.com/ios/)
[![License](https://img.shields.io/badge/License-Proprietary-red)](LICENSE)
[![Build](https://img.shields.io/github/actions/workflow/status/MohamedJebahi21/cinetrekker-mobile/ci.yml?branch=main&label=CI&logo=github-actions&logoColor=white)](https://github.com/MohamedJebahi21/cinetrekker-mobile/actions/workflows/ci.yml)
[![Release](https://img.shields.io/github/v/release/MohamedJebahi21/cinetrekker-mobile?label=Latest%20Release&color=success)](https://github.com/MohamedJebahi21/cinetrekker-mobile/releases/latest)

*Discover. Track. Share.*

</div>

---

## ⬇️ Download the latest release

**CineTrekker v1.1.8** (Build 11) fixes the Android launcher icon and provides updated Android and iOS release artifacts. Android users can install the APK directly. The iOS IPA is an unsigned download and must be signed before it can be installed on an iPhone.

<div align="center">

[![Download APK](https://img.shields.io/badge/Download%20APK-v1.1.8-2ea44f?style=for-the-badge&logo=android&logoColor=white)](https://github.com/MohamedJebahi21/cinetrekker-mobile/releases/download/v1.1.8/cinetrekker-v1.1.8.apk)
[![Download unsigned iOS IPA](https://img.shields.io/badge/Download%20unsigned%20iOS%20IPA-v1.1.8-111111?style=for-the-badge&logo=apple&logoColor=white)](https://github.com/MohamedJebahi21/cinetrekker-mobile/releases/download/v1.1.8/cinetrekker-v1.1.8-unsigned.ipa)

[**View release notes and all downloads**](https://github.com/MohamedJebahi21/cinetrekker-mobile/releases/tag/v1.1.8) · [All releases](https://github.com/MohamedJebahi21/cinetrekker-mobile/releases)

</div>

To install the APK, allow **Install unknown apps** for your browser or file manager when Android prompts you, then open the downloaded APK. The app requires **Android 7.0 (API 24)** or higher. On Android 13+, grant notification permission in Settings to receive episode reminders.

**Upgrading from v1.1.6:** That APK was signed with Android's debug certificate, while v1.1.7 and later use CineTrekker's release certificate. Android cannot install v1.1.8 over v1.1.6, so uninstall the old app first. Uninstalling removes data stored only on the device; account data synced to CineTrekker remains available after you sign in again. Users on v1.1.7 can update directly to v1.1.8.

The unsigned IPA is downloadable by anyone, but iOS will not install it until it is signed with a valid identity and provisioning profile.

---

## ✨ Features

| Feature | Description |
|---|---|
| 🎬 **Movie & TV Discovery** | Browse trending, top-rated, and upcoming titles powered by TMDB |
| 📋 **Watchlist Management** | Save movies and TV shows to your personal watchlist |
| 📺 **TV Season Tracking** | Track watched episodes season by season |
| 🔔 **Native Episode Notifications** | Schedule OS notifications for upcoming episodes, with delivery-time controls, quiet hours, reboot restoration, and tap-to-open show details |
| 🔄 **In-App Update Checker** | Check GitHub Releases and open the latest download page from Settings |
| 🎭 **People Profiles** | Explore cast and crew filmographies |
| 📦 **Collections** | Browse official movie collections (e.g. Marvel, DC, Bond) |
| 🏆 **Achievements** | Unlock cinematic achievements as you track your viewing |
| 🔍 **Intelligent Search** | Search movies, TV shows, and people in real time |
| 📡 **Where to Watch** | See streaming availability with provider logos via JustWatch |
| 🌙 **Dark / Light / AMOLED** | Three system-aware themes with Material You design |
| 🌍 **Region Aware** | Content filtered by your streaming region |
| 🔒 **Secure Auth** | OAuth 2.0 (PKCE) via Supabase with session persistence |
| 📱 **App Shortcuts** | Long-press icon to jump to Search, Trending, Watchlist, or Discover |
| 🔙 **Predictive Back** | Native Android 14 back gesture animation support |
| 🎴 **Share Cards** | Cinematic 9:16 story-card PNGs and native link/text sharing (current development changes may be unreleased) |
| 📤 **Data Export** | JSON backup snapshot and watched/watchlist CSV sharing; third-party CSV import compatibility is not guaranteed |
| 🧹 **Data deletion controls** | Clear local data or delete app-associated records; the current Android client does not delete the Supabase Auth identity |

---

## 🏗️ Architecture

CineTrekker is built with a clean, feature-first architecture:

```
lib/
├── core/
│   ├── api/          # TMDB + Supabase REST clients
│   ├── auth/         # OAuth 2.0 (PKCE) auth controller & deep link handler
│   ├── constants/    # Environment variables & app-wide constants
│   ├── errors/       # Crash fallback & error boundary
│   ├── notifications/# Native episode notification scheduling and routing
│   ├── reminders/    # Reminder preferences and schedule computation
│   ├── storage/      # Secure session + durable app data storage
│   ├── theme/        # Material You theme + colors
│   └── widgets/      # Shared core widgets (offline banner, etc.)
├── features/
│   ├── home/         # Home screen & trending content
│   ├── search/       # Full-text search
│   ├── details/      # Movie / TV show detail screen
│   ├── discover/     # Filter & genre discovery
│   ├── watchlist/    # Personal watchlist
│   ├── tv_tracking/  # Episode & season tracker
│   ├── collections/  # Official collections browser
│   ├── people/       # Cast & crew profiles
│   ├── achievements/ # Gamified viewing achievements
│   ├── social/       # Comments & in-app notifications
│   └── settings/     # App settings, theme, region, reminders, legal
└── shared/
    └── widgets/      # App-wide shared UI components
```

**Tech Stack:**
- **State Management**: [Riverpod](https://riverpod.dev) (AsyncNotifier)
- **Navigation**: [GoRouter](https://pub.dev/packages/go_router)
- **Backend**: [Supabase](https://supabase.com) (Auth, Database, REST + RLS)
- **Movie Data**: [TMDB API](https://www.themoviedb.org/documentation/api) via server proxy
- **Local Notifications**: [`flutter_local_notifications`](https://pub.dev/packages/flutter_local_notifications) and [`timezone`](https://pub.dev/packages/timezone)
- **Local Storage**: `flutter_secure_storage` (sessions) + durable app data cache
- **Crash reporting**: [Sentry](https://sentry.io) (optional via `CINETREKKER_SENTRY_DSN`)

---

## 🚀 Getting Started

### Prerequisites

| Tool | Version |
|---|---|
| Flutter | 3.50.3 (pinned by iOS CI) |
| Dart | 3.14.3 (Flutter 3.50.3; `pubspec.yaml` allows Dart 3.10+, while the resolved lockfile requires 3.14+) |
| Android Studio | Giraffe or later |
| Java | 17+ |
| Android | minSdk 24 (Android 7.0)+ |
| iOS development | macOS, Xcode 15+, iOS deployment target 15.0+ |

### Setup

1. **Clone the repository**
   ```bash
   git clone https://github.com/MohamedJebahi21/cinetrekker-mobile.git
   cd cinetrekker-mobile
   ```

2. **Install dependencies**
   ```bash
   flutter pub get
   ```

3. **Configure and run the app**
   No production service URLs or credentials are bundled as Dart defaults. Copy the example file, replace its placeholders with your own Supabase/API configuration, then run:
   ```bash
   cp .env.example .env
   # Edit .env with your own Supabase URL, anon key, and API URL
   flutter run --dart-define-from-file=.env
   ```
   In VS Code, use the `CineTrekker (.env Custom Defines)` launch profile after creating `.env`. Other launch profiles show the setup gate until valid configuration is supplied.

### Building a Release APK

For local signing, configure `android/key.properties` and the keystore as described in the Android Gradle signing configuration. Then:

```bash
flutter pub get
flutter build apk --release --obfuscate \
  --split-debug-info=build/debug-info \
  --dart-define-from-file=.env
```

The APK will be at `build/app/outputs/flutter-apk/app-release.apk`. The repository's automated release workflow also requires configured GitHub Actions secrets for signing and production dart-defines; see [`.github/workflows/release.yml`](.github/workflows/release.yml).

The Android project uses Gradle 9.3.1, Android Gradle Plugin 9.1.1, and Kotlin Gradle Plugin 2.4.10 to meet Flutter 3.50.3's Android build-tool minimums. Regular Linux CI compiles a debug APK with a checked-in non-production `.invalid` configuration. Release builds require valid release signing; debug signing is never used as a release fallback.

### iOS setup and simulator build

The repository includes a permanent Flutter-generated `ios/Runner` project, Xcode project, and workspace. On macOS with Flutter 3.50.3 and Xcode 15+, resolve the packages and open the workspace:

```bash
flutter pub get
open ios/Runner.xcworkspace
```

The provisional bundle identifier is `com.cinetrekker.android`, the display name is CineTrekker, and the minimum iOS deployment target is 15.0. The `cinetrekker` URL scheme handles the `cinetrekker://auth/callback` and `cinetrekker://auth/reset` Supabase redirects. Add `cinetrekker://auth/callback` and the narrow wildcard `cinetrekker://auth/reset?state=*` to the Supabase Auth redirect allowlist; the recovery callback includes a per-request state value and Supabase matches allowlist entries against the full URL. Universal Links are not enabled. Flutter 3.44+ uses Swift Package Manager by default and falls back to CocoaPods for plugins that do not yet provide Swift package support.

Run on an iOS simulator or build without signing:

```bash
flutter run -d <ios-simulator>
flutter build ios --simulator --no-codesign
```

For physical-device builds and TestFlight/App Store distribution, configure an Apple Developer Team, signing and provisioning in Xcode, and an App Store Connect app record. Do not commit certificates, provisioning profiles, or private credentials. Pass the existing `CINETREKKER_*` environment values through Dart defines or a local ignored `.env` file; configure the same Supabase redirects for iOS.

---

## 🔐 Environment Variables

| Variable | Description | Required for custom config |
|---|---|---|
| `CINETREKKER_SUPABASE_URL` | Your Supabase project URL | ✅ |
| `CINETREKKER_SUPABASE_ANON_KEY` | Your Supabase anonymous key | ✅ |
| `CINETREKKER_API_BASE_URL` | Base URL for the CineTrekker backend / TMDB proxy | ✅ |
| `CINETREKKER_SENTRY_DSN` | Sentry DSN for crash reporting | optional |

> Never commit your `.env` file. It is listed in `.gitignore`. Use [`.env.example`](.env.example) as a reference. GitHub Actions accepts `CINETREKKER_`-prefixed secrets and legacy unprefixed fallbacks.

### Backend security (RLS)

Client-side filters are **not** authorization. Apply and verify Supabase Row Level Security before release. See [`docs/supabase_rls.md`](docs/supabase_rls.md) and [`docs/supabase_rls_apply.sql`](docs/supabase_rls_apply.sql). Review the SQL against the live schema before applying it.

---

## 🔔 Episode Notifications

Scheduled episode reminders use the device's local timezone and are capped to the 64 soonest pending notifications on iOS. Android requests notification and exact-alarm access as needed, falls back to inexact alarms if exact access is declined, and restores schedules after reboot. Settings reports actual scheduling and permission results. iOS asks for notification authorization when the user enables reminders; tap routing and delivery still require physical-device verification before an iOS release.

---

## 🔁 CI / CD

| Workflow | Trigger | Description |
|---|---|---|
| [CI](.github/workflows/ci.yml) | Push / PR to `main` | Runs `flutter analyze` and `flutter test` |
| [iOS CI](.github/workflows/ios-ci.yml) | Push / PR to `main` | macOS resolves dependencies, checks Dart formatting, analyzes/tests, and builds the checked-in Runner for an unsigned simulator app |
| [Release](.github/workflows/release.yml) | Push tag `v*` | Builds the signed Android APK/AAB and an unsigned iOS device IPA; publishes only when all three builds succeed |

To prepare a release, update `pubspec.yaml`, `lib/core/constants/app_constants.dart`, and `CHANGELOG.md`, then create and push a new version tag that targets the release commit. Never describe a local version bump as released until CI and APK/AAB assets are verified:

```bash
git tag vX.Y.Z
git push origin vX.Y.Z
```

The release workflow requires Android signing and backend secrets. It uploads the unsigned iOS IPA alongside the signed Android APK and AAB. The IPA is for download only until it is signed; GitHub cannot provide App Store installation or iOS code signing.

---

## 📂 Project Structure (Key Files)

| File | Purpose |
|---|---|
| `lib/main.dart` | App entry point, crash boundary, Riverpod + Sentry setup |
| `lib/app.dart` | MaterialApp, GoRouter, theme wiring and notification tap handling |
| `lib/core/auth/auth_controller.dart` | OAuth 2.0 PKCE session management |
| `lib/core/auth/oauth_callback_host.dart` | Deep link + shortcut routing |
| `lib/core/api/tmdb_api_service.dart` | TMDB REST client with caching |
| `lib/core/api/supabase_rest_api.dart` | Supabase backend client + 401 refresh |
| `lib/core/notifications/local_notification_service.dart` | Native OS notification initialization, scheduling, permissions, and tap payloads |
| `lib/core/reminders/episode_reminder_controller.dart` | Reminder preferences and native notification sync |
| `android/app/src/main/AndroidManifest.xml` | Manifest, notification permissions/receivers, and deep links |
| `android/app/src/main/res/xml/shortcuts.xml` | Static launcher shortcuts |
| `docs/supabase_rls.md` | Required RLS policy checklist |
| `.github/workflows/ci.yml` | CI pipeline |
| `.github/workflows/release.yml` | Release automation |

---

## 📸 Screenshots

> _Screenshots coming soon._

---

## 📄 License

This project is proprietary software. All rights reserved.
© 2026 Mohamed Jebahi. Unauthorized copying, modification, or distribution is prohibited.

---

## 🙏 Acknowledgements

- Movie and TV data provided by [The Movie Database (TMDB)](https://www.themoviedb.org). _This product uses the TMDB API but is not endorsed or certified by TMDB._
- Streaming provider data via [JustWatch](https://www.justwatch.com).
- Backend powered by [Supabase](https://supabase.com).
- Notification scheduling powered by [`flutter_local_notifications`](https://pub.dev/packages/flutter_local_notifications).

---

<div align="center">
Made with ❤️ by <a href="https://github.com/MohamedJebahi21">Mohamed Jebahi</a>
</div>
