/// Discovery filters for moods and genres entered in the search field.
class SearchDiscoveryIntent {
  const SearchDiscoveryIntent({
    this.movieGenres,
    this.tvGenres,
    this.trending = false,
    this.minimumRating,
    this.minimumVotes,
  });
  final String? movieGenres;
  final String? tvGenres;
  final bool trending;
  final double? minimumRating;
  final int? minimumVotes;

  String? genresFor(String type) => type == 'tv' ? tvGenres : movieGenres;

  Map<String, String> paramsFor(String type) => {
    'sort_by': 'popularity.desc',
    if (genresFor(type) != null) 'with_genres': genresFor(type)!,
    if (minimumRating != null) 'vote_average.gte': minimumRating.toString(),
    if (minimumVotes != null) 'vote_count.gte': minimumVotes.toString(),
  };
}

SearchDiscoveryIntent? discoveryIntentFor(String query) {
  final normalized = query
      .toLowerCase()
      .replaceAll(RegExp(r'[^a-z0-9]+'), ' ')
      .trim();
  const intents = <String, SearchDiscoveryIntent>{
    'trending': SearchDiscoveryIntent(trending: true),
    'trending now': SearchDiscoveryIntent(trending: true),
    'feel good': SearchDiscoveryIntent(
      movieGenres: '35|10751|10749',
      tvGenres: '35|10751',
      minimumVotes: 50,
    ),
    'fast paced': SearchDiscoveryIntent(
      movieGenres: '28|53|12',
      tvGenres: '10759|9648',
      minimumVotes: 50,
    ),
    'horror vault': SearchDiscoveryIntent(
      movieGenres: '27',
      tvGenres: '9648|80',
    ),
    'action thriller': SearchDiscoveryIntent(
      movieGenres: '28|53',
      tvGenres: '10759|9648',
    ),
    'mind bending': SearchDiscoveryIntent(
      movieGenres: '878|9648|53',
      tvGenres: '10765|9648',
    ),
    'highly rated': SearchDiscoveryIntent(
      minimumRating: 7.5,
      minimumVotes: 100,
    ),
    'action': SearchDiscoveryIntent(movieGenres: '28', tvGenres: '10759'),
    'adventure': SearchDiscoveryIntent(movieGenres: '12', tvGenres: '10759'),
    'animation': SearchDiscoveryIntent(movieGenres: '16', tvGenres: '16'),
    'comedy': SearchDiscoveryIntent(movieGenres: '35', tvGenres: '35'),
    'crime': SearchDiscoveryIntent(movieGenres: '80', tvGenres: '80'),
    'documentary': SearchDiscoveryIntent(movieGenres: '99', tvGenres: '99'),
    'drama': SearchDiscoveryIntent(movieGenres: '18', tvGenres: '18'),
    'family': SearchDiscoveryIntent(movieGenres: '10751', tvGenres: '10751'),
    'fantasy': SearchDiscoveryIntent(movieGenres: '14', tvGenres: '10765'),
    'horror': SearchDiscoveryIntent(movieGenres: '27', tvGenres: '9648|80'),
    'mystery': SearchDiscoveryIntent(movieGenres: '9648', tvGenres: '9648'),
    'romance': SearchDiscoveryIntent(movieGenres: '10749', tvGenres: '18'),
    'sci fi': SearchDiscoveryIntent(movieGenres: '878', tvGenres: '10765'),
    'science fiction': SearchDiscoveryIntent(
      movieGenres: '878',
      tvGenres: '10765',
    ),
    'thriller': SearchDiscoveryIntent(movieGenres: '53', tvGenres: '9648|80'),
    'western': SearchDiscoveryIntent(movieGenres: '37', tvGenres: '37'),
  };
  return intents[normalized];
}
