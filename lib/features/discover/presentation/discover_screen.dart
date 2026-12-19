import 'package:flutter/material.dart';
import '../../../core/motion/haptic_service.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../../core/models/media_models.dart';
import '../../../core/localization/locale_controller.dart';
import '../../../core/localization/app_localizations.dart';
import '../../../shared/widgets/app_error_card.dart';
import '../../../shared/widgets/screenroom_widgets.dart';
import '../../../shared/widgets/bouncy_pressable.dart';
import 'discover_controller.dart';

const _earliestCatalogYear = 1870;
int get _latestCatalogYear => DateTime.now().year + 5;
RangeValues get _fullYearRange => RangeValues(
  _earliestCatalogYear.toDouble(), _latestCatalogYear.toDouble(),
);

class DiscoverScreen extends ConsumerStatefulWidget {
  const DiscoverScreen({super.key, this.initialMediaType = 'movie'});

  final String initialMediaType;

  @override
  ConsumerState<DiscoverScreen> createState() => _DiscoverScreenState();
}

class _DiscoverScreenState extends ConsumerState<DiscoverScreen> {
  final _scrollController = ScrollController();
  late String _mediaType = widget.initialMediaType == 'tv' ? 'tv' : 'movie';

  // Filter state (Phase 2.3)
  RangeValues _yearRange = _fullYearRange;
  double _minRating = 0;
  final Set<int> _selectedGenreIds = {};

  Map<String, String> _buildFilterParams() {
    final params = <String, String>{'sort_by': 'popularity.desc'};
    final dateKey = _mediaType == 'movie' ? 'primary_release_date' : 'first_air_date';
    if (_yearRange.start > _earliestCatalogYear) {
      params['$dateKey.gte'] = '${_yearRange.start.round()}-01-01';
    }
    if (_yearRange.end < _latestCatalogYear) {
      params['$dateKey.lte'] = '${_yearRange.end.round()}-12-31';
    }
    if (_minRating > 0) {
      params['vote_average.gte'] = _minRating.toStringAsFixed(1);
      params['vote_count.gte'] = '50';
    }
    if (_selectedGenreIds.isNotEmpty) {
      params['with_genres'] = _selectedGenreIds.join(',');
    }
    return params;
  }

