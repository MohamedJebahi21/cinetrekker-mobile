import 'package:flutter/material.dart';

import 'app_cached_image.dart';

/// Flat, lightly outlined surfaces for settings, activity and summary panels.
BoxDecoration screenroomPanelDecoration(ThemeData theme) => BoxDecoration(
  color: theme.cardTheme.color ?? theme.colorScheme.surface,
  borderRadius: BorderRadius.circular(14),
  border: Border.all(color: theme.colorScheme.outlineVariant),
);

/// A consistent resting state for pages without content.
class ScreenroomEmptyState extends StatelessWidget {
  const ScreenroomEmptyState({
    super.key,
    required this.icon,
    required this.title,
    required this.message,
    this.actionLabel,
    this.onAction,
  });

  final IconData icon;
  final String title;
  final String message;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 64,
          height: 64,
          decoration: BoxDecoration(
            color: theme.colorScheme.primary.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(18),
          ),
          child: Icon(icon, color: theme.colorScheme.primary, size: 30),
        ),
        const SizedBox(height: 16),
        Text(
          title,
          textAlign: TextAlign.center,
          style: theme.textTheme.titleLarge?.copyWith(
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          message,
          textAlign: TextAlign.center,
          style: theme.textTheme.bodyMedium?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        if (actionLabel != null && onAction != null) ...[
          const SizedBox(height: 18),
          FilledButton(onPressed: onAction, child: Text(actionLabel!)),
        ],
      ],
    );
  }
}

/// An artwork-led feature with actions that remain visible over the image.
class ScreenroomHero extends StatelessWidget {
  const ScreenroomHero({
    super.key,
    required this.imageUrl,
    required this.label,
    required this.title,
    required this.metadata,
    required this.primaryLabel,
    required this.listLabel,
    required this.isSaved,
    required this.onOpen,
    required this.onToggleList,
  });

  final String imageUrl;
  final String label;
  final String title;
  final List<String> metadata;
  final String primaryLabel;
  final String listLabel;
  final bool isSaved;
  final VoidCallback onOpen;
  final VoidCallback onToggleList;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Stack(
      fit: StackFit.expand,
      children: [
        GestureDetector(
          onTap: onOpen,
          child: AppCachedImage(imageUrl: imageUrl, fit: BoxFit.cover),
        ),
        IgnorePointer(
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  Colors.black.withValues(alpha: 0.12),
                  Colors.black.withValues(alpha: 0.38),
                  const Color(0xE6111217),
                  const Color(0xFF111217),
                  theme.scaffoldBackgroundColor,
                ],
                stops: const [0, 0.38, 0.72, 0.98, 1],
              ),
            ),
          ),
        ),
        Positioned(
          left: 18,
          right: 18,
          bottom: 12,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: const Color(0xBB17171D),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: Colors.white24),
                ),
                child: Text(
                  label,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: Colors.white,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.8,
                  ),
                ),
              ),
              const SizedBox(height: 7),
              Text(
                title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.headlineMedium?.copyWith(
                  color: Colors.white,
                  fontWeight: FontWeight.w700,
                  height: 1.08,
                  letterSpacing: -1.2,
                ),
              ),
              if (metadata.isNotEmpty) ...[
                const SizedBox(height: 6),
                Text(
                  metadata.join(' · '),
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: const Color(0xFFE4DCD9),
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  FilledButton.icon(
                    onPressed: onOpen,
                    icon: const Icon(Icons.info_outline_rounded, size: 18),
                    label: Text(primaryLabel),
                  ),
                  OutlinedButton.icon(
                    onPressed: onToggleList,
                    style: OutlinedButton.styleFrom(
                      foregroundColor: Colors.white,
                      backgroundColor: const Color(0xAA17171D),
                      side: const BorderSide(color: Colors.white38),
                    ),
                    icon: Icon(
                      isSaved ? Icons.check_rounded : Icons.add_rounded,
                      size: 18,
                    ),
                    label: Text(listLabel),
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// Consistent hierarchy for headings above artwork rails and grouped content.
class ScreenroomSectionHeading extends StatelessWidget {
  const ScreenroomSectionHeading({
    super.key,
    required this.title,
    this.actionLabel,
    this.onAction,
  });

  final String title;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final heading = Row(
      children: [
        Container(
          width: 3,
          height: 20,
          decoration: BoxDecoration(
            color: theme.colorScheme.primary,
            borderRadius: BorderRadius.circular(3),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Semantics(
            header: true,
            child: Text(
              title,
              style: theme.textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.w700,
                letterSpacing: -0.7,
              ),
            ),
          ),
        ),
      ],
    );
    final action = actionLabel != null && onAction != null
        ? TextButton(onPressed: onAction, child: Text(actionLabel!))
        : null;
    return LayoutBuilder(
      builder: (context, constraints) {
        final scale = MediaQuery.textScalerOf(context).scale(16) / 16;
        if (action != null && (constraints.maxWidth < 360 || scale > 1.3)) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              heading,
              Align(alignment: AlignmentDirectional.centerEnd, child: action),
            ],
          );
        }
        return Row(
          children: [
            Expanded(child: heading),
            if (action != null) Flexible(child: action),
          ],
        );
      },
    );
  }
}

