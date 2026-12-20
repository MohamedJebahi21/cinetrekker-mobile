import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/api/supabase_rest_api.dart';
import '../../../core/auth/auth_controller.dart';
import '../../../core/models/media_models.dart';
import '../../../core/offline/offline_mutation_queue.dart';
import '../../../core/storage/local_media_list_storage.dart';

class UserLibraryRepository {
  UserLibraryRepository({
    required SupabaseRestApi supabaseRestApi,
    required LocalMediaListStorage localStorage,
    required String? userId,
  }) : _supabaseRestApi = supabaseRestApi,
       _localStorage = localStorage,
       _userId = userId;

  final SupabaseRestApi _supabaseRestApi;
  final LocalMediaListStorage _localStorage;
  final String? _userId;

  bool get _isSignedIn => _userId != null && _userId.isNotEmpty;

  /// Public hook to trigger an offline queue flush when connectivity returns
  Future<void> flushMutationQueue() => _flushMutationQueue();

  Future<void>? _flushFuture;
  Future<void> _episodeWrites = Future<void>.value();

  Future<void> _runEpisodeWrite(Future<void> Function() action) {
    final result = _episodeWrites.then((_) => action());
    _episodeWrites = result.catchError((Object _) {});
    return result;
  }

  Future<bool> _hasPendingEpisodeWrites() async {
    final pending = await OfflineMutationQueue.instance.getQueueForUser(_userId);
    return pending.any((m) => const {
      OfflineMutationType.markEpisodeWatched,
      OfflineMutationType.unmarkEpisodeWatched,
      OfflineMutationType.unmarkSeasonWatched,
      OfflineMutationType.unfollowShow,
    }.contains(m.type));
  }

  Future<void> _flushMutationQueue() {
    return _flushFuture ??= _flushQueue().whenComplete(() => _flushFuture = null);
  }

  Future<void> _syncCommentRating(int mediaId, String mediaType, double? rating) async {
    try {
      await _supabaseRestApi.updateRows(
        'comments',
        <String, dynamic>{'rating': rating},
        equals: <String, dynamic>{
          'user_id': _userId,
          'media_id': mediaId,
          'media_type': mediaType,
        },
      );
    } catch (_) {
      // A review may be unavailable while offline. The watched record remains authoritative.
    }
  }

