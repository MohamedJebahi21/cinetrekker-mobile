import 'package:cinetrekker_android/core/localization/locale_controller.dart';
import 'package:cinetrekker_android/core/models/media_models.dart';
import 'package:cinetrekker_android/features/home/data/home_repository.dart';
import 'package:cinetrekker_android/features/home/presentation/home_controller.dart';
import 'package:cinetrekker_android/features/tv_tracking/presentation/tv_tracking_controller.dart';
import 'package:cinetrekker_android/features/watchlist/presentation/watchlist_controller.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _HomeRepository extends Fake implements HomeRepository {
  int loads = 0;
  final feed = const HomeFeedData(
    trendingDay: [],
    trendingWeek: [TmdbMedia(id: 7, title: 'Trending')],
    nowPlaying: [],
    continueWatching: [TmdbMedia(id: 1, name: 'Show')],
    watchlistPreview: [],
    genreSuggestions: [],
    watched: [],
    watchlist: [],
  );

  @override
  Future<HomeFeedData> load({required String language}) async {
    loads++;
    return feed;
  }
}

class _Tracking extends TvTrackingController {
  @override
  TvTrackingState build() => const TvTrackingState(
    continueWatching: [],
    followedShows: [
      FollowedShowItem(showId: 1, userId: 'test', showName: 'Show'),
    ],
    watchedEpisodes: [
      WatchedEpisodeItem(showId: 1, seasonNumber: 1, episodeNumber: 1),
    ],
    recentEpisodes: [],
    isLoading: false,
    error: null,
  );

  void addEpisode(int showId, int episode) {
    state = state.copyWith(
      watchedEpisodes: [
        ...state.watchedEpisodes,
        WatchedEpisodeItem(
          showId: showId,
          seasonNumber: 1,
          episodeNumber: episode,
        ),
      ],
    );
  }
}

class _Watchlist extends WatchlistController {
  @override
  WatchlistState build() => WatchlistState.initial();
}

void main() {
  test('marking an episode does not reload the home catalog', () async {
    final repository = _HomeRepository();
    final container = ProviderContainer(
      overrides: [
        homeRepositoryProvider.overrideWith((ref) => repository),
        tvTrackingControllerProvider.overrideWith(_Tracking.new),
        watchlistControllerProvider.overrideWith(_Watchlist.new),
        tmdbLanguageProvider.overrideWith((ref) => 'en'),
      ],
    );
    addTearDown(container.dispose);
    final feed = await container.read(homeControllerProvider.future);
    container.read(tvTrackingControllerProvider.notifier);
    (container.read(tvTrackingControllerProvider.notifier) as _Tracking)
        .addEpisode(1, 2);
    await Future<void>.delayed(Duration.zero);
    expect(repository.loads, 1);
    expect(container.read(homeControllerProvider).requireValue, same(feed));
    expect(
      episodeProgressForShow(container.read(tvTrackingControllerProvider), 1),
      (1, 2),
    );
  });

  test('new resumable shows update only the rail', () async {
    final repository = _HomeRepository();
    final container = ProviderContainer(
      overrides: [
        homeRepositoryProvider.overrideWith((ref) => repository),
        tvTrackingControllerProvider.overrideWith(_Tracking.new),
        watchlistControllerProvider.overrideWith(_Watchlist.new),
        tmdbLanguageProvider.overrideWith((ref) => 'en'),
      ],
    );
    addTearDown(container.dispose);
    final feed = await container.read(homeControllerProvider.future);
    (container.read(tvTrackingControllerProvider.notifier) as _Tracking)
        .addEpisode(2, 1);
    await Future<void>.delayed(Duration.zero);
    final updated = container.read(homeControllerProvider).requireValue;
    expect(repository.loads, 1);
    expect(
      updated.continueWatching.map((item) => item.id),
      containsAll([1, 2]),
    );
    expect(updated.trendingWeek, same(feed.trendingWeek));
  });
}
