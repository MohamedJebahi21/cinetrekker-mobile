import 'package:cinetrekker_android/core/api/tmdb_api_service.dart';
import 'package:cinetrekker_android/core/models/media_models.dart';
import 'package:cinetrekker_android/features/home/data/home_repository.dart';
import 'package:cinetrekker_android/features/watchlist/data/user_library_repository.dart';
import 'package:flutter_test/flutter_test.dart';

class _Library extends Fake implements UserLibraryRepository {
  _Library({
    this.watched = const [],
    this.episodes = const [],
    this.followed = const [],
  });
  final List<UserMediaItem> watched;
  final List<WatchedEpisodeItem> episodes;
  final List<FollowedShowItem> followed;

  @override
  Future<List<UserMediaItem>> getWatched() async => watched;
  @override
  Future<List<UserMediaItem>> getWatchlist() async => [];
  @override
  Future<List<WatchedEpisodeItem>> getWatchedEpisodes({int? showId}) async =>
      episodes;
  @override
  Future<List<FollowedShowItem>> getFollowedShows() async => followed;
}

class _Catalog extends Fake implements TmdbApiService {
  static const page = TmdbPagedResponse<TmdbMedia>(
    page: 1,
    totalPages: 50,
    totalResults: 1000,
    results: [TmdbMedia(id: 10, title: 'Catalog title')],
  );

  @override
  Future<TmdbPagedResponse<TmdbMedia>> trending({
    String mediaType = 'all',
    String timeWindow = 'day',
    String language = 'en',
    int page = 1,
    bool includeAdult = false,
  }) async => _Catalog.page;
  @override
  Future<TmdbPagedResponse<TmdbMedia>> nowPlayingMovies({
    String language = 'en',
    int page = 1,
    bool includeAdult = false,
  }) async => _Catalog.page;
  @override
  Future<TmdbPagedResponse<TmdbMedia>> discover({
    required String mediaType,
    String language = 'en',
    int page = 1,
    Map<String, String> params = const {},
  }) async => _Catalog.page;
  @override
  Future<TmdbMediaDetails> details({
    required String mediaType,
    required int mediaId,
    String language = 'en',
  }) async => throw StateError('Metadata unavailable');
}

UserMediaItem _title(int id, String? status) => UserMediaItem(
  id: 'tv-$id',
  mediaId: id,
  mediaType: 'tv',
  userId: 'test',
  addedAt: '',
  status: status,
);

void main() {
  test('only recorded in-progress shows are resumable', () {
    final ids = continueWatchingShowIds(
      followedShows: const [
        FollowedShowItem(showId: 1, userId: 'test'),
        FollowedShowItem(
          showId: 2,
          userId: 'test',
          lastWatchedSeason: 1,
          lastWatchedEpisode: 2,
        ),
      ],
      watchedEpisodes: const [
        WatchedEpisodeItem(
          showId: 3,
          seasonNumber: 1,
          episodeNumber: 1,
          watchedAt: '2026-12-18',
        ),
        WatchedEpisodeItem(showId: 4, seasonNumber: 1, episodeNumber: 1),
      ],
      watched: [_title(4, 'completed'), _title(5, 'watching'), _title(6, null)],
    );
    expect(ids, containsAll([2, 3, 5]));
    expect(ids, isNot(contains(1)));
    expect(ids, isNot(contains(4)));
    expect(ids, isNot(contains(6)));
    expect(ids.first, 3);
  });

  test('empty progress leaves Continue Watching empty', () {
    expect(
      continueWatchingShowIds(
        followedShows: const [FollowedShowItem(showId: 1, userId: 'test')],
        watchedEpisodes: const [],
        watched: const [],
      ),
      isEmpty,
    );
  });

  test('progress remains visible when title metadata fails', () async {
    final repo = HomeRepository(
      tmdbApiService: _Catalog(),
      userLibraryRepository: _Library(
        watched: [_title(42, 'watching')],
        episodes: const [
          WatchedEpisodeItem(showId: 42, seasonNumber: 1, episodeNumber: 2),
        ],
        followed: const [
          FollowedShowItem(showId: 42, userId: 'test', showName: 'A show'),
        ],
      ),
    );
    final feed = await repo.load(language: 'en');
    expect(feed.continueWatching.single.id, 42);
    expect(feed.continueWatching.single.displayTitle, 'A show');
    expect(feed.popularMovies, isNotEmpty);
    expect(feed.popularTv, isNotEmpty);
  });
}