  Future<void> _flushQueue() async {
    if (!_isSignedIn) return;
    final queue = await OfflineMutationQueue.instance.getQueueForUser(_userId);
    if (queue.isEmpty) return;

    for (final mutation in queue) {
      try {
        switch (mutation.type) {
          case OfflineMutationType.addToWatchlist:
            final p = mutation.payload;
            await _supabaseRestApi.upsertRow('user_watchlist', <String, dynamic>{
              'user_id': _userId,
              'media_id': p['media_id'],
              'media_type': p['media_type'],
              'added_at': p['added_at'],
              if (p['title'] != null) 'title': p['title'],
              if (p['poster_path'] != null) 'poster_path': p['poster_path'],
              if (p['backdrop_path'] != null) 'backdrop_path': p['backdrop_path'],
              if (p['vote_average'] != null) 'vote_average': p['vote_average'],
              if (p['release_date'] != null) 'release_date': p['release_date'],
            }, onConflict: 'user_id,media_id,media_type');
            break;
          case OfflineMutationType.removeFromWatchlist:
            final p = mutation.payload;
            await _supabaseRestApi.deleteRows('user_watchlist', equals: <String, dynamic>{
              'user_id': _userId,
              'media_id': p['media_id'],
              'media_type': p['media_type'],
            });
            break;
          case OfflineMutationType.addToWatched:
            final p = mutation.payload;
            await _supabaseRestApi.upsertRow('user_watched', <String, dynamic>{
              'user_id': _userId,
              'media_id': p['media_id'],
              'media_type': p['media_type'],
              if (p.containsKey('rating')) 'rating': p['rating'],
              if (p['note'] != null) 'note': p['note'],
              if (p['status'] != null) 'status': p['status'],
              if (p['watched_at'] != null) 'watched_at': p['watched_at'],
              if (p['title'] != null) 'title': p['title'],
              if (p['poster_path'] != null) 'poster_path': p['poster_path'],
              if (p['backdrop_path'] != null) 'backdrop_path': p['backdrop_path'],
              if (p['vote_average'] != null) 'vote_average': p['vote_average'],
              if (p['release_date'] != null) 'release_date': p['release_date'],
            }, onConflict: 'user_id,media_id,media_type');
            if (p.containsKey('rating')) {
              await _syncCommentRating(p['media_id'] as int, p['media_type'] as String,
                  (p['rating'] as num?)?.toDouble());
            }
            break;
          case OfflineMutationType.removeFromWatched:
            final p = mutation.payload;
            await _supabaseRestApi.deleteRows('user_watched', equals: <String, dynamic>{
              'user_id': _userId,
              'media_id': p['media_id'],
              'media_type': p['media_type'],
            });
            break;
          case OfflineMutationType.followShow:
            final p = mutation.payload;
            await _supabaseRestApi.upsertRow('followed_shows', <String, dynamic>{
              'user_id': _userId,
              'show_id': p['show_id'],
              if (p['show_name'] != null && (p['show_name'] as String).trim().isNotEmpty)
                'show_name': (p['show_name'] as String).trim(),
              if (p['poster_path'] != null) 'poster_path': p['poster_path'],
              if (p['next_air_date'] != null) 'next_air_date': p['next_air_date'],
              if (p['next_episode_name'] != null) 'next_episode_name': p['next_episode_name'],
              if (p['last_watched_season'] != null)
                'last_watched_season': p['last_watched_season'],
              if (p['last_watched_episode'] != null)
                'last_watched_episode': p['last_watched_episode'],
              if (p['followed_at'] != null) 'followed_at': p['followed_at'],
            }, onConflict: 'user_id,show_id');
            break;
          case OfflineMutationType.unfollowShow:
            final p = mutation.payload;
            if (p['clear_progress'] == true) {
              await _deleteShowTracking(p['show_id'] as int);
            } else {
              await _supabaseRestApi.deleteRows('followed_shows', equals: {
                'user_id': _userId, 'show_id': p['show_id'],
              });
            }
            break;
          case OfflineMutationType.markEpisodeWatched:
            final p = mutation.payload;
            await _supabaseRestApi.upsertRow('watched_episodes', <String, dynamic>{
              'user_id': _userId,
              'show_id': p['show_id'],
              'season_number': p['season_number'],
              'episode_number': p['episode_number'],
              if (p['episode_name'] != null) 'episode_name': p['episode_name'],
              if (p['air_date'] != null) 'air_date': p['air_date'],
              if (p['watched_at'] != null) 'watched_at': p['watched_at'],
            }, onConflict: 'user_id,show_id,season_number,episode_number');
            if (p['show_name'] != null) {
              await _supabaseRestApi.upsertRow('followed_shows', {
                'user_id': _userId, 'show_id': p['show_id'],
                'show_name': p['show_name'],
                if (p['poster_path'] != null) 'poster_path': p['poster_path'],
                'last_watched_season': p['season_number'],
                'last_watched_episode': p['episode_number'],
              }, onConflict: 'user_id,show_id');
            }
            break;
          case OfflineMutationType.unmarkSeasonWatched:
            final p = mutation.payload;
            await _supabaseRestApi.deleteRows('watched_episodes', equals: {
              'user_id': _userId, 'show_id': p['show_id'],
              'season_number': p['season_number'],
              if (p['episode_number'] != null) 'episode_number': p['episode_number'],
            });
            await _supabaseRestApi.updateRows('followed_shows', {
              'last_watched_season': p['last_watched_season'],
              'last_watched_episode': p['last_watched_episode'],
            }, equals: {'user_id': _userId, 'show_id': p['show_id']});
            break;
          case OfflineMutationType.unmarkEpisodeWatched:
            final p = mutation.payload;
            await _supabaseRestApi.deleteRows('watched_episodes', equals: <String, dynamic>{
              'user_id': _userId,
              'show_id': p['show_id'],
              'season_number': p['season_number'],
              'episode_number': p['episode_number'],
            });
            break;
        }
        await OfflineMutationQueue.instance.remove(mutation.id);
      } catch (_) {
        // Stop flushing on error (likely offline or network glitch)
        break;
      }
    }
  }

  Future<List<UserMediaItem>> getWatchlist() async {
    if (!_isSignedIn) {
      return _localStorage.readList(_guestWatchlistKey);
    }

    await _flushMutationQueue();
    final pending = await OfflineMutationQueue.instance.getQueueForUser(_userId);
    if (pending.any((m) => m.type == OfflineMutationType.addToWatchlist ||
        m.type == OfflineMutationType.removeFromWatchlist)) {
      return _localStorage.readList(_watchlistCacheKey);
    }
    try {
      final rows = await _supabaseRestApi.selectRows(
        'user_watchlist',
        equals: <String, dynamic>{'user_id': _userId},
        orderBy: 'added_at',
        descending: true,
      );
      final items = rows.map(UserMediaItem.fromJson).toList(growable: false);
      await _localStorage.writeList(_watchlistCacheKey, items);
      return items;
    } catch (_) {
      final list = await _localStorage.readList(_watchlistCacheKey);
      if (list.isNotEmpty) return list;
      return _localStorage.readList('cinetrekker_watchlist_cache');
    }
  }

