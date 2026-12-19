import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/api/tmdb_api_service.dart';
import '../../../core/models/media_models.dart';
import '../../watchlist/data/user_library_repository.dart';

class HomeFeedData {
  const HomeFeedData({
    required this.trendingDay,
    required this.trendingWeek,
    required this.nowPlaying,
    this.popularMovies = const <TmdbMedia>[],
    this.popularTv = const <TmdbMedia>[],
    required this.continueWatching,
    required this.watchlistPreview,
    required this.genreSuggestions,
    required this.watched,
    required this.watchlist,
    this.genreName,
  });

  final List<TmdbMedia> trendingDay;
  final List<TmdbMedia> trendingWeek;
  final List<TmdbMedia> nowPlaying;
  final List<TmdbMedia> popularMovies;
  final List<TmdbMedia> popularTv;
  final List<TmdbMedia> continueWatching;
  final List<TmdbMedia> watchlistPreview;
  final List<TmdbMedia> genreSuggestions;
  final List<UserMediaItem> watched;
  final List<UserMediaItem> watchlist;
  final String? genreName;

  HomeFeedData withContinueWatching(List<TmdbMedia> items) => HomeFeedData(
    trendingDay: trendingDay,
    trendingWeek: trendingWeek,
    nowPlaying: nowPlaying,
    popularMovies: popularMovies,
    popularTv: popularTv,
    continueWatching: items,
    watchlistPreview: watchlistPreview,
    genreSuggestions: genreSuggestions,
    watched: watched,
    watchlist: watchlist,
    genreName: genreName,
  );
}

class HomeRepository {
  HomeRepository({
    required TmdbApiService tmdbApiService,
    required UserLibraryRepository userLibraryRepository,
  }) : _tmdbApiService = tmdbApiService,
       _userLibraryRepository = userLibraryRepository;

  final TmdbApiService _tmdbApiService;
  final UserLibraryRepository _userLibraryRepository;

  static const _genreNames = <int, String>{
    28: 'Action',
    12: 'Adventure',
    16: 'Animation',
    35: 'Comedy',
    80: 'Crime',
    99: 'Documentary',
    18: 'Drama',
    10751: 'Family',
    14: 'Fantasy',
    36: 'History',
    27: 'Horror',
    10402: 'Music',
    9648: 'Mystery',
    10749: 'Romance',
    878: 'Sci-Fi',
    10770: 'TV Movie',
    53: 'Thriller',
    10752: 'War',
    37: 'Western',
    10759: 'Action & Adventure',
    10762: 'Kids',
    10764: 'Reality',
    10765: 'Sci-Fi & Fantasy',
  };

  Future<HomeFeedData> load({required String language}) async {
    final libraryResults = await Future.wait([
      _userLibraryRepository.getWatched(),
      _userLibraryRepository.getWatchlist(),
      _userLibraryRepository.getFollowedShows(),
      _userLibraryRepository.getWatchedEpisodes(),
    ]);

    final watched = libraryResults[0] as List<UserMediaItem>;
    final watchlist = libraryResults[1] as List<UserMediaItem>;
    final followedShows = libraryResults[2] as List<FollowedShowItem>;
    final watchedEpisodes = libraryResults[3] as List<WatchedEpisodeItem>;

    final catalogs = await Future.wait([
      _catalogOrEmpty(_tmdbApiService.trending(language: language)),
      _catalogOrEmpty(
        _tmdbApiService.trending(language: language, timeWindow: 'week'),
      ),
      _catalogOrEmpty(_tmdbApiService.nowPlayingMovies(language: language)),
      _catalogOrEmpty(
        _tmdbApiService.discover(mediaType: 'movie', language: language),
      ),
      _catalogOrEmpty(
        _tmdbApiService.discover(mediaType: 'tv', language: language),
      ),
    ]);
    final watchlistDetails = watchlist.isEmpty
        ? null
        : await _tryDetails(
            watchlist.first.mediaType,
            watchlist.first.mediaId,
            language,
          );
    final watchedDetails = watched.isEmpty
        ? null
        : await _tryDetails(
            watched.first.mediaType,
            watched.first.mediaId,
            language,
          );

    final genreId = watchedDetails?.genreIds.isNotEmpty == true
        ? watchedDetails!.genreIds.first
        : watchlistDetails?.genreIds.isNotEmpty == true
        ? watchlistDetails!.genreIds.first
        : 878;
    final genreName = _genreNames[genreId] ?? 'Sci-Fi & Action';
    final genreSuggestions = await _catalogOrEmpty(
      _tmdbApiService.discover(
        mediaType:
            watchedDetails?.mediaKind ?? watchlistDetails?.mediaKind ?? 'movie',
        language: language,
        params: <String, String>{
          'with_genres': genreId.toString(),
          'sort_by': 'popularity.desc',
        },
      ),
    );

    final watchlistPreview = (await Future.wait(
      watchlist.take(2).map((item) async {
        final details = await _tryDetails(
          item.mediaType,
          item.mediaId,
          language,
        );
        return details == null
            ? _mediaFromUserItem(item)
            : _mediaFromDetails(details);
      }),
    )).toList(growable: false);

    final continueWatching = await _loadContinueWatching(
      followedShows: followedShows,
      watchedEpisodes: watchedEpisodes,
      watched: watched,
      language: language,
    );
    if (catalogs.every((items) => items.isEmpty) &&
        continueWatching.isEmpty &&
        watched.isEmpty &&
        watchlist.isEmpty) {
      throw StateError('The catalog is currently unavailable.');
    }

    final recentWatched = await Future.wait(
      watched.take(15).map((item) async {
        if (item.title?.trim().isNotEmpty == true && item.posterPath != null)
          return item;
        final details = await _tryDetails(
          item.mediaType,
          item.mediaId,
          language,
        );
        if (details == null) return item;
        return item.copyWith(
          title: details.displayTitle,
          posterPath: details.posterPath,
          backdropPath: details.backdropPath,
          voteAverage: details.voteAverage,
          releaseDate: details.releaseDate ?? details.firstAirDate,
        );
      }),
    );

    return HomeFeedData(
      trendingDay: catalogs[0],
      trendingWeek: catalogs[1],
      nowPlaying: catalogs[2],
      popularMovies: catalogs[3],
      popularTv: catalogs[4],
      continueWatching: continueWatching,
      watchlistPreview: watchlistPreview,
      genreSuggestions: genreSuggestions.take(12).toList(growable: false),
      genreName: genreName,
      watched: recentWatched,
      watchlist: watchlist,
    );
  }

