# CineTrekker Android — Technical Architecture & Invariants

This document details the architectural design, component layers, data flows, and technical invariants of the CineTrekker Android codebase.

---

## 1. System Layers & Dependency Hierarchy

CineTrekker is architected in four distinct layers following a unidirectional data flow:

```
┌────────────────────────────────────────────────────────┐
│                   Presentation Layer                   │
│   Widgets, Screens, Dialogs, BottomSheets, Pressables  │
└───────────────────────────┬────────────────────────────┘
                            │ Dispatches User Actions
                            │ Observes State
┌───────────────────────────▼────────────────────────────┐
│                    Controller Layer                    │
│   Riverpod AsyncNotifier & Notifier Providers          │
└───────────────────────────┬────────────────────────────┘
                            │ Queries / Mutates Entities
┌───────────────────────────▼────────────────────────────┐
│                    Repository Layer                    │
│   Domain logic, Cache management, Offline Queue        │
└───────────────────────────┬────────────────────────────┘
                            │ Network / Storage I/O
┌───────────────────────────▼────────────────────────────┐
│                       Data Layer                       │
│  TmdbApiService (Proxy) │ SupabaseRestApi (PostgREST)  │
│  LocalCacheManager      │ FlutterSecureStorage         │
└────────────────────────────────────────────────────────┘
```

### Invariants:
1. **Widgets never call APIs directly**: Widgets communicate strictly with Riverpod controllers or repositories.
2. **Repositories never depend on UI context**: Repositories are pure Dart classes handling network, local cache, and error transformation.
3. **State is immutable**: State classes use `copyWith` and immutable collections.

---

## 2. Technical Data Flows

### A. TMDB Movie/TV Metadata Fetch Flow (with Caching & In-Flight Deduplication)
```
User navigates to Title Details (/details/:mediaType/:mediaId)
   │
   ▼
DetailsScreen reads detailsControllerProvider
   │
   ▼
DetailsController.load(mediaType: mediaType, mediaId: mediaId)
   │
   ▼
TmdbApiService.fetchDetails(mediaType, mediaId)
   │
   ▼
TmdbApiService._fetchJson(endpoint)
   │
   ├─► 1. Check in-flight request map (_inFlightRequests[cacheKey])
   │      └─► If pending: return existing Future (Deduplicates concurrent bursts)
   │
   ├─► 2. Execute HTTP GET to /api/tmdb-proxy on Environment.apiBaseUrl
   │      │
   │      ├─► Success (HTTP 200):
   │      │     ├─► Asynchronously write payload to LocalCacheManager (TTL: 24h)
   │      │     └─► Parse JSON into TmdbMediaDetails domain model
   │      │
   │      └─► Network / Timeout / Socket Error:
   │            ├─► Read LocalCacheManager snapshot for cacheKey
   │            ├─► If cache hit: return cached data (Graceful offline degradation)
   │            └─► If cache miss: throw user-friendly AppError
   ▼
DetailsController updates state (DetailsState(details: data, isLoading: false))
   ▼
DetailsScreen renders UI / AppErrorCard with retry
```

### B. Library Mutation & Offline Replay Flow
```
User taps "Add to Watchlist" or "Mark as Watched"
   │
   ▼
WatchlistController calls UserLibraryRepository.addToWatchlist(...)
   │
   ├─► 1. Optimistic Local Write:
   │      Updates LocalMediaListStorage immediately so UI reflects change instantly
   │
   ├─► 2. Check Authentication & Network:
   │      │
   │      ├─► Signed-in & Online:
   │      │     Send POST /rest/v1/user_watchlist via SupabaseRestApi.upsertRow
   │      │
   │      └─► Offline or Network Glitch:
   │            Enqueue OfflineMutation into OfflineMutationQueue
   │            (stored persistently in file cache via LocalCacheManager)
   │
   ▼
On next successful library fetch or network reconnect:
   UserLibraryRepository._flushMutationQueue() iterates queue FIFO:
   - For each OfflineMutation: execute remote SupabaseRestApi call
   - On success: remove mutation from OfflineMutationQueue
   - On error: stop flush and preserve remaining queue for next retry
```

