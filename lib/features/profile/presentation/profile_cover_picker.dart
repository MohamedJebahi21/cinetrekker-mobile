import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/api/tmdb_api_service.dart';
import '../../../core/localization/app_localizations.dart';
import '../../../core/localization/locale_controller.dart';
import '../../../core/models/media_models.dart';
import '../../../shared/widgets/app_cached_image.dart';
import '../../../shared/widgets/screenroom_widgets.dart';
import '../../watchlist/presentation/watchlist_controller.dart';

/// The stored media key identifies the landscape artwork used in the cover.
class ProfileCover extends ConsumerWidget {
  const ProfileCover({super.key, this.mediaKey});

  final String? mediaKey;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final path = mediaKey == null
        ? null
        : ref.watch(favoriteMediaProvider(mediaKey!)).valueOrNull?.backdropPath;
    return ScreenroomProfileCover(
      imageUrl: path == null ? null : 'https://image.tmdb.org/t/p/w780$path',
    );
  }
}

Future<String?> chooseProfileCover(BuildContext context, String? selected) {
  return showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => _CoverPicker(selected: selected),
  );
}

class _CoverPicker extends ConsumerStatefulWidget {
  const _CoverPicker({required this.selected});
  final String? selected;

  @override
  ConsumerState<_CoverPicker> createState() => _CoverPickerState();
}

class _CoverPickerState extends ConsumerState<_CoverPicker> {
  final _search = TextEditingController();
  List<TmdbMedia>? _results;
  bool _loading = false;
  bool _failed = false;
  int _request = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load(''));
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _load(String query) async {
    final request = ++_request;
    setState(() {
      _loading = true;
      _failed = false;
    });
    try {
      final api = ref.read(tmdbApiServiceProvider);
      final language = ref.read(tmdbLanguageProvider);
      final page = query.trim().isEmpty
          ? await api.trending(
              mediaType: 'all',
              timeWindow: 'week',
              language: language,
            )
          : await api.search(
              query: query.trim(),
              type: 'all',
              language: language,
            );
      if (!mounted || request != _request) return;
      setState(() {
        _results = page.results
            .where(
              (item) =>
                  (item.mediaKind == 'movie' || item.mediaKind == 'tv') &&
                  item.backdropPath != null,
            )
            .toList();
        _loading = false;
      });
    } catch (_) {
      if (mounted && request == _request) {
        setState(() {
          _loading = false;
          _failed = true;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = ref.watch(appLocalizationsProvider);
    final theme = Theme.of(context);
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: SizedBox(
          height: MediaQuery.sizeOf(context).height * 0.72,
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      l10n.translate('choose_profile_cover'),
                      style: theme.textTheme.titleLarge,
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: _search,
                      textInputAction: TextInputAction.search,
                      onSubmitted: _load,
                      decoration: InputDecoration(
                        hintText: l10n.translate('search_movies_shows_people'),
                        prefixIcon: const Icon(Icons.search_rounded),
                        suffixIcon: IconButton(
                          onPressed: () => _load(_search.text),
                          icon: const Icon(Icons.arrow_forward_rounded),
                        ),
                      ),
                    ),
                    TextButton.icon(
                      onPressed: () => Navigator.pop(context, ''),
                      icon: const Icon(Icons.hide_image_outlined),
                      label: Text(l10n.translate('default_profile_cover')),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: _loading
                    ? const Center(child: CircularProgressIndicator.adaptive())
                    : _failed
                    ? Center(
                        child: TextButton(
                          onPressed: () => _load(_search.text),
                          child: Text(l10n.translate('try_again')),
                        ),
                      )
                    : _results == null || _results!.isEmpty
                    ? Center(
                        child: Text(
                          '${l10n.translate('no_results_for')} ${_search.text.trim()}',
                        ),
                      )
                    : GridView.builder(
                        padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
                        gridDelegate:
                            const SliverGridDelegateWithMaxCrossAxisExtent(
                              maxCrossAxisExtent: 300,
                              mainAxisExtent: 150,
                              crossAxisSpacing: 12,
                              mainAxisSpacing: 12,
                            ),
                        itemCount: _results!.length,
                        itemBuilder: (context, index) {
                          final item = _results![index];
                          final key = '${item.mediaKind}:${item.id}';
                          return InkWell(
                            borderRadius: BorderRadius.circular(12),
                            onTap: () => Navigator.pop(context, key),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Expanded(
                                  child: Stack(
                                    fit: StackFit.expand,
                                    children: [
                                      ClipRRect(
                                        borderRadius: BorderRadius.circular(12),
                                        child: AppCachedImage(
                                          imageUrl:
                                              'https://image.tmdb.org/t/p/w780${item.backdropPath}',
                                        ),
                                      ),
                                      if (key == widget.selected)
                                        PositionedDirectional(
                                          top: 8,
                                          end: 8,
                                          child: Icon(
                                            Icons.check_circle_rounded,
                                            color: theme.colorScheme.primary,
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
                                ),
                              ],
                            ),
                          );
                        },
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
