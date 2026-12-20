import 'dart:io';

import 'package:cinetrekker_android/core/api/supabase_rest_api.dart';
import 'package:cinetrekker_android/core/models/media_models.dart';
import 'package:cinetrekker_android/core/storage/local_cache_manager.dart';
import 'package:cinetrekker_android/core/storage/local_media_list_storage.dart';
import 'package:cinetrekker_android/features/watchlist/data/user_library_repository.dart';
import 'package:flutter_test/flutter_test.dart';

class _Api extends Fake implements SupabaseRestApi {
  final tables = <String, List<Map<String, dynamic>>>{
    'watched_episodes': [
      {'user_id': 'u', 'show_id': 1, 'season_number': 1, 'episode_number': 1},
      {'user_id': 'u', 'show_id': 1, 'season_number': 1, 'episode_number': 2},
      {'user_id': 'u', 'show_id': 1, 'season_number': 2, 'episode_number': 1},
      {'user_id': 'u', 'show_id': 2, 'season_number': 1, 'episode_number': 1},
    ],
    'followed_shows': [
      {
        'user_id': 'u',
        'show_id': 1,
        'last_watched_season': 2,
        'last_watched_episode': 1,
      },
      {'user_id': 'u', 'show_id': 2},
    ],
    'user_watched': [
      {'user_id': 'u', 'media_id': 1, 'media_type': 'tv', 'status': 'watching'},
      {
        'user_id': 'u',
        'media_id': 2,
        'media_type': 'tv',
        'status': 'completed',
      },
    ],
  };
  bool offline = false;

  @override
  Future<List<Map<String, dynamic>>> selectRows(
    String table, {
    Map<String, dynamic> equals = const {},
    String? orderBy,
    bool descending = false,
  }) async {
    if (offline) throw StateError('Offline');
    return [
      for (final row in tables[table] ?? <Map<String, dynamic>>[])
        if (equals.entries.every((e) => row[e.key] == e.value)) Map.of(row),
    ];
  }

  @override
  Future<void> upsertRow(
    String table,
    Map<String, dynamic> row, {
    String? onConflict,
  }) async {
    if (offline) throw StateError('Offline');
    final keys = (onConflict ?? '').split(',');
    final rows = tables.putIfAbsent(table, () => []);
    final index = rows.indexWhere(
      (existing) => keys.every((key) => existing[key] == row[key]),
    );
    if (index < 0) {
      rows.add(Map.of(row));
    } else {
      rows[index].addAll(row);
    }
  }

  @override
  Future<void> deleteRows(
    String table, {
    Map<String, dynamic> equals = const {},
  }) async {
    if (offline) throw StateError('Offline');
    tables[table]!.removeWhere(
      (row) => equals.entries.every((e) => row[e.key] == e.value),
    );
  }

  @override
  Future<List<Map<String, dynamic>>> updateRows(
    String table,
    Map<String, dynamic> values, {
    required Map<String, dynamic> equals,
  }) async {
    if (offline) throw StateError('Offline');
    final rows = tables[table]!.where(
      (row) => equals.entries.every((e) => row[e.key] == e.value),
    );
    for (final row in rows) {
      row.addAll(values);
    }
    return rows.toList();
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory directory;
  late _Api api;
  late LocalMediaListStorage storage;
  late UserLibraryRepository repository;
  setUp(() async {
    directory = await Directory.systemTemp.createTemp(
      'cinetrekker-episodes-test-',
    );
    LocalCacheManager.instance.setDocumentsDirForTesting(directory);
    api = _Api();
    storage = LocalMediaListStorage();
    repository = UserLibraryRepository(
      supabaseRestApi: api,
      localStorage: storage,
      userId: 'u',
    );
    await storage.writeWatchedEpisodes(
      'cinetrekker_watched_episodes_u',
      (await api.selectRows(
        'watched_episodes',
      )).map(WatchedEpisodeItem.fromJson).toList(),
    );
    await storage.writeFollowedShows(
      'cinetrekker_followed_shows_u',
      (await api.selectRows(
        'followed_shows',
      )).map(FollowedShowItem.fromJson).toList(),
    );
    await storage.writeList(
      'cinetrekker_watched_u',
      (await api.selectRows(
        'user_watched',
      )).map(UserMediaItem.fromJson).toList(),
    );
  });
  tearDown(() async {
    LocalCacheManager.instance.setDocumentsDirForTesting(null);
    await directory.delete(recursive: true);
  });

  test('marking then unmarking a season stays unmarked after reload', () async {
    await repository.markEpisodeWatched(
      showId: 1,
      seasonNumber: 1,
      episodeNumber: 3,
      showName: 'Show',
    );
    await repository.removeSeasonWatched(
      showId: 1,
      seasonNumber: 1,
      episodeNumbers: [1, 2, 3],
    );
    final reloaded = UserLibraryRepository(
      supabaseRestApi: api,
      localStorage: storage,
      userId: 'u',
    );
    expect(
      (await reloaded.getWatchedEpisodes()).where(
        (e) => e.showId == 1 && e.seasonNumber == 1,
      ),
      isEmpty,
    );
    expect(
      (await reloaded.getWatchedEpisodes()).any(
        (e) => e.showId == 1 && e.seasonNumber == 2,
      ),
      isTrue,
    );
  });

  test(
    'unmark season persists and preserves other seasons and shows',
    () async {
      await repository.removeSeasonWatched(
        showId: 1,
        seasonNumber: 2,
        episodeNumbers: [1],
      );
      final episodes = await repository.getWatchedEpisodes();
      expect(episodes.where((e) => e.showId == 1).length, 2);
      expect(
        episodes.any((e) => e.showId == 1 && e.seasonNumber == 2),
        isFalse,
      );
      final show = (await repository.getFollowedShows()).firstWhere(
        (s) => s.showId == 1,
      );
      expect((show.lastWatchedSeason, show.lastWatchedEpisode), (1, 2));
    },
  );

  test('offline unmark survives reload and replays on reconnect', () async {
    api.offline = true;
    await repository.removeSeasonWatched(
      showId: 1,
      seasonNumber: 1,
      episodeNumbers: [1, 2],
    );
    expect(
      (await repository.getWatchedEpisodes()).where(
        (e) => e.showId == 1 && e.seasonNumber == 1,
      ),
      isEmpty,
    );
    api.offline = false;
    await repository.flushMutationQueue();
    expect(
      (await repository.getWatchedEpisodes()).where(
        (e) => e.showId == 1 && e.seasonNumber == 1,
      ),
      isEmpty,
    );
  });

  test(
    'unfollow clears progress for this show and preserves other history',
    () async {
      await repository.unfollowShow(showId: 1);
      expect((await repository.getWatchedEpisodes()).map((e) => e.showId), [2]);
      expect((await repository.getFollowedShows()).map((s) => s.showId), [2]);
      expect(
        (await repository.getWatched()).any((s) => s.mediaId == 2),
        isTrue,
      );
    },
  );
}
