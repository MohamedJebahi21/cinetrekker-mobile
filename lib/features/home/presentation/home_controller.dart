import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/localization/locale_controller.dart';
import '../../../core/models/media_models.dart';
import '../../tv_tracking/presentation/tv_tracking_controller.dart';
import '../../watchlist/presentation/watchlist_controller.dart';

import '../data/home_repository.dart';

final homeControllerProvider =
    AsyncNotifierProvider<HomeController, HomeFeedData>(HomeController.new);

class HomeController extends AsyncNotifier<HomeFeedData> {
  @override
  Future<HomeFeedData> build() {
    final repository = ref.watch(homeRepositoryProvider);
    final language = ref.watch(tmdbLanguageProvider);
    // Update only the Continue Watching rail when tracking changes.
    ref.listen(
      tvTrackingControllerProvider.select(
        (state) => (state.followedShows, state.watchedEpisodes),
      ),
      (previous, next) {
        final feed = state.asData?.value;
        if (feed == null) return;
        final tracking = ref.read(tvTrackingControllerProvider);
        final items = reconcileContinueWatching(feed, tracking);
        if (items != null) {
          state = AsyncData(feed.withContinueWatching(items));
        }
      },
    );
    ref.watch(
      watchlistControllerProvider.select(
        (state) => (state.watchlist, state.watched),
      ),
    );
    return repository.load(language: language);
  }

  Future<void> refresh() async {
    state = const AsyncLoading();
    state = await AsyncValue.guard(() {
      return ref
          .read(homeRepositoryProvider)
          .load(language: ref.read(tmdbLanguageProvider));
    });
  }
}

/// Returns null when only episode progress changed, keeping the home feed intact.
List<TmdbMedia>? reconcileContinueWatching(
  HomeFeedData feed,
  TvTrackingState tracking,
) {
  final ids = continueWatchingShowIds(
    followedShows: tracking.followedShows,
    watchedEpisodes: tracking.watchedEpisodes,
    watched: feed.watched,
  ).take(12).toList();
  final existing = {for (final item in feed.continueWatching) item.id: item};
  if (ids.length == existing.length && ids.every(existing.containsKey))
    return null;
  return [
    for (final id in ids)
      existing[id] ?? _trackedMedia(id, tracking.followedShows, feed.watched),
  ];
}

TmdbMedia _trackedMedia(
  int id,
  List<FollowedShowItem> followed,
  List<UserMediaItem> watched,
) {
  final show = followed.where((item) => item.showId == id).firstOrNull;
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
}