### C. Authentication & Session Auto-Refresh Flow
```

Password recovery uses hosted Supabase Auth PKCE. The app creates and stores a one-time verifier plus callback state, sends only its SHA-256 challenge with `/auth/v1/recover`, and accepts a state-matched authorization code only at `cinetrekker://auth/reset`. It exchanges the code and verifier through `/auth/v1/token?grant_type=pkce`; reusable access/refresh tokens in callback URLs are rejected. The app then updates the password through the authenticated `/auth/v1/user` endpoint. OAuth sign-in also uses PKCE and accepts authorization-code callbacks only. The Supabase Auth redirect allowlist must include `cinetrekker://auth/callback` and `cinetrekker://auth/reset?state=*` (or an equivalent exact pattern that permits this random state query); exact URL matching without the query wildcard falls back to the site URL. The router permits the recovery-only route while preserving existing signed-in routing elsewhere.
App Startup (main.dart -> StartupConfigGate -> CineTrekkerApp)
   │
   ▼
AuthController.build():
   Read session JSON from FlutterSecureStorage (key: 'cinetrekker_auth_session')
   │
   ├─► Valid and unexpired: restore CineTrekkerAuthSession
   │
   ├─► Expired but has refreshToken:
   │      Execute POST /auth/v1/token?grant_type=refresh_token
   │      Update secure storage and restore session
   │
   └─► Invalid / empty: enter Guest Mode (session is null)
   │
During App Execution (Dio Interceptor in SupabaseRestApi):
   On HTTP 401 Unauthorized response from Supabase PostgREST:
      1. Trigger AuthController.refreshSession()
      2. If refreshed: update Authorization header to 'Bearer $refreshedToken'
      3. Replay request seamlessly via dio.fetch(requestOptions)
      4. If refresh fails: propagate error to UI
