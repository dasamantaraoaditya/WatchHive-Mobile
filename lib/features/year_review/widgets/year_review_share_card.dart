import 'package:flutter/material.dart';
import 'package:qr_flutter/qr_flutter.dart';
import '../../../core/config/web_urls.dart';
import '../../../core/theme/app_colors.dart';
import '../../../shared/widgets/shared_widgets.dart';
import '../models/year_review.dart';

enum YearReviewCardKind {
  overview,
  influencers,
  genres,
  favorites,
  summary,
}

enum YearReviewExportFormat {
  story,
  post,
}

extension YearReviewCardKindX on YearReviewCardKind {
  String get label {
    switch (this) {
      case YearReviewCardKind.overview:
        return 'Year Rewind';
      case YearReviewCardKind.influencers:
        return 'Top Influencers';
      case YearReviewCardKind.genres:
        return 'Top Genres';
      case YearReviewCardKind.favorites:
        return 'Top Rated';
      case YearReviewCardKind.summary:
        return 'Full Summary';
    }
  }

  String get shortTitle {
    switch (this) {
      case YearReviewCardKind.overview:
        return 'Rewind';
      case YearReviewCardKind.influencers:
        return 'Influencers';
      case YearReviewCardKind.genres:
        return 'Genres';
      case YearReviewCardKind.favorites:
        return 'Favorites';
      case YearReviewCardKind.summary:
        return 'Summary';
    }
  }
}

String _displayName(String? name, String username) {
  final trimmed = name?.trim() ?? '';
  return trimmed.isNotEmpty ? trimmed : username;
}

/// Renders a branded Warm Honey & Cream Year-End Review card ready for
/// Instagram Stories (9:16 with safe zones) or Social Posts (4:5).
class YearReviewShareCard extends StatelessWidget {
  final YearReviewData review;
  final YearReviewCardKind kind;
  final YearReviewExportFormat format;
  final bool showQrFooter;

  const YearReviewShareCard({
    super.key,
    required this.review,
    required this.kind,
    this.format = YearReviewExportFormat.story,
    this.showQrFooter = true,
  });

