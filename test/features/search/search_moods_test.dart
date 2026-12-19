import 'package:cinetrekker_android/features/search/presentation/search_moods.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('recognizes mood labels and punctuation', () {
    expect(discoveryIntentFor('Trending Now')!.trending, isTrue);
    expect(discoveryIntentFor('fast-paced')!.genresFor('movie'), '28|53|12');
    expect(
      discoveryIntentFor('Feel Good')!.paramsFor('tv')['with_genres'],
      '35|10751',
    );
    expect(discoveryIntentFor('Horror Vault')!.genresFor('movie'), '27');
    expect(discoveryIntentFor('Sci-Fi')!.genresFor('tv'), '10765');
  });
  test('ordinary titles continue to use title search', () {
    expect(discoveryIntentFor('The Matrix'), isNull);
  });
}
