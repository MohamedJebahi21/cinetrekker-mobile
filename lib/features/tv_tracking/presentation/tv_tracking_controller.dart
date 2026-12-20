import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/errors/app_error_messages.dart';
import '../../../core/api/tmdb_api_service.dart';
import '../../../core/localization/locale_controller.dart';
import '../../../core/models/media_models.dart';
import '../../watchlist/data/user_library_repository.dart';

/// Finds the next aired episode that has no recorded watch event.
TmdbEpisode? nextUnwatchedAiredEpisode({
  required Iterable<TmdbEpisode> episodes,
  required List<WatchedEpisodeItem> watched,
  FollowedShowItem? followed,
  DateTime? now,
}) {
  final sorted = [...episodes]..sort((a, b) {
    final season = a.seasonNumber.compareTo(b.seasonNumber);
    return season != 0 ? season : a.episodeNumber.compareTo(b.episodeNumber);
  });
  var lastSeason = followed?.lastWatchedSeason ?? -1;
  var lastEpisode = followed?.lastWatchedEpisode ?? -1;
  for (final entry in watched) {
    if (entry.seasonNumber > lastSeason ||
        (entry.seasonNumber == lastSeason && entry.episodeNumber > lastEpisode)) {
      lastSeason = entry.seasonNumber;
      lastEpisode = entry.episodeNumber;
    }
  }
  for (final episode in sorted) {
    final aired = DateTime.tryParse(episode.airDate ?? '');
    if (episode.seasonNumber <= 0 || aired == null || aired.isAfter(now ?? DateTime.now())) continue;
    if (episode.seasonNumber < lastSeason ||
        (episode.seasonNumber == lastSeason && episode.episodeNumber <= lastEpisode)) continue;
    return episode;
  }
  return null;
}

/// The furthest recorded position for one show, used to scope episode lookups.
(int, int) episodeProgressForShow(TvTrackingState state, int showId) {
  final followed = state.followedShows.where((show) => show.showId == showId).firstOrNull;
  var season = followed?.lastWatchedSeason ?? -1;
  var episode = followed?.lastWatchedEpisode ?? -1;
  for (final item in state.watchedEpisodes.where((item) => item.showId == showId)) {
    if (item.seasonNumber > season ||
        (item.seasonNumber == season && item.episodeNumber > episode)) {
      season = item.seasonNumber;
      episode = item.episodeNumber;
    }
  }
  return (season, episode);
}

final nextEpisodeForShowProvider = FutureProvider.autoDispose.family<TmdbEpisode?, int>((ref, showId) async {
  // Other shows and loading flags must not restart this episode lookup.
  ref.watch(tvTrackingControllerProvider.select(
    (state) => episodeProgressForShow(state, showId),
  ));
  final tracking = ref.read(tvTrackingControllerProvider);
  final api = ref.watch(tmdbApiServiceProvider);
  final language = ref.watch(tmdbLanguageProvider);
  final watched = tracking.watchedEpisodes.where((e) => e.showId == showId).toList();
  final followed = tracking.followedShows.where((s) => s.showId == showId).firstOrNull;
  final details = await api.details(mediaType: 'tv', mediaId: showId, language: language);
  final seasons = [...details.seasons]..sort((a, b) => a.seasonNumber.compareTo(b.seasonNumber));
  var firstSeason = followed?.lastWatchedSeason ?? 1;
  for (final episode in watched) {
    if (episode.seasonNumber > firstSeason) firstSeason = episode.seasonNumber;
  }
  for (final season in seasons) {
    if (season.seasonNumber < firstSeason || season.seasonNumber <= 0) continue;
    final data = await api.seasonDetails(tvId: showId, seasonNumber: season.seasonNumber, language: language);
    final next = nextUnwatchedAiredEpisode(episodes: data.episodes, watched: watched, followed: followed);
    if (next != null) return next;
  }
  return null;
});

class TvTrackingProgressItem {
  const TvTrackingProgressItem({
    required this.followedShow,
    required this.watchedEpisodeCount,
    required this.isCompleted,
    required this.lastEpisode,
  });

  final FollowedShowItem followedShow;
  final int watchedEpisodeCount;
  final bool isCompleted;
  final WatchedEpisodeItem? lastEpisode;
}

class TvTrackingState {
  const TvTrackingState({
    required this.continueWatching,
    required this.followedShows,
    required this.watchedEpisodes,
    required this.recentEpisodes,
    required this.isLoading,
    required this.error,
  });

