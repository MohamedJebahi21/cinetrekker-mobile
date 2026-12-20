import 'dart:async';
import 'dart:math' as math;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:youtube_player_flutter/youtube_player_flutter.dart';

import '../../../core/api/tmdb_api_service.dart';
import '../../../core/auth/auth_controller.dart';
import '../../../core/localization/app_localizations.dart';
import '../../../core/localization/locale_controller.dart';
import '../../../core/models/media_models.dart';
import '../../../core/motion/haptic_service.dart';
import '../../../core/motion/motion_tokens.dart';
import '../../../shared/widgets/app_cached_image.dart';
import '../../../shared/widgets/app_error_card.dart';
import '../../../shared/widgets/bouncy_pressable.dart';
import '../../../shared/widgets/personal_rating_selector.dart';
import '../../profile/presentation/profile_controller.dart';
import '../../social/presentation/comments_controller.dart';
import '../../tv_tracking/presentation/tv_tracking_controller.dart';
import '../../tv_tracking/presentation/confirm_remove_tracking.dart';
import '../../watchlist/presentation/watchlist_controller.dart';
import '../../../core/accessibility/app_semantics.dart';
import '../../../shared/widgets/skeleton_loaders.dart';
import 'package:share_plus/share_plus.dart';

import '../../../shared/widgets/cinematic_share_card_dialog.dart';
import 'details_controller.dart';
import 'ratings_badges.dart';

class DetailsScreen extends ConsumerStatefulWidget {
  const DetailsScreen({
    super.key,
    required this.mediaType,
    required this.mediaId,
    this.heroTag,
  });

  final String mediaType;
  final int mediaId;
  final String? heroTag;

  @override
  ConsumerState<DetailsScreen> createState() => _DetailsScreenState();
}

class _DetailsScreenState extends ConsumerState<DetailsScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      ref.read(profileControllerProvider.notifier).load();
      ref.read(tvTrackingControllerProvider.notifier).load();
      ref
          .read(detailsControllerProvider.notifier)
          .load(
            mediaType: widget.mediaType,
            mediaId: widget.mediaId,
            language: ref.read(tmdbLanguageProvider),
          );
      ref
          .read(commentsControllerProvider.notifier)
          .load(mediaType: widget.mediaType, mediaId: widget.mediaId);
    });
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(detailsControllerProvider);
    final l10n = ref.watch(appLocalizationsProvider);
    final theme = Theme.of(context);

    ref.listen<String>(tmdbLanguageProvider, (previous, next) {
      if (previous == null || previous == next) return;
      ref
          .read(detailsControllerProvider.notifier)
          .load(
            mediaType: widget.mediaType,
            mediaId: widget.mediaId,
            language: next,
          );
      ref
          .read(commentsControllerProvider.notifier)
          .load(mediaType: widget.mediaType, mediaId: widget.mediaId);
    });

    final trailer = state.details?.videos
        .where(
          (v) =>
              v.site.toLowerCase() == 'youtube' &&
              (v.type == 'Trailer' || v.type == 'Teaser'),
        )
        .firstOrNull;

    return Scaffold(
      body: RefreshIndicator(
        color: theme.colorScheme.primary,
        onRefresh: () async {
          await ref
              .read(detailsControllerProvider.notifier)
              .refresh(
                mediaType: widget.mediaType,
                mediaId: widget.mediaId,
                language: ref.read(tmdbLanguageProvider),
              );
          await ref
              .read(commentsControllerProvider.notifier)
              .load(mediaType: widget.mediaType, mediaId: widget.mediaId);
        },
        child: CustomScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          slivers: [
            // Sliver App Bar with Backdrop
            SliverAppBar(
              pinned: true,
              expandedHeight: math
                  .min(MediaQuery.sizeOf(context).width * 0.58, 360.0)
                  .clamp(240.0, 360.0),
              leading: Container(
                margin: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: 0.55),
                  shape: BoxShape.circle,
                ),
                child: IconButton(
                  icon: const Icon(
                    Icons.arrow_back_rounded,
                    color: Colors.white,
                    size: 20,
                  ),
                  onPressed: () {
                    if (context.canPop()) {
                      context.pop();
                    } else {
                      context.go('/');
                    }
                  },
                ),
              ),
              actions: [
                Container(
                  margin: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.55),
                    shape: BoxShape.circle,
                  ),
                  child: IconButton(
                    icon: const Icon(
                      Icons.share_outlined,
                      color: Colors.white,
                      size: 20,
                    ),
                    onPressed: () {
                      if (state.details != null) {
                        final watchedItem = ref
                            .watch(watchlistControllerProvider)
                            .watched
                            .where(
                              (item) =>
                                  item.mediaId == widget.mediaId &&
                                  item.mediaType == widget.mediaType,
                            )
                            .firstOrNull;
                        _showShareModal(
                          context,
                          state.details!,
                          widget.mediaType,
                          localizations: l10n,
                          userRating: watchedItem?.rating,
                          userReview: watchedItem?.note,
                        );
                      }
                    },
                  ),
                ),
              ],
              flexibleSpace: FlexibleSpaceBar(
                collapseMode: CollapseMode.parallax,
                background: Stack(
                  fit: StackFit.expand,
                  children: [
                    _Backdrop(details: state.details),
                    DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [
                            Colors.black.withValues(alpha: 0.4),
                            Colors.transparent,
                            theme.scaffoldBackgroundColor,
                          ],
                          stops: const [0.0, 0.5, 1.0],
                        ),
                      ),
                    ),
                    if (trailer != null)
                      Positioned(
                        bottom: 16,
                        right: 16,
                        child: FilledButton.icon(
                          onPressed: () => _openTrailer(trailer.key),
                          style: FilledButton.styleFrom(
                            backgroundColor: Colors.black.withValues(
                              alpha: 0.75,
                            ),
                            foregroundColor: Colors.white,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10),
                              side: BorderSide(
                                color: Colors.white.withValues(alpha: 0.2),
                              ),
                            ),
                          ),
                          icon: const Icon(
                            Icons.play_arrow_rounded,
                            color: Colors.redAccent,
                            size: 18,
                          ),
                          label: Text(
                            l10n.translate('watch_trailer'),
                            style: GoogleFonts.dmSans(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),

            if (state.isLoading)
              const SliverToBoxAdapter(
                child: Padding(
                  padding: EdgeInsets.all(16),
                  child: DetailsHeaderSkeleton(),
                ),
              )
            else if (state.error != null)
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: AppErrorCard(
                    message: state.error!,
                    onRetry: () => ref
                        .read(detailsControllerProvider.notifier)
                        .load(
                          mediaType: widget.mediaType,
                          mediaId: widget.mediaId,
                        ),
                  ),
                ),
              )
            else if (state.details != null)
              SliverList(
                delegate: SliverChildListDelegate([
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // 1. Poster + Title + ScoreRing + Status
                        _DetailsHeader(
                          details: state.details!,
                          localizations: l10n,
                          heroTag: widget.heroTag,
                        ),
                        const SizedBox(height: 12),

                        // Enriched Ratings (Rotten Tomatoes, Metacritic, IMDb, TVMaze)
                        RatingsBadges(
                          imdbId: state.details!.imdbId,
                          isTv: widget.mediaType == 'tv',
                        ),
                        const SizedBox(height: 16),

                        // 2. Action Bar (Watchlist, Watched Dialog, Favorite)
                        _ActionBar(
                          mediaType: widget.mediaType,
                          mediaId: widget.mediaId,
                          details: state.details!,
                        ),
                        const SizedBox(height: 16),

                        // 3. Overview & Tagline
                        if (state.details!.tagline != null &&
                            state.details!.tagline!.isNotEmpty) ...[
                          Text(
                            '"${state.details!.tagline!}"',
                            style: GoogleFonts.dmSans(
                              fontSize: 14,
                              fontStyle: FontStyle.italic,
                              color: theme.colorScheme.primary,
                            ),
                          ),
                          const SizedBox(height: 8),
                        ],
                        if ((state.details!.overview ?? '').isNotEmpty)
                          Text(
                            state.details!.overview!,
                            style: GoogleFonts.dmSans(
                              color: theme.colorScheme.onSurface.withValues(
                                alpha: 0.8,
                              ),
                              fontSize: 14,
                              height: 1.6,
                            ),
                          ),
                        const SizedBox(height: 20),

                        // 4. Where to Watch / Streaming Badges
                        if (state.details!.watchProviders != null &&
                            state.details!.watchProviders!.flatrate.isNotEmpty) ...[
                          _WhereToWatchSection(
                            providers: state.details!.watchProviders!,
                            localizations: l10n,
                          ),
                          const SizedBox(height: 20),
                        ],

                        // 5. TV Episode Accordion Tracker (if TV show)
                        if (widget.mediaType == 'tv') ...[
                          _TvSeasonAccordion(
                            tvId: widget.mediaId,
                            details: state.details!,
                          ),
                          const SizedBox(height: 20),
                        ],

                        // 6. Cast & Crew Horizontal Rail
                        if (state.details!.cast.isNotEmpty) ...[
                          _CastRail(
                            cast: state.details!.cast,
                            localizations: l10n,
                          ),
                          const SizedBox(height: 20),
                        ],
                      ],
                    ),
                  ),

                  // 7. Recommended Titles Rail
                  if (state.recommendations.isNotEmpty)
                    _MediaRail(
                      title: l10n.translate('recommended'),
                      items: state.recommendations,
                      onTap: (item, heroTag) => context.push(
                        '/details/${item.mediaKind}/${item.id}?heroTag=${Uri.encodeComponent(heroTag)}',
                      ),
                    ),

                  // 8. Similar Titles Rail
                  if (state.similar.isNotEmpty)
                    _MediaRail(
                      title: l10n.translate('similar_titles'),
                      items: state.similar,
                      onTap: (item, heroTag) => context.push(
                        '/details/${item.mediaKind}/${item.id}?heroTag=${Uri.encodeComponent(heroTag)}',
                      ),
                    ),

                  const SizedBox(height: 20),

                  // 9. Community Comments / Reviews
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: _CommentsSection(
                      mediaType: widget.mediaType,
                      mediaId: widget.mediaId,
                      details: state.details!,
                    ),
                  ),
                  const SizedBox(height: 40),
                ]),
              )
            else
              const SliverToBoxAdapter(child: SizedBox.shrink()),
          ],
        ),
      ),
    );
  }

  void _openTrailer(String key) {
    final videoKey = key.trim();
    if (videoKey.isEmpty) {
      _showTrailerLaunchError();
      return;
    }
    Haptics.buttonTap();
    final details = ref.read(detailsControllerProvider).details;
    final title =
        details?.displayTitle ??
        ref.read(appLocalizationsProvider).translate('official_trailer');
    _showInAppTrailerModal(context, videoKey, title);
  }

  void _showInAppTrailerModal(
    BuildContext context,
    String videoKey,
    String title,
  ) {
    final theme = Theme.of(context);
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: theme.colorScheme.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => _TrailerPlayerSheet(
        videoKey: videoKey,
        title: title,
        localizations: ref.read(appLocalizationsProvider),
      ),
    );
  }

  void _showTrailerLaunchError() {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          ref.read(appLocalizationsProvider).translate('trailer_open_error'),
        ),
        duration: Duration(seconds: 3),
      ),
    );
  }
}