  Future<List<UserMediaItem>> getWatched() async {
    if (!_isSignedIn) {
      return _localStorage.readList(_guestWatchedKey);
    }

    await _flushMutationQueue();
    final pending = await OfflineMutationQueue.instance.getQueueForUser(_userId);
    if (pending.any((m) => m.type == OfflineMutationType.addToWatched ||
        m.type == OfflineMutationType.removeFromWatched ||
        m.type == OfflineMutationType.unfollowShow)) {
      return _localStorage.readList(_watchedCacheKey);
    }
    try {
      final rows = await _supabaseRestApi.selectRows(
        'user_watched',
        equals: <String, dynamic>{'user_id': _userId},
        orderBy: 'watched_at',
        descending: true,
      );
      final items = rows.map(UserMediaItem.fromJson).toList(growable: false);
      await _localStorage.writeList(_watchedCacheKey, items);
      return items;
    } catch (_) {
      final list = await _localStorage.readList(_watchedCacheKey);
      if (list.isNotEmpty) return list;
      return _localStorage.readList('cinetrekker_watched_cache');
    }
  }

  Future<void> addToWatchlist({
    required int mediaId,
    required String mediaType,
    String? title,
    String? posterPath,
    String? backdropPath,
    double? voteAverage,
    String? releaseDate,
  }) async {
    final item = UserMediaItem(
      id: '$mediaType-$mediaId',
      mediaId: mediaId,
      mediaType: mediaType,
      userId: _userId ?? 'guest',
      addedAt: DateTime.now().toIso8601String(),
      title: title,
      posterPath: posterPath,
      backdropPath: backdropPath,
      voteAverage: voteAverage,
      releaseDate: releaseDate,
    );

    final cacheKey = _isSignedIn ? _watchlistCacheKey : _guestWatchlistKey;
    final next = [...await _localStorage.readList(cacheKey)]
      ..removeWhere(
        (existing) =>
            existing.mediaId == mediaId && existing.mediaType == mediaType,
      )
      ..add(item);
    await _localStorage.writeList(cacheKey, next);

    if (!_isSignedIn) return;

    try {
      await _supabaseRestApi.upsertRow('user_watchlist', <String, dynamic>{
        'user_id': _userId,
        'media_id': mediaId,
        'media_type': mediaType,
        'added_at': item.addedAt,
        if (title != null) 'title': title,
        if (posterPath != null) 'poster_path': posterPath,
        if (backdropPath != null) 'backdrop_path': backdropPath,
        if (voteAverage != null) 'vote_average': voteAverage,
        if (releaseDate != null) 'release_date': releaseDate,
      }, onConflict: 'user_id,media_id,media_type');
    } catch (_) {
      await OfflineMutationQueue.instance.enqueue(
        OfflineMutationType.addToWatchlist,
        <String, dynamic>{
          'media_id': mediaId,
          'media_type': mediaType,
          'added_at': item.addedAt,
          if (title != null) 'title': title,
          if (posterPath != null) 'poster_path': posterPath,
          if (backdropPath != null) 'backdrop_path': backdropPath,
          if (voteAverage != null) 'vote_average': voteAverage,
          if (releaseDate != null) 'release_date': releaseDate,
        },
        userId: _userId,
      );
    }
  }

  Future<void> removeFromWatchlist({
    required int mediaId,
    required String mediaType,
  }) async {
    final cacheKey = _isSignedIn ? _watchlistCacheKey : _guestWatchlistKey;
    final next = [...await _localStorage.readList(cacheKey)]
      ..removeWhere(
        (existing) =>
            existing.mediaId == mediaId && existing.mediaType == mediaType,
      );
    await _localStorage.writeList(cacheKey, next);

    if (!_isSignedIn) return;

    try {
      await _supabaseRestApi.deleteRows(
        'user_watchlist',
        equals: <String, dynamic>{
          'user_id': _userId,
          'media_id': mediaId,
          'media_type': mediaType,
        },
      );
    } catch (_) {
      await OfflineMutationQueue.instance.enqueue(
        OfflineMutationType.removeFromWatchlist,
        <String, dynamic>{
          'media_id': mediaId,
          'media_type': mediaType,
        },
        userId: _userId,
      );
    }
  }

