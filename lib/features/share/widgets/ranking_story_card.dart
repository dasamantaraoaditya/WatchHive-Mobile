import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:qr_flutter/qr_flutter.dart';
import '../../../core/api/api_endpoints.dart';
import '../../../core/config/web_urls.dart';
import '../../../core/theme/app_colors.dart';
import '../../../shared/widgets/wh_brand_logo.dart';
import '../../rankings/models/ranking_stack.dart';

/// Visual card layout options when sharing a Ranking Stack to Instagram Stories.
enum RankingShareStyle {
  leaderboard,
  collage,
}

/// Splits items into balanced visual rows (1..3 rows) for the 9:16 Poster Collage layout.
List<List<T>> computeRankingCollageRows<T>(List<T> items) {
  final count = items.length;
  if (count == 0) return const [];
  if (count == 1) return [items];
  if (count == 2) return [items];
  if (count == 3) {
    return [
      [items[0]],
      [items[1], items[2]],
    ];
  }
  if (count == 4) {
    return [
      [items[0], items[1]],
      [items[2], items[3]],
    ];
  }
  if (count == 5) {
    return [
      [items[0], items[1]],
      [items[2], items[3], items[4]],
    ];
  }
  if (count == 6) {
    return [
      items.sublist(0, 3),
      items.sublist(3, 6),
    ];
  }
  if (count == 7) {
    return [
      items.sublist(0, 2),
      items.sublist(2, 5),
      items.sublist(5, 7),
    ];
  }
  if (count == 8) {
    return [
      items.sublist(0, 3),
      items.sublist(3, 6),
      items.sublist(6, 8),
    ];
  }
  if (count == 9) {
    return [
      items.sublist(0, 3),
      items.sublist(3, 6),
      items.sublist(6, 9),
    ];
  }
  // Up to 10 items: podium top duo + two 4-poster rows
  final capped = items.take(10).toList();
  return [
    capped.sublist(0, 2),
    capped.sublist(2, 6),
    capped.sublist(6, capped.length),
  ];
}

/// Formats a numbered leaderboard text summary suitable for captions & messaging apps.
String buildRankingLeaderboardShareText({
  required String stackName,
  required List<RankedItem> items,
  required String shareUrl,
  String? ownerDisplayName,
  String? ownerUsername,
}) {
  final rawAuthor = (ownerDisplayName != null && ownerDisplayName.trim().isNotEmpty)
      ? ownerDisplayName.trim()
      : (ownerUsername != null && ownerUsername.trim().isNotEmpty ? ownerUsername.trim() : '');
  final header = rawAuthor.isNotEmpty
      ? '🏆 $rawAuthor\'s "$stackName" Rankings on WatchersHive 🐝'
      : '🏆 My "$stackName" Rankings on WatchersHive 🐝';

  const medals = ['🥇', '🥈', '🥉'];
  final topItems = items.take(10).toList();
  final lines = <String>[];
  for (var i = 0; i < topItems.length; i++) {
    final item = topItems[i];
    final prefix = i < 3 ? medals[i] : '#${i + 1}';
    final rating = (item.localRating != null && item.localRating! > 0)
        ? item.localRating
        : (item.voteAverage != null && item.voteAverage! > 0 ? item.voteAverage : null);
    final ratingPart = rating != null ? ' (★ ${rating.toStringAsFixed(1)})' : '';
    final yearPart = item.year.isNotEmpty ? ' (${item.year})' : '';
    final title = (item.title != null && item.title!.trim().isNotEmpty)
        ? item.title!.trim()
        : 'Media #${item.tmdbId}';
    lines.add('$prefix #${i + 1} $title$yearPart$ratingPart');
  }

  return [header, '', ...lines, '', 'View full stack: $shareUrl'].join('\n');
}

/// Presentation-ready 9:16 Instagram Story card for a WatchersHive Ranking Stack.
/// Supports both a numbered Leaderboard view and a curated Poster Collage view,
/// strictly adhering to the Warm Honey & Cream palette, Golden Contrast Rule,
/// and Instagram Stories Safe Zones.
class RankingStoryCard extends StatelessWidget {
  final RankingStack stack;
  final List<RankedItem> items;
  final RankingShareStyle style;
  final String? ownerDisplayName;
  final String? ownerUsername;
  final String? ownerAvatarUrl;