  bool get _hasActiveFilters =>
      _yearRange.start > _earliestCatalogYear ||
      _yearRange.end < _latestCatalogYear ||
      _minRating > 0 ||
      _selectedGenreIds.isNotEmpty;

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_maybeLoadMore);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      ref
          .read(discoverControllerProvider.notifier)
          .load(mediaType: _mediaType, params: _buildFilterParams());
    });
  }

  @override
  void dispose() {
    _scrollController.removeListener(_maybeLoadMore);
    _scrollController.dispose();
    super.dispose();
  }

  void _maybeLoadMore() {
    if (!_scrollController.hasClients) return;
    final position = _scrollController.position;
    if (position.pixels >= position.maxScrollExtent - 240) {
      ref.read(discoverControllerProvider.notifier).loadMore();
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(discoverControllerProvider);
    final l10n = ref.watch(appLocalizationsProvider);
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    ref.listen<String>(tmdbLanguageProvider, (previous, next) {
      if (previous == null || previous == next) return;
      ref
          .read(discoverControllerProvider.notifier)
          .load(
            mediaType: _mediaType,
            language: next,
            params: _buildFilterParams(),
          );
    });

    return Scaffold(
      appBar: AppBar(
        title: Text(
          l10n.translate('discover'),
          style: GoogleFonts.spaceGrotesk(fontWeight: FontWeight.w700),
        ),
        actions: [
          IconButton(
            onPressed: () {
              Haptics.buttonTap();
              final items = state.items;
              if (items.isNotEmpty) {
                final randomItem = (List<TmdbMedia>.from(
                  items,
                )..shuffle()).first;
                context.push(
                  '/details/${randomItem.mediaKind}/${randomItem.id}',
                );
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(
                      '🎲 Surprising you with "${randomItem.displayTitle}"!',
                    ),
                    duration: const Duration(seconds: 2),
                  ),
                );
              }
            },
            icon: const Icon(Icons.auto_awesome_rounded),
            tooltip: l10n.translate('surprise_me'),
          ),
          IconButton(
            onPressed: () => _openFilterSheet(context),
            icon: Badge(
              isLabelVisible: _hasActiveFilters,
              smallSize: 8,
              child: Icon(
                Icons.tune_rounded,
                color: _hasActiveFilters ? theme.colorScheme.primary : null,
              ),
            ),
            tooltip: l10n.translate('filter'),
          ),
        ],
      ),
      body: RefreshIndicator(
        color: theme.colorScheme.primary,
        onRefresh: () => ref
            .read(discoverControllerProvider.notifier)
            .load(
              mediaType: _mediaType,
              language: ref.read(tmdbLanguageProvider),
              params: _buildFilterParams(),
            ),
        child: ListView(
          controller: _scrollController,
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.all(16),
          children: [
            // Toggle group (Movies / TV Shows)
            Container(
              padding: const EdgeInsets.all(4),
              decoration: BoxDecoration(
                color: theme.colorScheme.secondary,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: theme.colorScheme.outlineVariant,
                  width: 1,
                ),
              ),
              child: Row(
                children: ['movie', 'tv'].map((type) {
                  final isActive = _mediaType == type;
                  final label = type == 'movie'
                      ? l10n.translate('movies')
                      : l10n.translate('tv_shows');
                  return Expanded(
                    child: BouncyPressable(
                      onTap: () {
                        Haptics.tabSwitch();
                        if (_mediaType == type) return;
                        setState(() {
                          _mediaType = type;
                          _selectedGenreIds.clear();
                        });
                        ref
                            .read(discoverControllerProvider.notifier)
                            .load(
                              mediaType: type,
                              language: ref.read(tmdbLanguageProvider),
                              params: _buildFilterParams(),
                            );
                      },
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 180),
                        padding: const EdgeInsets.symmetric(vertical: 10),
                        decoration: BoxDecoration(
                          color: isActive
                              ? (isDark ? theme.cardTheme.color : Colors.white)
                              : Colors.transparent,
                          borderRadius: BorderRadius.circular(10),
                          boxShadow: isActive
                              ? [
                                  BoxShadow(
                                    color: theme.colorScheme.onSurface
                                        .withValues(alpha: 0.08),
                                    blurRadius: 2,
                                    offset: const Offset(0, 1),
                                  ),
                                ]
                              : null,
                        ),
                        child: Center(
                          child: Text(
                            label,
                            style: GoogleFonts.dmSans(
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                              color: isActive
                                  ? theme.colorScheme.onSurface
                                  : theme.colorScheme.onSurface.withValues(
                                      alpha: 0.72,
                                    ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  );
                }).toList(),
              ),
            ),
            const SizedBox(height: 16),

            // Artwork links to the existing discovery collections.
            LayoutBuilder(
              builder: (context, constraints) {
                final categories = [
                  ('Genres', Icons.category_outlined, '/genres'),
                  ('Decades', Icons.history_edu_outlined, '/decades'),
                  ('Awards', Icons.emoji_events_outlined, '/awards'),
                  (
                    'Picks For You',
                    Icons.recommend_outlined,
                    '/recommendations',
                  ),
                ];
                return GridView.builder(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 2,
                    crossAxisSpacing: 10,
                    mainAxisSpacing: 10,
                    mainAxisExtent:
                        92 * MediaQuery.textScalerOf(context).scale(14) / 14,
                  ),
                  itemCount: categories.length,
                  itemBuilder: (context, index) {
                    final category = categories[index];
                    final item = state.items.isEmpty
                        ? null
                        : state.items[index % state.items.length];
                    final path = item?.backdropPath ?? item?.posterPath;
                    return ScreenroomCategoryCard(
                      title: category.$1,
                      icon: category.$2,
                      imageUrl: path == null
                          ? null
                          : 'https://image.tmdb.org/t/p/w780' + path,
                      onTap: () => context.push(category.$3),
                    );
                  },
                );
              },
            ),
            const SizedBox(height: 20),

            if (state.isLoading && state.items.isEmpty)
              const Center(
                child: Padding(
                  padding: EdgeInsets.all(32),
                  child: CircularProgressIndicator.adaptive(),
                ),
              )
            else if (state.error != null && state.items.isEmpty)
              AppErrorCard(
                message: state.error!,
                onRetry: () => ref
                    .read(discoverControllerProvider.notifier)
                    .load(
                      mediaType: _mediaType,
                      language: ref.read(tmdbLanguageProvider),
                      params: _buildFilterParams(),
                    ),
              )
            else if (state.items.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 48),
                child: Center(
                  child: Column(
                    children: [
                      Icon(
                        Icons.movie_filter_outlined,
                        size: 56,
                        color: theme.colorScheme.onSurface.withValues(
                          alpha: 0.3,
                        ),
                      ),
                      const SizedBox(height: 14),
                      Text(
                        l10n.translate('no_matching_titles'),
                        style: GoogleFonts.spaceGrotesk(
                          fontSize: 17,
                          fontWeight: FontWeight.w600,
                          color: theme.colorScheme.onSurface,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        l10n.translate('adjust_filters_hint'),
                        style: GoogleFonts.dmSans(
                          fontSize: 13,
                          color: theme.colorScheme.onSurface.withValues(
                            alpha: 0.72,
                          ),
                        ),
                      ),
                      const SizedBox(height: 16),
                      FilledButton(
                        onPressed: () {
                          ref
                              .read(discoverControllerProvider.notifier)
                              .load(
                                mediaType: _mediaType,
                                language: ref.read(tmdbLanguageProvider),
                              );
                        },
                        child: Text(l10n.translate('refresh')),
                      ),
                    ],
                  ),
                ),
              )
            else
              LayoutBuilder(
                builder: (context, constraints) {

                  return GridView.builder(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    gridDelegate: screenroomMediaGridDelegate(
                      context,
                      availableWidth: constraints.maxWidth,
                      columns: 2,
                    ),
                    itemCount: state.items.length,
                    itemBuilder: (context, index) {
                      final item = state.items[index];
                      final heroTag =
                          'discover-' +
                          item.mediaKind +
                          '-' +
                          item.id.toString() +
                          '-' +
                          index.toString();
                      final path = item.posterPath;
                      return ScreenroomMediaTile(
                        title: item.displayTitle,
                        metadata: [
                          if (item.year != null) item.year.toString(),
                          if (item.mediaKind == 'tv')
                            l10n.translate('tv_shows')
                          else
                            l10n.translate('movies'),
                        ].join(' · '),
                        imageUrl: path == null
                            ? null
                            : 'https://image.tmdb.org/t/p/w342' + path,
                        heroTag: heroTag,
                        rating: item.voteAverage,
                        onTap: () => context.push(
                          '/details/' +
                              item.mediaKind +
                              '/' +
                              item.id.toString() +
                              '?heroTag=' +
                              Uri.encodeComponent(heroTag),
                        ),
                      );
                    },
                  );
                },
              ),

            if (!state.isLoading && state.hasMore && state.items.isNotEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 16),
                child: Center(
                  child: OutlinedButton(
                    onPressed: () => ref.read(discoverControllerProvider.notifier).loadMore(),
                    child: Text(l10n.translate('load_more')),
                  ),
                ),
              ),
            if (state.isLoading && state.items.isNotEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 24),
                child: Center(
                  child: SizedBox(
                    width: 24,
                    height: 24,
                    child: CircularProgressIndicator.adaptive(strokeWidth: 2),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Future<void> _openFilterSheet(BuildContext context) async {
    Haptics.buttonTap();
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetCtx) => _DiscoverFilterSheet(
        localizations: ref.read(appLocalizationsProvider),
        initialYearRange: _yearRange,
        initialMinRating: _minRating,
        initialGenreIds: Set<int>.from(_selectedGenreIds),
        mediaType: _mediaType,
        onApply: (yearRange, minRating, genreIds) {
          setState(() {
            _yearRange = yearRange;
            _minRating = minRating;
            _selectedGenreIds
              ..clear()
              ..addAll(genreIds);
          });
          ref
              .read(discoverControllerProvider.notifier)
              .load(
                mediaType: _mediaType,
                language: ref.read(tmdbLanguageProvider),
                params: _buildFilterParams(),
              );
        },
        onReset: () {
          setState(() {
            _yearRange = _fullYearRange;
            _minRating = 0;
            _selectedGenreIds.clear();
          });
          ref
              .read(discoverControllerProvider.notifier)
              .load(
                mediaType: _mediaType,
                language: ref.read(tmdbLanguageProvider),
                params: _buildFilterParams(),
              );
        },
      ),
    );
  }
}

typedef _FilterApplyCallback =
    void Function(RangeValues yearRange, double minRating, Set<int> genreIds);

class _DiscoverFilterSheet extends StatefulWidget {
  const _DiscoverFilterSheet({
    required this.localizations,
    required this.initialYearRange,
    required this.initialMinRating,
    required this.initialGenreIds,
    required this.mediaType,
    required this.onApply,
    required this.onReset,
  });

  final AppLocalizations localizations;
  final RangeValues initialYearRange;
  final double initialMinRating;
  final Set<int> initialGenreIds;
  final String mediaType;
  final _FilterApplyCallback onApply;
  final VoidCallback onReset;

  @override
  State<_DiscoverFilterSheet> createState() => _DiscoverFilterSheetState();
}

class _DiscoverFilterSheetState extends State<_DiscoverFilterSheet> {
  late RangeValues _yearRange;
  late double _minRating;
  late Set<int> _selectedGenreIds;

  // Common genre list (works for both movie and TV)
  static const _movieGenres = <({int id, String label})>[
    (id: 28, label: 'Action'),
    (id: 12, label: 'Adventure'),
    (id: 16, label: 'Animation'),
    (id: 35, label: 'Comedy'),
    (id: 80, label: 'Crime'),
    (id: 99, label: 'Documentary'),
    (id: 18, label: 'Drama'),
    (id: 10751, label: 'Family'),
    (id: 14, label: 'Fantasy'),
    (id: 36, label: 'History'),
    (id: 27, label: 'Horror'),
    (id: 10402, label: 'Music'),
    (id: 9648, label: 'Mystery'),
    (id: 10749, label: 'Romance'),
    (id: 878, label: 'Sci-Fi'),
    (id: 53, label: 'Thriller'),
    (id: 10752, label: 'War'),
    (id: 37, label: 'Western'),
  ];

  static const _tvGenres = <({int id, String label})>[
    (id: 10759, label: 'Action & Adventure'),
    (id: 16, label: 'Animation'),
    (id: 35, label: 'Comedy'),
    (id: 80, label: 'Crime'),
    (id: 99, label: 'Documentary'),
    (id: 18, label: 'Drama'),
    (id: 10751, label: 'Family'),
    (id: 10762, label: 'Kids'),
    (id: 9648, label: 'Mystery'),
    (id: 10763, label: 'News'),
    (id: 10764, label: 'Reality'),
    (id: 10765, label: 'Sci-Fi & Fantasy'),
    (id: 10766, label: 'Soap'),
    (id: 10767, label: 'Talk'),
    (id: 10768, label: 'War & Politics'),
    (id: 37, label: 'Western'),
  ];

  @override
  void initState() {
    super.initState();
    _yearRange = widget.initialYearRange;
    _minRating = widget.initialMinRating;
    _selectedGenreIds = Set<int>.from(widget.initialGenreIds);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l10n = widget.localizations;
    final genres = widget.mediaType == 'tv' ? _tvGenres : _movieGenres;

    return DraggableScrollableSheet(
      initialChildSize: 0.75,
      minChildSize: 0.4,
      maxChildSize: 0.95,
      expand: false,
      builder: (_, scrollCtrl) => Container(
        decoration: BoxDecoration(
          color: theme.colorScheme.surface,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        ),
        child: Column(
          children: [
            // Handle
            const SizedBox(height: 10),
            Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: theme.colorScheme.onSurface.withValues(alpha: 0.18),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            const SizedBox(height: 12),
            // Header
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 8,
                runSpacing: 4,
                children: [
                  Text(
                    l10n.translate('filter_results'),
                    style: GoogleFonts.spaceGrotesk(
                      fontSize: 20,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  TextButton(
                    onPressed: () {
                      widget.onReset();
                      Navigator.of(context).pop();
                    },
                    child: Text(l10n.translate('reset')),
                  ),
                ],
              ),
            ),
            const Divider(height: 1),
            Expanded(
              child: ListView(
                controller: scrollCtrl,
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
                children: [
                  // Year Range
                  Text(
                    l10n.translate('release_year'),
                    style: GoogleFonts.spaceGrotesk(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            runSpacing: 4,
            children: [
                      Text(
                        _yearRange.start.round().toString(),
                        style: GoogleFonts.dmSans(
                          fontWeight: FontWeight.w600,
                          color: theme.colorScheme.primary,
                        ),
                      ),
                      Text(
                        _yearRange.end.round().toString(),
                        style: GoogleFonts.dmSans(
                          fontWeight: FontWeight.w600,
                          color: theme.colorScheme.primary,
                        ),
                      ),
                    ],
                  ),
                  RangeSlider(
                    values: _yearRange,
                    min: _earliestCatalogYear.toDouble(),
                    max: _latestCatalogYear.toDouble(),
                    divisions: _latestCatalogYear - _earliestCatalogYear,
                    labels: RangeLabels(
                      _yearRange.start.round().toString(),
                      _yearRange.end.round().toString(),
                    ),
                    onChanged: (v) => setState(() => _yearRange = v),
                  ),
                  const SizedBox(height: 20),

                  // Min Rating
                  Text(
                    '${l10n.translate('minimum_rating')}  ★ ${_minRating == 0 ? l10n.translate('any') : _minRating.toStringAsFixed(1)}',
                    style: GoogleFonts.spaceGrotesk(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  Slider(
                    value: _minRating,
                    min: 0,
                    max: 9,
                    divisions: 18,
                    label: _minRating == 0
                        ? 'Any'
                        : _minRating.toStringAsFixed(1),
                    onChanged: (v) => setState(() => _minRating = v),
                  ),
                  const SizedBox(height: 20),

                  // Genres
                  Text(
                    l10n.translate('genres'),
                    style: GoogleFonts.spaceGrotesk(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: genres.map((g) {
                      final isSelected = _selectedGenreIds.contains(g.id);
                      return FilterChip(
                        selected: isSelected,
                        label: Text(g.label),
                        onSelected: (selected) {
                          Haptics.selection();
                          setState(() {
                            if (selected) {
                              _selectedGenreIds.add(g.id);
                            } else {
                              _selectedGenreIds.remove(g.id);
                            }
                          });
                        },
                        selectedColor: theme.colorScheme.primary.withValues(
                          alpha: 0.18,
                        ),
                        checkmarkColor: theme.colorScheme.primary,
                        labelStyle: GoogleFonts.dmSans(
                          fontWeight: FontWeight.w600,
                          fontSize: 13,
                          color: isSelected
                              ? theme.colorScheme.primary
                              : theme.colorScheme.onSurface,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                          side: BorderSide(
                            color: isSelected
                                ? theme.colorScheme.primary.withValues(
                                    alpha: 0.4,
                                  )
                                : theme.colorScheme.outlineVariant,
                          ),
                        ),
                      );
                    }).toList(),
                  ),
                ],
              ),
            ),
            // Apply Button
            Padding(
              padding: EdgeInsets.fromLTRB(
                20,
                8,
                20,
                MediaQuery.of(context).padding.bottom + 12,
              ),
              child: SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: () {
                    Haptics.success();
                    widget.onApply(_yearRange, _minRating, _selectedGenreIds);
                    Navigator.of(context).pop();
                  },
                  style: FilledButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  child: Text(
                    l10n.translate('apply_filters'),
                    style: GoogleFonts.spaceGrotesk(
                      fontWeight: FontWeight.w700,
                      fontSize: 15,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
