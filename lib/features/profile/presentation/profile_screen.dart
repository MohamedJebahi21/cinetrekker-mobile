import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../../core/auth/auth_controller.dart';
import '../../../core/models/media_models.dart';
import '../../../core/localization/app_localizations.dart';
import '../../../shared/widgets/app_error_card.dart';
import '../../../shared/widgets/screenroom_widgets.dart';
import '../../watchlist/presentation/watchlist_controller.dart';
import '../../../shared/widgets/bouncy_pressable.dart';
import '../data/profile_repository.dart';
import 'profile_controller.dart';
import 'featured_profile_poster.dart';

class ProfileScreen extends ConsumerStatefulWidget {
  const ProfileScreen({super.key});

  @override
  ConsumerState<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends ConsumerState<ProfileScreen> {
  final _formKey = GlobalKey<FormState>();
  final _displayNameController = TextEditingController();
  final _bioController = TextEditingController();
  bool _isPublic = false;
  bool _showWatchlist = true;
  bool _showStats = true;
  bool _allowRecommendations = true;
  String? _syncedProfileSignature;
  String? _featuredMediaKey;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      ref.read(profileControllerProvider.notifier).load();
    });
  }

  @override
  void dispose() {
    _displayNameController.dispose();
    _bioController.dispose();
    super.dispose();
  }

  void _syncFields(UserProfileData? profile) {
    if (profile == null) {
      _displayNameController.clear();
      _bioController.clear();
      _isPublic = false;
      _showWatchlist = true;
      _showStats = true;
      _allowRecommendations = true;
      _featuredMediaKey = null;
      _syncedProfileSignature = null;
      return;
    }

    final signature = Object.hash(
      profile.userId, profile.displayName, profile.bio, profile.isPublic,
      profile.showWatchlist, profile.showStats, profile.allowRecommendations,
      profile.featuredMediaKey,
    ).toString();
    if (signature == _syncedProfileSignature) return;
    _displayNameController.text = profile.displayName ?? '';
    _bioController.text = profile.bio ?? '';
    _featuredMediaKey = profile.featuredMediaKey;
    _isPublic = profile.isPublic;
    _showWatchlist = profile.showWatchlist;
    _showStats = profile.showStats;
    _allowRecommendations = profile.allowRecommendations;
    _syncedProfileSignature = signature;
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(profileControllerProvider);
    final l10n = ref.watch(appLocalizationsProvider);
    _syncFields(state.profile);
    final session = ref.watch(authControllerProvider).valueOrNull;
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final primary = theme.colorScheme.primary;
    final watched = ref.watch(watchlistControllerProvider).watched;
    final coverPath = watched
        .where((item) => item.backdropPath != null)
        .firstOrNull
        ?.backdropPath;
    final coverUrl = coverPath == null
        ? null
        : 'https://image.tmdb.org/t/p/w780' + coverPath;

    final watchedCount = state.watchedCount;
    String levelName = 'Casual Viewer';
    int nextMilestone = 50;
    int prevMilestone = 0;
    if (watchedCount <= 50) {
      levelName = 'Casual Viewer';
      nextMilestone = 50;
      prevMilestone = 0;
    } else if (watchedCount <= 150) {
      levelName = 'Movie Buff';
      nextMilestone = 150;
      prevMilestone = 50;
    } else if (watchedCount <= 300) {
      levelName = 'Cinephile';
      nextMilestone = 300;
      prevMilestone = 150;
    } else {
      levelName = 'Film Historian';
      nextMilestone = 600;
      prevMilestone = 300;
    }

    final double progress = nextMilestone == prevMilestone
        ? 1.0
        : ((watchedCount - prevMilestone) / (nextMilestone - prevMilestone))
              .clamp(0.0, 1.0);

    return Scaffold(
      appBar: AppBar(
        title: Text(
          'Profile',
          style: GoogleFonts.spaceGrotesk(fontWeight: FontWeight.w700),
        ),
        actions: [
          IconButton(
            onPressed: () => context.push('/settings'),
            icon: const Icon(Icons.settings_outlined),
            tooltip: l10n.translate('settings'),
          ),
        ],
      ),
      body: RefreshIndicator(
        color: theme.colorScheme.primary,
        onRefresh: () => ref.read(profileControllerProvider.notifier).load(),
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.all(16),
          children: [
            if (state.error != null) ...[
              AppErrorCard(
                message: state.error!,
                onRetry: () =>
                    ref.read(profileControllerProvider.notifier).load(),
              ),
              const SizedBox(height: 16),
            ],
            if (state.isLoading) ...[
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 40),
                child: Center(child: CircularProgressIndicator.adaptive()),
              ),
            ] else ...[
              // User info card
              if (session != null)
                Container(
                  decoration: _glassCard(theme, isDark),
                  clipBehavior: Clip.antiAlias,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      ScreenroomProfileCover(imageUrl: coverUrl),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Transform.translate(
                                  offset: const Offset(0, -24),
                                  child: Container(
                                    padding: const EdgeInsets.all(3),
                                    decoration: BoxDecoration(
                                      color: theme.colorScheme.surface,
                                      shape: BoxShape.circle,
                                    ),
                                    child: CircleAvatar(
                                      radius: 34,
                                      backgroundColor: primary.withValues(alpha: 0.15),
                                      backgroundImage: session.user.avatarUrl == null
                                          ? null : NetworkImage(session.user.avatarUrl!),
                                      child: session.user.avatarUrl == null
                                          ? Text(
                                              (state.profile?.displayName?.trim().isNotEmpty == true
                                                  ? state.profile!.displayName!.trim()
                                                  : session.user.displayName).isEmpty
                                                  ? 'U'
                                                  : (state.profile?.displayName?.trim().isNotEmpty == true
                                                      ? state.profile!.displayName!.trim()
                                                      : session.user.displayName)[0].toUpperCase(),
                                              style: theme.textTheme.headlineSmall?.copyWith(
                                                color: primary, fontWeight: FontWeight.w700,
                                              ),
                                            )
                                          : null,
                                    ),
                                  ),
                                ),
                                if (state.profile?.featuredMediaKey != null) ...[
                                  const SizedBox(width: 12),
                                  Transform.translate(
                                    offset: const Offset(0, -24),
                                    child: FeaturedProfilePoster(mediaKey: state.profile!.featuredMediaKey!),
                                  ),
                                ],
                              ],
                            ),
                            Text(
                              state.profile?.displayName?.trim().isNotEmpty == true
                                  ? state.profile!.displayName!.trim()
                                  : session.user.displayName,
                              style: theme.textTheme.headlineSmall?.copyWith(
                                fontWeight: FontWeight.w700,
                                letterSpacing: -0.8,
                              ),
                            ),
                            if (session.user.email?.isNotEmpty == true)
                              Text(
                                session.user.email!,
                                style: theme.textTheme.bodyMedium?.copyWith(
                                  color: theme.colorScheme.onSurfaceVariant,
                                ),
                              ),
                            const SizedBox(height: 10),
                            Chip(
                              label: Text(levelName),
                              avatar: Icon(
                                Icons.star_rounded,
                                size: 16,
                                color: primary,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                )
              else
                Container(
                  padding: const EdgeInsets.all(20),
                  decoration: _glassCard(theme, isDark),
                  child: Column(
                    children: [
                      Text(
                        'Welcome to CineTrekker',
                        style: GoogleFonts.spaceGrotesk(
                          fontSize: 18,
                          fontWeight: FontWeight.w700,
                          color: theme.colorScheme.onSurface,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'Sign in to synchronize your profile, watchlist, achievements, and stats across devices.',
                        textAlign: TextAlign.center,
                        style: GoogleFonts.dmSans(
                          fontSize: 13,
                          color: theme.colorScheme.onSurface.withValues(
                            alpha: 0.72,
                          ),
                        ),
                      ),
                      const SizedBox(height: 14),
                      FilledButton(
                        onPressed: () => context.push('/login'),
                        child: Text(l10n.translate('sign_in_register')),
                      ),
                    ],
                  ),
                ),
              const SizedBox(height: 16),

              // Milestone Progress Card
              Container(
                padding: const EdgeInsets.all(16),
                decoration: _glassCard(theme, isDark),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            runSpacing: 4,
            children: [
                        Text(
                          'Next Milestone',
                          style: GoogleFonts.spaceGrotesk(
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                            color: theme.colorScheme.onSurface,
                          ),
                        ),
                        Text(
                          '$watchedCount / $nextMilestone watched',
                          style: GoogleFonts.dmSans(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: primary,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(4),
                      child: LinearProgressIndicator(
                        value: progress,
                        minHeight: 6,
                        backgroundColor:
                            theme.colorScheme.surfaceContainerHighest,
                        valueColor: AlwaysStoppedAnimation<Color>(primary),
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      '${nextMilestone - watchedCount > 0 ? nextMilestone - watchedCount : 0} more titles to reach the next tier!',
                      style: GoogleFonts.dmSans(
                        fontSize: 11.5,
                        color: theme.colorScheme.onSurface.withValues(
                          alpha: 0.72,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),

              // Stats row (Watchlist, Watched, Favorites)
              Row(
                children: [
                  Expanded(
                    child: _StatCard(
                      label: 'Watchlist',
                      value: '${state.watchlistCount}',
                      icon: Icons.bookmark_rounded,
                      theme: theme,
                      isDark: isDark,
                      onTap: () => context.push('/watchlist'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _StatCard(
                      label: 'Watched',
                      value: '${state.watchedCount}',
                      icon: Icons.check_circle_rounded,
                      theme: theme,
                      isDark: isDark,
                      onTap: () => context.push('/watched'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _StatCard(
                      label: 'Favorites',
                      value: '${state.favorites.length}',
                      icon: Icons.favorite_rounded,
                      theme: theme,
                      isDark: isDark,
                      onTap: () => context.push('/favorites'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
            ],

            // Navigation Links
            Container(
              decoration: _glassCard(theme, isDark),
              child: Column(
                children: [
                  _ProfileNavTile(
                    icon: Icons.folder_outlined,
                    label: 'My Collections',
                    subtitle: l10n.translate('create_custom_lists'),
                    onTap: () => context.push('/collections'),
                    theme: theme,
                  ),
                  const Divider(height: 1),
                  _ProfileNavTile(
                    icon: Icons.emoji_events_outlined,
                    label: 'Achievements & Quests',
                    subtitle: l10n.translate('badges_monthly_challenges'),
                    onTap: () => context.push('/achievements'),
                    theme: theme,
                  ),
                  const Divider(height: 1),
                  _ProfileNavTile(
                    icon: Icons.auto_awesome_outlined,
                    label: 'Year in Review',
                    subtitle: l10n.translate('annual_summary_stats'),
                    onTap: () => context.push('/year-in-review'),
                    theme: theme,
                  ),
                  const Divider(height: 1),
                  _ProfileNavTile(
                    icon: Icons.people_outline_rounded,
                    label: 'Community & People',
                    subtitle: l10n.translate('follow_cinephiles'),
                    onTap: () => context.push('/people'),
                    theme: theme,
                  ),
                  const Divider(height: 1),
                  _ProfileNavTile(
                    icon: Icons.settings_outlined,
                    label: 'App Settings',
                    subtitle: l10n.translate('appearance_language_privacy'),
                    onTap: () => context.push('/settings'),
                    theme: theme,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),

            // Profile Edit Form (if signed in)
            if (session != null) ...[
              Text(
                l10n.translate('edit_profile'),
                style: GoogleFonts.spaceGrotesk(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                  color: theme.colorScheme.onSurface,
                ),
              ),
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(16),
                decoration: _glassCard(theme, isDark),
                child: Form(
                  key: _formKey,
                  child: Column(
                    children: [
                      TextFormField(
                        controller: _displayNameController,
                        decoration: InputDecoration(
                          labelText: l10n.translate('display_name'),
                          isDense: true,
                        ),
                        validator: (value) {
                          if (value == null || value.trim().isEmpty) {
                            return l10n.translate('enter_display_name');
                          }
                          return null;
                        },
                      ),
                      const SizedBox(height: 12),
                      TextFormField(
                        controller: _bioController,
                        maxLines: 3,
                        decoration: InputDecoration(
                          labelText: l10n.translate('bio'),
                          hintText: l10n.translate('bio_hint'),
                          isDense: true,
                        ),
                      ),
                      const SizedBox(height: 12),
                      OutlinedButton.icon(
                        onPressed: () async {
                          final library = ref.read(watchlistControllerProvider);
                          final choices = <String, UserMediaItem?>{
                            for (final key in state.favorites)
                              if (key.startsWith('movie:') || key.startsWith('tv:')) key: null,
                            for (final item in [...library.watched, ...library.watchlist])
                              ProfileRepository.favoriteKey(item.mediaType, item.mediaId): item,
                          };
                          final selected = await chooseFeaturedPoster(context, choices, l10n);
                          if (mounted && selected != null) {
                            setState(() => _featuredMediaKey = selected.isEmpty ? null : selected);
                          }
                        },
                        icon: const Icon(Icons.local_movies_outlined),
                        label: Text(l10n.translate(_featuredMediaKey == null ? 'choose_profile_poster' : 'change_profile_poster')),
                      ),
                      const SizedBox(height: 12),
                      SwitchListTile.adaptive(
                        contentPadding: EdgeInsets.zero,
                        title: Text(
                          l10n.translate('public_profile'),
                          style: GoogleFonts.dmSans(
                            fontWeight: FontWeight.w600,
                            fontSize: 14,
                          ),
                        ),
                        subtitle: Text(
                          l10n.translate('discover_profile_lists'),
                          style: GoogleFonts.dmSans(
                            fontSize: 12,
                            color: theme.colorScheme.onSurface.withValues(
                              alpha: 0.72,
                            ),
                          ),
                        ),
                        value: _isPublic,
                        onChanged: (val) => setState(() => _isPublic = val),
                      ),
                      const SizedBox(height: 12),
                      SizedBox(
                        width: double.infinity,
                        child: FilledButton(
                          onPressed: _saving ? null : () async {
                            if (!_formKey.currentState!.validate()) return;
                            setState(() => _saving = true);
                            try {
                              await ref.read(profileControllerProvider.notifier).save(
                                displayName: _displayNameController.text.trim(),
                                bio: _bioController.text.trim(),
                                isPublic: _isPublic,
                                showWatchlist: _showWatchlist,
                                showStats: _showStats,
                                allowRecommendations: _allowRecommendations,
                                featuredMediaKey: _featuredMediaKey,
                              );
                              if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(content: Text(l10n.translate('profile_updated'))),
                              );
                            } catch (_) {
                              if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(content: Text(l10n.translate('profile_save_failed'))),
                              );
                            } finally {
                              if (mounted) setState(() => _saving = false);
                            }
                          },
                          child: Text(l10n.translate('save_changes')),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
            const SizedBox(height: 32),
          ],
        ),
      ),
    );
  }

  BoxDecoration _glassCard(ThemeData theme, bool isDark) =>
      screenroomPanelDecoration(theme);
}

class _StatCard extends StatelessWidget {
  const _StatCard({
    required this.label,
    required this.value,
    required this.icon,
    required this.theme,
    required this.isDark,
    required this.onTap,
  });

  final String label;
  final String value;
  final IconData icon;
  final ThemeData theme;
  final bool isDark;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return BouncyPressable(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 10),
        decoration: BoxDecoration(
          color: theme.cardTheme.color ?? theme.colorScheme.surface,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: theme.colorScheme.outlineVariant),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: isDark ? 0.20 : 0.04),
              blurRadius: 8,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Column(
          children: [
            Icon(icon, size: 20, color: theme.colorScheme.primary),
            const SizedBox(height: 6),
            Text(
              value,
              style: GoogleFonts.spaceGrotesk(
                fontSize: 17,
                fontWeight: FontWeight.w700,
                color: theme.colorScheme.onSurface,
              ),
            ),
            Text(
              label,
              style: GoogleFonts.dmSans(
                fontSize: 11,
                color: theme.colorScheme.onSurface.withValues(alpha: 0.72),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ProfileNavTile extends StatelessWidget {
  const _ProfileNavTile({
    required this.icon,
    required this.label,
    required this.subtitle,
    required this.onTap,
    required this.theme,
  });

  final IconData icon;
  final String label;
  final String subtitle;
  final VoidCallback onTap;
  final ThemeData theme;

  @override
  Widget build(BuildContext context) {
    return Material(
      type: MaterialType.transparency,
      child: ListTile(
        onTap: onTap,
        leading: Container(
          width: 36,
          height: 36,
          decoration: BoxDecoration(
            color: theme.colorScheme.secondary,
            borderRadius: BorderRadius.circular(10),
          ),
          child: Icon(icon, size: 18, color: theme.colorScheme.primary),
        ),
        title: Text(
          label,
          style: GoogleFonts.spaceGrotesk(
            fontSize: 14.5,
            fontWeight: FontWeight.w600,
            color: theme.colorScheme.onSurface,
          ),
        ),
        subtitle: Text(
          subtitle,
          style: GoogleFonts.dmSans(
            fontSize: 11.5,
            color: theme.colorScheme.onSurface.withValues(alpha: 0.72),
          ),
        ),
        trailing: Icon(
          Icons.chevron_right_rounded,
          size: 20,
          color: theme.colorScheme.onSurface.withValues(alpha: 0.4),
        ),
      ),
    );
  }
}