  factory TvTrackingState.initial() {
    return const TvTrackingState(
      continueWatching: <TvTrackingProgressItem>[],
      followedShows: <FollowedShowItem>[],
      watchedEpisodes: <WatchedEpisodeItem>[],
      recentEpisodes: <WatchedEpisodeItem>[],
      isLoading: false,
      error: null,
    );
  }

  final List<TvTrackingProgressItem> continueWatching;
  final List<FollowedShowItem> followedShows;
  final List<WatchedEpisodeItem> watchedEpisodes;
  final List<WatchedEpisodeItem> recentEpisodes;
  final bool isLoading;
  final String? error;

  bool isFollowed(int showId) =>
      followedShows.any((show) => show.showId == showId);

  bool isEpisodeWatched({
    required int showId,
    required int seasonNumber,
    required int episodeNumber,
  }) => watchedEpisodes.any(
    (ep) =>
        ep.showId == showId &&
        ep.seasonNumber == seasonNumber &&
        ep.episodeNumber == episodeNumber,
  );

  TvTrackingState copyWith({
    List<TvTrackingProgressItem>? continueWatching,
    List<FollowedShowItem>? followedShows,
    List<WatchedEpisodeItem>? watchedEpisodes,
    List<WatchedEpisodeItem>? recentEpisodes,
    bool? isLoading,
    String? error,
  }) {
    return TvTrackingState(
      continueWatching: continueWatching ?? this.continueWatching,
      followedShows: followedShows ?? this.followedShows,
      watchedEpisodes: watchedEpisodes ?? this.watchedEpisodes,
      recentEpisodes: recentEpisodes ?? this.recentEpisodes,
      isLoading: isLoading ?? this.isLoading,
      error: error,
    );
  }
}

final tvTrackingControllerProvider =
    NotifierProvider<TvTrackingController, TvTrackingState>(
      TvTrackingController.new,
    );

class TvTrackingController extends Notifier<TvTrackingState> {
  int _loadRequest = 0;
  @override
  TvTrackingState build() {
    ref.watch(userLibraryRepositoryProvider);
    ++_loadRequest;
    Future.microtask(load);
    return TvTrackingState.initial();
  }

  Future<void> load({bool silent = false}) async {
    final request = ++_loadRequest;
    if (!silent &&
        state.watchedEpisodes.isEmpty &&
        state.followedShows.isEmpty) {
      state = state.copyWith(isLoading: true, error: null);
    }
    try {
      final repository = ref.read(userLibraryRepositoryProvider);
      final results = await Future.wait([
        repository.getFollowedShows(),
        repository.getWatchedEpisodes(),
        repository.getWatched(),
      ]);

      final followedShows = results[0] as List<FollowedShowItem>;
      final watchedEpisodes = results[1] as List<WatchedEpisodeItem>;
      final watchedTitles = results[2] as List<UserMediaItem>;

      final completedTvIds = watchedTitles
          .where((item) => item.mediaType == 'tv' && item.status == 'completed')
          .map((item) => item.mediaId)
          .toSet();

      final watchedCountByShowId = <int, int>{};
      for (final episode in watchedEpisodes) {
        watchedCountByShowId.update(
          episode.showId,
          (value) => value + 1,
          ifAbsent: () => 1,
        );
      }

      final lastEpisodeByShowId = <int, WatchedEpisodeItem>{};
      for (final episode in watchedEpisodes) {
        final existing = lastEpisodeByShowId[episode.showId];
        if (existing == null) {
          lastEpisodeByShowId[episode.showId] = episode;
          continue;
        }

        final existingStamp =
            DateTime.tryParse(existing.watchedAt ?? '') ??
            DateTime.fromMillisecondsSinceEpoch(0);
        final nextStamp =
            DateTime.tryParse(episode.watchedAt ?? '') ??
            DateTime.fromMillisecondsSinceEpoch(0);
        if (nextStamp.isAfter(existingStamp)) {
          lastEpisodeByShowId[episode.showId] = episode;
        }
      }

      final continueWatching = followedShows
          .where(
            (show) =>
                watchedCountByShowId[show.showId] != null &&
                watchedCountByShowId[show.showId]! > 0,
          )
          .where((show) => !completedTvIds.contains(show.showId))
          .map(
            (show) => TvTrackingProgressItem(
              followedShow: show,
              watchedEpisodeCount: watchedCountByShowId[show.showId] ?? 0,
              isCompleted: completedTvIds.contains(show.showId),
              lastEpisode: lastEpisodeByShowId[show.showId],
            ),
          )
          .toList(growable: false);

      final recentEpisodes = [...watchedEpisodes]
        ..sort((a, b) {
          final aStamp =
              DateTime.tryParse(a.watchedAt ?? '') ??
              DateTime.fromMillisecondsSinceEpoch(0);
          final bStamp =
              DateTime.tryParse(b.watchedAt ?? '') ??
              DateTime.fromMillisecondsSinceEpoch(0);
          return bStamp.compareTo(aStamp);
        });

      if (request != _loadRequest) return;
      state = TvTrackingState(
        continueWatching: continueWatching,
        followedShows: followedShows,
        watchedEpisodes: watchedEpisodes,
        recentEpisodes: recentEpisodes,
        isLoading: false,
        error: null,
      );
    } catch (error) {
      if (request != _loadRequest) return;
      state = state.copyWith(isLoading: false, error: describeAppError(error));
    }
  }

