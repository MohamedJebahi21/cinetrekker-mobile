# CineTrekker — Project Context & System State

## Profile covers and episode removal

Profile covers can be selected from trending or searched titles. Removing show tracking clears its episode progress after confirmation. Season unmarking updates local and remote history in a single operation, with queued replay when offline. Continue Watching uses the app theme and landscape cards.

## Continue Watching interaction

Marking an episode updates its card without reloading the Home catalog. Changes to the set of resumable shows update only the Continue Watching rail.

## Search, viewing and profile follow-up

Search recognizes supported English mood and genre phrases and uses TMDB discovery or trending endpoints. Mood results use genre and rating approximations. Continue Watching can mark the next aired episode, and Home hydrates recent titles from TMDB. Profiles use a selected landscape cover from movie or TV artwork, stored through the existing featured_media_key column.

## Catalog and Continue Watching follow-up

Home exposes popular movie and TV rails with links to paginated Discover. TMDB limits each query to 500 pages, and year and genre filters can narrow the catalog. Continue Watching uses recorded TV progress, excludes completed shows, and remains hidden when there is no progress. The home library follows authentication changes and can display locally available title metadata when TMDB details fail.

## Responsive layout follow-up

Catalog and library grids size cells using poster dimensions and measured text styles. Shared headings and several screen controls wrap when space is limited. Widget tests cover catalog layouts at multiple widths, text scales and reading directions. Physical-device review remains necessary for individual screens.

The current working tree includes the Screenroom visual refresh across discovery, search, catalogs, library, details, profiles, account forms, settings, activity, tracking and recap screens. Shared panels, section headings and empty states provide consistent styling. Device visual verification remains pending.

## Current catalog follow-up

Home links to the Trending catalog, which supports movie and TV filters, daily and weekly windows, and loading additional pages. Live proxy checks returned 20 results per page for movie and TV discovery with distinct results on the second page. The client does not have access to the upstream TMDB key.

## Current details and library follow-up

Details show subscription streaming providers only. The watched dialog and review editor share a half-point rating selector with haptic feedback. Ratings are stored in watched records and are included with reviews. Existing review ratings are updated when the watched record syncs, with best-effort handling for review updates. Favorites can be displayed independently of watchlist and watched history. Discover retains active filters across pages and offers a load-more action. Live account synchronization and catalog freshness still require device and service verification.

## 1. Project Overview
- **Name**: CineTrekker Mobile
- **Type**: Shared Flutter/Dart cinema discovery, tracking, and companion application targeting Android and iOS.
- **Audience**: Cinema enthusiasts, TV series binge-watchers, and film collectors who want a fast, intentional, and ad-free experience.
- **Core Goals**:
  - Seamless movie and TV series discovery powered by TMDB metadata.
  - Granular personal watchlist, watched history, and season/episode tracking.
  - Social interactions (reviews, comments, user following, public profiles).
  - Rich cinephile analytics (ratings distribution, watch time, 6-month viewing timeline, rank progression).
  - Offline-first reliability with optimistic local mutations and automated remote sync.
  - Flagship Android ergonomics: Material You styling, AMOLED pure black, haptic feedback, custom typography scaling, and TalkBack accessibility.