class _TrailerPlayerSheet extends StatefulWidget {
  const _TrailerPlayerSheet({
    required this.videoKey,
    required this.title,
    required this.localizations,
  });

  final String videoKey;
  final String title;
  final AppLocalizations localizations;

  @override
  State<_TrailerPlayerSheet> createState() => _TrailerPlayerSheetState();
}

class _TrailerPlayerSheetState extends State<_TrailerPlayerSheet>
    with WidgetsBindingObserver {
  late final YoutubePlayerController _controller;
  String? _webResourceError;

  String get _youtubeUrl =>
      'https://www.youtube.com/watch?v=${widget.videoKey}';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _controller = YoutubePlayerController(
      params: const YoutubePlayerParams(
        enableCaption: true,
        showControls: true,
        showFullscreenButton: true,
      ),
      onWebResourceError: (error) {
        if (!mounted || error.isForMainFrame == false) return;
        setState(() => _webResourceError = error.description);
      },
    );
    unawaited(_loadVideo());
  }

  Future<void> _loadVideo() async {
    try {
      await _controller.cueVideoById(videoId: widget.videoKey);
    } catch (_) {
      if (mounted) setState(() => _webResourceError = 'load_failed');
    }
  }

  Future<void> _retry() async {
    setState(() => _webResourceError = null);
    await _loadVideo();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) {
      unawaited(_controller.pauseVideo());
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    unawaited(_controller.close());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l10n = widget.localizations;
    final youtubeUrl = _youtubeUrl;

    return SafeArea(
      child: SingleChildScrollView(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: theme.colorScheme.onSurface.withValues(alpha: 0.2),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Container(
                    width: 42,
                    height: 42,
                    decoration: BoxDecoration(
                      color: theme.colorScheme.primary.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Icon(Icons.movie_filter_rounded,
                        color: theme.colorScheme.primary),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(l10n.translate('trailer_preview'),
                          style: GoogleFonts.dmSans(
                            fontSize: 12, fontWeight: FontWeight.w600,
                            color: theme.colorScheme.primary,
                          )),
                        Text(widget.title,
                          maxLines: 2, overflow: TextOverflow.ellipsis,
                          style: GoogleFonts.spaceGrotesk(
                            fontSize: 20, fontWeight: FontWeight.w700,
                            color: theme.colorScheme.onSurface,
                          )),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: l10n.translate('close_trailer'),
                    icon: const Icon(Icons.close_rounded),
                    onPressed: () => Navigator.pop(context),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              ClipRRect(
                borderRadius: BorderRadius.circular(16),
                child: Semantics(
                  label: l10n.translate('trailer_player_semantics', {
                    'title': widget.title,
                  }),
                  child: AspectRatio(
                    aspectRatio: 16 / 9,
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        YoutubePlayer(
                          controller: _controller,
                          aspectRatio: 16 / 9,
                          autoFullScreen: true,
                        ),
                        StreamBuilder<YoutubePlayerValue>(
                          stream: _controller.stream,
                          initialData: _controller.value,
                          builder: (context, snapshot) {
                            final playerError =
                                snapshot.data?.hasError ?? false;
                            if (!playerError && _webResourceError == null) {
                              return const SizedBox.shrink();
                            }
                            return ColoredBox(
                              color: Colors.black.withValues(alpha: 0.6),
                              child: Center(
                                child: Padding(
                                  padding: const EdgeInsets.all(16),
                                  child: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      const Icon(
                                        Icons.wifi_off_rounded,
                                        color: Colors.white,
                                        size: 28,
                                      ),
                                      const SizedBox(height: 8),
                                      Text(
                                        l10n.translate(
                                          'trailer_playback_error',
                                        ),
                                        textAlign: TextAlign.center,
                                        style: TextStyle(color: Colors.white),
                                      ),
                                      TextButton(
                                        onPressed: _retry,
                                        child: Text(
                                          l10n.translate('try_again'),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            );
                          },
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 18),
              Row(
                children: [
                  Expanded(
                    child: FilledButton.icon(
                      onPressed: () async {
                        Haptics.buttonTap();
                        await _controller.playVideo();
                      },
                      icon: const Icon(Icons.play_arrow_rounded),
                      label: Text(l10n.translate('play_in_app')),
                      style: FilledButton.styleFrom(minimumSize: const Size(0, 48)),
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton.outlined(
                    tooltip: l10n.translate('open_youtube_app'),
                    icon: const Icon(Icons.smart_display_outlined),
                    onPressed: () async {
                      Haptics.buttonTap();
                      try {
                        final opened = await launchUrl(
                          Uri.parse(youtubeUrl),
                          mode: LaunchMode.externalNonBrowserApplication,
                        );
                        if (!opened && context.mounted) _showYouTubeAppUnavailable(context);
                      } catch (_) {
                        if (context.mounted) _showYouTubeAppUnavailable(context);
                      }
                    },
                  ),
                  const SizedBox(width: 8),
                  IconButton.outlined(
                    tooltip: l10n.translate('copy_trailer_link'),
                    icon: const Icon(Icons.copy_rounded),
                    onPressed: () async {
                      Haptics.success();
                      await Clipboard.setData(ClipboardData(text: youtubeUrl));
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                          content: Text(l10n.translate('trailer_link_copied')),
                          behavior: SnackBarBehavior.floating,
                          duration: const Duration(seconds: 2),
                        ));
                      }
                    },
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showYouTubeAppUnavailable(BuildContext context) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(widget.localizations.translate('youtube_unavailable')),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Details Header (Poster + Title + ScoreRing + Meta Chips)
// ─────────────────────────────────────────────────────────────────────────────

class _DetailsHeader extends StatelessWidget {
  const _DetailsHeader({
    required this.details,
    required this.localizations,
    this.heroTag,
  });

  final TmdbMediaDetails details;
  final AppLocalizations localizations;
  final String? heroTag;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    final imageWidget = AppCachedImage(
      imageUrl: details.posterPath == null
          ? ''
          : 'https://image.tmdb.org/t/p/w342${details.posterPath}',
      fit: BoxFit.cover,
    );

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Compact poster alongside the title and viewing information.
        Container(
          width: 88,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: theme.colorScheme.outlineVariant.withValues(alpha: 0.6),
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: isDark ? 0.30 : 0.08),
                blurRadius: 14,
                offset: const Offset(0, 5),
              ),
            ],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(14),
            child: AspectRatio(
              aspectRatio: 2 / 3,
              child: heroTag != null
                  ? Hero(tag: heroTag!, child: imageWidget)
                  : imageWidget,
            ),
          ),
        ),
        const SizedBox(width: 16),

        // Metadata column
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Title
              Text(
                details.displayTitle,
                style: GoogleFonts.spaceGrotesk(
                  fontSize: 26,
                  fontWeight: FontWeight.w700,
                  letterSpacing: -0.5,
                  color: theme.colorScheme.onSurface,
                ),
              ),
              const SizedBox(height: 6),

              // Year · Certification · Runtime
              Wrap(
                spacing: 6,
                runSpacing: 4,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  if (details.year != null)
                    Text(
                      '${details.year}',
                      style: GoogleFonts.dmSans(
                        fontSize: 13,
                        color: theme.colorScheme.onSurface.withValues(
                          alpha: 0.65,
                        ),
                      ),
                    ),
                  if (details.certification != null) ...[
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 5,
                        vertical: 1.5,
                      ),
                      decoration: BoxDecoration(
                        border: Border.all(
                          color: theme.colorScheme.outlineVariant,
                        ),
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: Text(
                        details.certification!,
                        style: GoogleFonts.dmSans(
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                          color: theme.colorScheme.onSurface.withValues(
                            alpha: 0.8,
                          ),
                        ),
                      ),
                    ),
                  ],
                  if (details.runtime != null && details.runtime! > 0)
                    Text(
                      localizations.translate('runtime_minutes', {
                        'count': '${details.runtime}',
                      }),
                      style: GoogleFonts.dmSans(
                        fontSize: 13,
                        color: theme.colorScheme.onSurface.withValues(
                          alpha: 0.65,
                        ),
                      ),
                    ),
                  if (details.numberOfSeasons != null &&
                      details.numberOfSeasons! > 0)
                    Text(
                      localizations.translate('season_count', {
                        'count': '${details.numberOfSeasons}',
                      }),
                      style: GoogleFonts.dmSans(
                        fontSize: 13,
                        color: theme.colorScheme.onSurface.withValues(
                          alpha: 0.65,
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 8),

              // Score Ring & Status Badge
              Wrap(
                spacing: 10,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  _ScoreRing(
                    score: details.voteAverage,
                    localizations: localizations,
                  ),
                  if (details.status != null && details.status!.isNotEmpty)
                    _StatusBadge(status: details.status!),
                ],
              ),
              const SizedBox(height: 8),

              // Genres chips
              if (details.genres.isNotEmpty)
                Wrap(
                  spacing: 4,
                  runSpacing: 4,
                  children: details.genres.take(3).map((g) {
                    return Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 7,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: theme.colorScheme.secondary,
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(
                          color: theme.colorScheme.outlineVariant,
                        ),
                      ),
                      child: Text(
                        g.name,
                        style: GoogleFonts.dmSans(
                          fontSize: 11,
                          fontWeight: FontWeight.w500,
                          color: theme.colorScheme.onSurface.withValues(
                            alpha: 0.75,
                          ),
                        ),
                      ),
                    );
                  }).toList(),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// ScoreRing matching website's Circular Score Ring
// ─────────────────────────────────────────────────────────────────────────────

class _ScoreRing extends StatefulWidget {
  const _ScoreRing({required this.score, required this.localizations});

  final double score;
  final AppLocalizations localizations;
  static const _size = 46.0;

  @override
  State<_ScoreRing> createState() => _ScoreRingState();
}

class _ScoreRingState extends State<_ScoreRing>
    with SingleTickerProviderStateMixin {
  late final AnimationController _animController;
  late final Animation<double> _animation;

  @override
  void initState() {
    super.initState();
    _animController = AnimationController(
      vsync: this,
      duration: MotionTokens.emphasis,
    );
    _animation = CurvedAnimation(
      parent: _animController,
      curve: MotionTokens.easeOut,
    );
    _animController.forward();
  }

  @override
  void didUpdateWidget(covariant _ScoreRing oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.score != widget.score) {
      _animController.forward(from: 0.0);
    }
  }

  @override
  void dispose() {
    _animController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final localizations = widget.localizations;
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final score = widget.score;
    final color = score >= 7.0
        ? const Color(0xFF4CAF50)
        : (score >= 5.0 ? const Color(0xFFFFB300) : const Color(0xFFE53935));

    final disableAnimations =
        MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    final targetPercentage = (score / 10.0).clamp(0.0, 1.0);

    return BouncyPressable(
      onTap: () {
        showDialog(
          context: context,
          builder: (dialogCtx) => AlertDialog(
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
            ),
            title: Row(
              children: [
                Icon(Icons.star_rounded, color: color, size: 24),
                const SizedBox(width: 8),
                Text(
                  localizations.translate('community_score'),
                  style: GoogleFonts.spaceGrotesk(fontWeight: FontWeight.w700),
                ),
              ],
            ),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  score > 0
                      ? localizations.translate('approval_rating', {
                          'percent': (score * 10).toStringAsFixed(0),
                        })
                      : localizations.translate('not_rated_yet'),
                  style: GoogleFonts.spaceGrotesk(
                    fontSize: 20,
                    fontWeight: FontWeight.w700,
                    color: color,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  score >= 7.0
                      ? localizations.translate('score_acclaimed')
                      : (score >= 5.0
                            ? localizations.translate('score_mixed')
                            : localizations.translate('score_low')),
                  style: GoogleFonts.dmSans(
                    fontSize: 13.5,
                    height: 1.5,
                    color: theme.colorScheme.onSurface.withValues(alpha: 0.75),
                  ),
                ),
              ],
            ),
            actions: [
              FilledButton(
                onPressed: () => Navigator.of(dialogCtx).pop(),
                child: Text(localizations.translate('close')),
              ),
            ],
          ),
        );
      },
      child: SizedBox(
        width: _ScoreRing._size,
        height: _ScoreRing._size,
        child: Stack(
          alignment: Alignment.center,
          children: [
            AnimatedBuilder(
              animation: _animation,
              builder: (context, child) {
                final progress = disableAnimations
                    ? targetPercentage
                    : (_animation.value * targetPercentage);
                return CustomPaint(
                  size: const Size(_ScoreRing._size, _ScoreRing._size),
                  painter: _ScoreRingPainter(
                    progress: progress,
                    color: color,
                    backgroundColor: isDark
                        ? Colors.white.withValues(alpha: 0.12)
                        : Colors.black.withValues(alpha: 0.10),
                  ),
                );
              },
            ),
            Text(
              score > 0 ? score.toStringAsFixed(1) : 'NR',
              style: GoogleFonts.spaceGrotesk(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: theme.colorScheme.onSurface,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ScoreRingPainter extends CustomPainter {
  const _ScoreRingPainter({
    required this.progress,
    required this.color,
    required this.backgroundColor,
  });

  final double progress;
  final Color color;
  final Color backgroundColor;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = (size.width - 6) / 2;
    const strokeWidth = 3.5;

    final bgPaint = Paint()
      ..color = backgroundColor
      ..strokeWidth = strokeWidth
      ..style = PaintingStyle.stroke;

    final fgPaint = Paint()
      ..color = color
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;

    canvas.drawCircle(center, radius, bgPaint);
    final sweepAngle = 2 * math.pi * progress;
    canvas.drawArc(
      Rect.fromCircle(center: center, radius: radius),
      -math.pi / 2,
      sweepAngle,
      false,
      fgPaint,
    );
  }

  @override
  bool shouldRepaint(covariant _ScoreRingPainter oldDelegate) =>
      oldDelegate.progress != progress || oldDelegate.color != color;
}

// ─────────────────────────────────────────────────────────────────────────────
// Status Badge with Colored Indicator Dot
// ─────────────────────────────────────────────────────────────────────────────

class _StatusBadge extends StatelessWidget {
  const _StatusBadge({required this.status});

  final String status;

  @override
  Widget build(BuildContext context) {
    final lower = status.toLowerCase();

    Color dotColor = Colors.grey;
    if (lower.contains('returning') || lower.contains('released')) {
      dotColor = const Color(0xFF4CAF50);
    } else if (lower.contains('production') || lower.contains('planned')) {
      dotColor = const Color(0xFF2196F3);
    } else if (lower.contains('ended')) {
      dotColor = const Color(0xFF9E9E9E);
    } else if (lower.contains('cancel')) {
      dotColor = const Color(0xFFE53935);
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: dotColor.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: dotColor.withValues(alpha: 0.35)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 6,
            height: 6,
            decoration: BoxDecoration(color: dotColor, shape: BoxShape.circle),
          ),
          const SizedBox(width: 6),
          Text(
            status,
            style: GoogleFonts.dmSans(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: dotColor,
            ),
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Action Bar (Watchlist, Watched Dialog, Favorite Toggle)
// ─────────────────────────────────────────────────────────────────────────────

class _ActionBar extends ConsumerWidget {
  const _ActionBar({
    required this.mediaType,
    required this.mediaId,
    required this.details,
  });

  final String mediaType;
  final int mediaId;
  final TmdbMediaDetails details;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final l10n = ref.watch(appLocalizationsProvider);
    final isDark = theme.brightness == Brightness.dark;
    final primary = theme.colorScheme.primary;

    final watchlistState = ref.watch(watchlistControllerProvider);
    final isWatchlist = watchlistState.watchlist.any(
      (item) => item.mediaId == mediaId && item.mediaType == mediaType,
    );
    final isWatched = watchlistState.watched.any(
      (item) => item.mediaId == mediaId && item.mediaType == mediaType,
    );

    ref.watch(profileControllerProvider);
    final isFavorite = ref
        .read(profileControllerProvider.notifier)
        .isFavorite(mediaType: mediaType, mediaId: mediaId);

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: theme.cardTheme.color ?? theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: theme.colorScheme.outlineVariant),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.20 : 0.04),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: LayoutBuilder(builder: (context, constraints) {
        final compact = constraints.maxWidth < 340 ||
            MediaQuery.textScalerOf(context).scale(16) > 20;
        return Flex(
          direction: compact ? Axis.vertical : Axis.horizontal,
          mainAxisSize: MainAxisSize.min,
          children: [
          Flexible(
            fit: compact ? FlexFit.loose : FlexFit.tight,
            child: SizedBox(
              width: compact ? double.infinity : null,
              child: FilledButton.icon(
              onPressed: () async {
                final messenger = ScaffoldMessenger.of(context);
                messenger.hideCurrentSnackBar();
                final isRemoving = isWatchlist;
                try {
                  if (isRemoving) {
                    await ref
                        .read(watchlistControllerProvider.notifier)
                        .removeFromWatchlist(
                          mediaId: mediaId,
                          mediaType: mediaType,
                        );
                    Haptics.removeFromWatchlist();
                    AppSemantics.announceWatchlistRemove(details.displayTitle);
                  } else {
                    await ref
                        .read(watchlistControllerProvider.notifier)
                        .addToWatchlist(
                          mediaId: mediaId,
                          mediaType: mediaType,
                          title: details.displayTitle,
                          posterPath: details.posterPath,
                          backdropPath: details.backdropPath,
                          voteAverage: details.voteAverage,
                          releaseDate:
                              details.releaseDate ?? details.firstAirDate,
                        );
                    Haptics.addToWatchlist();
                    AppSemantics.announceWatchlistAdd(details.displayTitle);
                  }
                  if (context.mounted) {
                    messenger.showSnackBar(
                      SnackBar(
                        content: Text(
                          l10n.translate(
                            isRemoving
                                ? 'removed_from_watchlist'
                                : 'added_to_watchlist',
                            {'title': details.displayTitle},
                          ),
                        ),
                        duration: const Duration(seconds: 2),
                        behavior: SnackBarBehavior.floating,
                      ),
                    );
                  }
                } catch (_) {
                  if (context.mounted) {
                    messenger.showSnackBar(
                      SnackBar(
                        content: Text(
                          l10n.translate('could_not_update_watchlist'),
                        ),
                        duration: const Duration(seconds: 3),
                        behavior: SnackBarBehavior.floating,
                      ),
                    );
                  }
                }
              },
              style: FilledButton.styleFrom(
                backgroundColor: isWatchlist
                    ? primary.withValues(alpha: 0.15)
                    : theme.colorScheme.secondary,
                foregroundColor: isWatchlist
                    ? primary
                    : theme.colorScheme.onSurface,
                elevation: 0,
                minimumSize: const Size(0, 42),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                  side: BorderSide(
                    color: isWatchlist
                        ? primary.withValues(alpha: 0.3)
                        : theme.colorScheme.outlineVariant,
                  ),
                ),
              ),
              icon: Icon(
                isWatchlist
                    ? Icons.bookmark_added_rounded
                    : Icons.bookmark_add_outlined,
                size: 18,
              ),
              label: Text(
                isWatchlist
                    ? l10n.translate('watchlist')
                    : l10n.translate('add_to_list'),
                style: GoogleFonts.dmSans(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            ),
          ),
          const SizedBox(width: 8, height: 8),
          Flexible(
            fit: compact ? FlexFit.loose : FlexFit.tight,
            child: SizedBox(
              width: compact ? double.infinity : null,
              child: Semantics(
              button: true,
              label: isWatched
                  ? l10n.translate('watched')
                  : l10n.translate('mark_as_watched'),
              child: FilledButton.icon(
                onPressed: () => _showWatchedDialog(context, ref),
                style: FilledButton.styleFrom(
                  backgroundColor: isWatched
                      ? const Color(0xFF4CAF50).withValues(alpha: 0.15)
                      : theme.colorScheme.secondary,
                  foregroundColor: isWatched
                      ? const Color(0xFF4CAF50)
                      : theme.colorScheme.onSurface,
                  elevation: 0,
                  minimumSize: const Size(0, 42),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                    side: BorderSide(
                      color: isWatched
                          ? const Color(0xFF4CAF50).withValues(alpha: 0.3)
                          : theme.colorScheme.outlineVariant,
                    ),
                  ),
                ),
                icon: Icon(
                  isWatched
                      ? Icons.check_circle_rounded
                      : Icons.check_circle_outline_rounded,
                  size: 18,
                ),
                label: Text(
                  isWatched
                      ? l10n.translate('watched')
                      : l10n.translate('mark_seen'),
                  style: GoogleFonts.dmSans(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
            ),
          ),
          const SizedBox(width: 8, height: 8),
          Semantics(
            button: true,
            label: isFavorite
                ? l10n.translate('favorites')
                : l10n.translate('add_to_favorites'),
            child: BouncyPressable(
              onTap: () async {
                final messenger = ScaffoldMessenger.of(context);
                messenger.hideCurrentSnackBar();
                try {
                  await ref
                      .read(profileControllerProvider.notifier)
                      .toggleFavoriteTitle(
                        mediaType: mediaType,
                        mediaId: mediaId,
                      );
                  if (isFavorite) {
                    Haptics.unfavorite();
                  } else {
                    Haptics.favorite();
                  }
                  AppSemantics.announceFavorite(
                    title: details.displayTitle,
                    isFavorite: !isFavorite,
                  );
                  if (context.mounted) {
                    messenger.showSnackBar(
                      SnackBar(
                        content: Text(
                          l10n.translate(
                            isFavorite
                                ? 'removed_from_favorites'
                                : 'saved_to_favorites',
                            {'title': details.displayTitle},
                          ),
                        ),
                        duration: const Duration(seconds: 2),
                        behavior: SnackBarBehavior.floating,
                      ),
                    );
                  }
                } catch (_) {
                  if (context.mounted) {
                    messenger.showSnackBar(
                      SnackBar(
                        content: Text(
                          l10n.translate('could_not_update_favorites'),
                        ),
                        duration: const Duration(seconds: 3),
                        behavior: SnackBarBehavior.floating,
                      ),
                    );
                  }
                }
              },
              child: Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: isFavorite
                      ? primary.withValues(alpha: 0.12)
                      : theme.colorScheme.secondary,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: isFavorite
                        ? primary.withValues(alpha: 0.3)
                        : theme.colorScheme.outlineVariant,
                  ),
                ),
                child: Icon(
                  isFavorite
                      ? Icons.favorite_rounded
                      : Icons.favorite_outline_rounded,
                  color: isFavorite
                      ? primary
                      : theme.colorScheme.onSurface.withValues(alpha: 0.65),
                  size: 22,
                ),
              ),
            ),
          ),
          ],
        );
      }),
    );
  }

  void _showWatchedDialog(BuildContext context, WidgetRef ref) {
    final l10n = ref.read(appLocalizationsProvider);
    final existing = ref.read(watchlistControllerProvider).watched.where(
      (item) => item.mediaId == mediaId && item.mediaType == mediaType,
    ).firstOrNull;
    double rating = existing?.rating ?? 0.0;
    bool saving = false;
    final currentlyWatched = ref
        .read(watchlistControllerProvider)
        .isWatched(mediaId, mediaType);
    showDialog(
      context: context,
      builder: (dialogCtx) {
        return StatefulBuilder(
          builder: (_, setDialogState) {
            return AlertDialog(
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(18),
              ),
              title: Text(
                currentlyWatched
                    ? l10n.translate('update_view_record')
                    : l10n.translate('mark_as_watched'),
                style: GoogleFonts.spaceGrotesk(fontWeight: FontWeight.w700),
              ),
              scrollable: true,
              content: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    details.displayTitle,
                    style: GoogleFonts.dmSans(fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 16),
                  PersonalRatingSelector(
                    value: rating,
                    label: l10n.translate('your_rating'),
                    noRatingLabel: l10n.translate('personal_rating_optional'),
                    onChanged: saving ? null : (value) =>
                        setDialogState(() => rating = value),
                  ),
                ],
              ),
              actions: [
                if (currentlyWatched)
                  TextButton(
                    onPressed: saving
                        ? null
                        : () async {
                            setDialogState(() => saving = true);
                            try {
                              await ref
                                  .read(watchlistControllerProvider.notifier)
                                  .removeFromWatched(
                                    mediaId: mediaId,
                                    mediaType: mediaType,
                                  );
                              if (dialogCtx.mounted) {
                                Navigator.of(dialogCtx).pop();
                              }
                              if (context.mounted) {
                                final messenger = ScaffoldMessenger.of(context);
                                messenger.hideCurrentSnackBar();
                                messenger.showSnackBar(
                                  SnackBar(
                                    content: Text(
                                      l10n.translate('remove_history'),
                                    ),
                                  ),
                                );
                              }
                            } catch (_) {
                              setDialogState(() => saving = false);
                              if (dialogCtx.mounted) {
                                ScaffoldMessenger.of(dialogCtx).showSnackBar(
                                  SnackBar(
                                    content: Text(
                                      l10n.translate(
                                        'could_not_update_history',
                                      ),
                                    ),
                                  ),
                                );
                              }
                            }
                          },
                    child: Text(l10n.translate('remove')),
                  ),
                TextButton(
                  onPressed: saving
                      ? null
                      : () => Navigator.of(dialogCtx).pop(),
                  child: Text(l10n.translate('cancel')),
                ),
                FilledButton(
                  onPressed: saving
                      ? null
                      : () async {
                          setDialogState(() => saving = true);
                          try {
                            await ref
                                .read(watchlistControllerProvider.notifier)
                                .markWatched(
                                  mediaId: mediaId,
                                  mediaType: mediaType,
                                  rating: rating > 0 ? rating : null,
                                  title: details.displayTitle,
                                  posterPath: details.posterPath,
                                  backdropPath: details.backdropPath,
                                  voteAverage: details.voteAverage,
                                  releaseDate:
                                      details.releaseDate ??
                                      details.firstAirDate,
                                );
                            Haptics.markWatched();
                            if (dialogCtx.mounted) {
                              Navigator.of(dialogCtx).pop();
                            }
                            if (context.mounted) {
                              final messenger = ScaffoldMessenger.of(context);
                              messenger.hideCurrentSnackBar();
                              messenger.showSnackBar(
                                SnackBar(
                                  content: Text(
                                    '${l10n.translate('marked_title_as_watched', {'title': details.displayTitle})}${rating > 0 ? ' (${rating.toStringAsFixed(1)} ★)' : ''}',
                                  ),
                                  duration: const Duration(seconds: 4),
                                  persist: false,
                                  showCloseIcon: true,
                                  behavior: SnackBarBehavior.floating,
                                  action: SnackBarAction(
                                    label: l10n.translate('story_card'),
                                    onPressed: () {
                                      ScaffoldMessenger.of(context).hideCurrentSnackBar();
                                      _openStoryCardDialog(
                                        context,
                                        details,
                                        mediaType,
                                        userRating: rating > 0 ? rating : null,
                                      );
                                    },
                                  ),
                                ),
                              );
                            }
                          } catch (_) {
                            setDialogState(() => saving = false);
                            if (dialogCtx.mounted) {
                              ScaffoldMessenger.of(dialogCtx).showSnackBar(
                                SnackBar(
                                  content: Text(
                                    l10n.translate('could_not_save_view'),
                                  ),
                                ),
                              );
                            }
                          }
                        },
                  child: saving
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : Text(l10n.translate('save')),
                ),
              ],
            );
          },
        );
      },
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Where to Watch Section (Streaming Providers Badges)
// ─────────────────────────────────────────────────────────────────────────────

class _WhereToWatchSection extends StatelessWidget {
  const _WhereToWatchSection({
    required this.providers,
    required this.localizations,
  });

  final TmdbWatchProvidersGroup providers;
  final AppLocalizations localizations;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: theme.cardTheme.color ?? theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: theme.colorScheme.outlineVariant),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.20 : 0.04),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            runSpacing: 4,
            children: [
              Row(
                children: [
                  Icon(
                    Icons.tv_rounded,
                    color: theme.colorScheme.primary,
                    size: 20,
                  ),
                  const SizedBox(width: 8),
                  Text(
                    localizations.translate('where_to_watch'),
                    style: GoogleFonts.spaceGrotesk(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      color: theme.colorScheme.onSurface,
                    ),
                  ),
                ],
              ),
              if (providers.link != null)
                IconButton(
                  icon: const Icon(Icons.open_in_new_rounded, size: 18),
                  tooltip: 'View on JustWatch',
                  onPressed: () async {
                    try {
                      await launchUrl(
                        Uri.parse(providers.link!),
                        mode: LaunchMode.externalApplication,
                      );
                    } catch (_) {}
                  },
                ),
            ],
          ),
          const SizedBox(height: 12),

          if (providers.flatrate.isNotEmpty) ...[
            Text(
              localizations.translate('stream').toUpperCase(),
              style: GoogleFonts.dmSans(
                fontSize: 10,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.8,
                color: theme.colorScheme.onSurface.withValues(alpha: 0.72),
              ),
            ),
            const SizedBox(height: 6),
            _ProviderLogos(items: providers.flatrate, link: providers.link),
            const SizedBox(height: 12),
          ],

        ],
      ),
    );
  }
}

class _ProviderLogos extends StatelessWidget {
  const _ProviderLogos({required this.items, this.link});

  final List<TmdbWatchProvider> items;
  final String? link;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: items.map((p) {
        return Tooltip(
          message: p.providerName,
          child: BouncyPressable(
            onTap: link != null
                ? () async {
                    try {
                      await launchUrl(
                        Uri.parse(link!),
                        mode: LaunchMode.externalApplication,
                      );
                    } catch (_) {}
                  }
                : null,
            child: Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: Theme.of(context).colorScheme.outlineVariant,
                ),
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: p.logoPath != null
                    ? AppCachedImage(
                        imageUrl: 'https://image.tmdb.org/t/p/w92${p.logoPath}',
                        fit: BoxFit.cover,
                      )
                    : Center(
                        child: Text(
                          p.providerName.isNotEmpty ? p.providerName[0] : '?',
                          style: GoogleFonts.spaceGrotesk(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
              ),
            ),
          ),
        );
      }).toList(),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Interactive TV Season & Episode Accordion Tracker
// ─────────────────────────────────────────────────────────────────────────────

class _TvSeasonAccordion extends ConsumerStatefulWidget {
  const _TvSeasonAccordion({required this.tvId, required this.details});

  final int tvId;
  final TmdbMediaDetails details;

  @override
  ConsumerState<_TvSeasonAccordion> createState() => _TvSeasonAccordionState();
}

class _TvSeasonAccordionState extends ConsumerState<_TvSeasonAccordion> {
  int _selectedSeasonNumber = 1;
  TmdbSeasonDetails? _seasonData;
  bool _loadingSeason = false;
  bool _updatingSeason = false;
  final _seasonCache = <int, TmdbSeasonDetails>{};

  @override
  void initState() {
    super.initState();
    if (widget.details.seasons.isNotEmpty) {
      _selectedSeasonNumber = widget.details.seasons.first.seasonNumber;
      _loadSeason(_selectedSeasonNumber);
    }
  }

  Future<void> _loadSeason(int seasonNum) async {
    if (_seasonCache.containsKey(seasonNum)) {
      setState(() {
        _selectedSeasonNumber = seasonNum;
        _seasonData = _seasonCache[seasonNum];
        _loadingSeason = false;
      });
      return;
    }

    setState(() {
      _selectedSeasonNumber = seasonNum;
      _loadingSeason = true;
    });

    try {
      final data = await ref
          .read(tmdbApiServiceProvider)
          .seasonDetails(
            tvId: widget.tvId,
            seasonNumber: seasonNum,
            language: ref.read(tmdbLanguageProvider),
          );
      _seasonCache[seasonNum] = data;
      if (mounted) {
        setState(() {
          _seasonData = data;
          _loadingSeason = false;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() => _loadingSeason = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l10n = ref.watch(appLocalizationsProvider);
    final tracking = ref.watch(tvTrackingControllerProvider);
    final controller = ref.read(tvTrackingControllerProvider.notifier);
    final followed = tracking.isFollowed(widget.tvId);

    final seasons = widget.details.seasons;
    if (seasons.isEmpty) return const SizedBox.shrink();

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: theme.cardTheme.color ?? theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: theme.colorScheme.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                Icons.tv_rounded,
                color: theme.colorScheme.primary,
                size: 20,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  l10n.translate('episodes_tracker'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.spaceGrotesk(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    color: theme.colorScheme.onSurface,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              FilledButton.tonal(
                style: FilledButton.styleFrom(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                onPressed: () async {
                  if (followed) {
                    if (!await confirmRemoveTracking(context, l10n)) return;
                    Haptics.light();
                    await controller.unfollowShow(showId: widget.tvId);
                  } else {
                    Haptics.follow();
                    await controller.followShow(
                      showId: widget.tvId,
                      showName: widget.details.displayTitle,
                      posterPath: widget.details.posterPath,
                      nextAirDate: widget.details.nextEpisodeToAir?.airDate,
                      nextEpisodeName: widget.details.nextEpisodeToAir?.name,
                    );
                  }
                },
                child: Text(
                  followed
                      ? l10n.translate('tracking_show')
                      : l10n.translate('track_show'),
                  style: const TextStyle(fontSize: 12),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),

          // Season Tabs & Batch Action
          Row(
            children: [
              Expanded(
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: seasons.map((s) {
                      final isSelected =
                          s.seasonNumber == _selectedSeasonNumber;
                      return Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: ChoiceChip(
                          label: Text(s.name),
                          selected: isSelected,
                          onSelected: _updatingSeason
                              ? null
                              : (_) {
                                  Haptics.tabSwitch();
                                  _loadSeason(s.seasonNumber);
                                },
                          selectedColor: theme.colorScheme.primary.withValues(
                            alpha: 0.2,
                          ),
                          labelStyle: GoogleFonts.dmSans(
                            fontSize: 12.5,
                            fontWeight: isSelected
                                ? FontWeight.w700
                                : FontWeight.w500,
                            color: isSelected
                                ? theme.colorScheme.primary
                                : theme.colorScheme.onSurface,
                          ),
                        ),
                      );
                    }).toList(),
                  ),
                ),
              ),
              if (_seasonData != null && _seasonData!.episodes.isNotEmpty) ...[
                const SizedBox(width: 8),
                Builder(
                  builder: (context) {
                    final seasonEpisodes = _seasonData!.episodes;
                    final isSeasonFullyWatched =
                        seasonEpisodes.isNotEmpty &&
                        seasonEpisodes.every(
                          (ep) => tracking.isEpisodeWatched(
                            showId: widget.tvId,
                            seasonNumber: _selectedSeasonNumber,
                            episodeNumber: ep.episodeNumber,
                          ),
                        );

                    return TextButton.icon(
                      onPressed: _updatingSeason
                          ? null
                          : () async {
                              setState(() => _updatingSeason = true);
                              try {
                                if (isSeasonFullyWatched) {
                                  Haptics.selection();
                                  await controller.unmarkSeasonWatched(
                                    showId: widget.tvId,
                                    seasonNumber: _selectedSeasonNumber,
                                    episodes: seasonEpisodes,
                                  );
                                  if (context.mounted) {
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      SnackBar(
                                        content: Text(
                                          l10n.translate('unmarked_season', {
                                            'number': '$_selectedSeasonNumber',
                                          }),
                                        ),
                                        duration: const Duration(seconds: 2),
                                      ),
                                    );
                                  }
                                } else {
                                  Haptics.markWatched();
                                  await controller.markSeasonWatched(
                                    showId: widget.tvId,
                                    seasonNumber: _selectedSeasonNumber,
                                    episodes: seasonEpisodes,
                                    showName: widget.details.displayTitle,
                                    posterPath: widget.details.posterPath,
                                  );
                                  if (context.mounted) {
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      SnackBar(
                                        content: Text(
                                          l10n.translate(
                                            'marked_season_watched',
                                            {
                                              'number':
                                                  '$_selectedSeasonNumber',
                                            },
                                          ),
                                        ),
                                        duration: const Duration(seconds: 2),
                                      ),
                                    );
                                  }
                                }
                              } catch (_) {
                                if (context.mounted)
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(
                                      content: Text(
                                        l10n.translate(
                                          'could_not_update_history',
                                        ),
                                      ),
                                    ),
                                  );
                              } finally {
                                if (mounted)
                                  setState(() => _updatingSeason = false);
                              }
                            },
                      icon: Icon(
                        isSeasonFullyWatched
                            ? Icons.remove_done_rounded
                            : Icons.done_all_rounded,
                        size: 16,
                      ),
                      label: Text(
                        isSeasonFullyWatched
                            ? l10n.translate('unmark_season')
                            : l10n.translate('all_seen'),
                        style: const TextStyle(fontSize: 12),
                      ),
                      style: TextButton.styleFrom(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 4,
                        ),
                        visualDensity: VisualDensity.compact,
                      ),
                    );
                  },
                ),
              ],
            ],
          ),
          const SizedBox(height: 14),

          if (_loadingSeason)
            const Center(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: CircularProgressIndicator.adaptive(),
              ),
            )
          else if (_seasonData != null) ...[
            ListView.separated(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: _seasonData!.episodes.length,
              separatorBuilder: (_, __) => const Divider(height: 16),
              itemBuilder: (context, index) {
                final ep = _seasonData!.episodes[index];
                final isWatched = tracking.isEpisodeWatched(
                  showId: widget.tvId,
                  seasonNumber: ep.seasonNumber,
                  episodeNumber: ep.episodeNumber,
                );

                return Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Episode thumbnail
                    Container(
                      width: 80,
                      height: 52,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(
                          color: theme.colorScheme.outlineVariant,
                        ),
                      ),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(8),
                        child: ep.stillPath != null
                            ? AppCachedImage(
                                imageUrl:
                                    'https://image.tmdb.org/t/p/w185${ep.stillPath}',
                                fit: BoxFit.cover,
                              )
                            : Container(
                                color:
                                    theme.colorScheme.surfaceContainerHighest,
                                child: const Icon(Icons.tv_outlined, size: 20),
                              ),
                      ),
                    ),
                    const SizedBox(width: 12),

                    // Episode Title & Air date
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'E${ep.episodeNumber} · ${ep.name}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: GoogleFonts.spaceGrotesk(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w600,
                              color: theme.colorScheme.onSurface,
                            ),
                          ),
                          if (ep.airDate != null) ...[
                            const SizedBox(height: 2),
                            Text(
                              ep.airDate!,
                              style: GoogleFonts.dmSans(
                                fontSize: 11,
                                color: theme.colorScheme.onSurface.withValues(
                                  alpha: 0.72,
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),

                    // Watched Checkbox
                    Checkbox(
                      value: isWatched,
                      activeColor: theme.colorScheme.primary,
                      onChanged: _updatingSeason
                          ? null
                          : (val) async {
                              if (val == true) {
                                Haptics.episodeProgress();
                                await controller.markEpisodeWatched(
                                  showId: widget.tvId,
                                  seasonNumber: ep.seasonNumber,
                                  episodeNumber: ep.episodeNumber,
                                  showName: widget.details.displayTitle,
                                  posterPath: widget.details.posterPath,
                                );
                              } else {
                                Haptics.selection();
                                await controller.unmarkEpisodeWatched(
                                  showId: widget.tvId,
                                  seasonNumber: ep.seasonNumber,
                                  episodeNumber: ep.episodeNumber,
                                );
                              }
                            },
                    ),
                  ],
                );
              },
            ),
          ],
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Cast & Crew Horizontal Rail
// ─────────────────────────────────────────────────────────────────────────────

class _CastRail extends StatelessWidget {
  const _CastRail({required this.cast, required this.localizations});

  final List<TmdbCastMember> cast;
  final AppLocalizations localizations;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          localizations.translate('top_cast'),
          style: GoogleFonts.spaceGrotesk(
            fontSize: 18,
            fontWeight: FontWeight.w700,
            letterSpacing: -0.3,
            color: theme.colorScheme.onSurface,
          ),
        ),
        const SizedBox(height: 12),
        SizedBox(
          height: 140,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: cast.take(15).length,
            separatorBuilder: (_, __) => const SizedBox(width: 14),
            itemBuilder: (context, index) {
              final member = cast[index];
              return BouncyPressable(
                onTap: () => context.push('/person/${member.id}'),
                child: SizedBox(
                  width: 80,
                  child: Column(
                    children: [
                      CircleAvatar(
                        radius: 36,
                        backgroundColor:
                            theme.colorScheme.surfaceContainerHighest,
                        backgroundImage: member.profilePath != null
                            ? CachedNetworkImageProvider(
                                'https://image.tmdb.org/t/p/w185${member.profilePath}',
                              )
                            : null,
                        child: member.profilePath == null
                            ? const Icon(Icons.person, size: 28)
                            : null,
                      ),
                      const SizedBox(height: 6),
                      Text(
                        member.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.center,
                        style: GoogleFonts.dmSans(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: theme.colorScheme.onSurface,
                        ),
                      ),
                      if (member.character != null &&
                          member.character!.isNotEmpty)
                        Text(
                          member.character!,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          textAlign: TextAlign.center,
                          style: GoogleFonts.dmSans(
                            fontSize: 10.5,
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
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Media Rail (Recommended & Similar)
// ─────────────────────────────────────────────────────────────────────────────

class _MediaRail extends StatelessWidget {
  const _MediaRail({
    required this.title,
    required this.items,
    required this.onTap,
  });

  final String title;
  final List<TmdbMedia> items;
  final void Function(TmdbMedia item, String heroTag) onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: GoogleFonts.spaceGrotesk(
              fontSize: 18,
              fontWeight: FontWeight.w700,
              letterSpacing: -0.3,
              color: theme.colorScheme.onSurface,
            ),
          ),
          const SizedBox(height: 12),
          SizedBox(
            height: 220,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: items.length,
              separatorBuilder: (_, __) => const SizedBox(width: 12),
              itemBuilder: (context, index) {
                final item = items[index];
                final heroTag =
                    'details-rail-${item.mediaKind}-${item.id}-$title-$index';
                final posterUrl = item.posterPath != null
                    ? 'https://image.tmdb.org/t/p/w342${item.posterPath}'
                    : null;

                return BouncyPressable(
                  onTap: () => onTap(item, heroTag),
                  child: SizedBox(
                    width: 120,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          height: 165,
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: theme.colorScheme.outlineVariant
                                  .withValues(alpha: 0.6),
                            ),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withValues(
                                  alpha: isDark ? 0.25 : 0.05,
                                ),
                                blurRadius: 10,
                                offset: const Offset(0, 4),
                              ),
                            ],
                          ),
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(12),
                            child: posterUrl != null
                                ? Hero(
                                    tag: heroTag,
                                    child: AppCachedImage(
                                      imageUrl: posterUrl,
                                      fit: BoxFit.cover,
                                    ),
                                  )
                                : Container(
                                    color: theme
                                        .colorScheme
                                        .surfaceContainerHighest,
                                    child: const Icon(Icons.movie_outlined),
                                  ),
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

// ─────────────────────────────────────────────────────────────────────────────
// Comments / Community Reviews Section
// ─────────────────────────────────────────────────────────────────────────────

class _CommentsSection extends ConsumerStatefulWidget {
  const _CommentsSection({
    required this.mediaType,
    required this.mediaId,
    required this.details,
  });

  final String mediaType;
  final int mediaId;
  final TmdbMediaDetails details;

  @override
  ConsumerState<_CommentsSection> createState() => _CommentsSectionState();
}

class _CommentsSectionState extends ConsumerState<_CommentsSection> {
  final _commentController = TextEditingController();
  double? _draftRating;
  bool _saving = false;
  bool _spoiler = false;

  Future<bool> _saveRating(double rating) async {
    final details = widget.details;
    try {
      await ref.read(watchlistControllerProvider.notifier).markWatched(
        mediaId: widget.mediaId,
        mediaType: widget.mediaType,
        rating: rating > 0 ? rating : null,
        title: details.displayTitle,
        posterPath: details.posterPath,
        backdropPath: details.backdropPath,
        voteAverage: details.voteAverage,
        releaseDate: details.releaseDate ?? details.firstAirDate,
      );
      if (!mounted) return false;
      Haptics.markWatched();
      setState(() => _draftRating = null);
      return true;
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(ref.read(appLocalizationsProvider).translate('could_not_save_view')),
          behavior: SnackBarBehavior.floating,
        ));
      }
      return false;
    }
  }

  @override
  void dispose() {
    _commentController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(commentsControllerProvider);
    final notifier = ref.read(commentsControllerProvider.notifier);
    final session = ref.watch(authControllerProvider).valueOrNull;
    final theme = Theme.of(context);
    final l10n = ref.watch(appLocalizationsProvider);
    final watched = ref.watch(watchlistControllerProvider).watched.where(
      (item) => item.mediaId == widget.mediaId && item.mediaType == widget.mediaType,
    ).firstOrNull;
    final rating = _draftRating ?? watched?.rating ?? 0.0;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          l10n.translate('reviews_comments'),
          style: GoogleFonts.spaceGrotesk(
            fontSize: 18,
            fontWeight: FontWeight.w700,
            letterSpacing: -0.3,
            color: theme.colorScheme.onSurface,
          ),
        ),
        const SizedBox(height: 12),

        if (session == null)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            decoration: BoxDecoration(
              color: theme.cardTheme.color ?? theme.colorScheme.surface,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: theme.colorScheme.outlineVariant),
            ),
            child: Row(
              children: [
                Icon(
                  Icons.rate_review_outlined,
                  size: 24,
                  color: theme.colorScheme.primary,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    l10n.translate('sign_in_to_review'),
                    style: GoogleFonts.dmSans(
                      fontSize: 13,
                      color: theme.colorScheme.onSurface.withValues(
                        alpha: 0.75,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                FilledButton.tonal(
                  onPressed: () => context.push('/login'),
                  style: FilledButton.styleFrom(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 8,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                  child: Text(
                    l10n.translate('sign_in'),
                    style: GoogleFonts.dmSans(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
          )
        else ...[
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: theme.cardTheme.color ?? theme.colorScheme.surface,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: theme.colorScheme.outlineVariant),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TextField(
                  controller: _commentController,
                  minLines: 2,
                  maxLines: 4,
                  decoration: InputDecoration(
                    hintText: l10n.translate('review_hint'),
                  ),
                ),
                const SizedBox(height: 10),
                PersonalRatingSelector(
                  value: rating,
                  label: l10n.translate('your_rating'),
                  noRatingLabel: l10n.translate('personal_rating_optional'),
                  onChanged: _saving ? null : (value) =>
                      setState(() => _draftRating = value),
                ),
                if (_draftRating != null)
                  Align(
                    alignment: AlignmentDirectional.centerEnd,
                    child: TextButton(
                      onPressed: _saving ? null : () async {
                        setState(() => _saving = true);
                        await _saveRating(rating);
                        if (mounted) setState(() => _saving = false);
                      },
                      child: Text(l10n.translate('save_rating')),
                    ),
                  ),
                const SizedBox(height: 10),
                Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    FilterChip(
                      label: Text(l10n.translate('spoiler')),
                      selected: _spoiler,
                      onSelected: (val) => setState(() => _spoiler = val),
                    ),
                    FilledButton(
                      onPressed: _saving ? null : () async {
                        final text = _commentController.text.trim();
                        if (text.isEmpty) return;
                        setState(() => _saving = true);
                        if (_draftRating != null && !await _saveRating(rating)) {
                          if (mounted) setState(() => _saving = false);
                          return;
                        }
                        final posted = await notifier.addComment(
                          mediaType: widget.mediaType,
                          mediaId: widget.mediaId,
                          content: text,
                          containsSpoiler: _spoiler,
                          rating: rating > 0 ? rating : null,
                        );
                        if (!mounted) return;
                        if (posted) _commentController.clear();
                        setState(() {
                          _saving = false;
                          if (posted) _spoiler = false;
                        });
                      },
                      child: Text(l10n.translate('post_review')),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],

        const SizedBox(height: 14),
        if (state.error != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: AppErrorCard(
              title: l10n.translate('reviews_comments'),
              message: l10n.translate('reviews_unavailable'),
              onRetry: () => notifier.load(
                mediaId: widget.mediaId,
                mediaType: widget.mediaType,
              ),
            ),
          ),
        if (state.isLoading)
          const Center(child: CircularProgressIndicator.adaptive())
        else if (state.error != null)
          const SizedBox.shrink()
        else if (state.comments.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Text(
              l10n.translate('no_reviews_yet'),
              style: GoogleFonts.dmSans(
                color: theme.colorScheme.onSurface.withValues(alpha: 0.72),
              ),
            ),
          )
        else
          ListView.separated(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: state.comments.length,
            separatorBuilder: (_, __) => const SizedBox(height: 10),
            itemBuilder: (context, index) {
              final comment = state.comments[index];
              final commentRating = comment.userId == session?.user.id
                  ? watched?.rating
                  : comment.rating;
              return Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: theme.cardTheme.color ?? theme.colorScheme.surface,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: theme.colorScheme.outlineVariant),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        CircleAvatar(
                          radius: 14,
                          child: Text(
                            (comment.displayName ?? 'U')[0].toUpperCase(),
                            style: GoogleFonts.spaceGrotesk(fontSize: 12),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(child: Text(
                          comment.displayName ?? 'Anonymous',
                          style: GoogleFonts.spaceGrotesk(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: theme.colorScheme.onSurface,
                          ),
                        )),
                        if (commentRating != null && commentRating > 0)
                          Row(mainAxisSize: MainAxisSize.min, children: [
                            const Icon(Icons.star_rounded, size: 16, color: Color(0xFFFFC107)),
                            Text(commentRating.toStringAsFixed(1) + ' / 10',
                              style: theme.textTheme.labelMedium),
                          ]),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text(
                      comment.content,
                      style: GoogleFonts.dmSans(
                        fontSize: 13,
                        color: theme.colorScheme.onSurface.withValues(
                          alpha: 0.85,
                        ),
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
      ],
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Backdrop Image Helper
// ─────────────────────────────────────────────────────────────────────────────

class _Backdrop extends StatelessWidget {
  const _Backdrop({required this.details});

  final TmdbMediaDetails? details;

  @override
  Widget build(BuildContext context) {
    final backdropPath = details?.backdropPath;
    if (backdropPath == null) {
      return Container(
        color: Theme.of(context).colorScheme.surfaceContainerHighest,
      );
    }

    return AppCachedImage(
      imageUrl: 'https://image.tmdb.org/t/p/original$backdropPath',
      fit: BoxFit.cover,
    );
  }
}

void _showShareModal(
  BuildContext context,
  TmdbMediaDetails details,
  String mediaType, {
  required AppLocalizations localizations,
  double? userRating,
  String? userReview,
}) {
  Haptics.buttonTap();
  final theme = Theme.of(context);
  final isDark = theme.brightness == Brightness.dark;
  final title = details.displayTitle;
  final url = 'https://cinetrekker.vercel.app/$mediaType/${details.id}';
  final vote = details.voteAverage.toStringAsFixed(1);
  final year = (details.releaseDate?.isNotEmpty ?? false)
      ? details.releaseDate!.split('-').first
      : (details.firstAirDate?.isNotEmpty ?? false)
      ? details.firstAirDate!.split('-').first
      : '';

  showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    backgroundColor: theme.colorScheme.surface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (ctx) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: theme.colorScheme.onSurface.withValues(alpha: 0.2),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 16),
            Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            runSpacing: 4,
            children: [
                Text(
                  localizations.translate('share_title'),
                  style: GoogleFonts.spaceGrotesk(
                    fontSize: 20,
                    fontWeight: FontWeight.w700,
                    color: theme.colorScheme.onSurface,
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.close_rounded, size: 20),
                  onPressed: () => Navigator.pop(ctx),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Container(
              width: double.infinity,
              height: 250,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(20),
                border: Border.all(
                  color: theme.colorScheme.outlineVariant,
                  width: 1.5,
                ),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: isDark ? 0.35 : 0.12),
                    blurRadius: 16,
                    offset: const Offset(0, 6),
                  ),
                ],
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(19),
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    if (details.backdropPath != null)
                      AppCachedImage(
                        imageUrl:
                            'https://image.tmdb.org/t/p/w780${details.backdropPath}',
                        fit: BoxFit.cover,
                      )
                    else
                      Container(
                        color: theme.colorScheme.surfaceContainerHighest,
                      ),
                    DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [
                            Colors.black.withValues(alpha: 0.35),
                            Colors.black.withValues(alpha: 0.85),
                          ],
                          stops: const [0.3, 1.0],
                        ),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.all(16),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          if (details.posterPath != null)
                            Container(
                              width: 60,
                              height: 90,
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(
                                  color: Colors.white.withValues(alpha: 0.3),
                                  width: 1,
                                ),
                                boxShadow: const [
                                  BoxShadow(
                                    color: Colors.black54,
                                    blurRadius: 10,
                                    offset: Offset(0, 4),
                                  ),
                                ],
                              ),
                              child: ClipRRect(
                                borderRadius: BorderRadius.circular(9),
                                child: AppCachedImage(
                                  imageUrl:
                                      'https://image.tmdb.org/t/p/w185${details.posterPath}',
                                  fit: BoxFit.cover,
                                ),
                              ),
                            ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.end,
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    const Icon(
                                      Icons.star_rounded,
                                      color: Color(0xFFFFB800),
                                      size: 18,
                                    ),
                                    const SizedBox(width: 4),
                                    Text(
                                      userRating != null && userRating > 0
                                          ? '${userRating.toStringAsFixed(1)} (${localizations.translate('my_rating')})'
                                          : vote,
                                      style: GoogleFonts.spaceGrotesk(
                                        fontSize: 15,
                                        fontWeight: FontWeight.w700,
                                        color: const Color(0xFFFFB800),
                                      ),
                                    ),
                                    if (year.isNotEmpty) ...[
                                      const SizedBox(width: 8),
                                      Text(
                                        '• $year',
                                        style: GoogleFonts.dmSans(
                                          fontSize: 13,
                                          color: Colors.white70,
                                        ),
                                      ),
                                    ],
                                  ],
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  title,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: GoogleFonts.spaceGrotesk(
                                    fontSize: 16,
                                    fontWeight: FontWeight.w700,
                                    color: Colors.white,
                                  ),
                                ),
                                const SizedBox(height: 6),
                                Row(
                                  children: [
                                    ClipRRect(
                                      borderRadius: BorderRadius.circular(4),
                                      child: Image.asset(
                                        'assets/images/logo.png',
                                        width: 14,
                                        height: 14,
                                        fit: BoxFit.cover,
                                      ),
                                    ),
                                    const SizedBox(width: 6),
                                    Text(
                                      'CineTrekker',
                                      style: GoogleFonts.spaceGrotesk(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w700,
                                        letterSpacing: 0.5,
                                        color: theme.colorScheme.primary,
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 20),
            Row(
              children: [
                Expanded(
                  child: FilledButton.icon(
                    onPressed: () {
                      Haptics.success();
                      Clipboard.setData(ClipboardData(text: '$title: $url'));
                      Navigator.pop(ctx);
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(localizations.translate('link_copied')),
                          duration: const Duration(seconds: 2),
                        ),
                      );
                    },
                    icon: const Icon(Icons.copy_rounded, size: 18),
                    label: Text(localizations.translate('copy_link')),
                    style: FilledButton.styleFrom(
                      minimumSize: const Size(0, 46),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () async {
                      Haptics.buttonTap();
                      final text = localizations.translate(
                        userRating != null && userRating > 0
                            ? 'share_message_rated'
                            : 'share_message_tracking',
                        {
                          'title': title,
                          'rating': userRating?.toStringAsFixed(1) ?? '',
                          'url': url,
                        },
                      );
                      try {
                        await Share.share(text, subject: title);
                      } catch (_) {
                        await Clipboard.setData(
                          ClipboardData(text: '$title: $url'),
                        );
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(
                                localizations.translate('link_copied'),
                              ),
                              duration: const Duration(seconds: 2),
                            ),
                          );
                        }
                      }
                    },
                    icon: const Icon(Icons.share_rounded, size: 18),
                    label: Text(localizations.translate('share')),
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size(0, 46),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            SizedBox(
              width: double.infinity,
              child: FilledButton.tonalIcon(
                onPressed: () {
                  Navigator.pop(ctx);
                  _openStoryCardDialog(
                    context,
                    details,
                    mediaType,
                    userRating: userRating,
                    userReview: userReview,
                  );
                },
                icon: const Icon(Icons.photo_library_outlined, size: 18),
                label: Text(localizations.translate('export_story_card')),
                style: FilledButton.styleFrom(
                  minimumSize: const Size(0, 46),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

void _openStoryCardDialog(
  BuildContext context,
  TmdbMediaDetails details,
  String mediaType, {
  double? userRating,
  String? userReview,
}) {
  Haptics.buttonTap();
  final year = (details.releaseDate?.isNotEmpty ?? false)
      ? details.releaseDate!.split('-').first
      : (details.firstAirDate?.isNotEmpty ?? false)
      ? details.firstAirDate!.split('-').first
      : null;

  CinematicShareCardDialog.show(
    context,
    mediaId: details.id,
    mediaType: mediaType,
    title: details.displayTitle,
    posterPath: details.posterPath,
    backdropPath: details.backdropPath,
    voteAverage: details.voteAverage > 0 ? details.voteAverage : null,
    releaseYear: year,
    genres: details.genres.map((g) => g.name).toList(),
    userRating: userRating,
    userReview: userReview,
  );
}