  const RankingStoryCard({
    super.key,
    required this.stack,
    required this.items,
    this.style = RankingShareStyle.leaderboard,
    this.ownerDisplayName,
    this.ownerUsername,
    this.ownerAvatarUrl,
  });

  String get _shareUrl {
    if (stack.userId.isNotEmpty) {
      return WebUrls.userRankings(stack.userId, stackId: stack.id);
    }
    return WebUrls.rankingStack(stack.id);
  }

  String? get _backdropUrl {
    final first = items.firstOrNull;
    if (first == null) return null;
    final path = first.backdropPath ?? first.posterPath;
    if (path == null || path.trim().isEmpty) return null;
    return ApiEndpoints.tmdbBackdrop(path);
  }

  String get _handleLabel {
    if (ownerUsername != null && ownerUsername!.trim().isNotEmpty) {
      return '@${ownerUsername!.trim()}';
    }
    if (ownerDisplayName != null && ownerDisplayName!.trim().isNotEmpty) {
      return ownerDisplayName!.trim();
    }
    return 'WatchersHive';
  }

  @override
  Widget build(BuildContext context) {
    final topItems = items.take(10).toList();
    final backdropUrl = _backdropUrl;

    return AspectRatio(
      aspectRatio: 9 / 16,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final cardHeight = constraints.maxHeight.isFinite ? constraints.maxHeight : 640.0;

          // Instagram Story Safe Zones:
          // Clear Instagram's top story bar/profile header (~14.5%) and bottom reply bar (~11.5%)
          final topSafeMargin = cardHeight * 0.145;
          final bottomSafeMargin = cardHeight * 0.115;

          return Container(
            decoration: BoxDecoration(
              color: AppColors.background,
              borderRadius: BorderRadius.circular(24),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.15),
                  blurRadius: 28,
                  offset: const Offset(0, 10),
                ),
                BoxShadow(
                  color: AppColors.primary.withValues(alpha: 0.18),
                  blurRadius: 18,
                  spreadRadius: 1,
                ),
              ],
            ),
            clipBehavior: Clip.antiAlias,
            child: Stack(
              fit: StackFit.expand,
              children: [
                // Blurred #1 pick wash over Warm Honey & Cream canvas
                if (backdropUrl != null) ...[
                  Positioned.fill(
                    child: CachedNetworkImage(
                      imageUrl: backdropUrl,
                      fit: BoxFit.cover,
                      fadeInDuration: Duration.zero,
                      fadeOutDuration: Duration.zero,
                      errorWidget: (_, __, ___) => const SizedBox.shrink(),
                    ),
                  ),
                  Positioned.fill(
                    child: BackdropFilter(
                      filter: ui.ImageFilter.blur(sigmaX: 24, sigmaY: 24),
                      child: Container(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            colors: [
                              const Color(0xFFFFFDF8).withValues(alpha: 0.90),
                              const Color(0xFFFFF9F0).withValues(alpha: 0.94),
                              const Color(0xFFFFF4E0).withValues(alpha: 0.97),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ] else
                  Container(
                    decoration: const BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          Color(0xFFFFFDF7),
                          Color(0xFFFFF9F0),
                          Color(0xFFFFF3DE),
                        ],
                      ),
                    ),
                  ),

                // Ambient honey glow orbs
                Positioned(
                  top: -56,
                  right: -56,
                  child: Container(
                    width: 210,
                    height: 210,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: AppColors.primary.withValues(alpha: 0.22),
                    ),
                  ),
                ),
                Positioned(
                  bottom: -76,
                  left: -76,
                  child: Container(
                    width: 230,
                    height: 230,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: AppColors.primaryLight.withValues(alpha: 0.18),
                    ),
                  ),
                ),

                // Main content strictly inside Instagram Story safe margins
                Padding(
                  padding: EdgeInsets.fromLTRB(16, topSafeMargin, 16, bottomSafeMargin),
                  child: Column(
                    children: [
                      _buildTopCapsule(),
                      const SizedBox(height: 8),
                      _buildStackHeading(topItems.length),
                      const SizedBox(height: 8),

                      // Center Leaderboard or Collage
                      Expanded(
                        child: topItems.isEmpty
                            ? _buildEmptyBody()
                            : (style == RankingShareStyle.leaderboard
                                ? _buildLeaderboardBody(topItems)
                                : _buildCollageBody(topItems)),
                      ),

                      const SizedBox(height: 8),
                      _buildBottomDiscoveryCard(),
                    ],
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _buildTopCapsule() {
    final pillLabel = style == RankingShareStyle.collage
        ? '🎞️ TOP PICKS COLLAGE'
        : '🏆 TOP RANKINGS';

    return Center(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.96),
          borderRadius: BorderRadius.circular(22),
          border: Border.all(
            color: AppColors.primary.withValues(alpha: 0.5),
            width: 1.2,
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.05),
              blurRadius: 8,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: const Color(0xFFFFF3D6),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: const Color(0xFFE59700), width: 1),
              ),
              child: Text(
                pillLabel,
                style: const TextStyle(
                  fontFamily: 'Inter',
                  fontSize: 8.5,
                  fontWeight: FontWeight.w900,
                  letterSpacing: 0.5,
                  color: Color(0xFF995700),
                ),
              ),
            ),
            const SizedBox(width: 7),
            Container(
              width: 3.5,
              height: 3.5,
              decoration: const BoxDecoration(
                shape: BoxShape.circle,
                color: AppColors.textMuted,
              ),
            ),
            const SizedBox(width: 7),
            if (ownerAvatarUrl != null && ownerAvatarUrl!.trim().isNotEmpty) ...[
              CircleAvatar(
                radius: 7,
                backgroundImage: CachedNetworkImageProvider(
                  ApiEndpoints.resolveAvatarUrl(ownerAvatarUrl),
                ),
                backgroundColor: AppColors.surface,
              ),
              const SizedBox(width: 4),
            ],
            Flexible(
              child: Text(
                _handleLabel,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontFamily: 'Inter',
                  fontSize: 10,
                  fontWeight: FontWeight.w800,
                  color: AppColors.textPrimary,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildStackHeading(int count) {
    final subtitle = (stack.description != null && stack.description!.trim().isNotEmpty)
        ? stack.description!.trim()
        : 'TOP $count ${count == 1 ? 'PICK' : 'PICKS'} • CURATED LEADERBOARD';

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          stack.name,
          textAlign: TextAlign.center,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
            fontFamily: 'Inter',
            fontSize: 19,
            fontWeight: FontWeight.w900,
            color: AppColors.textPrimary,
            letterSpacing: -0.4,
            height: 1.15,
          ),
        ),
        const SizedBox(height: 3),
        Text(
          subtitle,
          textAlign: TextAlign.center,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
            fontFamily: 'Inter',
            fontSize: 9.5,
            fontWeight: FontWeight.w700,
            color: AppColors.textMuted,
            letterSpacing: 0.4,
          ),
        ),
      ],
    );
  }

  Widget _buildEmptyBody() {
    return Center(
      child: Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: AppColors.border),
        ),
        child: const Text(
          'Add titles to this stack to generate your leaderboard.',
          textAlign: TextAlign.center,
          style: TextStyle(
            fontFamily: 'Inter',
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: AppColors.textMuted,
          ),
        ),
      ),
    );
  }

  Widget _buildLeaderboardBody(List<RankedItem> topItems) {
    final count = topItems.length;
    final compact = count > 6;
    final ultraCompact = count >= 8;

    return Column(
      mainAxisAlignment: count <= 5 ? MainAxisAlignment.center : MainAxisAlignment.spaceBetween,
      children: List.generate(count, (idx) {
        final item = topItems[idx];
        final rank = idx + 1;
        final isLast = idx == count - 1;
        return Expanded(
          child: Padding(
            padding: EdgeInsets.only(bottom: isLast ? 0 : (ultraCompact ? 3.0 : compact ? 4.0 : 7.0)),
            child: _buildLeaderboardRow(
              item: item,
              rank: rank,
              compact: compact,
              ultraCompact: ultraCompact,
            ),
          ),
        );
      }),
    );
  }

  Widget _buildLeaderboardRow({
    required RankedItem item,
    required int rank,
    required bool compact,
    required bool ultraCompact,
  }) {
    final badge = _rankColors(rank);
    final rating = (item.localRating != null && item.localRating! > 0)
        ? item.localRating
        : (item.voteAverage != null && item.voteAverage! > 0 ? item.voteAverage : null);
    final posterUrl = (item.posterPath != null && item.posterPath!.isNotEmpty)
        ? ApiEndpoints.tmdbPoster(item.posterPath!)
        : null;

    final rowPadV = ultraCompact ? 2.0 : compact ? 4.0 : 6.0;
    final posterW = ultraCompact ? 16.0 : compact ? 20.0 : 28.0;
    final posterH = ultraCompact ? 22.0 : compact ? 28.0 : 41.0;
    final badgeSize = ultraCompact ? 18.0 : compact ? 21.0 : 26.0;

    return Container(
      padding: EdgeInsets.symmetric(horizontal: 8, vertical: rowPadV),
      decoration: BoxDecoration(
        color: rank == 1 ? const Color(0xFFFFFBEB) : Colors.white.withValues(alpha: 0.96),
        borderRadius: BorderRadius.circular(ultraCompact ? 10 : 12),
        border: Border.all(
          color: rank == 1
              ? AppColors.primary
              : (rank <= 3 ? AppColors.primary.withValues(alpha: 0.45) : AppColors.border),
          width: rank == 1 ? 1.4 : 1.0,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 6,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Row(
        children: [
          // Rank Badge (#1 Gold, #2 Silver, #3 Bronze, #4..#10 Clean)
          Container(
            width: badgeSize,
            height: badgeSize,
            decoration: BoxDecoration(
              color: badge.bg,
              borderRadius: BorderRadius.circular(7),
              border: Border.all(color: badge.border, width: 1),
            ),
            child: Center(
              child: Text(
                '#$rank',
                style: TextStyle(
                  fontFamily: 'Inter',
                  fontSize: ultraCompact ? 8.5 : 9.5,
                  fontWeight: FontWeight.w900,
                  color: badge.fg,
                ),
              ),
            ),
          ),
          const SizedBox(width: 7),

          // Poster Thumbnail
          ClipRRect(
            borderRadius: BorderRadius.circular(5),
            child: posterUrl != null
                ? CachedNetworkImage(
                    imageUrl: posterUrl,
                    width: posterW,
                    height: posterH,
                    fit: BoxFit.cover,
                    fadeInDuration: Duration.zero,
                    fadeOutDuration: Duration.zero,
                    errorWidget: (_, __, ___) => _posterFallback(posterW, posterH),
                  )
                : _posterFallback(posterW, posterH),
          ),
          const SizedBox(width: 8),

          // Title + Metadata
          Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${item.title ?? 'Media #${item.tmdbId}'}${badge.emoji.isNotEmpty ? ' ${badge.emoji}' : ''}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontFamily: 'Inter',
                    fontSize: ultraCompact ? 10 : compact ? 10.5 : 12,
                    fontWeight: FontWeight.w800,
                    color: AppColors.textPrimary,
                    height: 1.15,
                  ),
                ),
                if (!ultraCompact) ...[
                  const SizedBox(height: 1),
                  Text(
                    [
                      item.mediaType == 'tv' ? 'SERIES' : 'MOVIE',
                      if (item.year.isNotEmpty) item.year,
                    ].join(' • '),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontFamily: 'Inter',
                      fontSize: 8,
                      fontWeight: FontWeight.w700,
                      color: AppColors.textMuted,
                    ),
                  ),
                ],
              ],
            ),
          ),

          // Rating Chip
          if (rating != null) ...[
            const SizedBox(width: 6),
            Container(
              padding: EdgeInsets.symmetric(
                horizontal: ultraCompact ? 5 : 6,
                vertical: ultraCompact ? 2 : 3,
              ),
              decoration: BoxDecoration(
                color: const Color(0xFFFFF3D6),
                borderRadius: BorderRadius.circular(7),
                border: Border.all(color: AppColors.primary.withValues(alpha: 0.45), width: 0.8),
              ),
              child: Text(
                '★ ${rating.toStringAsFixed(1)}',
                style: TextStyle(
                  fontFamily: 'Inter',
                  fontSize: ultraCompact ? 8.5 : 9.5,
                  fontWeight: FontWeight.w900,
                  color: const Color(0xFF262626),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildCollageBody(List<RankedItem> topItems) {
    final indexed = topItems
        .asMap()
        .entries
        .map((e) => (rank: e.key + 1, item: e.value))
        .toList();
    final rows = computeRankingCollageRows(indexed);

    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: List.generate(rows.length, (rowIndex) {
        final row = rows[rowIndex];
        return Expanded(
          child: Padding(
            padding: EdgeInsets.only(bottom: rowIndex == rows.length - 1 ? 0 : 7),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: List.generate(row.length, (colIndex) {
                final entry = row[colIndex];
                return Expanded(
                  child: Padding(
                    padding: EdgeInsets.only(right: colIndex == row.length - 1 ? 0 : 7),
                    child: _buildCollageTile(entry.item, entry.rank, dense: rows.length >= 3 || row.length >= 3),
                  ),
                );
              }),
            ),
          ),
        );
      }),
    );
  }

  Widget _buildCollageTile(RankedItem item, int rank, {required bool dense}) {
    final badge = _rankColors(rank);
    final posterUrl = (item.posterPath != null && item.posterPath!.isNotEmpty)
        ? ApiEndpoints.tmdbPoster(item.posterPath!)
        : null;
    final rating = (item.localRating != null && item.localRating! > 0)
        ? item.localRating
        : (item.voteAverage != null && item.voteAverage! > 0 ? item.voteAverage : null);

    return Container(
      decoration: BoxDecoration(
        color: const Color(0xFF23201D),
        borderRadius: BorderRadius.circular(dense ? 10 : 14),
        border: Border.all(
          color: rank == 1 ? AppColors.primary : Colors.white.withValues(alpha: 0.9),
          width: rank == 1 ? 2.2 : 1.4,
        ),
        boxShadow: [
          BoxShadow(
            color: rank == 1
                ? AppColors.primary.withValues(alpha: 0.30)
                : Colors.black.withValues(alpha: 0.16),
            blurRadius: rank == 1 ? 12 : 8,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (posterUrl != null)
            CachedNetworkImage(
              imageUrl: posterUrl,
              fit: BoxFit.cover,
              fadeInDuration: Duration.zero,
              fadeOutDuration: Duration.zero,
              errorWidget: (_, __, ___) => const Center(
                child: Icon(Icons.movie_rounded, color: AppColors.primary, size: 28),
              ),
            )
          else
            const Center(
              child: Icon(Icons.movie_rounded, color: AppColors.primary, size: 28),
            ),

          // Bottom readability scrim
          Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    Colors.transparent,
                    Colors.transparent,
                    Colors.black.withValues(alpha: 0.85),
                  ],
                  stops: const [0.0, 0.45, 1.0],
                ),
              ),
            ),
          ),

          // Floating Rank Pill top-left
          Positioned(
            top: dense ? 4 : 6,
            left: dense ? 4 : 6,
            child: Container(
              padding: EdgeInsets.symmetric(
                horizontal: dense ? 5 : 7,
                vertical: dense ? 2 : 3,
              ),
              decoration: BoxDecoration(
                color: badge.bg,
                borderRadius: BorderRadius.circular(dense ? 6 : 8),
                border: Border.all(color: badge.border, width: 1),
              ),
              child: Text(
                badge.emoji.isNotEmpty ? '${badge.emoji} #$rank' : '#$rank',
                style: TextStyle(
                  fontFamily: 'Inter',
                  fontSize: dense ? 8 : 9.5,
                  fontWeight: FontWeight.w900,
                  color: badge.fg,
                ),
              ),
            ),
          ),

          // Rating chip top-right on non-dense tiles
          if (rating != null && !dense)
            Positioned(
              top: 6,
              right: 6,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                decoration: BoxDecoration(
                  color: const Color(0xFFFFF9F0).withValues(alpha: 0.94),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  '★ ${rating.toStringAsFixed(1)}',
                  style: const TextStyle(
                    fontFamily: 'Inter',
                    fontSize: 8.5,
                    fontWeight: FontWeight.w900,
                    color: Color(0xFF262626),
                  ),
                ),
              ),
            ),

          // Bottom title overlay
          Positioned(
            left: dense ? 5 : 7,
            right: dense ? 5 : 7,
            bottom: dense ? 4 : 6,
            child: Text(
              item.title ?? '#$rank',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontFamily: 'Inter',
                fontSize: dense ? 8.5 : 10,
                fontWeight: FontWeight.w800,
                color: Colors.white,
                shadows: [
                  Shadow(
                    color: Colors.black.withValues(alpha: 0.7),
                    blurRadius: 4,
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _posterFallback(double w, double h) {
    return Container(
      width: w,
      height: h,
      color: const Color(0xFFFFF3E0),
      child: const Center(
        child: Icon(Icons.movie_rounded, color: AppColors.primaryDark, size: 14),
      ),
    );
  }

  Widget _buildBottomDiscoveryCard() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: AppColors.primary.withValues(alpha: 0.65),
          width: 1.4,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.08),
            blurRadius: 14,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(3),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(
                color: AppColors.primary.withValues(alpha: 0.45),
                width: 1,
              ),
            ),
            child: QrImageView(
              data: _shareUrl,
              version: QrVersions.auto,
              size: 42,
              backgroundColor: Colors.white,
              eyeStyle: const QrEyeStyle(
                eyeShape: QrEyeShape.square,
                color: Color(0xFF2D2926),
              ),
              dataModuleStyle: const QrDataModuleStyle(
                dataModuleShape: QrDataModuleShape.square,
                color: Color(0xFF2D2926),
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                const WHBrandLogo(
                  logoSize: 16,
                  fontSize: 13,
                ),
                const SizedBox(height: 2),
                Text(
                  'See full "${stack.name}" leaderboard',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontFamily: 'Inter',
                    fontSize: 9.5,
                    fontWeight: FontWeight.w700,
                    color: AppColors.textSecondary,
                  ),
                ),
                const SizedBox(height: 3),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2.5),
                  decoration: BoxDecoration(
                    color: AppColors.primary,
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        'watchershive.com',
                        style: TextStyle(
                          fontFamily: 'Inter',
                          fontSize: 9.5,
                          fontWeight: FontWeight.w900,
                          color: Color(0xFF262626), // Charcoal Black per Golden Contrast Rule
                        ),
                      ),
                      SizedBox(width: 3),
                      Icon(
                        Icons.arrow_forward_rounded,
                        size: 10,
                        color: Color(0xFF262626),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  ({Color bg, Color fg, Color border, String emoji}) _rankColors(int rank) {
    if (rank == 1) {
      return (
        bg: const Color(0xFFFFB700),
        fg: const Color(0xFF262626),
        border: const Color(0xFFE59700),
        emoji: '🥇',
      );
    }
    if (rank == 2) {
      return (
        bg: const Color(0xFFE2E8F0),
        fg: const Color(0xFF262626),
        border: const Color(0xFFCBD5E1),
        emoji: '🥈',
      );
    }
    if (rank == 3) {
      return (
        bg: const Color(0xFFD97706),
        fg: Colors.white,
        border: const Color(0xFFB45309),
        emoji: '🥉',
      );
    }
    return (
      bg: Colors.white,
      fg: AppColors.textPrimary,
      border: AppColors.border,
      emoji: '',
    );
  }
}