/// Sizes catalog cells from their poster width and the active text styles.
/// The extra space accommodates font fallback and fractional pixel rounding.
SliverGridDelegateWithFixedCrossAxisCount screenroomMediaGridDelegate(
  BuildContext context, {
  required double availableWidth,
  required int columns,
  double crossAxisSpacing = 12,
  double mainAxisSpacing = 16,
  TextStyle? titleStyle,
  TextStyle? metadataStyle,
  int titleLines = 2,
  double verticalPadding = 0,
  double textGap = 6,
}) {
  final theme = Theme.of(context);
  final baseStyle = DefaultTextStyle.of(context).style;
  final scaler = MediaQuery.textScalerOf(context);
  final direction = Directionality.of(context);
  final width = (availableWidth - crossAxisSpacing * (columns - 1)) / columns;
  double textHeight(TextStyle style, int lines) {
    final painter = TextPainter(
      text: TextSpan(
        text: List.filled(lines, 'Ag').join('\n'),
        style: baseStyle.merge(style),
      ),
      textDirection: direction,
      textScaler: scaler,
      maxLines: lines,
    )..layout();
    final height = painter.height;
    painter.dispose();
    return height;
  }

  final titleHeight = textHeight(
    titleStyle ?? theme.textTheme.titleSmall ?? baseStyle,
    titleLines,
  );
  final metadataHeight = textHeight(
    metadataStyle ?? theme.textTheme.bodySmall ?? baseStyle,
    1,
  );
  return SliverGridDelegateWithFixedCrossAxisCount(
    crossAxisCount: columns,
    crossAxisSpacing: crossAxisSpacing,
    mainAxisSpacing: mainAxisSpacing,
    mainAxisExtent:
        width * 1.5 +
        verticalPadding +
        textGap +
        titleHeight +
        metadataHeight +
        10,
  );
}

/// Artwork and metadata used in catalog grids.
class ScreenroomMediaTile extends StatelessWidget {
  const ScreenroomMediaTile({
    super.key,
    required this.title,
    required this.metadata,
    required this.onTap,
    this.imageUrl,
    this.heroTag,
    this.rating,
    this.rank,
    this.placeholderIcon = Icons.movie_outlined,
  });

  final IconData placeholderIcon;
  final String title;
  final String metadata;
  final String? imageUrl;
  final String? heroTag;
  final double? rating;
  final int? rank;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final image = imageUrl == null
        ? ColoredBox(
            color: theme.colorScheme.surfaceContainerHighest,
            child: Center(child: Icon(placeholderIcon, size: 32)),
          )
        : AppCachedImage(imageUrl: imageUrl!);
    return Semantics(
      button: true,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            AspectRatio(
              aspectRatio: 2 / 3,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    if (heroTag != null && imageUrl != null)
                      Hero(tag: heroTag!, child: image)
                    else
                      image,
                    if (rank != null)
                      Positioned(
                        left: 8,
                        top: 8,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: const Color(0xDD17171D),
                            borderRadius: BorderRadius.circular(7),
                          ),
                          child: Text(
                            '#$rank',
                            style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.w700,
                              fontSize: 12,
                            ),
                          ),
                        ),
                      ),
                    if (rating != null && rating! > 0)
                      Positioned(
                        top: 8,
                        right: 8,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: const Color(0xDD17171D),
                            borderRadius: BorderRadius.circular(7),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(
                                Icons.star_rounded,
                                size: 13,
                                color: Color(0xFFF1BC65),
                              ),
                              const SizedBox(width: 2),
                              Text(
                                rating!.toStringAsFixed(1),
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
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
            Text(
              title,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            Text(
              metadata,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// A compact artwork link for the discovery collections.
class ScreenroomCategoryCard extends StatelessWidget {
  const ScreenroomCategoryCard({
    super.key,
    required this.title,
    required this.icon,
    required this.onTap,
    this.imageUrl,
  });

  final String title;
  final IconData icon;
  final String? imageUrl;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Semantics(
      button: true,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(14),
          child: Stack(
            fit: StackFit.expand,
            children: [
              if (imageUrl != null) AppCachedImage(imageUrl: imageUrl!),
              if (imageUrl == null)
                ColoredBox(color: theme.colorScheme.surfaceContainerHighest),
              const DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.bottomLeft,
                    end: Alignment.topRight,
                    colors: [Color(0xEE17171D), Color(0x5517171D)],
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Icon(icon, color: Colors.white, size: 20),
                    Text(
                      title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleSmall?.copyWith(
                        color: Colors.white,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A restrained cover for personal and public viewing profiles.
class ScreenroomProfileCover extends StatelessWidget {
  const ScreenroomProfileCover({super.key, this.imageUrl});

  final String? imageUrl;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SizedBox(
      height: 112,
      width: double.infinity,
      child: Stack(
        fit: StackFit.expand,
        children: [
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [theme.colorScheme.primary, const Color(0xFF29222C)],
              ),
            ),
          ),
          if (imageUrl != null) AppCachedImage(imageUrl: imageUrl!),
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  Colors.transparent,
                  Colors.black.withValues(alpha: 0.48),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
