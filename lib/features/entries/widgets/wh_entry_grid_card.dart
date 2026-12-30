import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:shimmer/shimmer.dart';
import '../../../core/api/api_endpoints.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/playback_time.dart';
import '../../../shared/widgets/wh_alert.dart';
import '../../search/repositories/search_repository.dart';
import 'platform_logo_badge.dart';

enum WHEntryCardMode {
  watching,
  history,
  watchlist,
  suggestion,
}

class WHEntryGridCard extends ConsumerWidget {
  final int tmdbId;
  final String title;
  final String? initialPosterPath;
  final String mediaType; // 'movie' or 'tv'
  final WHEntryCardMode mode;
  final double? rating; // User rating or TMDB vote_average
  final DateTime? watchedAt;
  final DateTime? startedAt;
  final DateTime? loggedAt;
  final DateTime? addedAt;
  final DateTime? suggestedAt;
  final String? suggestedByUsername;
  final String? suggestedByAvatarUrl;
  final String? suggestionComment;
  final int suggestionCommentCount;
  final String? watchLocation;
  final List<String> tags;
  final bool isPendingSync;
  final int? currentSeason;
  final int? currentEpisode;
  final int? progressSeconds;
  final int? totalRuntimeSeconds;
  final VoidCallback onTap;
  final VoidCallback? onUpdateProgress;
  final VoidCallback? onMoveToWatching;
  final void Function(String resolvedTitle)? onMoveToWatchingWithTitle;
  final VoidCallback? onMarkWatched;
  final void Function(String resolvedTitle)? onMarkWatchedWithTitle;
  final VoidCallback? onEdit;
  final VoidCallback? onDelete;
  final void Function(String resolvedTitle)? onDeleteWithTitle;
  final VoidCallback? onSuggestionDetails;

  const WHEntryGridCard({
    super.key,
    required this.tmdbId,
    required this.title,
    this.initialPosterPath,
    required this.mediaType,
    required this.mode,
    this.rating,
    this.watchedAt,
    this.startedAt,
    this.loggedAt,
    this.addedAt,
    this.suggestedAt,
    this.suggestedByUsername,
    this.suggestedByAvatarUrl,
    this.suggestionComment,
    this.suggestionCommentCount = 0,
    this.watchLocation,
    this.tags = const [],
    this.isPendingSync = false,
    this.currentSeason,
    this.currentEpisode,
    this.progressSeconds,
    this.totalRuntimeSeconds,
    required this.onTap,
    this.onUpdateProgress,
    this.onMoveToWatching,
    this.onMoveToWatchingWithTitle,
    this.onMarkWatched,
    this.onMarkWatchedWithTitle,
    this.onEdit,
    this.onDelete,
    this.onDeleteWithTitle,
    this.onSuggestionDetails,
  });