  @override
  Widget build(BuildContext context) {
    final aspectRatio = format == YearReviewExportFormat.story ? 9 / 16 : 4 / 5;
    final shareUrl = WebUrls.yearReview(
      review.year,
      review.user.username,
      token: review.shareToken,
    );

    const double w = 360;
    final double h = w / aspectRatio;
    final isStory = format == YearReviewExportFormat.story;
    final topPad = isStory ? h * 0.085 : h * 0.055;
    final bottomPad = isStory ? h * 0.065 : h * 0.045;
    const sidePad = w * 0.065;

    return AspectRatio(
      aspectRatio: aspectRatio,
      child: FittedBox(
        fit: BoxFit.contain,
        child: Container(
          width: w,
          height: h,
          decoration: BoxDecoration(
            color: AppColors.background,
            borderRadius: BorderRadius.circular(24),
            border: Border.all(color: AppColors.border, width: 1.5),
            gradient: const LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                Color(0xFFFFFBF2),
                Color(0xFFFFF5E0),
                Color(0xFFFFF9F0),
              ],
            ),
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(22.5),
            child: Stack(
              children: [
                Positioned(
                  top: -w * 0.25,
                  right: -w * 0.2,
                  child: Container(
                    width: w * 0.65,
                    height: w * 0.65,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: RadialGradient(
                        colors: [
                          AppColors.primary.withValues(alpha: 0.22),
                          AppColors.primary.withValues(alpha: 0.0),
                        ],
                      ),
                    ),
                  ),
                ),
                Positioned(
                  bottom: -w * 0.22,
                  left: -w * 0.2,
                  child: Container(
                    width: w * 0.55,
                    height: w * 0.55,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: RadialGradient(
                        colors: [
                          AppColors.primaryLight.withValues(alpha: 0.25),
                          AppColors.primaryLight.withValues(alpha: 0.0),
                        ],
                      ),
                    ),
                  ),
                ),
                Padding(
                  padding: EdgeInsets.fromLTRB(sidePad, topPad, sidePad, bottomPad),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _buildCardHeader(w),
                      SizedBox(height: h * 0.02),
                      Expanded(
                        child: _buildCardBody(w),
                      ),
                      if (showQrFooter) ...[
                        SizedBox(height: h * 0.015),
                        _buildFooter(shareUrl, w),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildCardHeader(double w) {
    final scale = (w / 340).clamp(0.78, 1.35);
    return Row(
      children: [
        Expanded(
          child: Align(
            alignment: Alignment.centerLeft,
            child: WHBrandLogo(
              logoSize: 22 * scale,
              fontSize: 15 * scale,
              showText: true,
            ),
          ),
        ),
        const SizedBox(width: 8),
        Container(
          padding: EdgeInsets.symmetric(
            horizontal: 10 * scale,
            vertical: 5 * scale,
          ),
          decoration: BoxDecoration(
            color: AppColors.primary,
            borderRadius: BorderRadius.circular(999),
          ),
          child: Text(
            '${review.year} REWIND',
            style: TextStyle(
              fontSize: 10 * scale,
              fontWeight: FontWeight.w900,
              letterSpacing: 0.9,
              color: AppColors.textPrimary, // Golden Contrast Rule
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildCardBody(double w) {
    final scale = (w / 340).clamp(0.75, 1.35);
    switch (kind) {
      case YearReviewCardKind.overview:
        return _OverviewBody(review: review, scale: scale);
      case YearReviewCardKind.influencers:
        return _InfluencersBody(review: review, scale: scale);
      case YearReviewCardKind.genres:
        return _GenresBody(review: review, scale: scale);
      case YearReviewCardKind.favorites:
        return _FavoritesBody(review: review, scale: scale);
      case YearReviewCardKind.summary:
        return _SummaryBody(review: review, scale: scale);
    }
  }

  Widget _buildFooter(String shareUrl, double w) {
    final scale = (w / 340).clamp(0.78, 1.35);
    return Container(
      padding: EdgeInsets.symmetric(horizontal: 10 * scale, vertical: 8 * scale),
      decoration: BoxDecoration(
        color: AppColors.surface.withValues(alpha: 0.92),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.border),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(3),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: AppColors.border),
            ),
            child: QrImageView(
              data: shareUrl,
              version: QrVersions.auto,
              size: 36 * scale,
              padding: EdgeInsets.zero,
              eyeStyle: const QrEyeStyle(
                eyeShape: QrEyeShape.square,
                color: AppColors.textPrimary,
              ),
              dataModuleStyle: const QrDataModuleStyle(
                dataModuleShape: QrDataModuleShape.square,
                color: AppColors.textPrimary,
              ),
            ),
          ),
          SizedBox(width: 10 * scale),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  '@${review.user.username}’s ${review.year} Year-End Review',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 11 * scale,
                    fontWeight: FontWeight.w800,
                    color: AppColors.textPrimary,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  'Scan QR or tap link to view on WatchersHive',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 9.5 * scale,
                    fontWeight: FontWeight.w500,
                    color: AppColors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _OverviewBody extends StatelessWidget {
  final YearReviewData review;
  final double scale;

  const _OverviewBody({required this.review, required this.scale});

  @override
  Widget build(BuildContext context) {
    final s = review.summary;
    final name = _displayName(review.user.displayName, review.user.username);
    final peakMonth = s.topMonth != null ? '${s.topMonth!.month} (${s.topMonth!.count})' : '—';

    return FittedBox(
      fit: BoxFit.scaleDown,
      alignment: Alignment.topCenter,
      child: SizedBox(
        width: 300 * scale,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'YOUR ${review.year} IN CINEMA',
              style: TextStyle(
                fontSize: 10.5 * scale,
                fontWeight: FontWeight.w800,
                letterSpacing: 1.2,
                color: AppColors.textSecondary,
              ),
            ),
            SizedBox(height: 4 * scale),
            Text(
              '$name watched ${s.totalWatches} titles',
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 22 * scale,
                fontWeight: FontWeight.w900,
                height: 1.15,
                color: AppColors.textPrimary,
              ),
            ),
            SizedBox(height: 14 * scale),
            Row(
              children: [
                Expanded(
                  child: _StatTile(
                    label: 'Movies',
                    value: '${s.moviesCount}',
                    icon: Icons.movie_outlined,
                    scale: scale,
                    accent: true,
                  ),
                ),
                SizedBox(width: 8 * scale),
                Expanded(
                  child: _StatTile(
                    label: 'Series',
                    value: '${s.tvShowsCount}',
                    icon: Icons.tv_rounded,
                    scale: scale,
                  ),
                ),
              ],
            ),
            SizedBox(height: 8 * scale),
            Row(
              children: [
                Expanded(
                  child: _StatTile(
                    label: 'Avg Rating',
                    value: s.averageRating > 0 ? '${s.averageRating.toStringAsFixed(1)}/10' : '—',
                    icon: Icons.star_rounded,
                    scale: scale,
                  ),
                ),
                SizedBox(width: 8 * scale),
                Expanded(
                  child: _StatTile(
                    label: 'Peak Month',
                    value: peakMonth,
                    icon: Icons.local_fire_department_rounded,
                    scale: scale,
                  ),
                ),
              ],
            ),
            SizedBox(height: 12 * scale),
            Container(
              padding: EdgeInsets.all(12 * scale),
              decoration: BoxDecoration(
                color: AppColors.surface,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: AppColors.border),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: _MiniBadge(
                      label: 'Active Mos',
                      value: '${s.activeMonths}',
                      scale: scale,
                    ),
                  ),
                  Container(width: 1, height: 26 * scale, color: AppColors.border),
                  Expanded(
                    child: _MiniBadge(
                      label: 'Rated',
                      value: '${s.ratedCount}',
                      scale: scale,
                    ),
                  ),
                  Container(width: 1, height: 26 * scale, color: AppColors.border),
                  Expanded(
                    child: _MiniBadge(
                      label: 'Friends\' Picks',
                      value: '${review.influencers.totalSuggestionsWatched}',
                      scale: scale,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _InfluencersBody extends StatelessWidget {
  final YearReviewData review;
  final double scale;

  const _InfluencersBody({required this.review, required this.scale});

  @override
  Widget build(BuildContext context) {
    final most = review.influencers.mostSuggestedBy;
    final best = review.influencers.bestSuggester;
    final list = review.influencers.topInfluencers.take(3).toList();

    return FittedBox(
      fit: BoxFit.scaleDown,
      alignment: Alignment.topCenter,
      child: SizedBox(
        width: 300 * scale,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'TOP INFLUENCERS',
              style: TextStyle(
                fontSize: 10.5 * scale,
                fontWeight: FontWeight.w800,
                letterSpacing: 1.2,
                color: AppColors.textSecondary,
              ),
            ),
            SizedBox(height: 4 * scale),
            Text(
              'Who shaped your watchlist',
              style: TextStyle(
                fontSize: 19 * scale,
                fontWeight: FontWeight.w900,
                color: AppColors.textPrimary,
              ),
            ),
            SizedBox(height: 12 * scale),
            if (most == null && best == null)
              _EmptyCardMessage(
                text: 'Tag friends in "Suggested By" when logging watches to crown your top influencers!',
                scale: scale,
              )
            else ...[
              if (most != null)
                _SpotlightTile(
                  badge: 'MOST SUGGESTED',
                  influencer: most,
                  metric: '${most.suggestedCount} ${most.suggestedCount == 1 ? 'title' : 'titles'} suggested',
                  icon: Icons.bolt_rounded,
                  highlight: true,
                  scale: scale,
                ),
              if (best != null) ...[
                SizedBox(height: 8 * scale),
                _SpotlightTile(
                  badge: 'BEST SUGGESTIONS',
                  influencer: best,
                  metric: (best.avgRating ?? 0) > 0
                      ? '${best.avgRating!.toStringAsFixed(1)}★ avg · ${best.bestPick != null ? best.bestPick!.title : '${best.watchedCount} watched'}'
                      : '${best.watchedCount} watched',
                  icon: Icons.workspace_premium_rounded,
                  highlight: false,
                  scale: scale,
                ),
              ],
              if (list.isNotEmpty) ...[
                SizedBox(height: 10 * scale),
                Container(
                  padding: EdgeInsets.all(10 * scale),
                  decoration: BoxDecoration(
                    color: AppColors.surface,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: AppColors.border),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'INFLUENCER LEADERBOARD',
                        style: TextStyle(
                          fontSize: 9.5 * scale,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 0.8,
                          color: AppColors.textMuted,
                        ),
                      ),
                      SizedBox(height: 6 * scale),
                      ...list.asMap().entries.map((entry) {
                        final idx = entry.key;
                        final inf = entry.value;
                        final infName = _displayName(inf.displayName, inf.username);
                        return Padding(
                          padding: EdgeInsets.only(bottom: idx == list.length - 1 ? 0 : 5 * scale),
                          child: Row(
                            children: [
                              Container(
                                width: 20 * scale,
                                height: 20 * scale,
                                alignment: Alignment.center,
                                decoration: BoxDecoration(
                                  color: idx == 0 ? AppColors.primary : AppColors.surfaceElevated,
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: Text(
                                  '#${idx + 1}',
                                  style: TextStyle(
                                    fontSize: 9.5 * scale,
                                    fontWeight: FontWeight.w900,
                                    color: AppColors.textPrimary,
                                  ),
                                ),
                              ),
                              SizedBox(width: 8 * scale),
                              Expanded(
                                child: Text(
                                  infName,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 11.5 * scale,
                                    fontWeight: FontWeight.w700,
                                    color: AppColors.textPrimary,
                                  ),
                                ),
                              ),
                              Text(
                                '${inf.suggestedCount} picks · ${(inf.avgRating ?? 0) > 0 ? '${inf.avgRating!.toStringAsFixed(1)}★' : '—'}',
                                style: TextStyle(
                                  fontSize: 10.5 * scale,
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.textSecondary,
                                ),
                              ),
                            ],
                          ),
                        );
                      }),
                    ],
                  ),
                ),
              ],
            ],
          ],
        ),
      ),
    );
  }
}

class _GenresBody extends StatelessWidget {
  final YearReviewData review;
  final double scale;

  const _GenresBody({required this.review, required this.scale});

  @override
  Widget build(BuildContext context) {
    final top = review.genres.favoriteGenres;
    final all = review.genres.allGenres;

    return FittedBox(
      fit: BoxFit.scaleDown,
      alignment: Alignment.topCenter,
      child: SizedBox(
        width: 300 * scale,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'YOUR GENRE PALETTE',
              style: TextStyle(
                fontSize: 10.5 * scale,
                fontWeight: FontWeight.w800,
                letterSpacing: 1.2,
                color: AppColors.textSecondary,
              ),
            ),
            SizedBox(height: 4 * scale),
            Text(
              top.isNotEmpty ? '${top.first.name} led your screen time' : 'Genres Explored',
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 19 * scale,
                fontWeight: FontWeight.w900,
                color: AppColors.textPrimary,
              ),
            ),
            SizedBox(height: 12 * scale),
            if (all.isEmpty)
              _EmptyCardMessage(
                text: 'Log movies or TV shows this year to map out your favorite and all watched genres.',
                scale: scale,
              )
            else ...[
              ...top.take(3).toList().asMap().entries.map((entry) {
                final i = entry.key;
                final g = entry.value;
                return Padding(
                  padding: EdgeInsets.only(bottom: 7 * scale),
                  child: Container(
                    padding: EdgeInsets.all(9 * scale),
                    decoration: BoxDecoration(
                      color: i == 0 ? AppColors.primary.withValues(alpha: 0.25) : AppColors.surface,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: i == 0 ? AppColors.primaryDark : AppColors.border,
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              '#${i + 1} ${g.name}',
                              style: TextStyle(
                                fontSize: 12 * scale,
                                fontWeight: FontWeight.w800,
                                color: AppColors.textPrimary,
                              ),
                            ),
                            Text(
                              '${g.count} (${g.percentage}%) · ${(g.avgRating ?? 0) > 0 ? '${g.avgRating!.toStringAsFixed(1)}★' : '—'}',
                              style: TextStyle(
                                fontSize: 10.5 * scale,
                                fontWeight: FontWeight.w700,
                                color: AppColors.textSecondary,
                              ),
                            ),
                          ],
                        ),
                        SizedBox(height: 5 * scale),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(999),
                          child: LinearProgressIndicator(
                            value: (g.percentage / 100).clamp(0.06, 1.0),
                            minHeight: 6 * scale,
                            backgroundColor: AppColors.surfaceElevated,
                            valueColor: const AlwaysStoppedAnimation<Color>(AppColors.primary),
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              }),
              SizedBox(height: 6 * scale),
              Text(
                'ALL ${all.length} GENRES WATCHED IN ${review.year}',
                style: TextStyle(
                  fontSize: 9.5 * scale,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 0.8,
                  color: AppColors.textMuted,
                ),
              ),
              SizedBox(height: 6 * scale),
              Wrap(
                spacing: 5 * scale,
                runSpacing: 5 * scale,
                children: all.take(12).map((g) {
                  return Container(
                    padding: EdgeInsets.symmetric(horizontal: 8 * scale, vertical: 4 * scale),
                    decoration: BoxDecoration(
                      color: AppColors.surface,
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(color: AppColors.border),
                    ),
                    child: Text(
                      '${g.name} · ${g.count}',
                      style: TextStyle(
                        fontSize: 10 * scale,
                        fontWeight: FontWeight.w700,
                        color: AppColors.textPrimary,
                      ),
                    ),
                  );
                }).toList(),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _FavoritesBody extends StatelessWidget {
  final YearReviewData review;
  final double scale;

  const _FavoritesBody({required this.review, required this.scale});

  @override
  Widget build(BuildContext context) {
    final items = review.favorites.topRatedOverall.take(4).toList();

    return FittedBox(
      fit: BoxFit.scaleDown,
      alignment: Alignment.topCenter,
      child: SizedBox(
        width: 300 * scale,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'TOP RATED FAVORITES',
              style: TextStyle(
                fontSize: 10.5 * scale,
                fontWeight: FontWeight.w800,
                letterSpacing: 1.2,
                color: AppColors.textSecondary,
              ),
            ),
            SizedBox(height: 4 * scale),
            Text(
              'Your ${review.year} Standouts',
              style: TextStyle(
                fontSize: 19 * scale,
                fontWeight: FontWeight.w900,
                color: AppColors.textPrimary,
              ),
            ),
            SizedBox(height: 10 * scale),
            if (items.isEmpty)
              _EmptyCardMessage(
                text: 'Rate the movies and series you watched in ${review.year} to crown your top favorites.',
                scale: scale,
              )
            else
              ...items.asMap().entries.map((entry) {
                final i = entry.key;
                final item = entry.value;
                return Padding(
                  padding: EdgeInsets.only(bottom: 7 * scale),
                  child: Container(
                    padding: EdgeInsets.all(8 * scale),
                    decoration: BoxDecoration(
                      color: i == 0 ? AppColors.primary.withValues(alpha: 0.22) : AppColors.surface,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: i == 0 ? AppColors.primaryDark : AppColors.border,
                      ),
                    ),
                    child: Row(
                      children: [
                        TMDBPosterImage(
                          posterPath: item.posterPath,
                          width: 34 * scale,
                          height: 50 * scale,
                          borderRadius: 7,
                        ),
                        SizedBox(width: 9 * scale),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '#${i + 1} ${item.title}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 12 * scale,
                                  fontWeight: FontWeight.w800,
                                  color: AppColors.textPrimary,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                item.mediaType == 'tv' ? 'TV Series' : 'Movie',
                                style: TextStyle(
                                  fontSize: 10 * scale,
                                  fontWeight: FontWeight.w600,
                                  color: AppColors.textSecondary,
                                ),
                              ),
                            ],
                          ),
                        ),
                        Container(
                          padding: EdgeInsets.symmetric(horizontal: 8 * scale, vertical: 4 * scale),
                          decoration: BoxDecoration(
                            color: AppColors.primary,
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Text(
                            item.rating != null ? '${item.rating!.toStringAsFixed(1)}★' : '★',
                            style: TextStyle(
                              fontSize: 11 * scale,
                              fontWeight: FontWeight.w900,
                              color: AppColors.textPrimary,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              }),
          ],
        ),
      ),
    );
  }
}

class _SummaryBody extends StatelessWidget {
  final YearReviewData review;
  final double scale;

  const _SummaryBody({required this.review, required this.scale});

  @override
  Widget build(BuildContext context) {
    final name = _displayName(review.user.displayName, review.user.username);
    final topGenre = review.genres.favoriteGenres.isNotEmpty
        ? review.genres.favoriteGenres.first.name
        : '—';
    final topMovie = review.favorites.topMovies.isNotEmpty ? review.favorites.topMovies.first : null;
    final topShow = review.favorites.topShows.isNotEmpty ? review.favorites.topShows.first : null;
    final mostInf = review.influencers.mostSuggestedBy;
    final bestInf = review.influencers.bestSuggester;

    return FittedBox(
      fit: BoxFit.scaleDown,
      alignment: Alignment.topCenter,
      child: SizedBox(
        width: 300 * scale,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'THE COMPLETE REWIND',
              style: TextStyle(
                fontSize: 10.5 * scale,
                fontWeight: FontWeight.w800,
                letterSpacing: 1.2,
                color: AppColors.textSecondary,
              ),
            ),
            SizedBox(height: 4 * scale),
            Text(
              '$name · ${review.year}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 20 * scale,
                fontWeight: FontWeight.w900,
                color: AppColors.textPrimary,
              ),
            ),
            SizedBox(height: 10 * scale),
            _SummaryRow(
              label: 'Total Watched',
              value: '${review.summary.totalWatches} (${review.summary.moviesCount}M / ${review.summary.tvShowsCount}TV)',
              scale: scale,
            ),
            _SummaryRow(
              label: '#1 Favorite Genre',
              value: '$topGenre (${review.genres.allGenres.length} total genres)',
              scale: scale,
            ),
            _SummaryRow(
              label: 'Top Movie',
              value: topMovie != null
                  ? '${topMovie.title}${topMovie.rating != null ? ' (${topMovie.rating!.toStringAsFixed(1)}★)' : ''}'
                  : '—',
              scale: scale,
            ),
            _SummaryRow(
              label: 'Top Series',
              value: topShow != null
                  ? '${topShow.title}${topShow.rating != null ? ' (${topShow.rating!.toStringAsFixed(1)}★)' : ''}'
                  : '—',
              scale: scale,
            ),
            _SummaryRow(
              label: 'Most Suggested By',
              value: mostInf != null
                  ? '${_displayName(mostInf.displayName, mostInf.username)} (${mostInf.suggestedCount} picks)'
                  : '—',
              scale: scale,
            ),
            _SummaryRow(
              label: 'Best Suggester',
              value: bestInf != null
                  ? '${_displayName(bestInf.displayName, bestInf.username)} (${(bestInf.avgRating ?? 0) > 0 ? '${bestInf.avgRating!.toStringAsFixed(1)}★' : '—'})'
                  : '—',
              scale: scale,
              isLast: true,
            ),
          ],
        ),
      ),
    );
  }
}

class _StatTile extends StatelessWidget {
  final String label;
  final String value;
  final IconData icon;
  final double scale;
  final bool accent;

  const _StatTile({
    required this.label,
    required this.value,
    required this.icon,
    required this.scale,
    this.accent = false,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.all(10 * scale),
      decoration: BoxDecoration(
        color: accent ? AppColors.primary : AppColors.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: accent ? AppColors.primaryDark : AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 15 * scale, color: AppColors.textPrimary),
              SizedBox(width: 5 * scale),
              Text(
                label,
                style: TextStyle(
                  fontSize: 10 * scale,
                  fontWeight: FontWeight.w700,
                  color: accent ? AppColors.textPrimary : AppColors.textSecondary,
                ),
              ),
            ],
          ),
          SizedBox(height: 5 * scale),
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 16 * scale,
              fontWeight: FontWeight.w900,
              color: AppColors.textPrimary,
            ),
          ),
        ],
      ),
    );
  }
}

class _MiniBadge extends StatelessWidget {
  final String label;
  final String value;
  final double scale;

  const _MiniBadge({required this.label, required this.value, required this.scale});

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          value,
          style: TextStyle(
            fontSize: 13 * scale,
            fontWeight: FontWeight.w900,
            color: AppColors.textPrimary,
          ),
        ),
        Text(
          label,
          style: TextStyle(
            fontSize: 9.5 * scale,
            fontWeight: FontWeight.w600,
            color: AppColors.textSecondary,
          ),
        ),
      ],
    );
  }
}