  Future<void> addToWatched({
    required int mediaId,
    required String mediaType,
    double? rating,
    String? note,
    String? status,
    String? title,
    String? posterPath,
    String? backdropPath,
    double? voteAverage,
    String? releaseDate,
  }) async {
    final cacheKey = _isSignedIn ? _watchedCacheKey : _guestWatchedKey;
    final cached = await _localStorage.readList(cacheKey);
    final existing = cached.where((item) =>
        item.mediaId == mediaId && item.mediaType == mediaType).firstOrNull;
    final now = DateTime.now().toIso8601String();
    final item = UserMediaItem(
      id: existing?.id ?? '$mediaType-$mediaId',
      mediaId: mediaId,
      mediaType: mediaType,
      userId: _userId ?? 'guest',
      rating: rating,
      note: note ?? existing?.note,
      status: status ?? existing?.status ?? 'completed',
      addedAt: existing?.addedAt ?? now,
      watchedAt: existing?.watchedAt ?? now,
      title: title ?? existing?.title,
      posterPath: posterPath ?? existing?.posterPath,
      backdropPath: backdropPath ?? existing?.backdropPath,
      voteAverage: voteAverage ?? existing?.voteAverage,
      releaseDate: releaseDate ?? existing?.releaseDate,
    );
    final next = [...cached]
      ..removeWhere((entry) => entry.mediaId == mediaId && entry.mediaType == mediaType)
      ..add(item);
    await _localStorage.writeList(cacheKey, next);

    if (!_isSignedIn) return;

    try {
      await _supabaseRestApi.upsertRow('user_watched', <String, dynamic>{
        'user_id': _userId,
        'media_id': mediaId,
        'media_type': mediaType,
        'rating': rating,
        'note': item.note,
        'status': item.status,
        'watched_at': item.watchedAt,
        if (title != null) 'title': title,
        if (posterPath != null) 'poster_path': posterPath,
        if (backdropPath != null) 'backdrop_path': backdropPath,
        if (voteAverage != null) 'vote_average': voteAverage,
        if (releaseDate != null) 'release_date': releaseDate,
      }, onConflict: 'user_id,media_id,media_type');
      await _syncCommentRating(mediaId, mediaType, rating);
    } catch (_) {
      await OfflineMutationQueue.instance.enqueue(
        OfflineMutationType.addToWatched,
        <String, dynamic>{
          'media_id': mediaId,
          'media_type': mediaType,
          'rating': rating,
          'note': item.note,
          'status': item.status,
          'watched_at': item.watchedAt,
          if (title != null) 'title': title,
          if (posterPath != null) 'poster_path': posterPath,
          if (backdropPath != null) 'backdrop_path': backdropPath,
          if (voteAverage != null) 'vote_average': voteAverage,
          if (releaseDate != null) 'release_date': releaseDate,
        },
        userId: _userId,
      );
    }
  }

  Future<void> updateWatched({
    required int mediaId,
    required String mediaType,
    double? rating,
    String? note,
    String? status,
  }) async {
    if (!_isSignedIn) {
      final list = await _localStorage.readList(_guestWatchedKey);
      final next = list
          .map(
            (existing) =>
                existing.mediaId == mediaId && existing.mediaType == mediaType
                ? UserMediaItem(
                    id: existing.id,
                    mediaId: existing.mediaId,
                    mediaType: existing.mediaType,
                    userId: existing.userId,
                    rating: rating ?? existing.rating,
                    note: note ?? existing.note,
                    status: status ?? existing.status,
                    addedAt: existing.addedAt,
                    watchedAt: existing.watchedAt,
                  )
                : existing,
          )
          .toList(growable: false);
      await _localStorage.writeList(_guestWatchedKey, next);
      return;
    }

    final updates = <String, dynamic>{
      if (rating != null) 'rating': rating,
      if (note != null) 'note': note,
      if (status != null) 'status': status,
    };

    await _supabaseRestApi.upsertRow('user_watched', <String, dynamic>{
      'user_id': _userId,
      'media_id': mediaId,
      'media_type': mediaType,
      ...updates,
    }, onConflict: 'user_id,media_id,media_type');
  }

  Future<void> removeFromWatched({
    required int mediaId,
    required String mediaType,
  }) async {
    final cacheKey = _isSignedIn ? _watchedCacheKey : _guestWatchedKey;
    final next = [...await _localStorage.readList(cacheKey)]
      ..removeWhere(
        (existing) =>
            existing.mediaId == mediaId && existing.mediaType == mediaType,
      );
    await _localStorage.writeList(cacheKey, next);

    if (!_isSignedIn) return;

    try {
      await _supabaseRestApi.deleteRows(
        'user_watched',
        equals: <String, dynamic>{
          'user_id': _userId,
          'media_id': mediaId,
          'media_type': mediaType,
        },
      );
    } catch (_) {
      await OfflineMutationQueue.instance.enqueue(
        OfflineMutationType.removeFromWatched,
        <String, dynamic>{
          'media_id': mediaId,
          'media_type': mediaType,
        },
        userId: _userId,
      );
    }
  }

