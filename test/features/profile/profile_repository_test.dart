import 'package:cinetrekker_android/core/api/supabase_rest_api.dart';
import 'package:cinetrekker_android/features/profile/data/profile_repository.dart';
import 'package:flutter_test/flutter_test.dart';

class _ProfileApi extends Fake implements SupabaseRestApi {
  Map<String, dynamic>? row;
  Map<String, dynamic>? lastUpdate;

  @override
  Future<List<Map<String, dynamic>>> updateRows(
    String table,
    Map<String, dynamic> values, {
    required Map<String, dynamic> equals,
  }) async {
    lastUpdate = values;
    if (row == null) return [];
    row = {...row!, ...values};
    return [row!];
  }

  @override
  Future<void> upsertRow(
    String table,
    Map<String, dynamic> values, {
    String? onConflict,
  }) async {
    row = {...?row, ...values};
  }

  @override
  Future<List<Map<String, dynamic>>> selectRows(
    String table, {
    Map<String, dynamic> equals = const {},
    String? orderBy,
    bool descending = false,
  }) async => row == null ? [] : [row!];
}

void main() {
  test(
    'saves name and featured poster with supported profile columns',
    () async {
      final api = _ProfileApi()
        ..row = {'user_id': 'user', 'display_name': 'Old'};
      final repo = ProfileRepository(api: api, userId: 'user');
      final profile = (await repo.loadProfile()).copyWith(
        displayName: 'New name',
        featuredMediaKey: 'tv:42',
      );
      final saved = await repo.saveEdits(profile, includeFeatured: true);
      expect(saved.displayName, 'New name');
      expect(saved.featuredMediaKey, 'tv:42');
      expect(api.lastUpdate, isNot(contains('maturity_rating')));
      final cleared = await repo.saveEdits(
        saved.copyWith(clearFeaturedMedia: true),
        includeFeatured: true,
      );
      expect(cleared.featuredMediaKey, isNull);
    },
  );

  test('creates a missing profile using supported fields', () async {
    final api = _ProfileApi();
    final repo = ProfileRepository(api: api, userId: 'user');
    final profile = (await repo.loadProfile()).copyWith(
      displayName: 'New name',
    );
    final saved = await repo.saveEdits(profile, includeFeatured: false);
    expect(saved.displayName, 'New name');
    expect(api.row, isNot(contains('maturity_rating')));
  });
}
