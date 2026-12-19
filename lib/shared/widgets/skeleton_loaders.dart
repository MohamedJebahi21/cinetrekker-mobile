import 'package:flutter/material.dart';

import '../../core/motion/motion_tokens.dart';

class AppSkeletonBox extends StatefulWidget {
  const AppSkeletonBox({
    super.key,
    this.width,
    required this.height,
    this.borderRadius = BorderRadius.zero,
  });

  final double? width;
  final double height;
  final BorderRadius borderRadius;

  @override
  State<AppSkeletonBox> createState() => _AppSkeletonBoxState();
}

class _AppSkeletonBoxState extends State<AppSkeletonBox>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: MotionTokens.shimmer,
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.maybeOf(context)?.disableAnimations ?? false) {
      _controller.stop();
      _controller.value = 0.5;
    } else if (!_controller.isAnimating) {
      _controller.repeat();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final baseColor = Theme.of(context).colorScheme.secondary; // Muted color
    final highlightColor = Theme.of(
      context,
    ).colorScheme.onSurface.withValues(alpha: 0.12); // Muted foreground opacity

    return AnimatedBuilder(
      animation: _controller,
      builder: (context, child) {
        final shimmerOffset = _controller.value * 2 - 1;
        return Container(
          width: widget.width,
          height: widget.height,
          decoration: BoxDecoration(
            borderRadius: widget.borderRadius,
            gradient: LinearGradient(
              begin: Alignment(shimmerOffset - 1, 0),
              end: Alignment(shimmerOffset, 0),
              colors: [
                baseColor,
                Color.lerp(baseColor, highlightColor, 0.45)!,
                baseColor,
              ],
              stops: const [0.0, 0.5, 1.0],
            ),
          ),
        );
      },
    );
  }
}

class HomeHeroSkeleton extends StatelessWidget {
  const HomeHeroSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final textScale = MediaQuery.textScalerOf(context).scale(32) - 32;
    final height = 310.0 + (textScale * 2).clamp(0.0, 110.0);
    return SizedBox(
      height: height,
      child: Stack(
        fit: StackFit.expand,
        children: [
          AppSkeletonBox(width: double.infinity, height: height),
          IgnorePointer(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Colors.transparent, theme.scaffoldBackgroundColor],
                  stops: const [0.25, 1],
                ),
              ),
            ),
          ),
          Positioned(
            left: 18,
            right: 18,
            bottom: 12,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                const AppSkeletonBox(
                  width: 72,
                  height: 18,
                  borderRadius: BorderRadius.all(Radius.circular(9)),
                ),
                const SizedBox(height: 10),
                const AppSkeletonBox(
                  width: 190,
                  height: 28,
                  borderRadius: BorderRadius.all(Radius.circular(6)),
                ),
                const SizedBox(height: 8),
                const AppSkeletonBox(
                  width: 115,
                  height: 14,
                  borderRadius: BorderRadius.all(Radius.circular(4)),
                ),
                const SizedBox(height: 14),
                const AppSkeletonBox(
                  width: 220,
                  height: 42,
                  borderRadius: BorderRadius.all(Radius.circular(11)),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class PosterRailSkeleton extends StatelessWidget {
  const PosterRailSkeleton({super.key, this.itemCount = 4});

  final int itemCount;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const AppSkeletonBox(
          width: 180,
          height: 24,
          borderRadius: BorderRadius.all(Radius.circular(6)),
        ),
        const SizedBox(height: 12),
        SizedBox(
          height: 236,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: itemCount,
            separatorBuilder: (_, __) => const SizedBox(width: 12),
            itemBuilder: (context, index) {
              return SizedBox(
                width: 130,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const AppSkeletonBox(
                      width: 130,
                      height: 180,
                      borderRadius: BorderRadius.all(Radius.circular(14)),
                    ),
                    const SizedBox(height: 8),
                    const AppSkeletonBox(
                      width: 110,
                      height: 14,
                      borderRadius: BorderRadius.all(Radius.circular(4)),
                    ),
                    const SizedBox(height: 6),
                    AppSkeletonBox(
                      width: index.isEven ? 90 : 70,
                      height: 14,
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ],
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}

class DetailsHeaderSkeleton extends StatelessWidget {
  const DetailsHeaderSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    return const Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        AppSkeletonBox(
          width: 120,
          height: 180,
          borderRadius: BorderRadius.all(Radius.circular(18)),
        ),
        SizedBox(width: 16),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              AppSkeletonBox(
                height: 28,
                borderRadius: BorderRadius.all(Radius.circular(6)),
              ),
              SizedBox(height: 8),
              AppSkeletonBox(
                width: 180,
                height: 16,
                borderRadius: BorderRadius.all(Radius.circular(4)),
              ),
              SizedBox(height: 8),
              AppSkeletonBox(
                width: 120,
                height: 16,
                borderRadius: BorderRadius.all(Radius.circular(4)),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