  Future<List<FollowedShowItem>> getFollowedShows() async {
    await _episodeWrites;
    if (!_isSignedIn) {
      return _localStorage.readFollowedShows(_guestFollowedShowsKey);
    }
    final pending = await OfflineMutationQueue.instance.getQueueForUser(_userId);
    if (pending.any((item) => const {
      OfflineMutationType.followShow,
      OfflineMutationType.unfollowShow,
      OfflineMutationType.markEpisodeWatched,
      OfflineMutationType.unmarkEpisodeWatched,
      OfflineMutationType.unmarkSeasonWatched,
    }.contains(item.type))) {
      return _localStorage.readFollowedShows(_followedShowsCacheKey);
    }

    try {
      final rows = await _supabaseRestApi.selectRows(
        'followed_shows',
        equals: <String, dynamic>{'user_id': _userId},
        orderBy: 'followed_at',
        descending: true,
      );
      final items = rows.map(FollowedShowItem.fromJson).toList(growable: false);
      await _localStorage.writeFollowedShows(_followedShowsCacheKey, items);
      unawaited(_flushMutationQueue());
      return items;
    } catch (_) {
      final cached = await _localStorage.readFollowedShows(_followedShowsCacheKey);
      return cached;
    }
  }

  Future<List<WatchedEpisodeItem>> getWatchedEpisodes({int? showId}) async {
    await _episodeWrites;
    if (!_isSignedIn) {
      final list = await _localStorage.readWatchedEpisodes(
        _guestWatchedEpisodesKey,
      );
      if (showId != null) {
        return list.where((ep) => ep.showId == showId).toList(growable: false);
      }
      return list;
    }
    final pending = await OfflineMutationQueue.instance.getQueueForUser(_userId);
    if (pending.any((item) =>
        item.type == OfflineMutationType.markEpisodeWatched ||
        item.type == OfflineMutationType.unmarkEpisodeWatched ||
        item.type == OfflineMutationType.unmarkSeasonWatched ||
        item.type == OfflineMutationType.unfollowShow)) {
      final list = await _localStorage.readWatchedEpisodes(_watchedEpisodesCacheKey);
      return showId == null
          ? list
          : list.where((episode) => episode.showId == showId).toList(growable: false);
    }

    try {
      final rows = await _supabaseRestApi.selectRows(
        'watched_episodes',
        equals: <String, dynamic>{
          'user_id': _userId,
          if (showId != null) 'show_id': showId,
        },
        orderBy: 'watched_at',
        descending: true,
      );
      final items = rows
          .map(WatchedEpisodeItem.fromJson)
          .toList(growable: false);
      if (showId == null) {
        await _localStorage.writeWatchedEpisodes(
          _watchedEpisodesCacheKey,
          items,
        );
      }
      unawaited(_flushMutationQueue());
      return items;
    } catch (_) {
      final list = await _localStorage.readWatchedEpisodes(
        _watchedEpisodesCacheKey,
      );
      final source = list;
      if (showId != null) {
        return source.where((ep) => ep.showId == showId).toList(growable: false);
      }
      return source;
    }
  }

  Future<void> followShow({
    required int showId,
    required String showName,
    String? posterPath,
    String? nextAirDate,
    String? nextEpisodeName,
  }) async {
    final item = FollowedShowItem(
      showId: showId,
      showName: showName.trim(),
      posterPath: posterPath,
      userId: _userId ?? 'guest',
      followedAt: DateTime.now().toIso8601String(),
      nextAirDate: nextAirDate,
      nextEpisodeName: nextEpisodeName,
    );

    final current = await _localStorage.readFollowedShows(
      _followedShowsCacheKey,
    );
    final next = [...current.where((s) => s.showId != showId), item];
    await _localStorage.writeFollowedShows(_followedShowsCacheKey, next);

    if (!_isSignedIn) {
      return;
    }

    try {
      await _supabaseRestApi.upsertRow('followed_shows', <String, dynamic>{
        'user_id': _userId,
        'show_id': showId,
        if (showName.trim().isNotEmpty) 'show_name': showName.trim(),
        if (posterPath != null) 'poster_path': posterPath,
        if (nextAirDate != null) 'next_air_date': nextAirDate,
        if (nextEpisodeName != null) 'next_episode_name': nextEpisodeName,
      }, onConflict: 'user_id,show_id');
    } catch (_) {
      await OfflineMutationQueue.instance.enqueue(
        OfflineMutationType.followShow,
        <String, dynamic>{
          'show_id': showId,
          'show_name': showName.trim(),
          if (posterPath != null) 'poster_path': posterPath,
          if (nextAirDate != null) 'next_air_date': nextAirDate,
          if (nextEpisodeName != null) 'next_episode_name': nextEpisodeName,
          'followed_at': item.followedAt,
        },
        userId: _userId,
      );
    }
  }

