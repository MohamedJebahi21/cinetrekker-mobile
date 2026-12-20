import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../../core/localization/app_localizations.dart';
import '../../../core/models/media_models.dart';
import '../../../core/errors/app_error_messages.dart';
import '../../../core/motion/haptic_service.dart';
import '../../../shared/widgets/animated_content_switcher.dart';
import '../../../shared/widgets/bouncy_pressable.dart';
import '../../../shared/widgets/skeleton_loaders.dart';
import '../../../shared/widgets/app_cached_image.dart';
import '../../../shared/widgets/screenroom_widgets.dart';
import '../../tv_tracking/presentation/tv_tracking_controller.dart';
import '../../../core/widgets/offline_banner.dart';
import '../../watchlist/data/user_library_repository.dart';
import '../../watchlist/presentation/watchlist_controller.dart';
import 'home_controller.dart';

class HomeShell extends ConsumerStatefulWidget {
  const HomeShell({super.key});

  @override
  ConsumerState<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends ConsumerState<HomeShell> {
  String _trendingWindow = 'week'; // 'day' | 'week'

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(homeControllerProvider);
    final l10n = ref.watch(appLocalizationsProvider);

    ref.listen<AsyncValue<bool>>(connectivityProvider, (previous, next) {
      if (previous?.valueOrNull == false && next.valueOrNull == true) {
        unawaited(ref.read(userLibraryRepositoryProvider).flushMutationQueue());
      }
    });
    final theme = Theme.of(context);

    return AnimatedContentSwitcher(
      child: state.when(
        loading: () => CustomScrollView(
          key: const ValueKey('home-loading'),
          physics: const AlwaysScrollableScrollPhysics(),
          slivers: [
            const SliverToBoxAdapter(child: HomeHeroSkeleton()),
            for (var i = 0; i < 4; i++)
              const SliverPadding(
                padding: EdgeInsets.fromLTRB(16, 16, 16, 0),
                sliver: SliverToBoxAdapter(child: PosterRailSkeleton()),
              ),
            const SliverPadding(padding: EdgeInsets.only(bottom: 24)),
          ],
        ),
        error: (error, _) => Center(
          key: const ValueKey('home-error'),
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.error_outline_rounded,
                  size: 48,
                  color: theme.colorScheme.error,
                ),
                const SizedBox(height: 12),
                Text(
                  l10n.translate(appErrorMessageKey(error)),
                  textAlign: TextAlign.center,
                  style: GoogleFonts.dmSans(fontSize: 14),
                ),
                const SizedBox(height: 16),
                FilledButton(
                  onPressed: () =>
                      ref.read(homeControllerProvider.notifier).refresh(),
                  child: Text(l10n.translate('try_again')),
                ),
              ],
            ),
          ),
        ),
        data: (feed) {
          final trendingItems = _trendingWindow == 'day'
              ? feed.trendingDay
              : feed.trendingWeek;

          return RefreshIndicator(
            key: const ValueKey('home-data'),
            color: theme.colorScheme.primary,
            onRefresh: ref.read(homeControllerProvider.notifier).refresh,
            child: CustomScrollView(
              physics: const AlwaysScrollableScrollPhysics(),
              slivers: [
                // 1. Mobile Hero Carousel matching website
                SliverToBoxAdapter(
                  child: _HomeHero(
                    items: feed.trendingWeek
                        .where((m) => m.backdropPath != null)
                        .take(5)
                        .toList(),
                    onItemTap: (item) =>
                        context.push('/details/${item.mediaKind}/${item.id}'),
                  ),
                ),

                if (feed.continueWatching.isNotEmpty)
                  SliverToBoxAdapter(
                    child: _ContinueWatchingSection(
                      title: l10n.translate('continue_watching_title'),
                      items: feed.continueWatching,
                      onItemTap: (item) =>
                          context.push('/details/tv/${item.id}'),
                    ),
                  ),

                // Recently Watched
                if (feed.watched.isNotEmpty) ...[
                  SliverToBoxAdapter(
                    child: _RecentlyWatchedSection(
                      items: feed.watched,
                      onItemTap: (item) => context.push(
                        '/details/${item.mediaType}/${item.mediaId}',
                      ),
                      onSeeAllTap: () => context.push('/watchlist?tab=watched'),
                    ),
                  ),
                ],

                // 3. Trending Section with Day / Week Toggle
                SliverToBoxAdapter(
                  child: _SectionContainer(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Wrap(
                          spacing: 12,
                          runSpacing: 8,
                          alignment: WrapAlignment.spaceBetween,
                          children: [
                            Text(
                              'Trending',
                              style: GoogleFonts.spaceGrotesk(
                                fontSize: 20,
                                fontWeight: FontWeight.w700,
                                letterSpacing: -0.4,
                                color: theme.colorScheme.onSurface,
                              ),
                            ),
                            // Day / Week toggle group
                            Container(
                              padding: const EdgeInsets.all(3),
                              decoration: BoxDecoration(
                                color: theme.colorScheme.secondary,
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(
                                  color: theme.colorScheme.outlineVariant,
                                ),
                              ),
                              child: Wrap(
                                children: [
                                  _ToggleChip(
                                    label: 'Today',
                                    isActive: _trendingWindow == 'day',
                                    onTap: () =>
                                        setState(() => _trendingWindow = 'day'),
                                  ),
                                  _ToggleChip(
                                    label: 'This Week',
                                    isActive: _trendingWindow == 'week',
                                    onTap: () => setState(
                                      () => _trendingWindow = 'week',
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 14),
                        _HorizontalPosterRail(
                          railId: 'trending',
                          items: trendingItems,
                          onTap: (item, heroTag) => context.push(
                            '/details/${item.mediaKind}/${item.id}?heroTag=${Uri.encodeComponent(heroTag)}',
                          ),
                        ),
                        Align(
                          alignment: AlignmentDirectional.centerEnd,
                          child: TextButton.icon(
                            onPressed: () => context.push('/trending?window=$_trendingWindow'),
                            icon: const Icon(Icons.arrow_forward_rounded, size: 18),
                            label: Text(l10n.translate('load_more')),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),

                // Separate entry points keep both full catalogs easy to browse.
                for (final catalog in [
                  (feed.popularMovies, 'popular_movies', 'movie'),
                  (feed.popularTv, 'popular_tv', 'tv'),
                ])
                  if (catalog.$1.isNotEmpty)
                    SliverToBoxAdapter(
                      child: _SectionContainer(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            _SectionHeaderWithAction(
                              title: l10n.translate(catalog.$2),
                              actionLabel: l10n.translate('load_more'),
                              onAction: () => context.go('/discover?type=${catalog.$3}'),
                            ),
                            const SizedBox(height: 12),
                            _HorizontalPosterRail(
                              railId: 'popular-${catalog.$3}',
                              items: catalog.$1,
                              onTap: (item, heroTag) => context.push(
                                '/details/${item.mediaKind}/${item.id}?heroTag=${Uri.encodeComponent(heroTag)}',
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),

                // 4. In Theaters / Now Playing
                if (feed.nowPlaying.isNotEmpty) ...[
                  SliverToBoxAdapter(
                    child: _SectionContainer(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _SectionHeaderWithAction(
                            title: l10n.translate('in_theaters'),
                            actionLabel: 'See all',
                            onAction: () => context.push('/calendar'),
                          ),
                          const SizedBox(height: 12),
                          _HorizontalPosterRail(
                            railId: 'theaters',
                            items: feed.nowPlaying,
                            onTap: (item, heroTag) => context.push(
                              '/details/${item.mediaKind}/${item.id}?heroTag=${Uri.encodeComponent(heroTag)}',
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],

                // 5. Watchlist Preview / Taste Matched
                if (feed.watchlistPreview.isNotEmpty) ...[
                  SliverToBoxAdapter(
                    child: _SectionContainer(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _SectionHeaderWithAction(
                            title: 'From Your Watchlist',
                            actionLabel: 'View list',
                            onAction: () => context.go('/watchlist'),
                          ),
                          const SizedBox(height: 12),
                          _HorizontalPosterRail(
                            railId: 'watchlist',
                            items: feed.watchlistPreview,
                            onTap: (item, heroTag) => context.push(
                              '/details/${item.mediaKind}/${item.id}?heroTag=${Uri.encodeComponent(heroTag)}',
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],

                // 6. Popular in Genre Suggestions
                if (feed.genreSuggestions.isNotEmpty) ...[
                  SliverToBoxAdapter(
                    child: _SectionContainer(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _SectionHeaderWithAction(
                            title:
                                'Popular in ${feed.genreName ?? 'Top Genres'}',
                            actionLabel: 'Genres',
                            onAction: () => context.push('/genres'),
                          ),
                          const SizedBox(height: 12),
                          _HorizontalPosterRail(
                            railId: 'genre',
                            items: feed.genreSuggestions,
                            onTap: (item, heroTag) => context.push(
                              '/details/${item.mediaKind}/${item.id}?heroTag=${Uri.encodeComponent(heroTag)}',
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],

              ],
            ),
          );
        },
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Section Container with padding
// ─────────────────────────────────────────────────────────────────────────────

class _SectionContainer extends StatelessWidget {
  const _SectionContainer({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 18, 16, 0),
      child: child,
    );
  }
}

class _SectionHeaderWithAction extends StatelessWidget {
  const _SectionHeaderWithAction({
    required this.title,
    required this.actionLabel,
    required this.onAction,
  });

  final String title;
  final String actionLabel;
  final VoidCallback onAction;

  @override
  Widget build(BuildContext context) {
    return ScreenroomSectionHeading(
      title: title,
      actionLabel: actionLabel,
      onAction: onAction,
    );
  }
}

class _ToggleChip extends StatelessWidget {
  const _ToggleChip({
    required this.label,
    required this.isActive,
    required this.onTap,
  });

  final String label;
  final bool isActive;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return BouncyPressable(
      onTap: () {
        Haptics.tabSwitch();
        onTap();
      },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: isActive
              ? (isDark ? theme.cardTheme.color : Colors.white)
              : Colors.transparent,
          borderRadius: BorderRadius.circular(8),
          boxShadow: isActive
              ? [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.08),
                    blurRadius: 3,
                    offset: const Offset(0, 1),
                  ),
                ]
              : null,
        ),
        child: Text(
          label,
          style: GoogleFonts.dmSans(
            fontSize: 11.5,
            fontWeight: FontWeight.w600,
            color: isActive
                ? theme.colorScheme.onSurface
                : theme.colorScheme.onSurface.withValues(alpha: 0.72),
          ),
        ),
      ),
    );
  }
}

class _ContinueWatchingSection extends ConsumerWidget {
  const _ContinueWatchingSection({
    required this.title,
    required this.items,
    required this.onItemTap,
  });

  final String title;
  final List<TmdbMedia> items;
  final void Function(TmdbMedia item) onItemTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final l10n = ref.watch(appLocalizationsProvider);
    final extraHeight =
        (MediaQuery.textScalerOf(context).scale(16) - 16).clamp(0.0, 32.0) * 6;
    return _SectionContainer(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Row(
              children: [
                Container(
                  width: 3,
                  height: 22,
                  decoration: BoxDecoration(
                    color: theme.colorScheme.primary,
                    borderRadius: BorderRadius.circular(3),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    title,
                    style: GoogleFonts.spaceGrotesk(
                      fontSize: 20,
                      fontWeight: FontWeight.w700,
                      color: theme.colorScheme.onSurface,
                    ),
                  ),
                ),
                TextButton(
                  onPressed: () => context.push('/tv-tracking'),
                  child: Text(l10n.translate('tv_tracking')),
                ),
              ],
            ),
          ),
          SizedBox(
            height: 266 + extraHeight,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: items.length,
              separatorBuilder: (_, __) => const SizedBox(width: 12),
              itemBuilder: (context, index) => _ContinueWatchingCard(
                item: items[index],
                onTap: () => onItemTap(items[index]),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ContinueWatchingCard extends ConsumerStatefulWidget {
  const _ContinueWatchingCard({required this.item, required this.onTap});
  final TmdbMedia item;
  final VoidCallback onTap;

  @override
  ConsumerState<_ContinueWatchingCard> createState() =>
      _ContinueWatchingCardState();
}

class _ContinueWatchingCardState extends ConsumerState<_ContinueWatchingCard> {
  bool _marking = false;

  Future<void> _markNext(TmdbEpisode next) async {
    if (_marking) return;
    setState(() => _marking = true);
    final l10n = ref.read(appLocalizationsProvider);
    final item = widget.item;
    try {
      await ref
          .read(tvTrackingControllerProvider.notifier)
          .markEpisodeWatched(
            showId: item.id,
            seasonNumber: next.seasonNumber,
            episodeNumber: next.episodeNumber,
            episodeName: next.name,
            airDate: next.airDate,
            showName: item.displayTitle,
            posterPath: item.posterPath,
          );
      Haptics.markWatched();
      if (mounted)
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(l10n.translate('episode_marked_watched'))),
        );
    } catch (_) {
      if (mounted)
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(l10n.translate('could_not_update_history'))),
        );
    } finally {
      if (mounted) setState(() => _marking = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final item = widget.item;
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final l10n = ref.watch(appLocalizationsProvider);
    final episode = ref.watch(nextEpisodeForShowProvider(item.id));
    final next = episode.isLoading ? null : episode.valueOrNull;
    final path = item.backdropPath ?? item.posterPath;
    return Container(
      width: 252,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: colors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: colors.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Semantics(
            button: true,
            label: item.displayTitle,
            child: InkWell(
              onTap: widget.onTap,
              child: SizedBox(
                width: double.infinity,
                height: 126,
                child: path == null
                    ? ColoredBox(
                        color: colors.surfaceContainerHighest,
                        child: Icon(
                          Icons.tv_outlined,
                          color: colors.onSurfaceVariant,
                        ),
                      )
                    : AppCachedImage(
                        imageUrl: 'https://image.tmdb.org/t/p/w780$path',
                        fit: BoxFit.cover,
                        errorIcon: Icons.tv_outlined,
                      ),
              ),
            ),
          ),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  InkWell(
                    onTap: widget.onTap,
                    child: Text(
                      item.displayTitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: GoogleFonts.spaceGrotesk(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: colors.onSurface,
                      ),
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    next == null
                        ? l10n.translate('tv_tracking')
                        : 'S${next.seasonNumber} · E${next.episodeNumber}  ·  ${next.name}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: GoogleFonts.dmSans(
                      fontSize: 12,
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                  const Spacer(),
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton.icon(
                      onPressed: _marking
                          ? null
                          : episode.hasError
                          ? () => ref.invalidate(
                              nextEpisodeForShowProvider(item.id),
                            )
                          : next == null
                          ? null
                          : () => _markNext(next),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: colors.primary,
                        side: BorderSide(
                          color: colors.primary.withValues(alpha: 0.5),
                        ),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 8,
                        ),
                      ),
                      icon: _marking
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.check_rounded, size: 18),
                      label: Text(
                        l10n.translate(
                          episode.hasError ? 'try_again' : 'mark_next_episode',
                        ),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.center,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Horizontal Poster Rail matching website MediaCard
// ─────────────────────────────────────────────────────────────────────────────

class _HorizontalPosterRail extends StatelessWidget {
  const _HorizontalPosterRail({required this.items, required this.onTap, required this.railId});

  final String railId;

  final List<TmdbMedia> items;
  final void Function(TmdbMedia item, String heroTag) onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return SizedBox(
      height: 236 + (MediaQuery.textScalerOf(context).scale(16) - 16).clamp(0.0, 32.0) * 2.5,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: items.length,
        separatorBuilder: (_, __) => const SizedBox(width: 12),
        itemBuilder: (context, index) {
          final item = items[index];
          final heroTag = 'home-$railId-${item.mediaKind}-${item.id}-$index';
          final posterUrl = item.posterPath != null
              ? 'https://image.tmdb.org/t/p/w342${item.posterPath}'
              : null;

          return BouncyPressable(
            onTap: () => onTap(item, heroTag),
            child: SizedBox(
              width: 130,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Poster with glass border & rating chip
                  Container(
                    height: 180,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: theme.colorScheme.outlineVariant.withValues(
                          alpha: 0.6,
                        ),
                        width: 1,
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(
                            alpha: isDark ? 0.28 : 0.06,
                          ),
                          blurRadius: 12,
                          offset: const Offset(0, 5),
                        ),
                      ],
                    ),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(14),
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          if (posterUrl != null)
                            Hero(
                              tag: heroTag,
                              child: AppCachedImage(
                                imageUrl: posterUrl,
                                fit: BoxFit.cover,
                                errorIcon: Icons.movie_outlined,
                              ),
                            )
                          else
                            Container(
                              color: theme.colorScheme.surfaceContainerHighest,
                              child: const Icon(Icons.movie_outlined),
                            ),
                          // Rating Badge on top right
                          if (item.voteAverage > 0)
                            Positioned(
                              top: 6,
                              right: 6,
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 6,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: Colors.black.withValues(alpha: 0.75),
                                  borderRadius: BorderRadius.circular(6),
                                  border: Border.all(
                                    color: Colors.white.withValues(alpha: 0.15),
                                  ),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    const Icon(
                                      Icons.star_rounded,
                                      color: Color(0xFFFFC107),
                                      size: 11,
                                    ),
                                    const SizedBox(width: 2),
                                    Text(
                                      item.voteAverage.toStringAsFixed(1),
                                      style: GoogleFonts.dmSans(
                                        fontSize: 10,
                                        fontWeight: FontWeight.w700,
                                        color: Colors.white,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 6),
                  // Title
                  Text(
                    item.displayTitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: GoogleFonts.spaceGrotesk(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: theme.colorScheme.onSurface,
                    ),
                  ),
                  // Year & Type
                  Text(
                    [
                      item.year,
                      item.mediaKind == 'tv' ? 'TV' : 'Movie',
                    ].whereType<String>().join(' · '),
                    style: GoogleFonts.dmSans(
                      fontSize: 11,
                      color: theme.colorScheme.onSurface.withValues(
                        alpha: 0.72,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Home Hero Section (Mobile layout with auto-rotation & spotlight info card)
// ─────────────────────────────────────────────────────────────────────────────

class _HomeHero extends ConsumerStatefulWidget {
  const _HomeHero({required this.items, required this.onItemTap});

  final List<TmdbMedia> items;
  final void Function(TmdbMedia item) onItemTap;

  @override
  ConsumerState<_HomeHero> createState() => _HomeHeroState();
}

class _HomeHeroState extends ConsumerState<_HomeHero> {
  int _currentIndex = 0;
  Timer? _timer;
  late final PageController _pageController;

  @override
  void initState() {
    super.initState();
    _pageController = PageController();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _timer?.cancel();
    } else if (widget.items.length > 1) {
      _startTimer();
    }
  }

  void _startTimer() {
    if (MediaQuery.disableAnimationsOf(context) || widget.items.length < 2)
      return;
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(seconds: 6), (_) {
      if (!mounted || !_pageController.hasClients || widget.items.isEmpty)
        return;
      final next = (_currentIndex + 1) % widget.items.length;
      _pageController.animateToPage(
        next,
        duration: const Duration(milliseconds: 400),
        curve: Curves.easeInOutCubic,
      );
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _pageController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (widget.items.isEmpty) return const SizedBox.shrink();
    final theme = Theme.of(context);
    final l10n = ref.watch(appLocalizationsProvider);
    final watchlist = ref.watch(watchlistControllerProvider);
    final scale = MediaQuery.textScalerOf(context).scale(16) / 16;
    final narrow = MediaQuery.sizeOf(context).width < 360;
    final height = 310.0 + (scale - 1).clamp(0.0, 2.0) * 170 + (narrow ? 36 : 0);
    return Column(
      children: [
        SizedBox(
          height: height,
          child: PageView.builder(
            controller: _pageController,
            itemCount: widget.items.length,
            onPageChanged: (index) {
              setState(() => _currentIndex = index);
              _startTimer();
            },
            itemBuilder: (context, index) {
              final item = widget.items[index];
              final saved = watchlist.isInWatchlist(item.id, item.mediaKind);
              return ScreenroomHero(
                imageUrl: 'https://image.tmdb.org/t/p/w780${item.backdropPath}',
                label: l10n.translate('featured'),
                title: item.displayTitle,
                metadata: [
                  l10n.translate(
                    item.mediaKind == 'tv' ? 'tv_shows' : 'movies',
                  ),
                  if (item.year != null) '${item.year}',
                  if (item.voteAverage > 0)
                    '${item.voteAverage.toStringAsFixed(1)} / 10',
                ],
                primaryLabel: l10n.translate('view_details'),
                listLabel: l10n.translate('watchlist'),
                isSaved: saved,
                onOpen: () => widget.onItemTap(item),
                onToggleList: () {
                  Haptics.buttonTap();
                  ref
                      .read(watchlistControllerProvider.notifier)
                      .toggleWatchlist(
                        mediaId: item.id,
                        mediaType: item.mediaKind,
                        title: item.displayTitle,
                        posterPath: item.posterPath,
                        backdropPath: item.backdropPath,
                        voteAverage: item.voteAverage,
                        releaseDate: item.releaseDate ?? item.firstAirDate,
                      );
                },
              );
            },
          ),
        ),
        if (widget.items.length > 1)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: List.generate(widget.items.length, (index) {
                final active = index == _currentIndex;
                return AnimatedContainer(
                  duration: MediaQuery.disableAnimationsOf(context)
                      ? Duration.zero
                      : const Duration(milliseconds: 180),
                  margin: const EdgeInsets.symmetric(horizontal: 3),
                  width: active ? 22 : 6,
                  height: 4,
                  decoration: BoxDecoration(
                    color: active
                        ? theme.colorScheme.primary
                        : theme.colorScheme.outlineVariant,
                    borderRadius: BorderRadius.circular(4),
                  ),
                );
              }),
            ),
          ),
      ],
    );
  }
}

class _RecentlyWatchedSection extends StatelessWidget {
  const _RecentlyWatchedSection({
    required this.items,
    required this.onItemTap,
    required this.onSeeAllTap,
  });

  final List<UserMediaItem> items;
  final void Function(UserMediaItem item) onItemTap;
  final VoidCallback onSeeAllTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return _SectionContainer(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _SectionHeaderWithAction(
            title: 'Recently Watched',
            actionLabel: 'See all',
            onAction: onSeeAllTap,
          ),
          const SizedBox(height: 12),
          SizedBox(
            height: 190 + (MediaQuery.textScalerOf(context).scale(16) - 16).clamp(0.0, 32.0) * 2.5,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              clipBehavior: Clip.none,
              itemCount: items.length > 15 ? 15 : items.length,
              separatorBuilder: (_, __) => const SizedBox(width: 12),
              itemBuilder: (context, index) {
                final item = items[index];
                final posterUrl = item.posterPath != null
                    ? 'https://image.tmdb.org/t/p/w342${item.posterPath}'
                    : null;

                return BouncyPressable(
                  onTap: () => onItemTap(item),
                  child: SizedBox(
                    width: 110,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        ClipRRect(
                          borderRadius: BorderRadius.circular(10),
                          child: Stack(
                            children: [
                              Container(
                                width: 110,
                                height: 148,
                                color:
                                    theme.colorScheme.surfaceContainerHighest,
                                child: posterUrl != null
                                    ? AppCachedImage(
                                        imageUrl: posterUrl,
                                        fit: BoxFit.cover,
                                      )
                                    : const Center(
                                        child: Icon(
                                          Icons.movie_outlined,
                                          size: 28,
                                        ),
                                      ),
                              ),
                              Positioned(
                                top: 6,
                                right: 6,
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 6,
                                    vertical: 2,
                                  ),
                                  decoration: BoxDecoration(
                                    color: Colors.black.withValues(alpha: 0.75),
                                    borderRadius: BorderRadius.circular(6),
                                  ),
                                  child: item.rating != null
                                      ? Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            const Icon(
                                              Icons.star_rounded,
                                              size: 12,
                                              color: Colors.amber,
                                            ),
                                            const SizedBox(width: 2),
                                            Text(
                                              item.rating!.toStringAsFixed(1),
                                              style: GoogleFonts.dmSans(
                                                fontSize: 10.5,
                                                fontWeight: FontWeight.w700,
                                                color: Colors.white,
                                              ),
                                            ),
                                          ],
                                        )
                                      : const Icon(
                                          Icons.check_circle_rounded,
                                          size: 13,
                                          color: Color(0xFF4ADE80),
                                        ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          item.displayTitle,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: GoogleFonts.spaceGrotesk(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                            color: theme.colorScheme.onSurface,
                          ),
                        ),
                        if (item.year != null)
                          Text(
                            item.year!,
                            style: GoogleFonts.dmSans(
                              fontSize: 11,
                              color: theme.colorScheme.onSurface.withValues(
                                alpha: 0.72,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