- **Published status**: v1.1.8 (Build 11) is the latest public release with Android APK/AAB and an unsigned iOS IPA; [release](https://github.com/MohamedJebahi21/cinetrekker-mobile/releases/tag/v1.1.8), [latest releases](https://github.com/MohamedJebahi21/cinetrekker-mobile/releases/latest).
- **Working tree status (2026-12-17)**: v1.1.8 is the latest published release. The current uncommitted follow-up improves in-app YouTube trailer playback, Android reminder permission/scheduling reporting, PKCE password recovery, backup exclusions, release signing safeguards, runtime configuration, CI permissions, offline queue deletion, session recovery, data export hardening, and app localization. Six-language UI copy now covers core navigation and Home/categorized errors, Discover, library and Watchlist actions/exports, curated feature errors/empty state, Search, public profiles, profile errors/empty states, collections, TV tracking, Settings/deletion, reminders, backup/export, content-safety controls, account fallbacks, the accessibility scale preview and RTL helper, authentication, social/people, achievements, Year in Review, details/trailers, accessibility, feedback, About, update status/actions, and the shared error card. Export, profile, library-mutation, and update failures now use generic messages instead of exposing raw exception details; crash reporting retains error types and stacks without raw exception messages. Legal policy body text remains English until reviewed translations are available; dynamic server-authored messages and physical Arabic RTL acceptance remain open. These changes are not released. The APK/AAB from v1.1.8 use the configured release signing key; the iOS IPA is unsigned and cannot be installed on a device. Apple device signing still requires macOS/Xcode and an Apple Developer account.

---

## 2. Technology Stack & Dependencies

### Core Framework & Runtime:
- **Flutter SDK**: 3.50.3 pinned by iOS CI; `pubspec.yaml` declares a Dart SDK floor of 3.10, while the resolved lockfile requires Dart 3.14+.
- **Target OS**: Android 7.0+ (minSdkVersion: 24, targetSdkVersion: 36, compileSdkVersion: 36); iOS deployment target 15.0 as generated by Flutter 3.50.3.
- **Native Android Engine**: Kotlin Gradle Plugin 2.4.10, Gradle 9.3.1, Android Gradle Plugin 9.1.1, Java/Kotlin JVM target 17, Kotlin language level 2.0, NDK 28.2.13676358. Debug and release APKs and the release AAB built locally. The official Android command-line tools 20.0 package was restored after its Guava and jopt-simple runtime JARs were found incomplete; Flutter's AAB post-build validation now passes.

### Production Dependencies (from `pubspec.yaml`):
- `flutter_riverpod: ^2.6.1` — State management (AsyncNotifier, Notifier, Provider, StreamProvider)
- `go_router: ^16.1.0` (resolved `16.3.0`) — Declarative URL-driven navigation & custom page transitions
- `dio: ^5.9.0` — HTTP networking, timeout handling, token auto-refresh interceptors
- `flutter_secure_storage: ^9.2.4` — Encrypted key-value storage for OAuth tokens and session data
- `google_fonts: ^6.2.1` (resolved `6.3.3`) — Runtime font loading (`Space Grotesk`, `DM Sans`)
- `cached_network_image: ^3.4.1` — Network poster/backdrop caching with memory & disk cache
- `sentry_flutter: ^9.30.0` — Crash reporting and error diagnostics
- `url_launcher: ^6.3.1` — Safe external URL launching (trailer YouTube links, legal URLs)
- `app_links: ^6.4.1` — Android deep linking and App Links (`/auth/callback`)
- `flutter_local_notifications: ^22.3.2` — local episode reminders and notification tap routing
- `flutter_timezone: ^5.1.1` — device IANA timezone discovery for zoned reminders
- `timezone: ^0.11.2` — zoned notification scheduling
- `crypto: ^3.0.6` — SHA-256 code verifier generation for PKCE OAuth 2.0 flow
- `flutter_localizations` (SDK) — Internationalization delegates

---

## 3. Environment Variables & Constants

Runtime configuration accepts `--dart-define` or `--dart-define-from-file=.env`. No service endpoint or Supabase key is bundled as a default. Without valid values, the app displays the startup configuration gate. `.env.example` contains placeholders only; use GitHub secrets for release builds and the safe `.invalid` values in `.github/config/ci-dart-defines.env` for CI tests/debug compilation.

| Key | Mandatory | Description | Validation / Behavior |
|---|---|---|---|
| `CINETREKKER_SUPABASE_URL` | Yes | Base URL for Supabase backend project | Missing or placeholder values block startup |
| `CINETREKKER_SUPABASE_ANON_KEY`| Yes | Public anonymous client API key for Supabase PostgREST/Auth | Missing or placeholder values block startup |
| `CINETREKKER_API_BASE_URL` | Yes | Base URL for backend server proxy; routes `/api/tmdb-proxy` & `/api/feedback` | Missing or placeholder values block startup |
| `CINETREKKER_SENTRY_DSN` | No | Sentry DSN endpoint for crash analytics | If omitted, crashes log locally only |

### Storage Keys (`AppConstants` in `lib/core/constants/app_constants.dart`):
- `cinetrekker_theme_style`: Theme choice (`system`, `light`, `dark`, `oled`).
- `cinetrekker_text_scale`: Preset text scale (`system`, `large`, `xLarge`).
- `cinetrekker_font_size_scale`: Fine-grained text scaling multiplier (`0.85` to `1.30`).
- `cinetrekker_locale_style`: Active locale (`system`, `en`, `ar`, `fr`, `es`, `de`, `tr`).
- `cinetrekker_auth_session`: Encrypted JSON representation of `CineTrekkerAuthSession`.
- `cinetrekker_oauth_code_verifier`: One-time OAuth PKCE verifier, cleared after exchange/sign-out.
- `cinetrekker_recovery_code_verifier` / `cinetrekker_recovery_flow_state`: Password-recovery PKCE verifier and flow state, cleared after exchange/sign-out.
- `cinetrekker_content_safety`: Adult content filtering and maturity ratings.
- `cinetrekker_reduced_motion`: Reduced motion override (`system`, `standard`, `reduced`).

---

## 4. Complete Riverpod Provider Registry

The application maintains 35 Riverpod providers:

| Provider Name | Type | Purpose | File Location |
|---|---|---|---|
| `apiClientProvider` | `Provider<Dio>` | Base Dio client pointing to `apiBaseUrl` | `lib/core/api/api_client.dart` |
| `tmdbApiServiceProvider` | `Provider<TmdbApiService>` | TMDB proxy client with in-flight deduplication & 24h cache | `lib/core/api/tmdb_api_service.dart` |
| `supabaseRestApiProvider` | `Provider<SupabaseRestApi>` | Supabase PostgREST client with 401 token auto-refresh | `lib/core/api/supabase_rest_api.dart` |
| `authControllerProvider` | `AsyncNotifierProvider<AuthController, CineTrekkerAuthSession?>` | PKCE OAuth 2.0, sign in/up, session refresh, secure storage | `lib/core/auth/auth_controller.dart` |
| `themeControllerProvider` | `NotifierProvider<ThemeController, CineTrekkerThemeStyle>` | Light, Dark, OLED Pure Black theme state | `lib/core/theme/theme_controller.dart` |
| `textScaleControllerProvider` | `NotifierProvider<TextScaleController, CineTrekkerTextScaleStyle>` | 3-step text scale preset state | `lib/core/accessibility/text_scale_controller.dart` |
| `fontSizeScaleControllerProvider` | `NotifierProvider<FontSizeScaleController, double>` | Continuous 0.85×–1.30× font scaling state | `lib/core/accessibility/text_scale_controller.dart` |
| `reducedMotionControllerProvider` | `NotifierProvider<ReducedMotionController, CineTrekkerMotionStyle>` | Reduced motion and animation preferences | `lib/core/accessibility/reduced_motion_controller.dart` |
| `localeControllerProvider` | `NotifierProvider<LocaleController, CineTrekkerLocaleStyle>` | Active app locale and language selection | `lib/core/localization/locale_controller.dart` |
| `tmdbLanguageProvider` | `Provider<String>` | Language code passed to TMDB proxy | `lib/core/localization/locale_controller.dart` |
| `appLocalizationsProvider` | `Provider<AppLocalizations>` | Localized string catalog lookup | `lib/core/localization/app_localizations.dart` |
| `contentSafetyControllerProvider`| `NotifierProvider<ContentSafetyController, CineTrekkerContentSafety>`| Maturity rating and adult content filtering | `lib/core/content_safety/content_safety_controller.dart` |
| `connectivityProvider` | `StreamProvider<bool>` | Live network connectivity listener | `lib/core/widgets/offline_banner.dart` |
| `analyticsServiceProvider` | `Provider<AnalyticsService>` | Navigation and interaction analytics logger | `lib/core/utils/analytics_service.dart` |
| `analyticsObserverProvider` | `Provider<AnalyticsObserver>` | GoRouter route observation adapter | `lib/core/utils/analytics_service.dart` |
| `appRouterProvider` | `Provider<GoRouter>` | Declarative router configuration | `lib/router/app_router.dart` |
| `homeControllerProvider` | `AsyncNotifierProvider<HomeController, HomeFeedData>` | Landing feed (spotlight, trending, top rated) | `lib/features/home/presentation/home_controller.dart` |
| `homeRepositoryProvider` | `Provider<HomeRepository>` | Multi-rail TMDB aggregator | `lib/features/home/data/home_repository.dart` |
| `searchControllerProvider` | `NotifierProvider<SearchController, SearchState>` | Debounced multi-search and mood filters | `lib/features/search/presentation/search_controller.dart` |
| `discoverControllerProvider` | `NotifierProvider<DiscoverController, DiscoverState>` | Multi-criteria discover matrix | `lib/features/discover/presentation/discover_controller.dart` |
| `detailsControllerProvider` | `NotifierProvider<DetailsController, DetailsState>` | Media details, cast, recommendations, videos | `lib/features/details/presentation/details_controller.dart` |
| `watchlistControllerProvider` | `NotifierProvider<WatchlistController, WatchlistState>` | Library items, tabs, filtering, batch selection | `lib/features/watchlist/presentation/watchlist_controller.dart` |
| `userLibraryRepositoryProvider` | `Provider<UserLibraryRepository>` | Library repository with optimistic caching & offline queue | `lib/features/watchlist/data/user_library_repository.dart` |
| `tvTrackingControllerProvider` | `NotifierProvider<TvTrackingController, TvTrackingState>` | TV progress, followed shows, air schedule | `lib/features/tv_tracking/presentation/tv_tracking_controller.dart` |
| `collectionsControllerProvider` | `NotifierProvider<CollectionsController, CollectionsState>` | Curated and user collections | `lib/features/collections/presentation/collections_controller.dart` |
| `collectionsRepositoryProvider` | `Provider<CollectionsRepository>` | Collections database repository | `lib/features/collections/data/collections_repository.dart` |
| `achievementsControllerProvider` | `NotifierProvider<AchievementsController, AchievementsState>` | Gamified viewing achievements | `lib/features/achievements/presentation/achievements_controller.dart` |
| `profileControllerProvider` | `NotifierProvider<ProfileController, ProfileState>` | Personal profile data, stats, favorites | `lib/features/profile/presentation/profile_controller.dart` |
| `profileRepositoryProvider` | `Provider<ProfileRepository?>` | Profile database repository | `lib/features/profile/data/profile_repository.dart` |
| `peopleControllerProvider` | `NotifierProvider<PeopleController, PeopleState>` | Following/followers network | `lib/features/social/presentation/people_controller.dart` |
| `commentsControllerProvider` | `NotifierProvider<CommentsController, CommentsState>` | Title comments, reviews, likes | `lib/features/social/presentation/comments_controller.dart` |
| `notificationsControllerProvider`| `NotifierProvider<NotificationsController, NotificationsState>`| User activity notifications | `lib/features/social/presentation/notifications_controller.dart` |
| `socialRepositoryProvider` | `Provider<SocialRepository>` | Social database repository | `lib/features/social/data/social_repository.dart` |
| `feedbackRepositoryProvider` | `Provider<FeedbackRepository>` | In-app feedback submission service | `lib/features/settings/data/feedback_repository.dart` |
| `yearInReviewControllerProvider` | `NotifierProvider<YearInReviewController, YearInReviewState>` | Annual viewing retrospective | `lib/features/year_in_review/presentation/year_in_review_controller.dart` |

---

## 5. Database Schema & Tables (Supabase PostgreSQL)

Authoritative SQL defined in `docs/supabase_rls_apply.sql`:

1. **`public.profiles`**:
   - Columns: `user_id` (PK, UUID), `display_name`, `bio`, `avatar_url`, `is_public` (bool), `show_watchlist` (bool), `show_stats` (bool), `allow_recommendations` (bool), `show_age` (bool), `favorite_genres` (int[]), `favorite_titles` (text[]), `maturity_rating`, `adult_content_enabled`, `strict_filtering_enabled`, `moderate_filtering_enabled`, `created_at`, `updated_at`.
   - RLS: Public read for public profiles (`is_public = true or auth.uid() = user_id`); owner insert/update/delete.
2. **`public.user_watchlist`**:
   - Columns: `id` (int), `user_id` (UUID), `media_id` (int), `media_type` (text), `title`, `poster_path`, `backdrop_path`, `vote_average` (numeric), `release_date`, `added_at` (timestamp).
   - RLS: Owner-only select, insert, update, delete (`auth.uid() = user_id`).
3. **`public.user_watched`**:
   - Columns: `id` (int), `user_id` (UUID), `media_id` (int), `media_type` (text), `title`, `poster_path`, `backdrop_path`, `vote_average`, `release_date`, `rating` (numeric 1.0–10.0), `note`, `status`, `watched_at`, `added_at`.
   - RLS: Owner-only select, insert, update, delete (`auth.uid() = user_id`).
4. **`public.followed_shows`**:
   - Columns: `user_id` (UUID), `show_id` (int), `show_title`, `poster_path`, `last_watched_season` (int), `last_watched_episode` (int), `next_air_date` (ISO date), `next_episode_name`, `created_at`.
   - RLS: Owner-only select, insert, update, delete.
5. **`public.watched_episodes`**:
   - Columns: `user_id` (UUID), `show_id` (int), `season_number` (int), `episode_number` (int), `watched_at`.
   - RLS: Owner-only select, insert, delete.
6. **`public.comments`**:
   - Columns: `id` (UUID), `user_id` (UUID), `media_type`, `media_id` (int), `content`, `rating`, `contains_spoiler` (bool), `likes_count` (int), `created_at`.
   - RLS: Authenticated read (`true`); author insert/update/delete (`auth.uid() = user_id`).
7. **`public.comment_likes`**:
   - Columns: `user_id` (UUID), `comment_id` (UUID), `created_at`.
   - RLS: Authenticated read; owner insert/delete.
8. **`public.notifications`**:
   - Columns: `id` (UUID), `user_id` (UUID), `type`, `message`, `data` (jsonb), `is_read` (bool), `created_at`.
   - RLS: Owner-only select, update, delete (`auth.uid() = user_id`).
9. **`public.user_follows` / `public.follows`**:
   - Columns: `follower_id` (UUID), `following_id` (UUID), `created_at`.
   - RLS: Authenticated read; insert requires `auth.uid() = follower_id`; delete allows either party.
10. **`public.collections` & `public.collection_items`**:
    - Columns: `id`, `user_id`, `name`, `description`, `item_count`, `created_at`, `updated_at`.
    - RLS: Owner-only CRUD for custom user collections.

---

## 6. Complete Routes Map

All routes in `lib/router/app_router.dart`:

### Full-Screen Routes (Root Navigator):
- `/login`: `AuthScreen(initialMode: AuthMode.signIn)`
- `/signup`: `AuthScreen(initialMode: AuthMode.signUp)`
- `/auth`: `AuthScreen()`
- `/auth/reset` & `/reset`: `AuthScreen(initialMode: AuthMode.reset)`
- `/auth/callback`: `AuthScreen()` (OAuth deep link callback handler)
- `/details/:mediaType/:mediaId`: `DetailsScreen(mediaType, mediaId, heroTag)`
- `/person/:personId`: `PersonDetailScreen(personId)`
- `/user/:userId`: `PublicProfileScreen(userId)`
- `/tv-tracking`: `TvTrackingScreen`
- `/collections`: `CollectionsScreen`
- `/achievements`: `AchievementsScreen`
- `/year-in-review`: `YearInReviewScreen`
- `/feedback`: `FeedbackScreen`
- `/privacy`: `PrivacyPolicyScreen`
- `/terms`: `TermsScreen`
- `/cookies`: `CookiesScreen`
- `/about`: `AboutScreen`

### Shell Routes (Persistent Bottom Nav):
- `/`: `HomeShell`
- `/discover`: `DiscoverScreen`
- `/search`: `SearchScreen`
- `/watchlist`: `WatchlistScreen(initialTab: 0)` (Watchlist tab)
- `/watched`: `WatchlistScreen(initialTab: 1)` (Watched tab)
- `/favorites`: `WatchlistScreen(initialTab: 2)` (Favorites tab)
- `/profile`: `ProfileScreen`
- `/settings`: `SettingsScreen`
- `/social`: `SocialScreen`
- `/following`: `PeopleScreen`
- `/notifications`: `SocialScreen`
- `/accessibility`: `AccessibilityScreen`
- `/stats` & `/enhanced-stats`: `FeatureParityScreen(mode: 'stats')`
- `/calendar`: `FeatureParityScreen(mode: 'calendar')`
- `/quests`: `FeatureParityScreen(mode: 'quests')`
- `/trending`: `FeatureParityScreen(mode: 'trending')`
- `/recommendations`: `FeatureParityScreen(mode: 'recommendations')`
- `/upcoming`: `FeatureParityScreen(mode: 'upcoming')`
- `/movies`: `FeatureParityScreen(mode: 'movies')`
- `/tv`: `FeatureParityScreen(mode: 'tv')`
- `/genres`: `FeatureParityScreen(mode: 'genres')`
- `/decades`: `FeatureParityScreen(mode: 'decades')`
- `/awards`: `FeatureParityScreen(mode: 'awards')`
- `/watch-history`: `FeatureParityScreen(mode: 'watch-history')`
- `/print-watchlist`: `FeatureParityScreen(mode: 'print-watchlist')`

---

## 7. Project Map (Where to Look)

| Feature / Task | Primary File | Supporting Files | Tests |
|---|---|---|---|
| **Authentication & OAuth** | `lib/core/auth/auth_controller.dart` | `lib/core/auth/auth_session.dart`, `lib/features/auth/presentation/auth_screen.dart` | `test/core/auth/auth_session_test.dart` |
| **Movie / TV Details Screen**| `lib/features/details/presentation/details_screen.dart` | `lib/features/details/presentation/details_controller.dart`, `lib/core/api/tmdb_api_service.dart` | Manual / Widget verification |
| **Share actions & cinematic story cards** | `lib/features/details/presentation/details_screen.dart` | `lib/shared/widgets/cinematic_share_card_dialog.dart`, `share_plus` | Manual/device verification pending |
| **Account data export & deletion controls** | `lib/features/settings/presentation/settings_screen.dart` | `lib/core/export/data_export_service.dart`, account repositories | Unit tests for CSV escaping; integration/device verification pending |
| **Watchlist & Batch Actions**| `lib/features/watchlist/presentation/watchlist_screen.dart` | `lib/features/watchlist/data/user_library_repository.dart`, `lib/core/offline/offline_mutation_queue.dart` | Integration tests |
| **TV Tracking & Air Reminders**| `lib/features/tv_tracking/presentation/tv_tracking_screen.dart`| `lib/features/tv_tracking/presentation/tv_tracking_controller.dart`, `lib/core/models/media_models.dart` | Integration tests |
| **Cinephile Analytics & Charts**| `lib/features/parity/presentation/feature_parity_screen.dart` | `lib/features/watchlist/data/user_library_repository.dart` | Manual verification |
| **Search & Mood Chips** | `lib/features/search/presentation/search_screen.dart` | `lib/features/search/presentation/search_controller.dart` | Manual verification |
| **Font Scaling & Accessibility**| `lib/features/settings/presentation/settings_screen.dart` | `lib/core/accessibility/text_scale_controller.dart`, `lib/core/accessibility/app_semantics.dart`, `lib/app.dart` | `flutter analyze` |
| **Theme & AMOLED Black** | `lib/core/theme/theme_controller.dart` | `lib/core/theme/app_theme.dart`, `lib/app.dart` | `flutter analyze` |
| **Routing & Shell** | `lib/router/app_router.dart` | `lib/shared/widgets/app_scaffold.dart`, `lib/features/home/presentation/home_shell.dart` | `test/core/analytics_observer_test.dart` |
| **Supabase REST & RLS** | `lib/core/api/supabase_rest_api.dart` | `docs/supabase_rls.md`, `docs/supabase_rls_apply.sql` | `test/core/api/supabase_rest_api_test.dart` |
| **Social, Comments & Follows**| `lib/features/social/presentation/social_screen.dart` | `lib/features/social/data/social_repository.dart`, `lib/features/social/presentation/comments_controller.dart` | `test/features/social/social_repository_test.dart` |
| **In-App User Feedback** | `lib/features/settings/presentation/feedback_screen.dart` | `lib/features/settings/data/feedback_repository.dart` | Manual verification |


## 8. Agent handoff: current in-progress features and known boundaries

- **iOS platform foundation (in progress)**: a Flutter-generated `ios/Runner`, Xcode project/workspace, branded AppIcon and launch images, display name, provisional bundle identifier `com.cinetrekker.android`, and `cinetrekker` URL scheme are now present. CI builds this checked-in project. No APNs, background modes, Associated Domains, or usage-string permissions were added; notification authorization is requested in-app. Universal Links remain optional and are not configured.
- **Current follow-up verification**: Flutter 3.50.3 / Dart 3.14.3. On 2026-12-17, whole-project analysis passed with 55 informational notices, all 81 tests passed, and six-language localization/key/interpolation tests passed. `flutter build apk --debug --no-pub` also passed after the prior Settings changes with process-only Kotlin in-process/non-incremental settings and Flutter dependency validation enabled. Later Settings/public-profile/Home/curated-page localization and error-sanitization changes are not covered by a passing Flutter test: targeted Dart analysis reported nine informational notices and no errors/warnings, then exited 1 because Dart could not update its analytics log; focused analysis for the error/localization files reported two informational notices and no errors/warnings. A focused `flutter test` run for the error and localization suites stalled for over 35 seconds without output and was stopped. Flutter prints upcoming Gradle/AGP/KGP support notices and plugin KGP warnings. Installed-icon verification remains pending. Physical Android checks and macOS/Xcode iOS builds require external devices or runners. A read-only Supabase catalog audit script was added at `docs/supabase_rls_audit.sql`, but live RLS remains unverified because no Supabase query tool is exposed in this runtime.

- **Cinematic share cards (unreleased work)**: details-screen share actions open `CinematicShareCardDialog`; it captures a 9:16 card to PNG and uses the native share sheet. Text/link sharing is also available. Validate image rendering on device, including missing artwork and share cancellation.
- **Data export (unreleased work)**: Settings builds a JSON snapshot containing account metadata, selected preferences, profile, watchlist, watched items, followed shows, watched episodes, collection metadata, social notifications, favorites, and content-safety settings. It offers file sharing, clipboard JSON, and separate watched/watchlist CSV files. CSV column shape resembles common movie tracking exports but third-party import compatibility is **not verified**; the backup is not a lossless archive of all backend records.
- **Deletion boundary**: Settings can clear local app data or delete app-owned profile/library/TV/collection/social rows and sign out. Supabase Auth identity deletion is **not implemented** in the Android client. Do not call this full account deletion or claim Play policy compliance. The current in-app copy directs the user to the public privacy policy contact path for identity deletion assistance; verify that external route with the service owner before release.
- **Deletion and session follow-up**: App-data deletion clears the user's offline mutation queue and generated export files; queue disk errors abort deletion, and failed remote deletion is presented as potentially partial and retryable. Temporary auth-refresh failures retain the saved session; only recognized invalid/replayed/revoked refresh-token failures clear it. Live Supabase schema/RLS behavior is not verified.
- **Background episode alerts**: Local reminders schedule only episode data already known to the client. Closed-app discovery needs a scheduled backend job and push delivery. This checkout contains no backend project, Firebase app configuration, or server credentials; do not add client polling or claim automatic delivery until that infrastructure is provided and tested.
- **Verification state**: all current follow-up changes remain worktree-only. Do not treat them as released or signed/published. Android artifact verification and device-level checks must be rerun before release; iOS simulator/device builds require macOS/Xcode and physical Apple devices.
