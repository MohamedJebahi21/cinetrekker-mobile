import 'package:cinetrekker_android/core/models/media_models.dart';
import 'package:cinetrekker_android/features/tv_tracking/presentation/tv_tracking_controller.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('selects the next aired episode after progress across seasons', () {
    const episodes = [
      TmdbEpisode(
        id: 1,
        seasonNumber: 1,
        episodeNumber: 1,
        name: 'One',
        airDate: '2025-01-01',
      ),
      TmdbEpisode(
        id: 2,
        seasonNumber: 2,
        episodeNumber: 1,
        name: 'Two',
        airDate: '2025-02-01',
      ),
      TmdbEpisode(
        id: 3,
        seasonNumber: 2,
        episodeNumber: 2,
        name: 'Three',
        airDate: '2030-01-01',
      ),
    ];
    final next = nextUnwatchedAiredEpisode(
      episodes: episodes.reversed,
      watched: const [
        WatchedEpisodeItem(showId: 9, seasonNumber: 1, episodeNumber: 1),
      ],
      now: DateTime(2026),
    );
    expect(next?.id, 2);
    expect(
      nextUnwatchedAiredEpisode(
        episodes: episodes,
        watched: const [],
        followed: const FollowedShowItem(
          showId: 9,
          userId: 'test',
          lastWatchedSeason: 2,
          lastWatchedEpisode: 1,
        ),
        now: DateTime(2026),
      ),
      isNull,
    );
  });
}
