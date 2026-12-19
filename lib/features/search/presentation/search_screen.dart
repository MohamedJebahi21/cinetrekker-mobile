import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../../core/models/media_models.dart';

import '../../../core/localization/app_localizations.dart';
import '../../../core/localization/locale_controller.dart';
import '../../../core/motion/haptic_service.dart';
import '../../../shared/widgets/app_error_card.dart';
import '../../../shared/widgets/screenroom_widgets.dart';
import '../../../shared/widgets/bouncy_pressable.dart';
import 'search_controller.dart';
import 'search_moods.dart';

class SearchScreen extends ConsumerStatefulWidget {
  const SearchScreen({super.key});

  @override
  ConsumerState<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends ConsumerState<SearchScreen> {
  static const _recentSearchesKey = 'cinetrekker_recent_searches';
  static const _storage = FlutterSecureStorage();
  final _controller = TextEditingController();
  final _scrollController = ScrollController();
  Timer? _debounce;
  String _type = 'all';
  String _sortBy = 'relevance'; // 'relevance' | 'rating' | 'newest'

  List<TmdbMedia> _getSortedResults(List<TmdbMedia> results) {
    if (_sortBy == 'rating') {
      final list = List<TmdbMedia>.from(results);
      list.sort((a, b) => b.voteAverage.compareTo(a.voteAverage));
      return list;
    } else if (_sortBy == 'newest') {
      final list = List<TmdbMedia>.from(results);
      list.sort((a, b) {
        final dateA = a.releaseDate ?? a.firstAirDate ?? '';
        final dateB = b.releaseDate ?? b.firstAirDate ?? '';
        return dateB.compareTo(dateA);
      });
      return list;
    }
    return results;
  }

  List<String> _recentSearches = [];

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_maybeLoadMore);
    _loadSavedSearches();
  }

  Future<void> _loadSavedSearches() async {
    try {
      final raw = await _storage.read(key: _recentSearchesKey);
      if (raw != null && raw.isNotEmpty) {
        final decoded = (jsonDecode(raw) as List).cast<String>();
        if (decoded.isNotEmpty && mounted) {
          setState(() => _recentSearches = decoded);
        }
      }
    } catch (_) {}
  }

  Future<void> _saveSearches(List<String> list) async {
    try {
      await _storage.write(key: _recentSearchesKey, value: jsonEncode(list));
    } catch (_) {}
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _scrollController.removeListener(_maybeLoadMore);
    _scrollController.dispose();
    _controller.dispose();
    super.dispose();
  }

  void _maybeLoadMore() {
    if (!_scrollController.hasClients) return;
    final position = _scrollController.position;
    if (position.pixels >= position.maxScrollExtent - 240) {
      ref.read(searchControllerProvider.notifier).loadMore();
    }
  }

  void _scheduleSearch(String value) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 350), () {
      final q = value.trim();
      if (q.isNotEmpty) {
        final updated = List<String>.from(_recentSearches);
        updated.remove(q);
        updated.insert(0, q);
        if (updated.length > 8) updated.removeLast();
        setState(() => _recentSearches = updated);
        _saveSearches(updated);
      }
      ref
          .read(searchControllerProvider.notifier)
          .search(query: value, type: _type);
    });
  }

  void _executeSearch(String query) {
    _controller.text = query;
    _scheduleSearch(query);
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(searchControllerProvider);
    final l10n = ref.watch(appLocalizationsProvider);
    final theme = Theme.of(context);

    ref.listen<String>(tmdbLanguageProvider, (previous, next) {
      if (previous == null || previous == next) return;
      final query = _controller.text.trim();
      if (query.isEmpty) return;
      ref
          .read(searchControllerProvider.notifier)
          .search(query: query, type: _type, language: next, forceTitle: state.forceTitle);
    });

    return Scaffold(
      appBar: AppBar(
        title: Text(
          l10n.translate('search'),
          style: GoogleFonts.spaceGrotesk(fontWeight: FontWeight.w700),
        ),
      ),
      body: GestureDetector(
        behavior: HitTestBehavior.translucent,
        onTap: () => FocusScope.of(context).unfocus(),
        child: RefreshIndicator(
          color: theme.colorScheme.primary,
          onRefresh: () => ref
              .read(searchControllerProvider.notifier)
              .search(
                query: _controller.text,
                type: _type,
                language: ref.read(tmdbLanguageProvider),
                forceTitle: state.forceTitle,
              ),
          child: ListView(
            controller: _scrollController,
            padding: const EdgeInsets.all(16),
            children: [
              // Search Input Field
              TextField(
                controller: _controller,
                textInputAction: TextInputAction.search,
                style: GoogleFonts.dmSans(
                  fontSize: 15,
                  color: theme.colorScheme.onSurface,
                ),
                decoration: InputDecoration(
                  hintText: l10n.translate('search_movies_shows_people'),
                  hintStyle: GoogleFonts.dmSans(
                    fontSize: 15,
                    color: theme.colorScheme.onSurface.withValues(alpha: 0.72),
                  ),
                  prefixIcon: Icon(
                    Icons.search_rounded,
                    color: theme.colorScheme.onSurface.withValues(alpha: 0.72),
                  ),
                  suffixIcon: _controller.text.isNotEmpty
                      ? IconButton(
                          icon: const Icon(Icons.clear_rounded, size: 18),
                          onPressed: () {
                            _controller.clear();
                            ref.read(searchControllerProvider.notifier).clear();
                            setState(() {});
                          },
                        )
                      : null,
                  filled: true,
                  fillColor: theme.colorScheme.surfaceContainerHighest
                      .withValues(alpha: 0.55),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide(
                      color: theme.colorScheme.outlineVariant,
                    ),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide(
                      color: theme.colorScheme.outlineVariant,
                    ),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide(
                      color: theme.colorScheme.primary,
                      width: 1.5,
                    ),
                  ),
                ),
                onChanged: _scheduleSearch,
                onSubmitted: (value) {
                  _executeSearch(value);
                },
              ),
              const SizedBox(height: 14),

              if (_type != 'person' && discoveryIntentFor(_controller.text) != null)
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: TextButton.icon(
                    onPressed: () {
                      _debounce?.cancel();
                      ref.read(searchControllerProvider.notifier).search(
                        query: _controller.text, type: _type, forceTitle: !state.forceTitle,
                      );
                    },
                    icon: Icon(state.forceTitle ? Icons.explore_outlined : Icons.title_rounded),
                    label: Text(l10n.translate(state.forceTitle ? 'search_mood_mode' : 'search_title_mode')),
                  ),
                ),

              // Filter Tabs (All, Movies, TV, People)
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
                  children: ['all', 'movie', 'tv', 'person'].map((type) {
                    final isActive = _type == type;
                    final label = switch (type) {
                      'all' => l10n.translate('all'),
                      'movie' => l10n.translate('movies'),
                      'tv' => l10n.translate('tv_shows'),
                      'person' => l10n.translate('people'),
                      _ => type,
                    };
                    return Expanded(
                      child: BouncyPressable(
                        onTap: () {
                          Haptics.tabSwitch();
                          setState(() => _type = type);
                          if (_controller.text.trim().isNotEmpty) {
                            ref
                                .read(searchControllerProvider.notifier)
                                .search(
                                  query: _controller.text,
                                  type: _type,
                                  language: ref.read(tmdbLanguageProvider),
                                  forceTitle: state.forceTitle,
                                );
                          }
                        },
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 180),
                          padding: const EdgeInsets.symmetric(vertical: 8),
                          decoration: BoxDecoration(
                            color: isActive
                                ? theme.colorScheme.primary.withValues(
                                    alpha: 0.16,
                                  )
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
                                fontSize: 12.5,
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

              // Recent Searches (if input is empty and has recent searches)
              if (_controller.text.trim().isEmpty) ...[
                if (_recentSearches.isNotEmpty) ...[
                  Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            runSpacing: 4,
            children: [
                      Text(
                        l10n.translate('recent_searches'),
                        style: GoogleFonts.spaceGrotesk(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                          color: theme.colorScheme.onSurface,
                        ),
                      ),
                      if (_recentSearches.isNotEmpty)
                        GestureDetector(
                          onTap: () {
                            setState(() => _recentSearches.clear());
                            _saveSearches(<String>[]);
                          },
                          child: Text(
                            l10n.translate('clear_all'),
                            style: GoogleFonts.dmSans(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: theme.colorScheme.primary,
                            ),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: _recentSearches.map((term) {
                      return InputChip(
                        avatar: const Icon(Icons.history_rounded, size: 14),
                        label: Text(
                          term,
                          style: GoogleFonts.dmSans(fontSize: 12),
                        ),
                        onPressed: () => _executeSearch(term),
                        onDeleted: () {
                          setState(() {
                            _recentSearches.remove(term);
                          });
                          _saveSearches(_recentSearches);
                        },
                        deleteIcon: const Icon(Icons.close_rounded, size: 14),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(20),
                        ),
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 20),
                ],

                // Mood & Quick Discovery Pills
                Text(
                  l10n.translate('explore_mood_genre'),
                  style: GoogleFonts.spaceGrotesk(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: theme.colorScheme.onSurface,
                  ),
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children:
                      [
                        '🔥 Trending Now',
                        '🚀 Sci-Fi',
                        '⭐ Highly Rated',
                        '🍿 Feel Good',
                        '⏳ Fast Paced',
                        '👻 Horror Vault',
                        '⚡ Action Thriller',
                        '🎭 Mind-Bending',
                      ].map((mood) {
                        return BouncyPressable(
                          onTap: () {
                            Haptics.buttonTap();
                            final query = mood
                                .replaceFirst(RegExp(r'^[^\w]+'), '')
                                .trim();
                            _controller.text = query;
                            _executeSearch(query);
                          },
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 7,
                            ),
                            decoration: BoxDecoration(
                              color: theme.colorScheme.secondary,
                              borderRadius: BorderRadius.circular(20),
                              border: Border.all(
                                color: theme.colorScheme.outlineVariant,
                              ),
                            ),
                            child: Text(
                              mood,
                              style: GoogleFonts.dmSans(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w600,
                                color: theme.colorScheme.onSurface,
                              ),
                            ),
                          ),
                        );
                      }).toList(),
                ),
                const SizedBox(height: 24),
              ],

              if (state.isLoading && state.results.isEmpty)
                const Padding(
                  padding: EdgeInsets.all(40),
                  child: Center(child: CircularProgressIndicator.adaptive()),
                )
              else if (state.error != null)
                AppErrorCard(
                  message: state.error!,
                  onRetry: () => ref
                      .read(searchControllerProvider.notifier)
                      .search(
                        query: _controller.text,
                        type: _type,
                        language: ref.read(tmdbLanguageProvider),
                        forceTitle: state.forceTitle,
                      ),
                )
              else if (state.results.isEmpty &&
                  _controller.text.trim().isNotEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 40),
                  child: Center(
                    child: Column(
                      children: [
                        Icon(
                          Icons.search_off_rounded,
                          size: 48,
                          color: theme.colorScheme.onSurface.withValues(
                            alpha: 0.72,
                          ),
                        ),
                        const SizedBox(height: 12),
                        Text(
                          '${l10n.translate('no_results_for')} “${_controller.text.trim()}”',
                          style: GoogleFonts.spaceGrotesk(
                            fontSize: 16,
                            fontWeight: FontWeight.w600,
                            color: theme.colorScheme.onSurface,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          l10n.translate('try_search_keywords'),
                          style: GoogleFonts.dmSans(
                            fontSize: 13,
                            color: theme.colorScheme.onSurface.withValues(
                              alpha: 0.72,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                )
              else ...[
                Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            runSpacing: 4,
            children: [
                    Text(
                      '${state.results.length} ${l10n.translate('results')}',
                      style: GoogleFonts.spaceGrotesk(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: theme.colorScheme.onSurface,
                      ),
                    ),
                    PopupMenuButton<String>(
                      initialValue: _sortBy,
                      onSelected: (val) {
                        Haptics.selection();
                        setState(() => _sortBy = val);
                      },
                      color: theme.cardTheme.color ?? theme.colorScheme.surface,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                        side: BorderSide(
                          color: theme.colorScheme.outlineVariant,
                        ),
                      ),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 5,
                        ),
                        decoration: BoxDecoration(
                          color: theme.colorScheme.secondary,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(
                            color: theme.colorScheme.outlineVariant,
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.sort_rounded,
                              size: 16,
                              color: theme.colorScheme.primary,
                            ),
                            const SizedBox(width: 4),
                            Text(
                              _sortBy == 'rating'
                                  ? l10n.translate('top_rated')
                                  : (_sortBy == 'newest'
                                        ? l10n.translate('newest')
                                        : l10n.translate('popularity')),
                              style: GoogleFonts.dmSans(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: theme.colorScheme.onSurface,
                              ),
                            ),
                            const SizedBox(width: 2),
                            Icon(
                              Icons.arrow_drop_down_rounded,
                              size: 18,
                              color: theme.colorScheme.onSurface,
                            ),
                          ],
                        ),
                      ),
                      itemBuilder: (context) => [
                        PopupMenuItem(
                          value: 'relevance',
                          child: Text(l10n.translate('popularity_relevance')),
                        ),
                        PopupMenuItem(
                          value: 'rating',
                          child: Text(l10n.translate('highest_rated')),
                        ),
                        PopupMenuItem(
                          value: 'newest',
                          child: Text(l10n.translate('newest_release')),
                        ),
                      ],
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                LayoutBuilder(
                  builder: (context, constraints) {
                    final results = _getSortedResults(state.results);

                    return GridView.builder(
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      gridDelegate: screenroomMediaGridDelegate(
                      context,
                      availableWidth: constraints.maxWidth,
                      columns: 2,
                    ),
                      itemCount: results.length,
                      itemBuilder: (context, index) {
                        final item = results[index];
                        final isPerson =
                            item.mediaKind == 'person' ||
                            item.profilePath != null;
                        final heroTag =
                            'search-' +
                            item.mediaKind +
                            '-' +
                            item.id.toString() +
                            '-' +
                            index.toString();
                        final path = isPerson
                            ? item.profilePath
                            : item.posterPath;
                        return ScreenroomMediaTile(
                          title: item.displayTitle,
                          metadata: [
                            if (item.year != null) item.year.toString(),
                            l10n.translate(
                              isPerson
                                  ? 'people'
                                  : item.mediaKind == 'tv'
                                  ? 'tv_shows'
                                  : 'movies',
                            ),
                          ].join(' · '),
                          imageUrl: path == null
                              ? null
                              : 'https://image.tmdb.org/t/p/w342' + path,
                          heroTag: isPerson ? null : heroTag,
                          rating: isPerson ? null : item.voteAverage,
                          placeholderIcon: isPerson
                              ? Icons.person_outline_rounded
                              : Icons.movie_outlined,
                          onTap: () {
                            if (isPerson) {
                              context.push('/person/' + item.id.toString());
                            } else {
                              context.push(
                                '/details/' +
                                    item.mediaKind +
                                    '/' +
                                    item.id.toString() +
                                    '?heroTag=' +
                                    Uri.encodeComponent(heroTag),
                              );
                            }
                          },
                        );
                      },
                    );
                  },
                ),
              ],

              if (state.isLoading && state.results.isNotEmpty)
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
      ),
    );
  }
}