  /// Formats and truncates suggested-by usernames to 10 characters max followed by '...'.
  static String formatSuggestedBy(String raw) {
    if (raw.isEmpty) return raw;

    String text = raw.trim();
    String prefix = '';
    String suffix = '';

    if (text.startsWith('To: @')) {
      prefix = 'To: @';
      text = text.substring(5).trim();
    } else if (text.startsWith('To: ')) {
      prefix = 'To: @';
      text = text.substring(4).trim();
      if (text.startsWith('@')) {
        text = text.substring(1).trim();
      }
    } else if (text.startsWith('@')) {
      prefix = '@';
      text = text.substring(1).trim();
    } else {
      prefix = '@';
    }

    // Check for suffix like "(+2)" or " (+1)"
    final parenIndex = text.indexOf('(');
    if (parenIndex != -1) {
      suffix = ' ${text.substring(parenIndex).trim()}';
      text = text.substring(0, parenIndex).trim();
    }

    final truncatedUser = text.length > 10 ? '${text.substring(0, 10)}...' : text;
    return '$prefix$truncatedUser$suffix';
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isTv = mediaType.toLowerCase().contains('tv') || mediaType.toLowerCase().contains('episode');
    final normalizedType = isTv ? 'tv' : 'movie';
    final hasNoPoster = initialPosterPath == null || initialPosterPath!.isEmpty;
    final isUntitled = title.isEmpty ||
        title.toLowerCase() == 'untitled' ||
        title.toLowerCase() == 'this title' ||
        title.startsWith('Movie #') ||
        title.startsWith('Media #');
    final shouldFetch = (hasNoPoster || isUntitled) && tmdbId > 0;

    final detailsAsync = shouldFetch
        ? ref.watch(tmdbMediaDetailsProvider((tmdbId: tmdbId, mediaType: normalizedType)))
        : null;

    final tmdbPoster = (detailsAsync?.value?['poster_path'] as String?) ??
        (detailsAsync?.value?['backdrop_path'] as String?);
    final posterPath = (initialPosterPath != null && initialPosterPath!.isNotEmpty)
        ? initialPosterPath
        : tmdbPoster;

    final effectiveUserRating = (rating != null && rating! > 0) ? rating : null;
    final tmdbScore = (detailsAsync?.value?['vote_average'] as num?)?.toDouble();
    final displayRating = effectiveUserRating ?? (tmdbScore != null && tmdbScore > 0 ? tmdbScore : null);
    final releaseDate = (detailsAsync?.value?['release_date'] as String?) ??
        (detailsAsync?.value?['first_air_date'] as String?);
    final year = releaseDate != null && releaseDate.length >= 4 ? releaseDate.substring(0, 4) : null;

    final tmdbTitle = (detailsAsync?.value?['title'] as String?) ??
        (detailsAsync?.value?['name'] as String?) ??
        (detailsAsync?.value?['original_title'] as String?) ??
        (detailsAsync?.value?['original_name'] as String?);

    final displayTitle = (!isUntitled && title.trim().isNotEmpty)
        ? title
        : (tmdbTitle ?? (detailsAsync != null && detailsAsync.isLoading ? '' : (title.isNotEmpty ? title : 'Untitled')));
    final posterUrl = ApiEndpoints.tmdbPoster(posterPath);

    return GestureDetector(
      onTap: onTap,
      child: Container(
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: AppColors.border),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.15),
              blurRadius: 8,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // ── Poster Banner Container (Top ~75%) ──────────────────────────
            Expanded(
              child: Stack(
                children: [
                  Positioned.fill(
                    child: posterUrl.isNotEmpty
                        ? CachedNetworkImage(
                            imageUrl: posterUrl,
                            memCacheWidth: 400,
                            maxWidthDiskCache: 400,
                            fit: BoxFit.cover,
                            placeholder: (context, url) => Shimmer.fromColors(
                              baseColor: AppColors.surfaceElevated,
                              highlightColor: AppColors.surfaceHighest,
                              child: Container(color: AppColors.surfaceElevated),
                            ),
                            errorWidget: (context, url, error) => Container(
                              color: AppColors.surfaceElevated,
                              child: const Center(
                                child: Icon(Icons.movie_outlined, color: AppColors.textMuted, size: 36),
                              ),
                            ),
                          )
                        : (detailsAsync != null && detailsAsync.isLoading)
                            ? Shimmer.fromColors(
                                baseColor: AppColors.surfaceElevated,
                                highlightColor: AppColors.surfaceHighest,
                                child: Container(color: AppColors.surfaceElevated),
                              )
                            : Container(
                                color: AppColors.surfaceElevated,
                                child: const Center(
                                  child: Icon(Icons.movie_outlined, color: AppColors.textMuted, size: 36),
                                ),
                              ),
                  ),

                  // Dark gradient overlay for text readability
                  Positioned.fill(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          stops: const [0.4, 1.0],
                          colors: [
                            Colors.transparent,
                            Colors.black.withValues(alpha: 0.88),
                          ],
                        ),
                      ),
                    ),
                  ),

                  // Top-Left Category Badge (🎬 Movie / 📺 TV) & Episode Progress Badge
                  Positioned(
                    top: 8,
                    left: 8,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                          decoration: BoxDecoration(
                            color: Colors.black.withValues(alpha: 0.75),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: AppColors.primary.withValues(alpha: 0.4)),
                          ),
                          child: Text(
                            normalizedType == 'tv' ? 'TV' : 'MOVIE',
                            style: const TextStyle(
                              fontFamily: 'Inter',
                              fontSize: 10,
                              fontWeight: FontWeight.w700,
                              color: AppColors.primary,
                            ),
                          ),
                        ),
                        if (currentSeason != null) ...[
                          const SizedBox(width: 4),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                            decoration: BoxDecoration(
                              color: AppColors.primary,
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Text(
                              (mode == WHEntryCardMode.watching && currentEpisode != null)
                                  ? 'S$currentSeason • E$currentEpisode'
                                  : 'Season $currentSeason',
                              style: const TextStyle(
                                fontFamily: 'Inter',
                                fontSize: 9.5,
                                fontWeight: FontWeight.w800,
                                color: AppColors.textPrimary,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),

                  // Pending Sync Badge
                  if (isPendingSync)
                    Positioned(
                      top: 32,
                      left: 8,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2.5),
                        decoration: BoxDecoration(
                          color: const Color(0xFFD97706),
                          borderRadius: BorderRadius.circular(10),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withValues(alpha: 0.4),
                              blurRadius: 4,
                            ),
                          ],
                        ),
                        child: const Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.sync_rounded, color: Colors.white, size: 10),
                            SizedBox(width: 3),
                            Text(
                              'Pending Sync',
                              style: TextStyle(
                                fontFamily: 'Inter',
                                fontSize: 9,
                                fontWeight: FontWeight.bold,
                                color: Colors.white,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),

                  // Top-Right Badge: Mode-Dependent (Watching, Rating, or Suggested By)
                  if (mode == WHEntryCardMode.watching)
                    Positioned(
                      top: 8,
                      right: 8,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                        decoration: BoxDecoration(
                          color: AppColors.info.withValues(alpha: 0.9),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: const Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.visibility, color: Colors.white, size: 11),
                            SizedBox(width: 3),
                            Text(
                              'Watching',
                              style: TextStyle(
                                fontFamily: 'Inter',
                                fontSize: 10,
                                fontWeight: FontWeight.bold,
                                color: Colors.white,
                              ),
                            ),
                          ],
                        ),
                      ),
                    )
                  else if (suggestedByUsername != null && suggestedByUsername!.isNotEmpty)
                    Positioned(
                      top: 8,
                      right: 8,
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: onSuggestionDetails,
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                          decoration: BoxDecoration(
                            color: Colors.black.withValues(alpha: 0.8),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: Colors.white.withValues(alpha: 0.15)),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if (suggestedByAvatarUrl != null && suggestedByAvatarUrl!.isNotEmpty) ...[
                                CircleAvatar(
                                  radius: 6,
                                  backgroundColor: Colors.amber,
                                  backgroundImage: NetworkImage(suggestedByAvatarUrl!),
                                ),
                                const SizedBox(width: 4),
                              ] else
                                const Text('💡 ', style: TextStyle(fontSize: 8)),
                              ConstrainedBox(
                                constraints: const BoxConstraints(maxWidth: 105),
                                child: Text(
                                  formatSuggestedBy(suggestedByUsername!),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontFamily: 'Inter',
                                    fontSize: 9,
                                    fontWeight: FontWeight.w700,
                                    color: Colors.amber,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    )
                  else if (displayRating != null)
                    Positioned(
                      top: 8,
                      right: 8,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.8),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: AppColors.primary.withValues(alpha: 0.5)),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(Icons.star_rounded, color: AppColors.primary, size: 12),
                            const SizedBox(width: 3),
                            Text(
                              displayRating.toStringAsFixed(1),
                              style: const TextStyle(
                                fontFamily: 'Inter',
                                fontSize: 10,
                                fontWeight: FontWeight.w800,
                                color: Colors.white,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),

                  // Bottom Title & Tags / Year Overlay
                  Positioned(
                    bottom: 8,
                    left: 8,
                    right: 8,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (displayTitle.isEmpty && detailsAsync != null && detailsAsync.isLoading)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 4),
                            child: Shimmer.fromColors(
                              baseColor: Colors.white.withValues(alpha: 0.25),
                              highlightColor: Colors.white.withValues(alpha: 0.5),
                              child: Container(
                                height: 13,
                                width: 110,
                                decoration: BoxDecoration(
                                  color: Colors.white,
                                  borderRadius: BorderRadius.circular(4),
                                ),
                              ),
                            ),
                          )
                        else
                          Text(
                            displayTitle.isNotEmpty ? displayTitle : (title.isNotEmpty ? title : 'Untitled'),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontFamily: 'Inter',
                              fontSize: 13,
                              fontWeight: FontWeight.w800,
                              color: Colors.white,
                              shadows: [
                                Shadow(offset: Offset(0, 1), blurRadius: 4, color: Colors.black),
                              ],
                            ),
                          ),
                        if (mode == WHEntryCardMode.suggestion &&
                            suggestionComment != null &&
                            suggestionComment!.trim().isNotEmpty) ...[
                          const SizedBox(height: 3),
                          GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onTap: onSuggestionDetails ?? () {
                              final sender = (suggestedByUsername != null && suggestedByUsername!.isNotEmpty)
                                  ? (suggestedByUsername!.startsWith('To: ') || suggestedByUsername!.startsWith('@')
                                      ? suggestedByUsername!
                                      : '@$suggestedByUsername')
                                  : 'Friend';
                              final alertTitle = (suggestedByUsername != null && suggestedByUsername!.startsWith('To: '))
                                  ? 'Note $sender'
                                  : 'Suggestion from $sender';
                              WHAlert.alert(
                                context,
                                title: alertTitle,
                                message: '"${suggestionComment!.trim()}"',
                                icon: Icons.lightbulb_outline_rounded,
                              );
                            },
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                              decoration: BoxDecoration(
                                color: Colors.black.withValues(alpha: 0.8),
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(color: Colors.amber.withValues(alpha: 0.4), width: 0.8),
                              ),
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Text(
                                    '“',
                                    style: TextStyle(
                                      fontFamily: 'Inter',
                                      fontSize: 11,
                                      fontWeight: FontWeight.w900,
                                      color: Colors.amber,
                                      height: 1.0,
                                    ),
                                  ),
                                  const SizedBox(width: 3),
                                  Expanded(
                                    child: Text(
                                      suggestionComment!.trim(),
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        fontFamily: 'Inter',
                                        fontSize: 9.5,
                                        fontStyle: FontStyle.italic,
                                        fontWeight: FontWeight.w500,
                                        color: Colors.white,
                                        height: 1.2,
                                      ),
                                    ),
                                  ),
                                  if (suggestionCommentCount > 1) ...[
                                    const SizedBox(width: 3),
                                    Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                                      decoration: BoxDecoration(
                                        color: Colors.amber.withValues(alpha: 0.25),
                                        borderRadius: BorderRadius.circular(4),
                                      ),
                                      child: Text(
                                        '+${suggestionCommentCount - 1}',
                                        style: const TextStyle(
                                          fontFamily: 'Inter',
                                          fontSize: 8,
                                          fontWeight: FontWeight.w800,
                                          color: Colors.amber,
                                        ),
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                          ),
                        ],
                        if (tags.isNotEmpty) ...[
                          const SizedBox(height: 3),
                          Text(
                            tags.take(2).map((t) => '#$t').join(' '),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontFamily: 'Inter',
                              fontSize: 10,
                              fontWeight: FontWeight.w600,
                              color: AppColors.primary,
                            ),
                          ),
                        ] else if (year != null) ...[
                          const SizedBox(height: 3),
                          Text(
                            year,
                            style: const TextStyle(
                              fontFamily: 'Inter',
                              fontSize: 10,
                              fontWeight: FontWeight.w600,
                              color: AppColors.textMuted,
                            ),
                          ),
                        ],
                        if (mode == WHEntryCardMode.watching &&
                            ((progressSeconds != null && progressSeconds! > 0) ||
                                onUpdateProgress != null)) ...[
                          const SizedBox(height: 5),
                          GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onTap: onUpdateProgress,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2.5),
                                  decoration: BoxDecoration(
                                    color: (progressSeconds != null && progressSeconds! > 0)
                                        ? AppColors.primary
                                        : Colors.black.withValues(alpha: 0.65),
                                    borderRadius: BorderRadius.circular(7),
                                    border: (progressSeconds != null && progressSeconds! > 0)
                                        ? null
                                        : Border.all(
                                            color: AppColors.primary.withValues(alpha: 0.55),
                                            width: 0.8,
                                          ),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(
                                        Icons.timer_outlined,
                                        size: 11,
                                        color: (progressSeconds != null && progressSeconds! > 0)
                                            ? Colors.black
                                            : AppColors.primary,
                                      ),
                                      const SizedBox(width: 3),
                                      Text(
                                        (progressSeconds != null && progressSeconds! > 0)
                                            ? 'Left at ${formatPlaybackTimestamp(progressSeconds)}'
                                            : 'Save Time',
                                        style: TextStyle(
                                          fontFamily: 'Inter',
                                          fontSize: 9.5,
                                          fontWeight: FontWeight.w800,
                                          color: (progressSeconds != null && progressSeconds! > 0)
                                              ? Colors.black
                                              : Colors.white,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                if (computePlaybackRatio(progressSeconds, totalRuntimeSeconds) != null) ...[
                                  const SizedBox(height: 3),
                                  ClipRRect(
                                    borderRadius: BorderRadius.circular(3),
                                    child: LinearProgressIndicator(
                                      value: computePlaybackRatio(progressSeconds, totalRuntimeSeconds)!,
                                      backgroundColor: Colors.white.withValues(alpha: 0.25),
                                      valueColor: const AlwaysStoppedAnimation<Color>(AppColors.primary),
                                      minHeight: 3,
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),

            // ── Action & Metadata Footer (Bottom ~25%) ──────────────────────
            Builder(
              builder: (context) {
                final DateTime? effectiveDate;
                final IconData modeIcon;
                final Color modeIconColor;

                switch (mode) {
                  case WHEntryCardMode.watching:
                    effectiveDate = startedAt ?? watchedAt;
                    modeIcon = Icons.play_circle_outline_rounded;
                    modeIconColor = AppColors.textSecondary;
                    break;
                  case WHEntryCardMode.watchlist:
                    effectiveDate = addedAt ?? watchedAt;
                    modeIcon = Icons.bookmark_added_rounded;
                    modeIconColor = AppColors.textSecondary;
                    break;
                  case WHEntryCardMode.suggestion:
                    effectiveDate = suggestedAt ?? watchedAt;
                    modeIcon = Icons.lightbulb_outline_rounded;
                    modeIconColor = AppColors.textSecondary;
                    break;
                  case WHEntryCardMode.history:
                    effectiveDate = watchedAt ?? startedAt;
                    modeIcon = Icons.calendar_today_outlined;
                    modeIconColor = AppColors.textSecondary;
                    break;
                }

                final dateText = switch (mode) {
                  WHEntryCardMode.history => watchedAt != null
                      ? DateFormat('MMM d, yyyy').format(watchedAt!)
                      : 'Date not set',
                  WHEntryCardMode.watching => startedAt != null
                      ? DateFormat('MMM d, yyyy').format(startedAt!)
                      : 'Currently Watching',
                  _ => effectiveDate != null
                      ? DateFormat('MMM d, yyyy').format(effectiveDate)
                      : (year ?? 'Watched'),
                };

                final showLoggedLine = (mode == WHEntryCardMode.history || mode == WHEntryCardMode.watching) &&
                    loggedAt != null;

                return Padding(
                  padding: const EdgeInsets.only(left: 10, right: 4, top: 4, bottom: 4),
                  child: Row(
                    children: [
                      // Left info: Watch/start date + location pill, plus compact logged timestamp
                      Expanded(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  modeIcon,
                                  size: 12,
                                  color: modeIconColor,
                                ),
                                const SizedBox(width: 4),
                                Flexible(
                                  child: Text(
                                    dateText,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontFamily: 'Inter',
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w600,
                                      color: AppColors.textPrimary,
                                    ),
                                  ),
                                ),
                                if (watchLocation != null && watchLocation!.trim().isNotEmpty) ...[
                                  const SizedBox(width: 5),
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1.5),
                                    decoration: BoxDecoration(
                                      color: AppColors.primary.withValues(alpha: 0.15),
                                      borderRadius: BorderRadius.circular(6),
                                    ),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        PlatformBrandLogo(
                                          platform: watchLocation!.trim(),
                                          size: 11,
                                        ),
                                        const SizedBox(width: 3),
                                        ConstrainedBox(
                                          constraints: const BoxConstraints(maxWidth: 55),
                                          child: Text(
                                            watchLocation!.trim(),
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: const TextStyle(
                                              fontFamily: 'Inter',
                                              fontSize: 9,
                                              fontWeight: FontWeight.w800,
                                              color: Color(0xFF2D2926),
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ],
                            ),
                            if (showLoggedLine) ...[
                              const SizedBox(height: 1.5),
                              Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Icon(Icons.schedule_rounded, size: 10.5, color: AppColors.textMuted),
                                  const SizedBox(width: 4),
                                  Flexible(
                                    child: Text(
                                      'Logged ${DateFormat('MMM d · h:mm a').format(loggedAt!)}',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        fontFamily: 'Inter',
                                        fontSize: 10,
                                        fontWeight: FontWeight.w500,
                                        color: AppColors.textMuted,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ],
                        ),
                      ),

                      // Three-Dots Context Menu Button
                      if (onSuggestionDetails != null ||
                          onUpdateProgress != null ||
                          onMoveToWatching != null ||
                          onMoveToWatchingWithTitle != null ||
                          onMarkWatched != null ||
                          onMarkWatchedWithTitle != null ||
                          onEdit != null ||
                          onDelete != null ||
                          onDeleteWithTitle != null)
                        PopupMenuButton<String>(
                          padding: EdgeInsets.zero,
                          constraints: const BoxConstraints(minWidth: 160),
                          icon: const Icon(Icons.more_vert_rounded, color: AppColors.textSecondary, size: 20),
                          color: AppColors.surfaceElevated,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                            side: const BorderSide(color: AppColors.border),
                          ),
                          itemBuilder: (_) => [
                            if (onSuggestionDetails != null)
                              const PopupMenuItem(
                                value: 'details',
                                child: Row(
                                  children: [
                                    Icon(Icons.info_outline_rounded, size: 18, color: AppColors.primary),
                                    SizedBox(width: 10),
                                    Text('Suggestion Details', style: TextStyle(fontSize: 13, color: AppColors.textPrimary)),
                                  ],
                                ),
                              ),
                            if (onMoveToWatching != null || onMoveToWatchingWithTitle != null)
                              const PopupMenuItem(
                                value: 'watching',
                                child: Row(
                                  children: [
                                    Icon(Icons.play_arrow_rounded, size: 18, color: AppColors.info),
                                    SizedBox(width: 10),
                                    Text('Log as Watching', style: TextStyle(fontSize: 13, color: AppColors.textPrimary)),
                                  ],
                                ),
                              ),
                            if (onMarkWatched != null || onMarkWatchedWithTitle != null)
                              const PopupMenuItem(
                                value: 'mark_watched',
                                child: Row(
                                  children: [
                                    Icon(Icons.check_circle_outline_rounded, size: 18, color: Colors.greenAccent),
                                    SizedBox(width: 10),
                                    Text('Mark as Watched', style: TextStyle(fontSize: 13, color: AppColors.textPrimary)),
                                  ],
                                ),
                              ),
                            if (mode == WHEntryCardMode.watching && onUpdateProgress != null)
                              PopupMenuItem(
                                value: 'progress',
                                child: Row(
                                  children: [
                                    const Icon(Icons.timer_outlined, size: 18, color: AppColors.primaryDark),
                                    const SizedBox(width: 10),
                                    Text(
                                      (progressSeconds != null && progressSeconds! > 0)
                                          ? 'Update Left Off Time'
                                          : 'Where I Left Off',
                                      style: const TextStyle(fontSize: 13, color: AppColors.textPrimary),
                                    ),
                                  ],
                                ),
                              ),
                            if (onEdit != null)
                              const PopupMenuItem(
                                value: 'edit',
                                child: Row(
                                  children: [
                                    Icon(Icons.edit_outlined, size: 18, color: AppColors.textSecondary),
                                    SizedBox(width: 10),
                                    Text('Edit Entry', style: TextStyle(fontSize: 13, color: AppColors.textPrimary)),
                                  ],
                                ),
                              ),
                            if (onDelete != null || onDeleteWithTitle != null)
                              PopupMenuItem(
                                value: 'delete',
                                child: Row(
                                  children: [
                                    const Icon(Icons.delete_outline_rounded, size: 18, color: AppColors.error),
                                    const SizedBox(width: 10),
                                    Text(
                                      mode == WHEntryCardMode.watchlist
                                          ? 'Remove'
                                          : mode == WHEntryCardMode.suggestion
                                              ? 'Delete Suggestion'
                                              : 'Delete Entry',
                                      style: const TextStyle(fontSize: 13, color: AppColors.error),
                                    ),
                                  ],
                                ),
                              ),
                          ],
                          onSelected: (value) {
                            if (value == 'details') {
                              onSuggestionDetails?.call();
                              return;
                            }
                            final resolved = displayTitle.isNotEmpty && displayTitle != 'Untitled'
                                ? displayTitle
                                : ((tmdbTitle != null && tmdbTitle.isNotEmpty && tmdbTitle != 'Untitled') ? tmdbTitle : title);
                            if (value == 'watching') {
                              if (onMoveToWatchingWithTitle != null) {
                                onMoveToWatchingWithTitle!(resolved);
                              } else {
                                onMoveToWatching?.call();
                              }
                            }
                            if (value == 'mark_watched') {
                              if (onMarkWatchedWithTitle != null) {
                                onMarkWatchedWithTitle!(resolved);
                              } else {
                                onMarkWatched?.call();
                              }
                            }
                            if (value == 'progress') onUpdateProgress?.call();
                            if (value == 'edit') onEdit?.call();
                            if (value == 'delete') {
                              if (onDeleteWithTitle != null) {
                                onDeleteWithTitle!(resolved);
                              } else {
                                onDelete?.call();
                              }
                            }
                          },
                        ),
                    ],
                  ),
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}