  Future<void> followShow({
    required int showId,
    required String showName,
    String? posterPath,
    String? nextAirDate,
    String? nextEpisodeName,
  }) async {
    final previousFollowed = state.followedShows;
    final optimistic = FollowedShowItem(
      showId: showId,
      showName: showName,
      posterPath: posterPath,
      userId: 'user',
      followedAt: DateTime.now().toIso8601String(),
      nextAirDate: nextAirDate,
      nextEpisodeName: nextEpisodeName,
    );
    state = state.copyWith(
      followedShows: [
        ...state.followedShows.where((s) => s.showId != showId),
        optimistic,
      ],
    );

    try {
      await ref
          .read(userLibraryRepositoryProvider)
          .followShow(
            showId: showId,
            showName: showName,
            posterPath: posterPath,
            nextAirDate: nextAirDate,
            nextEpisodeName: nextEpisodeName,
          );
      await load(silent: true);
    } catch (_) {
      state = state.copyWith(followedShows: previousFollowed);
      rethrow;
    }
  }

  Future<void> unfollowShow({required int showId}) async {
    final previousFollowed = state.followedShows;
    final previousEpisodes = state.watchedEpisodes;
    state = state.copyWith(
      followedShows: state.followedShows
          .where((s) => s.showId != showId)
          .toList(),
      watchedEpisodes: state.watchedEpisodes
          .where((ep) => ep.showId != showId)
          .toList(),
      recentEpisodes: state.recentEpisodes
          .where((ep) => ep.showId != showId)
          .toList(),
      continueWatching: state.continueWatching
          .where((s) => s.followedShow.showId != showId)
          .toList(),
    );
    try {
      await ref
          .read(userLibraryRepositoryProvider)
          .unfollowShow(showId: showId);
      await load(silent: true);
    } catch (_) {
      state = state.copyWith(
        followedShows: previousFollowed,
        watchedEpisodes: previousEpisodes,
      );
      rethrow;
    }
  }

  Future<void> markEpisodeWatched({
    required int showId,
    required int seasonNumber,
    required int episodeNumber,
    String? episodeName,
    String? airDate,
    String? showName,
    String? posterPath,
  }) async {
    // If show is not yet in followed list, automatically follow it so it shows in TV tracker
    if (!state.isFollowed(showId) && showName != null && showName.isNotEmpty) {
      try {
        await followShow(
          showId: showId,
          showName: showName,
          posterPath: posterPath,
        );
      } catch (_) {}
    }

    final previousEpisodes = state.watchedEpisodes;
    final optimistic = WatchedEpisodeItem(
      showId: showId,
      seasonNumber: seasonNumber,
      episodeNumber: episodeNumber,
      episodeName: episodeName,
      airDate: airDate,
      watchedAt: DateTime.now().toIso8601String(),
    );

    state = state.copyWith(
      watchedEpisodes: [
        ...state.watchedEpisodes.where(
          (ep) =>
              !(ep.showId == showId &&
                  ep.seasonNumber == seasonNumber &&
                  ep.episodeNumber == episodeNumber),
        ),
        optimistic,
      ],
    );

    try {
      await ref
          .read(userLibraryRepositoryProvider)
          .markEpisodeWatched(
            showId: showId,
            seasonNumber: seasonNumber,
            episodeNumber: episodeNumber,
            episodeName: episodeName,
            airDate: airDate,
            showName: showName,
            posterPath: posterPath,
          );
      await load(silent: true);
    } catch (_) {
      state = state.copyWith(watchedEpisodes: previousEpisodes);
      rethrow;
    }
  }

