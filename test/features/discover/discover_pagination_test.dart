import 'package:cinetrekker_android/core/api/tmdb_api_service.dart';
import 'package:cinetrekker_android/core/localization/locale_controller.dart';
import 'package:cinetrekker_android/core/models/media_models.dart';
import 'package:cinetrekker_android/features/discover/presentation/discover_controller.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _PagedCatalog extends Fake implements TmdbApiService {
  final requests = <({String type, int page, Map<String, String> params})>[];

  @override
  Future<TmdbPagedResponse<TmdbMedia>> discover({
    required String mediaType,
    String language = 'en',
    int page = 1,
    Map<String, String> params = const {},
  }) async {
    requests.add((type: mediaType, page: page, params: Map.of(params)));
    return TmdbPagedResponse(
      page: page,
      totalPages: 1001,
      totalResults: 20001,
      results: [
        TmdbMedia(id: page, mediaKind: mediaType),
        if (page > 1) const TmdbMedia(id: 1, mediaKind: 'tv'),
      ],
    );
  }
}

void main() {
  test('loading more keeps filters and removes duplicate titles', () async {
    final api = _PagedCatalog();
    final container = ProviderContainer(
      overrides: [
        tmdbApiServiceProvider.overrideWithValue(api),
        tmdbLanguageProvider.overrideWithValue('en'),
      ],
    );
    addTearDown(container.dispose);
    final controller = container.read(discoverControllerProvider.notifier);
    await controller.load(mediaType: 'tv', params: {'with_genres': '18'});
    await controller.loadMore();
    expect(api.requests.last.type, 'tv');
    expect(api.requests.last.page, 2);
    expect(api.requests.last.params['with_genres'], '18');
    expect(
      container.read(discoverControllerProvider).items.map((item) => item.id),
      [1, 2],
    );
  });

  test('pagination stops at the TMDB page limit', () {
    const state = DiscoverState(
      mediaType: 'movie',
      page: 500,
      totalPages: 1001,
      items: [],
      isLoading: false,
      error: null,
    );
    expect(state.hasMore, isFalse);
  });
}
