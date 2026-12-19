import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/api/tmdb_api_service.dart';
import '../../../core/errors/app_error_messages.dart';
import '../../../core/localization/locale_controller.dart';
import '../../../core/models/media_models.dart';
import '../../../core/utils/validation.dart';
import 'search_moods.dart';

class SearchState {
  const SearchState({
    required this.query,
    required this.type,
    required this.page,
    required this.results,
    required this.totalPages,
    required this.isLoading,
    required this.error,
    this.forceTitle = false,
  });

  factory SearchState.initial() {
    return const SearchState(
      query: '',
      type: 'all',
      page: 1,
      results: <TmdbMedia>[],
      totalPages: 0,
      isLoading: false,
      error: null,
    );
  }

  final String query;
  final String type;
  final int page;
  final List<TmdbMedia> results;
  final int totalPages;
  final bool isLoading;
  final String? error;
  final bool forceTitle;

  bool get hasMore => page < totalPages && page < 500;

  SearchState copyWith({
    String? query,
    String? type,
    int? page,
    List<TmdbMedia>? results,
    int? totalPages,
    bool? isLoading,
    String? error,
    bool? forceTitle,
  }) {
    return SearchState(
      query: query ?? this.query,
      type: type ?? this.type,
      page: page ?? this.page,
      results: results ?? this.results,
      totalPages: totalPages ?? this.totalPages,
      isLoading: isLoading ?? this.isLoading,
      error: error,
      forceTitle: forceTitle ?? this.forceTitle,
    );
  }
}

final searchControllerProvider =
    NotifierProvider<SearchController, SearchState>(SearchController.new);

class SearchController extends Notifier<SearchState> {
  int _request = 0;
  @override
  SearchState build() {
    return SearchState.initial();
  }

  Future<void> search({
    required String query,
    required String type,
    int page = 1,
    String? language,
    bool forceTitle = false,
  }) async {
    final request = ++_request;
    final sanitized = sanitizeSearchQuery(query);
    if (sanitized.isEmpty) {
      state = SearchState.initial();
      return;
    }

    final String selectedLanguage = language ?? ref.read(tmdbLanguageProvider);

    state = state.copyWith(
      query: sanitized,
      results: page == 1 ? const <TmdbMedia>[] : null,
      forceTitle: forceTitle,
      type: type,
      page: page,
      isLoading: true,
      error: null,
    );

    try {
      final api = ref.read(tmdbApiServiceProvider);
      final intent = forceTitle || type == 'person'
          ? null
          : discoveryIntentFor(sanitized);
      late final TmdbPagedResponse<TmdbMedia> response;
      if (intent == null) {
        response = await api.search(
          query: sanitized,
          type: type,
          language: selectedLanguage,
          page: page,
        );
      } else {
        final kinds = type == 'all' ? ['movie', 'tv'] : [type];
        final pages = await Future.wait(
          kinds.map((kind) {
            return intent.trending
                ? api.trending(
                    mediaType: kind,
                    timeWindow: 'day',
                    language: selectedLanguage,
                    page: page,
                  )
                : api.discover(
                    mediaType: kind,
                    language: selectedLanguage,
                    page: page,
                    params: intent.paramsFor(kind),
                  );
          }),
        );
        final merged = <TmdbMedia>[];
        for (
          var index = 0;
          pages.any((p) => index < p.results.length);
          index++
        ) {
          for (final result in pages) {
            if (index < result.results.length)
              merged.add(result.results[index]);
          }
        }
        response = TmdbPagedResponse(
          page: page,
          results: merged,
          totalPages: pages
              .map((p) => p.totalPages)
              .fold<int>(0, (a, b) => a > b ? a : b),
          totalResults: pages.fold<int>(0, (a, b) => a + b.totalResults),
        );
      }
      if (request != _request) return;
      final seen = <String>{};
      final results = [if (page > 1) ...state.results, ...response.results]
          .where((item) => seen.add('${item.mediaKind}:${item.id}'))
          .toList(growable: false);
      state = state.copyWith(
        results: results,
        totalPages: response.totalPages,
        page: page,
        isLoading: false,
      );
    } catch (error) {
      if (request != _request) return;
      state = state.copyWith(isLoading: false, error: describeAppError(error));
    }
  }

  void clear() {
    ++_request;
    state = SearchState.initial();
  }

  Future<void> loadMore() async {
    if (state.isLoading || !state.hasMore || state.query.isEmpty) {
      return;
    }
    await search(
      query: state.query,
      type: state.type,
      page: state.page + 1,
      forceTitle: state.forceTitle,
      language: ref.read(tmdbLanguageProvider),
    );
  }
}