  Future<void> unfollowShow({required int showId}) =>
      _runEpisodeWrite(() async {
        if (_isSignedIn) await _flushMutationQueue();
        final pending = _isSignedIn && await _hasPendingEpisodeWrites();
        final shows = await _localStorage.readFollowedShows(
          _followedShowsCacheKey,
        );
        await _localStorage.writeFollowedShows(
          _followedShowsCacheKey,
          shows.where((s) => s.showId != showId).toList(),
        );
        final episodes = await _localStorage.readWatchedEpisodes(
          _watchedEpisodesCacheKey,
        );
        await _localStorage.writeWatchedEpisodes(
          _watchedEpisodesCacheKey,
          episodes.where((ep) => ep.showId != showId).toList(),
        );
        final watched = await _localStorage.readList(_watchedCacheKey);
        await _localStorage.writeList(
          _watchedCacheKey,
          watched
              .where(
                (item) =>
                    !(item.mediaType == 'tv' &&
                        item.mediaId == showId &&
                        item.status == 'watching'),
              )
              .toList(),
        );
        if (!_isSignedIn) return;
        try {
          if (pending) throw StateError('Episode changes are pending.');
          await _deleteShowTracking(showId);
        } catch (_) {
          await OfflineMutationQueue.instance.enqueue(
            OfflineMutationType.unfollowShow,
            {'show_id': showId, 'clear_progress': true},
            userId: _userId,
          );
        }
      });

  Future<void> _deleteShowTracking(int showId) async {
    await _supabaseRestApi.deleteRows(
      'watched_episodes',
      equals: {'user_id': _userId, 'show_id': showId},
    );
    await _supabaseRestApi.deleteRows(
      'followed_shows',
      equals: {'user_id': _userId, 'show_id': showId},
    );
    await _supabaseRestApi.deleteRows(
      'user_watched',
      equals: {
        'user_id': _userId,
        'media_id': showId,
        'media_type': 'tv',
        'status': 'watching',
      },
    );
  }

  Future<void> markEpisodeWatched({
    required int showId,
    required int seasonNumber,
    required int episodeNumber,
    String? episodeName,
    String? airDate,
    String? showName,
    String? posterPath,
  }) {
    return _runEpisodeWrite(
      () => _markEpisodeWatched(
        showId: showId,
        seasonNumber: seasonNumber,
        episodeNumber: episodeNumber,
        episodeName: episodeName,
        airDate: airDate,
        showName: showName,
        posterPath: posterPath,
      ),
    );
  }

  Future<void> _markEpisodeWatched({
    required int showId,
    required int seasonNumber,
    required int episodeNumber,
    String? episodeName,
    String? airDate,
    String? showName,
    String? posterPath,
  }) async {
    if (_isSignedIn) await _flushMutationQueue();
    final pending = _isSignedIn && await _hasPendingEpisodeWrites();
    final validatedEpisodeName = _normalizeEpisodeName(episodeName);
    final watchedAtIso = DateTime.now().toIso8601String();
    final epItem = WatchedEpisodeItem(
      showId: showId,
      seasonNumber: seasonNumber,
      episodeNumber: episodeNumber,
      episodeName: validatedEpisodeName,
      airDate: airDate,
      watchedAt: watchedAtIso,
    );

    // Save to isolated local cache
    final currentEps = await _localStorage.readWatchedEpisodes(
      _watchedEpisodesCacheKey,
    );
    final nextEps = [
      ...currentEps.where(
        (ep) =>
            !(ep.showId == showId &&
                ep.seasonNumber == seasonNumber &&
                ep.episodeNumber == episodeNumber),
      ),
      epItem,
    ];
    await _localStorage.writeWatchedEpisodes(_watchedEpisodesCacheKey, nextEps);

    // Also track in followed shows
    final currentShows = await _localStorage.readFollowedShows(
      _followedShowsCacheKey,
    );
    final showItem = FollowedShowItem(
      showId: showId,
      userId: _userId ?? 'guest',
      showName:
          showName?.trim() ??
          currentShows.where((s) => s.showId == showId).firstOrNull?.showName,
      posterPath:
          posterPath ??
          currentShows.where((s) => s.showId == showId).firstOrNull?.posterPath,
      lastWatchedSeason: seasonNumber,
      lastWatchedEpisode: episodeNumber,
      followedAt: watchedAtIso,
    );
    final nextShows = [
      ...currentShows.where((s) => s.showId != showId),
      showItem,
    ];
    await _localStorage.writeFollowedShows(_followedShowsCacheKey, nextShows);

    // Keep existing title ratings and completion status when logging an episode.
    final watchedTitles = await _localStorage.readList(_watchedCacheKey);
    if (!watchedTitles.any((item) => item.mediaType == 'tv' && item.mediaId == showId)) {
      await addToWatched(
        mediaId: showId, mediaType: 'tv', status: 'watching',
        title: showName, posterPath: posterPath,
      );
    }

    if (!_isSignedIn) {
      return;
    }

    try {
      if (pending) throw StateError('Episode changes are pending.');
      await _supabaseRestApi.upsertRow('watched_episodes', <String, dynamic>{
        'user_id': _userId,
        'show_id': showId,
        'season_number': seasonNumber,
        'episode_number': episodeNumber,
        'episode_name': validatedEpisodeName,
        'air_date': airDate,
        'watched_at': watchedAtIso,
      }, onConflict: 'user_id,show_id,season_number,episode_number');

      await _supabaseRestApi.upsertRow('followed_shows', <String, dynamic>{
        'user_id': _userId,
        'show_id': showId,
        if (showName != null && showName.trim().isNotEmpty)
          'show_name': showName.trim(),
        if (posterPath != null) 'poster_path': posterPath,
        'last_watched_season': seasonNumber,
        'last_watched_episode': episodeNumber,
      }, onConflict: 'user_id,show_id');
    } catch (_) {
      await OfflineMutationQueue.instance.enqueue(
        OfflineMutationType.markEpisodeWatched,
        <String, dynamic>{
          'show_id': showId,
          'season_number': seasonNumber,
          'episode_number': episodeNumber,
          if (validatedEpisodeName != null)
            'episode_name': validatedEpisodeName,
          if (airDate != null) 'air_date': airDate,
          if (showName != null && showName.trim().isNotEmpty) 'show_name': showName.trim(),
          if (posterPath != null) 'poster_path': posterPath,
          'watched_at': watchedAtIso,
        },
        userId: _userId,
      );
    }
  }