```

---

## 3. Database Architecture & Row Level Security (RLS)

All cloud data is hosted on Supabase (PostgreSQL) and accessed via PostgREST `/rest/v1`.

### Security Model:
- **Zero Client-Side Trust**: Client passes `user_id` strictly for query convenience, but PostgreSQL RLS guarantees that only rows where `auth.uid() = user_id` can be read or written.
- **Public Tables**: `public.profiles` allows public read access for users where `is_public = true`.
- **Private Tables**: `user_watchlist`, `user_watched`, `watched_episodes`, `followed_shows`, `notifications`, `collections` are strictly private to the authenticated owner (`auth.uid() = user_id`).
- **Social Tables**: `comments` and `comment_likes` can be read by authenticated users, but mutations require `auth.uid() = user_id`.
- **Follows Table**: `user_follows` enforces `auth.uid() = follower_id` on insert, and either party can delete the edge.

Refer to `docs/supabase_rls.md` and `docs/supabase_rls_apply.sql` for the authoritative schema definitions.

---

### Details, ratings and library synchronization

The detail page reads the personal rating from the watched library state. Both the watched dialog and review editor write through the library controller. Review submissions include the current rating, and the library repository attempts to synchronize existing review ratings after a watched record is saved. The watched record remains authoritative for the current user's editor. Pending library mutations retain the local cached list until they have been replayed. Favorite keys not present in the library are resolved through the shared metadata service for display.

### Episode removal and tracking

Episode writes are serialized in the library repository. Season removal updates the local cache and deletes the season remotely in one operation. Removing tracking clears the show’s episode progress after confirmation. Failed remote operations are queued for replay.

### Home and TV progress updates

The Home controller listens to TV tracking changes and reconciles the Continue Watching rail in memory. Episode lookups observe only the progress of their own show. Catalog data remains in place during an episode update.

### Search discovery and featured profiles

Search maps recognized mood and genre terms to TMDB discovery or trending queries. Continue Watching resolves the next aired episode from TMDB season metadata. Profile edits persist the selected landscape cover title through the featured_media_key column. The title backdrop is resolved for private and public profiles.

## 4. Routing & Shell Architecture

The router in `lib/router/app_router.dart` uses **GoRouter** with a dual navigator hierarchy:
- **`_rootNavigatorKey`**: Used for full-screen routes that overlay and hide the bottom navigation bar (`/details/:mediaType/:mediaId`, `/person/:personId`, `/auth`, `/login`, `/tv-tracking`, `/feedback`, etc.).
- **`ShellRoute` with `AppScaffold`**: Wraps core tabs (`/`, `/discover`, `/search`, `/watchlist`, `/profile`, `/settings`, `/social`) to maintain persistent bottom navigation and tab state.
- **Predictive & Custom Transitions**:
  - `buildPageWithSlideTransition`: Slide-up + fade-in (240ms) for detail and modal pages.
  - `buildPageWithFadeTransition`: Cross-fade (180ms) for bottom navigation tab switching.
  - Honors `disableAnimations` / `reducedMotionStyle`.

---

## 5. Architectural Constraints (Must Not Break)

1. **TMDB Secret Protection**: Never embed TMDB API tokens into client code or `.env`. The client must only ever query `/api/tmdb-proxy`.
2. **Offline Resilience**: Guest mode and offline usage must always display cached content and allow local list edits. Do not block the app behind a mandatory login screen.
3. **Typography Scaling**: Font size scaling operates on `MediaQuery.textScaler` in `lib/app.dart`. Widgets must use `GoogleFonts.spaceGrotesk` and `GoogleFonts.dmSans` without hardcoded line wrapping constraints that clip at 1.30× scale.
4. **Haptics and Semantics**: User mutations (watchlist, favorites, rating submissions) must trigger tactile feedback via `Haptics` and screen-reader announcements via `AppSemantics` (`SemanticsService.sendAnnouncement`).

## 6. Native Episode Notifications (Android and iOS)

The episode reminder flow is exposed through `EpisodeReminderController` and `EpisodeReminderService`. Followed-show and preference changes cause the controller to recompute reminders and synchronize them with `LocalNotificationService` (`lib/core/notifications/local_notification_service.dart`). Android requests notification permission and checks `SCHEDULE_EXACT_ALARM`; it uses exact-while-idle only when allowed and falls back to inexact-while-idle otherwise. Settings reports notification denial, scheduling failures, and inexact delivery. Exact-alarm access is not a reason to use the restricted `USE_EXACT_ALARM` permission for this app. The app retains Android receivers for reboot restoration. On iOS, it requests notification authorization through Darwin APIs, supplies Darwin notification details, discovers the OS IANA timezone through `flutter_timezone`, and caps schedules at the 64 soonest unique upcoming shows. Notification taps are queued until GoRouter is ready and use the shared `/tv/:showId` route payload. Device-level permission, reboot, timezone/DST, delivery, and tap-routing behavior still requires physical-device verification.

Android backup excludes the `FlutterSecureStorage.xml` encrypted preference file from cloud backup and device transfer, while leaving app files (including the local library cache) eligible for transfer. This is intentional so guest/offline library data can survive restore; the JSON cache contains watch-history data and is therefore eligible for the user's normal Android backup. Verify behavior on supported Android backup/restore flows before relying on it as a user-data recovery guarantee.

Important operational constraints: exact-alarm permission and device policy can affect Android delivery. iOS has no Android-style exact-alarm permission or reboot receiver behavior. Device timezone setup and the iOS cap are implemented in shared Dart, but non-UTC/DST scheduling, permission states, notification taps, and delivery still require iOS device verification. These local reminders only schedule episode dates already known to the app; they cannot discover changed schedules while the app is closed. Reliable new-episode alerts require a scheduled server-side episode check and push delivery (for example, FCM for Android), plus server-held credentials and push-token lifecycle handling. This repository has no push backend or Firebase project configuration, so that behavior is not implemented. See [v1.1.5 release notes](https://github.com/MohamedJebahi21/cinetrekker-mobile/releases/tag/v1.1.5) for the published Android implementation.

## 7. iOS Native Project Status

The repository now contains a permanent Flutter-generated `ios/Runner`, Xcode project/workspace, launch storyboard, and branded AppIcon catalog. Runner uses display name CineTrekker, provisional bundle identifier `com.cinetrekker.android`, iOS deployment target 15.0, and the `cinetrekker` URL scheme for the shared OAuth callback routes. No APNs capability, background mode, Associated Domains entitlement, camera/microphone/photo permission string, or embedded service credential is configured. Notification authorization is requested at runtime. Flutter 3.50.3 uses Swift Package Manager for compatible plugins and falls back to CocoaPods for plugins without `Package.swift`; generated plugin package and configuration files remain build artifacts. The macOS workflow builds this checked-in project without signing. Universal Links are not configured. Supabase and TMDB remain shared Dart integrations using runtime configuration.


## 8. Share, export, and data deletion flows (unreleased work)

### Share cards
`DetailsScreen` launches `CinematicShareCardDialog` with title metadata, artwork, genres, external rating, and optional personal rating/review. The dialog renders a 9:16 `RepaintBoundary`, captures PNG bytes to temporary storage, and hands the file plus a deep-link message to `share_plus`. The image is a generated share artifact, not persisted library data. Validate rendering and native share targets on physical Android devices.

### Export
Settings assembles a JSON snapshot from existing profile, library, TV tracking, collection, and notification repositories; `DataExportService` writes it to a temporary file and invokes the system share sheet. CSV exports are generated from watched/watchlist rows. They are RFC-4180-escaped CSVs, but import compatibility with Letterboxd, IMDb, or another service is not guaranteed. The export is a snapshot of fields currently read by the app, not a complete database dump.

### Delete app data versus delete identity
The settings deletion flow calls app repositories to remove the user's profile, library, TV tracking, collection, and social rows, clears that user's offline mutation queue, app-local caches and scheduled reminders, removes generated exports from temporary storage, then signs out. Queue-clear disk failures abort the operation rather than silently leaving mutations that could replay. A missing optional `new_episodes_cache` table is tolerated; other deletion errors are reported as potentially partial so the user can retry. Supabase Auth identity deletion is not implemented in the Android client, so this remains app-data deletion, not complete account deletion. Full identity deletion requires a separately secured server-side deletion workflow and verified public user-request path. The deployed Supabase schema and RLS policies still require live verification.

## 9. Localization

`LocaleController` stores the selected app locale. Feature widgets that need app-owned copy watch `appLocalizationsProvider`, which maps stable string keys to the six supported languages (English, Spanish, French, German, Turkish, and Arabic), including placeholder interpolation for counts, names, dates, and links. The TMDB language provider separately supplies the selected language to shared metadata requests. Keep server content and user-authored titles separate from translated UI labels. Current UI coverage includes navigation, Home and its categorized error state, Discover filters, the curated feature page’s error and empty states, Library/Watchlist actions and exports, Search, public profiles and profile error/empty states, Profile, Collections, TV Tracking, Settings/deletion, reminder controls, backup/export, content-safety controls, account fallbacks, accessibility font-scaling preview and RTL helper text, authentication, social/people, achievement catalog, Year in Review, media/person details, trailer/story sharing, accessibility settings, feedback, About, update status/actions, and the shared error card. Privacy/terms/cookie legal body text stays canonical English until reviewed translations are available; backend-authored notification messages may also arrive in their source language. Physical Arabic right-to-left and text-scaling review remains open.