  Future<void> markSeasonWatched({
    required int showId,
    required int seasonNumber,
    required List<TmdbEpisode> episodes,
    String? showName,
    String? posterPath,
  }) async {
    if (!state.isFollowed(showId) && showName != null && showName.isNotEmpty) {
      try {
        await followShow(
          showId: showId,
          showName: showName,
          posterPath: posterPath,
        );
      } catch (_) {}
    }

    final previousEpisodes = state.watchedEpisodes;
    final now = DateTime.now().toIso8601String();
    final newItems = episodes
        .map(
          (ep) => WatchedEpisodeItem(
            showId: showId,
            seasonNumber: seasonNumber,
            episodeNumber: ep.episodeNumber,
            episodeName: ep.name,
            airDate: ep.airDate,
            watchedAt: now,
          ),
        )
        .toList();

    state = state.copyWith(
      watchedEpisodes: [
        ...state.watchedEpisodes.where(
          (ep) => !(ep.showId == showId && ep.seasonNumber == seasonNumber),
        ),
        ...newItems,
      ],
    );

    try {
      for (final ep in episodes) {
        await ref
            .read(userLibraryRepositoryProvider)
            .markEpisodeWatched(
              showId: showId,
              seasonNumber: seasonNumber,
              episodeNumber: ep.episodeNumber,
              episodeName: ep.name,
              airDate: ep.airDate,
              showName: showName,
              posterPath: posterPath,
            );
      }
      await load(silent: true);
    } catch (_) {
      state = state.copyWith(watchedEpisodes: previousEpisodes);
      rethrow;
    }
  }

  Future<void> unmarkSeasonWatched({
    required int showId,
    required int seasonNumber,
    required List<TmdbEpisode> episodes,
  }) async {
    final previousEpisodes = state.watchedEpisodes;
    state = state.copyWith(
      watchedEpisodes: state.watchedEpisodes
          .where(
            (ep) => !(ep.showId == showId && ep.seasonNumber == seasonNumber),
          )
          .toList(),
    );

    try {
      await ref
          .read(userLibraryRepositoryProvider)
          .removeSeasonWatched(
            showId: showId,
            seasonNumber: seasonNumber,
            episodeNumbers: episodes.map((ep) => ep.episodeNumber).toList(),
          );
      await load(silent: true);
    } catch (_) {
      state = state.copyWith(watchedEpisodes: previousEpisodes);
      rethrow;
    }
  }

  Future<void> removeEpisodeWatched({
    required int showId,
    required int seasonNumber,
    required int episodeNumber,
  }) async {
    final previousEpisodes = state.watchedEpisodes;
    state = state.copyWith(
      watchedEpisodes: state.watchedEpisodes
          .where(
            (ep) =>
                !(ep.showId == showId &&
                    ep.seasonNumber == seasonNumber &&
                    ep.episodeNumber == episodeNumber),
          )
          .toList(),
    );

    try {
      await ref
          .read(userLibraryRepositoryProvider)
          .removeEpisodeWatched(
            showId: showId,
            seasonNumber: seasonNumber,
            episodeNumber: episodeNumber,
          );
      await load(silent: true);
    } catch (_) {
      state = state.copyWith(watchedEpisodes: previousEpisodes);
      rethrow;
    }
  }

  Future<void> unmarkEpisodeWatched({
    required int showId,
    required int seasonNumber,
    required int episodeNumber,
  }) => removeEpisodeWatched(
    showId: showId,
    seasonNumber: seasonNumber,
    episodeNumber: episodeNumber,
  );

  Future<void> markSeasonWatchedMaps({
    required int showId,
    required int seasonNumber,
    required List<Map<String, dynamic>> episodes,
    String? showName,
    String? posterPath,
  }) async {
    await ref
        .read(userLibraryRepositoryProvider)
        .markSeasonWatched(
          showId: showId,
          seasonNumber: seasonNumber,
          episodes: episodes,
          showName: showName,
          posterPath: posterPath,
        );
    await load(silent: true);
  }

  Future<void> markAllSeasonsWatched({
    required int showId,
    required List<Map<String, dynamic>> episodes,
    String? showName,
    String? posterPath,
  }) async {
    await ref
        .read(userLibraryRepositoryProvider)
        .markAllSeasonsWatched(
          showId: showId,
          episodes: episodes,
          showName: showName,
          posterPath: posterPath,
        );
    await load(silent: true);
  }
}