class _SpotlightTile extends StatelessWidget {
  final String badge;
  final YearReviewInfluencer influencer;
  final String metric;
  final IconData icon;
  final bool highlight;
  final double scale;

  const _SpotlightTile({
    required this.badge,
    required this.influencer,
    required this.metric,
    required this.icon,
    required this.highlight,
    required this.scale,
  });

  @override
  Widget build(BuildContext context) {
    final name = _displayName(influencer.displayName, influencer.username);
    return Container(
      padding: EdgeInsets.all(10 * scale),
      decoration: BoxDecoration(
        color: highlight ? AppColors.primary.withValues(alpha: 0.25) : AppColors.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: highlight ? AppColors.primaryDark : AppColors.border),
      ),
      child: Row(
        children: [
          Container(
            width: 34 * scale,
            height: 34 * scale,
            decoration: BoxDecoration(
              color: AppColors.primary,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, size: 18 * scale, color: AppColors.textPrimary),
          ),
          SizedBox(width: 10 * scale),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  badge,
                  style: TextStyle(
                    fontSize: 9 * scale,
                    fontWeight: FontWeight.w900,
                    letterSpacing: 0.8,
                    color: AppColors.textSecondary,
                  ),
                ),
                Text(
                  '$name (@${influencer.username})',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12.5 * scale,
                    fontWeight: FontWeight.w800,
                    color: AppColors.textPrimary,
                  ),
                ),
                Text(
                  metric,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 10.5 * scale,
                    fontWeight: FontWeight.w600,
                    color: AppColors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _SummaryRow extends StatelessWidget {
  final String label;
  final String value;
  final double scale;
  final bool isLast;

  const _SummaryRow({
    required this.label,
    required this.value,
    required this.scale,
    this.isLast = false,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: EdgeInsets.only(bottom: isLast ? 0 : 6 * scale),
      padding: EdgeInsets.symmetric(horizontal: 10 * scale, vertical: 8 * scale),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppColors.border),
      ),
      child: Row(
        children: [
          Text(
            label,
            style: TextStyle(
              fontSize: 10.5 * scale,
              fontWeight: FontWeight.w700,
              color: AppColors.textSecondary,
            ),
          ),
          SizedBox(width: 8 * scale),
          Expanded(
            child: Text(
              value,
              textAlign: TextAlign.right,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 11 * scale,
                fontWeight: FontWeight.w800,
                color: AppColors.textPrimary,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _EmptyCardMessage extends StatelessWidget {
  final String text;
  final double scale;

  const _EmptyCardMessage({required this.text, required this.scale});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: EdgeInsets.all(14 * scale),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.border),
      ),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 12 * scale,
          fontWeight: FontWeight.w600,
          color: AppColors.textSecondary,
          height: 1.4,
        ),
      ),
    );
  }
}
