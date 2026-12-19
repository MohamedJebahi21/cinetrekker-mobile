import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/models/media_models.dart';
import '../../../core/localization/app_localizations.dart';
import '../../../shared/widgets/app_cached_image.dart';
import '../../watchlist/presentation/watchlist_controller.dart';

class FeaturedProfilePoster extends ConsumerWidget {
  const FeaturedProfilePoster({super.key, required this.mediaKey});
  final String mediaKey;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final item = ref.watch(favoriteMediaProvider(mediaKey)).valueOrNull;
    if (item?.posterPath == null) return const SizedBox.shrink();
    return Semantics(
      label: item!.displayTitle,
      button: true,
      child: InkWell(
        onTap: () => context.push('/details/${item.mediaType}/${item.mediaId}'),
        borderRadius: BorderRadius.circular(8),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(8),
          child: SizedBox(
            width: 52,
            height: 78,
            child: AppCachedImage(
              imageUrl: 'https://image.tmdb.org/t/p/w185${item.posterPath}',
            ),
          ),
        ),
      ),
    );
  }
}

Future<String?> chooseFeaturedPoster(
  BuildContext context,
  Map<String, UserMediaItem?> choices,
  AppLocalizations l10n,
) {
  return showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (context) => SafeArea(
      child: SizedBox(
        height: MediaQuery.sizeOf(context).height * 0.65,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
              child: Text(
                l10n.translate('choose_profile_poster'),
                style: const TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
            Expanded(
              child: ListView(
                children: [
                  ListTile(
                    leading: const Icon(Icons.hide_image_outlined),
                    title: Text(l10n.translate('no_profile_poster')),
                    onTap: () => Navigator.pop(context, ''),
                  ),
                  for (final entry in choices.entries)
                    _PosterChoice(mediaKey: entry.key, item: entry.value),
                ],
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

class _PosterChoice extends ConsumerWidget {
  const _PosterChoice({required this.mediaKey, required this.item});
  final String mediaKey;
  final UserMediaItem? item;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final resolved = item?.posterPath != null && item?.title != null
        ? item
        : ref.watch(favoriteMediaProvider(mediaKey)).valueOrNull ?? item;
    final path = resolved?.posterPath;
    return ListTile(
      leading: SizedBox(
        width: 36,
        height: 54,
        child: path == null
            ? const Icon(Icons.movie_outlined)
            : ClipRRect(
                borderRadius: BorderRadius.circular(5),
                child: AppCachedImage(
                  imageUrl: 'https://image.tmdb.org/t/p/w185$path',
                ),
              ),
      ),
      title: Text(resolved?.displayTitle ?? mediaKey),
      onTap: () => Navigator.pop(context, mediaKey),
    );
  }
}