  Future<void> markSeasonWatched({
    required int showId,
    required int seasonNumber,
    required List<Map<String, dynamic>> episodes,
    String? showName,
    String? posterPath,
  }) async {
    for (final ep in episodes) {
      final epNum = (ep['episode_number'] as num?)?.toInt() ?? 0;
      if (epNum > 0) {
        await markEpisodeWatched(
          showId: showId,
          seasonNumber: seasonNumber,
          episodeNumber: epNum,
          episodeName: ep['name'] as String?,
          airDate: ep['air_date'] as String?,
          showName: showName,
          posterPath: posterPath,
        );
      }
    }
  }

  Future<void> markAllSeasonsWatched({
    required int showId,
    required List<Map<String, dynamic>> episodes,
    String? showName,
    String? posterPath,
  }) async {
    for (final ep in episodes) {
      final sNum = (ep['season_number'] as num?)?.toInt() ?? 0;
      final epNum = (ep['episode_number'] as num?)?.toInt() ?? 0;
      if (sNum > 0 && epNum > 0) {
        await markEpisodeWatched(
          showId: showId,
          seasonNumber: sNum,
          episodeNumber: epNum,
          episodeName: ep['name'] as String?,
          airDate: ep['air_date'] as String?,
          showName: showName,
          posterPath: posterPath,
        );
      }
    }
  }

  Future<void> removeEpisodeWatched({
    required int showId,
    required int seasonNumber,
    required int episodeNumber,
  }) => _runEpisodeWrite(
    () => _removeWatchedEpisodes(
      showId: showId,
      seasonNumber: seasonNumber,
      episodeNumber: episodeNumber,
    ),
  );

  Future<void> removeSeasonWatched({
    required int showId,
    required int seasonNumber,
    required List<int> episodeNumbers,
  }) => _runEpisodeWrite(
    () => _removeWatchedEpisodes(showId: showId, seasonNumber: seasonNumber),
  );