  Future<List<TmdbMedia>> _catalogOrEmpty(
    Future<TmdbPagedResponse<TmdbMedia>> request,
  ) async {
    try {
      return (await request).results;
    } catch (_) {
      return const <TmdbMedia>[];
    }
  }

  Future<TmdbMediaDetails?> _tryDetails(
    String type,
    int id,
    String language,
  ) async {
    try {
      return await _tmdbApiService.details(
        mediaType: type,
        mediaId: id,
        language: language,
      );
    } catch (_) {
      return null;
    }
  }

  TmdbMedia _mediaFromUserItem(UserMediaItem item) => TmdbMedia(
    id: item.mediaId,
    mediaKind: item.mediaType,
    mediaType: item.mediaType,
    title: item.title,
    posterPath: item.posterPath,
    backdropPath: item.backdropPath,
    voteAverage: item.voteAverage ?? 0,
    releaseDate: item.releaseDate,
  );

  Future<List<TmdbMedia>> _loadContinueWatching({
    required List<FollowedShowItem> followedShows,
    required List<WatchedEpisodeItem> watchedEpisodes,
    required List<UserMediaItem> watched,
    required String language,
  }) async {
    final ids = continueWatchingShowIds(
      followedShows: followedShows,
      watchedEpisodes: watchedEpisodes,
      watched: watched,
    ).take(12);
    return Future.wait(
      ids.map((id) async {
        final details = await _tryDetails('tv', id, language);
        if (details != null) return _mediaFromDetails(details);
        final show = followedShows
            .where((item) => item.showId == id)
            .firstOrNull;
        final title = watched
            .where((item) => item.mediaType == 'tv' && item.mediaId == id)
            .firstOrNull;
        return TmdbMedia(
          id: id,
          mediaKind: 'tv',
          mediaType: 'tv',
          name: show?.showName ?? title?.title ?? 'TV Series #$id',
          posterPath: show?.posterPath ?? title?.posterPath,
          backdropPath: title?.backdropPath,
        );
      }),
    );
  }

  TmdbMedia _mediaFromDetails(TmdbMediaDetails details) {
    return TmdbMedia(
      id: details.id,
      title: details.title,
      name: details.name,
      originalTitle: details.originalTitle,
      originalName: details.originalName,
      overview: details.overview,
      posterPath: details.posterPath,
      profilePath: details.profilePath,
      backdropPath: details.backdropPath,
      releaseDate: details.releaseDate,
      firstAirDate: details.firstAirDate,
      voteAverage: details.voteAverage,
      voteCount: details.voteCount,
      popularity: details.popularity,
      genreIds: details.genreIds,
      mediaType: details.mediaKind,
      originalLanguage: details.originalLanguage,
      adult: details.adult,
    );
  }
}

/// A followed show is resumable only when there is recorded viewing progress.
List<int> continueWatchingShowIds({
  required List<FollowedShowItem> followedShows,
  required List<WatchedEpisodeItem> watchedEpisodes,
  required List<UserMediaItem> watched,
}) {
  final completed = watched
      .where((item) => item.mediaType == 'tv' && item.status == 'completed')
      .map((item) => item.mediaId)
      .toSet();
  final candidates =
      <int>{
          for (final show in followedShows)
            if (show.lastWatchedSeason != null &&
                show.lastWatchedEpisode != null)
              show.showId,
          for (final episode in watchedEpisodes) episode.showId,
          for (final item in watched)
            if (item.mediaType == 'tv' && item.status == 'watching')
              item.mediaId,
        }
        ..removeAll(completed)
        ..removeWhere((id) => id <= 0);

  final lastActivity = <int, DateTime>{};
  void record(int id, String? timestamp) {
    final date = DateTime.tryParse(timestamp ?? '');
    if (date != null &&
        (lastActivity[id] == null || date.isAfter(lastActivity[id]!))) {
      lastActivity[id] = date;
    }
  }

  for (final episode in watchedEpisodes) {
    record(episode.showId, episode.watchedAt);
  }
  for (final item in watched) {
    if (item.mediaType == 'tv') record(item.mediaId, item.watchedAt);
  }
  final ids = candidates.toList();
  final epoch = DateTime.fromMillisecondsSinceEpoch(0);
  ids.sort((a, b) {
    final byDate = (lastActivity[b] ?? epoch).compareTo(
      lastActivity[a] ?? epoch,
    );
    return byDate != 0 ? byDate : a.compareTo(b);
  });
  return ids;
}

final homeRepositoryProvider = Provider<HomeRepository>((ref) {
  return HomeRepository(
    tmdbApiService: ref.read(tmdbApiServiceProvider),
    userLibraryRepository: ref.watch(userLibraryRepositoryProvider),
  );
});