  Future<void> _removeWatchedEpisodes({
    required int showId,
    required int seasonNumber,
    int? episodeNumber,
  }) async {
    if (_isSignedIn) await _flushMutationQueue();
    final pending = _isSignedIn && await _hasPendingEpisodeWrites();
    final current = await _localStorage.readWatchedEpisodes(
      _watchedEpisodesCacheKey,
    );
    final remaining = current
        .where(
          (ep) =>
              !(ep.showId == showId &&
                  ep.seasonNumber == seasonNumber &&
                  (episodeNumber == null || ep.episodeNumber == episodeNumber)),
        )
        .toList();
    await _localStorage.writeWatchedEpisodes(
      _watchedEpisodesCacheKey,
      remaining,
    );

    final progress = remaining.where((ep) => ep.showId == showId).toList()
      ..sort((a, b) {
        final season = b.seasonNumber.compareTo(a.seasonNumber);
        return season != 0
            ? season
            : b.episodeNumber.compareTo(a.episodeNumber);
      });
    final last = progress.firstOrNull;
    final shows = await _localStorage.readFollowedShows(_followedShowsCacheKey);
    await _localStorage.writeFollowedShows(_followedShowsCacheKey, [
      for (final show in shows)
        if (show.showId == showId)
          FollowedShowItem.fromJson({
            ...show.toJson(),
            'last_watched_season': last?.seasonNumber,
            'last_watched_episode': last?.episodeNumber,
          })
        else
          show,
    ]);
    if (!_isSignedIn) return;
    final payload = <String, dynamic>{
      'show_id': showId,
      'season_number': seasonNumber,
      if (episodeNumber != null) 'episode_number': episodeNumber,
      'last_watched_season': last?.seasonNumber,
      'last_watched_episode': last?.episodeNumber,
    };
    try {
      if (pending) throw StateError('Episode changes are pending.');
      await _supabaseRestApi.deleteRows(
        'watched_episodes',
        equals: {
          'user_id': _userId,
          'show_id': showId,
          'season_number': seasonNumber,
          if (episodeNumber != null) 'episode_number': episodeNumber,
        },
      );
      await _supabaseRestApi.updateRows(
        'followed_shows',
        {
          'last_watched_season': last?.seasonNumber,
          'last_watched_episode': last?.episodeNumber,
        },
        equals: {'user_id': _userId, 'show_id': showId},
      );
    } catch (_) {
      await OfflineMutationQueue.instance.enqueue(
        OfflineMutationType.unmarkSeasonWatched,
        payload,
        userId: _userId,
      );
    }
  }

  Future<void> clearLocalData() async {
    await _localStorage.clear(_guestWatchlistKey);
    await _localStorage.clear(_guestWatchedKey);
    await _localStorage.clear(_guestFollowedShowsKey);
    await _localStorage.clear(_guestWatchedEpisodesKey);
    await _localStorage.clear('cinetrekker_watchlist_cache');
    await _localStorage.clear('cinetrekker_watched_cache');
    if (_userId != null && _userId.isNotEmpty) {
      await _localStorage.clear('cinetrekker_watchlist_$_userId');
      await _localStorage.clear('cinetrekker_watched_$_userId');
      await _localStorage.clear('cinetrekker_followed_shows_$_userId');
      await _localStorage.clear('cinetrekker_watched_episodes_$_userId');
    }
    await OfflineMutationQueue.instance.clearQueueForUser(_userId);
  }

  Future<void> deleteAccountData() async {
    if (!_isSignedIn) {
      await clearLocalData();
      return;
    }

    await _supabaseRestApi.deleteRows(
      'user_watchlist',
      equals: <String, dynamic>{'user_id': _userId},
    );
    await _supabaseRestApi.deleteRows(
      'user_watched',
      equals: <String, dynamic>{'user_id': _userId},
    );
    await _supabaseRestApi.deleteRows(
      'followed_shows',
      equals: <String, dynamic>{'user_id': _userId},
    );
    await _supabaseRestApi.deleteRows(
      'watched_episodes',
      equals: <String, dynamic>{'user_id': _userId},
    );
    try {
      await _supabaseRestApi.deleteRows(
        'new_episodes_cache',
        equals: <String, dynamic>{'user_id': _userId},
      );
    } on DioException catch (error) {
      // This cache table is optional and is not part of the checked-in schema.
      // Keep deletion idempotent when a deployment does not have that table.
      if (error.response?.statusCode != 404) rethrow;
    }
    await clearLocalData();
  }

  static String? _normalizeEpisodeName(String? value) {
    final trimmed = value?.trim();
    if (trimmed == null || trimmed.isEmpty) {
      return null;
    }
    return trimmed;
  }

  String get _watchlistCacheKey =>
      _isSignedIn ? 'cinetrekker_watchlist_$_userId' : _guestWatchlistKey;
  String get _watchedCacheKey =>
      _isSignedIn ? 'cinetrekker_watched_$_userId' : _guestWatchedKey;
  String get _followedShowsCacheKey =>
      _isSignedIn ? 'cinetrekker_followed_shows_$_userId' : _guestFollowedShowsKey;
  String get _watchedEpisodesCacheKey =>
      _isSignedIn ? 'cinetrekker_watched_episodes_$_userId' : _guestWatchedEpisodesKey;

  static const _guestWatchlistKey = 'mywatch_watchlist';
  static const _guestWatchedKey = 'mywatch_watched';
  static const _guestFollowedShowsKey = 'cinetrekker_guest_followed_shows_v1';
  static const _guestWatchedEpisodesKey =
      'cinetrekker_guest_watched_episodes_v1';
}

final userLibraryRepositoryProvider = Provider<UserLibraryRepository>((ref) {
  final session = ref.watch(authControllerProvider).valueOrNull;
  return UserLibraryRepository(
    supabaseRestApi: ref.read(supabaseRestApiProvider),
    localStorage: LocalMediaListStorage(),
    userId: session?.user.id,
  );
});
