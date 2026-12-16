import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/config/web_urls.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/error_handler.dart';
import '../../../shared/widgets/shared_widgets.dart';
import '../../auth/providers/auth_provider.dart';
import '../../feed/widgets/year_review_announcement_banner.dart';
import '../../profile/repositories/user_repository.dart';
import '../models/year_review.dart';
import '../providers/year_review_provider.dart';
import '../widgets/year_review_share_card.dart';
import '../widgets/year_review_share_sheet.dart';

enum _FavoriteFilter { all, movie, tv }

String _resolvedName(String? displayName, String username) {
  final trimmed = displayName?.trim() ?? '';
  return trimmed.isNotEmpty ? trimmed : username;
}

class YearReviewScreen extends ConsumerStatefulWidget {
  final int? initialYear;
  final String? identifier;
  final String? token;

  const YearReviewScreen({
    super.key,
    this.initialYear,
    this.identifier,
    this.token,
  });

  @override
  ConsumerState<YearReviewScreen> createState() => _YearReviewScreenState();
}

class _YearReviewScreenState extends ConsumerState<YearReviewScreen> {
  static const int _totalSlides = 5;
  static const Duration _slideDuration = Duration(seconds: 6);

  late int _selectedYear;
  late PageController _pageController;
  int _currentSlide = 0;
  bool _isAutoPlaying = false;
  bool _showAllCards = false;
  _FavoriteFilter _favoriteFilter = _FavoriteFilter.all;
  Timer? _autoPlayTimer;

  @override
  void initState() {
    super.initState();
    _selectedYear = widget.initialYear ?? DateTime.now().year;
    _pageController = PageController();
    if (widget.identifier == null) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _markBannerSeenIfOwner());
    }
  }

  void _markBannerSeenIfOwner() {
    if (!mounted) return;
    final user = ref.read(authStateProvider).value?.user;
    if (user == null || user.id.isEmpty) return;
    final key = YearReviewAnnouncementBanner.campaignKeyForYear(_selectedYear);
    YearReviewAnnouncementBanner.setDismissedLocally(user.id, _selectedYear);
    if (!user.isAnnouncementDismissed(key)) {
      final updatedPrefs = Map<String, dynamic>.from(user.preferences ?? {});
      final existingDismissed = updatedPrefs['dismissedAnnouncements'] is Map
          ? Map<String, dynamic>.from(updatedPrefs['dismissedAnnouncements'] as Map)
          : <String, dynamic>{};
      existingDismissed[key] = true;
      updatedPrefs['dismissedAnnouncements'] = existingDismissed;
      ref.read(authStateProvider.notifier).updateUser(
            user.copyWith(preferences: updatedPrefs),
          );
      ref.read(userRepositoryProvider).dismissAnnouncement(key);
    }
  }

  @override
  void dispose() {
    _autoPlayTimer?.cancel();
    _pageController.dispose();
    super.dispose();
  }

  void _toggleAutoPlay() {
    setState(() => _isAutoPlaying = !_isAutoPlaying);
    _syncAutoPlayTimer();
  }

  void _syncAutoPlayTimer() {
    _autoPlayTimer?.cancel();
    if (!_isAutoPlaying || _showAllCards) return;

    _autoPlayTimer = Timer.periodic(_slideDuration, (_) {
      if (!mounted) return;
      if (_currentSlide < _totalSlides - 1) {
        _goToSlide(_currentSlide + 1);
      } else {
        setState(() => _isAutoPlaying = false);
        _autoPlayTimer?.cancel();
      }
    });
  }

  void _goToSlide(int index) {
    final target = index.clamp(0, _totalSlides - 1);
    if (_pageController.hasClients) {
      _pageController.animateToPage(
        target,
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeOutCubic,
      );
    }
    setState(() => _currentSlide = target);
  }

  YearReviewCardKind _kindForSlide(int slideIndex) {
    switch (slideIndex) {
      case 0:
        return YearReviewCardKind.overview;
      case 1:
        return YearReviewCardKind.influencers;
      case 2:
        return YearReviewCardKind.genres;
      case 3:
        return YearReviewCardKind.favorites;
      default:
        return YearReviewCardKind.summary;
    }
  }

  Future<void> _copyShareLink(YearReviewData review) async {
    final url = WebUrls.yearReview(
      review.year,
      review.user.username,
      token: review.shareToken ?? widget.token,
    );
    await Clipboard.setData(ClipboardData(text: url));
    if (mounted) {
      WHAlert.showSuccess(context, 'Shareable Year-End Review link copied!');
    }
  }

  @override
  Widget build(BuildContext context) {
    final request = YearReviewRequest(
      year: _selectedYear,
      identifier: widget.identifier,
      token: widget.token,
    );
    final asyncReview = ref.watch(yearReviewProvider(request));

    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: asyncReview.when(
          loading: () => _buildLoadingSkeleton(),
          error: (error, _) => _buildErrorState(error, request),
          data: (review) => _buildContent(review),
        ),
      ),
    );
  }

  Widget _buildLoadingSkeleton() {
    return WHSkeleton(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: List.generate(
                _totalSlides,
                (i) => Expanded(
                  child: Padding(
                    padding: EdgeInsets.only(right: i == _totalSlides - 1 ? 0 : 6),
                    child: const WHSkeletonBox(height: 5, borderRadius: 99),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 18),
            const WHSkeletonBox(width: 140, height: 18, borderRadius: 8),
            const SizedBox(height: 10),
            const WHSkeletonBox(width: 260, height: 34, borderRadius: 10),
            const SizedBox(height: 24),
            const Row(
              children: [
                Expanded(child: WHSkeletonBox(height: 110, borderRadius: 16)),
                SizedBox(width: 12),
                Expanded(child: WHSkeletonBox(height: 110, borderRadius: 16)),
              ],
            ),
            const SizedBox(height: 12),
            const Row(
              children: [
                Expanded(child: WHSkeletonBox(height: 110, borderRadius: 16)),
                SizedBox(width: 12),
                Expanded(child: WHSkeletonBox(height: 110, borderRadius: 16)),
              ],
            ),
            const SizedBox(height: 18),
            const WHSkeletonBox(width: double.infinity, height: 140, borderRadius: 16),
          ],
        ),
      ),
    );
  }

  Widget _buildErrorState(Object error, YearReviewRequest request) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Container(
          padding: const EdgeInsets.all(24),
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: AppColors.border),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.auto_awesome_outlined, size: 42, color: AppColors.primaryDark),
              const SizedBox(height: 12),
              const Text(
                'Unable to load Year-End Review',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                  color: AppColors.textPrimary,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                AppErrorHandler.toUserFriendlyMessage(
                  error,
                  defaultMessage: 'Could not load your Year-End Review right now. Please try again.',
                ),
                textAlign: TextAlign.center,
                style: const TextStyle(color: AppColors.textSecondary, fontSize: 13.5),
              ),
              const SizedBox(height: 18),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  OutlinedButton(
                    onPressed: () => context.pop(),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppColors.textPrimary,
                      side: const BorderSide(color: AppColors.border),
                    ),
                    child: const Text('Back'),
                  ),
                  const SizedBox(width: 12),
                  ElevatedButton(
                    onPressed: () => ref.invalidate(yearReviewProvider(request)),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.primary,
                      foregroundColor: AppColors.textPrimary,
                    ),
                    child: const Text('Retry'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildContent(YearReviewData review) {
    final years = review.availableYears.isNotEmpty
        ? review.availableYears
        : <int>[review.year];

    return Column(
      children: [
        _buildTopHeader(review, years),
        Expanded(
          child: _showAllCards
              ? _buildAllCardsGallery(review)
              : Column(
                  children: [
                    _buildProgressIndicators(),
                    Expanded(
                      child: PageView(
                        controller: _pageController,
                        onPageChanged: (index) {
                          setState(() => _currentSlide = index);
                        },
                        children: [
                          _buildOverviewSlide(review),
                          _buildInfluencersSlide(review),
                          _buildGenresSlide(review),
                          _buildFavoritesSlide(review),
                          _buildShareStudioSlide(review),
                        ],
                      ),
                    ),
                    _buildBottomControls(review),
                  ],
                ),
        ),
      ],
    );
  }

  Widget _buildTopHeader(YearReviewData review, List<int> years) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 6),
      child: Row(
        children: [
          IconButton(
            tooltip: 'Close',
            icon: const Icon(Icons.arrow_back_rounded, color: AppColors.textPrimary),
            onPressed: () {
              if (context.canPop()) {
                context.pop();
              } else {
                context.go('/profile');
              }
            },
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${review.year} Year-End Review',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w900,
                    color: AppColors.textPrimary,
                  ),
                ),
                Text(
                  '@${review.user.username}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: AppColors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
          if (years.length > 1)
            DropdownButtonHideUnderline(
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
                decoration: BoxDecoration(
                  color: AppColors.surface,
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(color: AppColors.border),
                ),
                child: DropdownButton<int>(
                  value: years.contains(_selectedYear) ? _selectedYear : years.first,
                  isDense: true,
                  iconEnabledColor: AppColors.textPrimary,
                  style: const TextStyle(
                    color: AppColors.textPrimary,
                    fontWeight: FontWeight.w800,
                    fontSize: 13,
                  ),
                  items: years
                      .map((y) => DropdownMenuItem<int>(value: y, child: Text('$y')))
                      .toList(),
                  onChanged: (nextYear) {
                    if (nextYear != null && nextYear != _selectedYear) {
                      setState(() {
                        _selectedYear = nextYear;
                        _currentSlide = 0;
                      });
                      if (_pageController.hasClients) {
                        _pageController.jumpToPage(0);
                      }
                    }
                  },
                ),
              ),
            ),
          const SizedBox(width: 6),
          IconButton(
            tooltip: _showAllCards ? 'Slideshow View' : 'All Cards View',
            icon: Icon(
              _showAllCards ? Icons.amp_stories_rounded : Icons.grid_view_rounded,
              color: AppColors.textPrimary,
            ),
            onPressed: () {
              setState(() => _showAllCards = !_showAllCards);
              _syncAutoPlayTimer();
            },
          ),
          if (!_showAllCards)
            IconButton(
              tooltip: _isAutoPlaying ? 'Pause Autoplay' : 'Autoplay Slideshow',
              icon: Icon(
                _isAutoPlaying ? Icons.pause_circle_outline : Icons.play_circle_outline,
                color: AppColors.textPrimary,
              ),
              onPressed: _toggleAutoPlay,
            ),
        ],
      ),
    );
  }

  Widget _buildProgressIndicators() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      child: Row(
        children: List.generate(_totalSlides, (idx) {
          final isActive = idx == _currentSlide;
          final isPassed = idx < _currentSlide;
          return Expanded(
            child: GestureDetector(
              onTap: () => _goToSlide(idx),
              child: Padding(
                padding: EdgeInsets.only(right: idx == _totalSlides - 1 ? 0 : 6),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 220),
                  height: 5,
                  decoration: BoxDecoration(
                    color: isActive || isPassed ? AppColors.primary : AppColors.border,
                    borderRadius: BorderRadius.circular(999),
                  ),
                ),
              ),
            ),
          );
        }),
      ),
    );
  }

  Widget _buildBottomControls(YearReviewData review) {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 14),
      decoration: const BoxDecoration(
        color: AppColors.surface,
        border: Border(top: BorderSide(color: AppColors.border)),
      ),
      child: Row(
        children: [
          IconButton.outlined(
            tooltip: 'Previous Slide',
            onPressed: _currentSlide > 0 ? () => _goToSlide(_currentSlide - 1) : null,
            style: IconButton.styleFrom(
              foregroundColor: AppColors.textPrimary,
              side: const BorderSide(color: AppColors.border),
            ),
            icon: const Icon(Icons.chevron_left_rounded),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: ElevatedButton.icon(
              onPressed: () => showYearReviewShareSheet(
                context,
                review: review,
                initialKind: _kindForSlide(_currentSlide),
              ),
              icon: const Icon(Icons.ios_share_rounded, size: 18),
              label: Text('Share ${_kindForSlide(_currentSlide).shortTitle} Card'),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primary,
                foregroundColor: AppColors.textPrimary, // Golden Contrast Rule
                padding: const EdgeInsets.symmetric(vertical: 13),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                textStyle: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13.5),
              ),
            ),
          ),
          const SizedBox(width: 8),
          IconButton.outlined(
            tooltip: 'Next Slide',
            onPressed: _currentSlide < _totalSlides - 1
                ? () => _goToSlide(_currentSlide + 1)
                : null,
            style: IconButton.styleFrom(
              foregroundColor: AppColors.textPrimary,
              side: const BorderSide(color: AppColors.border),
            ),
            icon: const Icon(Icons.chevron_right_rounded),
          ),
        ],
      ),
    );
  }

  // Slide 1: Overview
  Widget _buildOverviewSlide(YearReviewData review) {
    final s = review.summary;
    final topMonth = s.topMonth;
    final name = _resolvedName(review.user.displayName, review.user.username);

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _SlideEyebrow(
            label: 'SLIDE 1 OF 5 · YEAR REWIND',
            title: '$name’s ${review.year} Cinema Story',
            subtitle:
                '${s.totalWatches} titles logged across movies and series over ${s.activeMonths} active months.',
          ),
          const SizedBox(height: 16),
          GridView.count(
            crossAxisCount: 2,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            mainAxisSpacing: 10,
            crossAxisSpacing: 10,
            childAspectRatio: 1.45,
            children: [
              _MetricCard(
                label: 'Total Watched',
                value: '${s.totalWatches}',
                sub: '${s.moviesCount} movies · ${s.tvShowsCount} shows',
                icon: Icons.local_movies_rounded,
                highlight: true,
              ),
              _MetricCard(
                label: 'Average Rating',
                value: s.averageRating > 0 ? '${s.averageRating.toStringAsFixed(1)}★' : '—',
                sub: '${s.ratedCount} rated titles',
                icon: Icons.star_rounded,
              ),
              _MetricCard(
                label: 'Peak Month',
                value: topMonth != null ? topMonth.month : '—',
                sub: topMonth != null ? '${topMonth.count} logs' : 'No activity yet',
                icon: Icons.local_fire_department_rounded,
              ),
              _MetricCard(
                label: 'Friends’ Picks Watched',
                value: '${review.influencers.totalSuggestionsWatched}',
                sub: '${review.influencers.totalSuggestionsReceived} suggestions received',
                icon: Icons.people_alt_rounded,
              ),
            ],
          ),
          const SizedBox(height: 16),
          _SectionCard(
            title: 'Your ${review.year} Card Preview',
            trailing: TextButton(
              onPressed: () => showYearReviewShareSheet(
                context,
                review: review,
                initialKind: YearReviewCardKind.overview,
              ),
              child: const Text(
                'Customize & Share',
                style: TextStyle(color: AppColors.textPrimary, fontWeight: FontWeight.w800),
              ),
            ),
            child: Center(
              child: SizedBox(
                width: 220,
                child: YearReviewShareCard(
                  review: review,
                  kind: YearReviewCardKind.overview,
                  format: YearReviewExportFormat.post,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // Slide 2: Top Influencers (Most Suggested + Best Suggestions + Leaderboard)
  Widget _buildInfluencersSlide(YearReviewData review) {
    final inf = review.influencers;
    final most = inf.mostSuggestedBy;
    final best = inf.bestSuggester;

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _SlideEyebrow(
            label: 'SLIDE 2 OF 5 · TOP INFLUENCERS',
            title: 'Who Shaped Your Watchlist',
            subtitle:
                'Celebrating the friends who suggested you the most titles and delivered the highest-rated recommendations in ${review.year}.',
          ),
          const SizedBox(height: 16),
          if (most == null && best == null)
            const _EmptySlideState(
              icon: Icons.group_add_outlined,
              title: 'No Friend Suggestions Yet',
              message:
                  'Tag friends in the "Suggested By" field when logging a movie or show to crown your Top Influencers next time!',
            )
          else ...[
            if (most != null)
              _InfluencerSpotlightCard(
                badge: 'SUGGESTED YOU THE MOST',
                influencer: most,
                headlineMetric:
                    '${most.suggestedCount} ${most.suggestedCount == 1 ? 'suggestion' : 'suggestions'}',
                subMetric:
                    '${most.watchedCount} watched · ${(most.avgRating ?? 0) > 0 ? '${most.avgRating!.toStringAsFixed(1)}★ avg' : 'unrated'}',
                icon: Icons.bolt_rounded,
                highlighted: true,
                onTap: () => _openUserProfile(most.userId),
              ),
            if (best != null) ...[
              const SizedBox(height: 12),
              _InfluencerSpotlightCard(
                badge: 'BEST SUGGESTIONS OF ${review.year}',
                influencer: best,
                headlineMetric: (best.avgRating ?? 0) > 0
                    ? '${best.avgRating!.toStringAsFixed(1)}★ Average Rating'
                    : '${best.watchedCount} Watched',
                subMetric: best.bestPick != null
                    ? 'Standout pick: ${best.bestPick!.title}${best.bestPick!.rating != null ? ' (${best.bestPick!.rating!.toStringAsFixed(1)}★)' : ''}'
                    : '${best.suggestedCount} total suggestions',
                icon: Icons.workspace_premium_rounded,
                highlighted: false,
                onTap: () => _openUserProfile(best.userId),
              ),
            ],
            if (inf.topInfluencers.isNotEmpty) ...[
              const SizedBox(height: 16),
              _SectionCard(
                title: 'Full Influencer Leaderboard',
                child: Column(
                  children: inf.topInfluencers.asMap().entries.map((entry) {
                    final idx = entry.key;
                    final person = entry.value;
                    final personName = _resolvedName(person.displayName, person.username);
                    return InkWell(
                      onTap: () => _openUserProfile(person.userId),
                      borderRadius: BorderRadius.circular(12),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
                        child: Row(
                          children: [
                            Container(
                              width: 28,
                              height: 28,
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                color: idx == 0 ? AppColors.primary : AppColors.surfaceElevated,
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Text(
                                '#${idx + 1}',
                                style: const TextStyle(
                                  fontWeight: FontWeight.w900,
                                  fontSize: 12,
                                  color: AppColors.textPrimary,
                                ),
                              ),
                            ),
                            const SizedBox(width: 10),
                            WHAvatar(
                              imageUrl: person.profilePictureUrl,
                              name: personName,
                              radius: 18,
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    personName,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w800,
                                      fontSize: 14,
                                      color: AppColors.textPrimary,
                                    ),
                                  ),
                                  Text(
                                    '@${person.username} · ${person.watchedCount} watched',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontSize: 12,
                                      color: AppColors.textSecondary,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.end,
                              children: [
                                Text(
                                  '${person.suggestedCount} picks',
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w800,
                                    fontSize: 12.5,
                                    color: AppColors.textPrimary,
                                  ),
                                ),
                                Text(
                                  (person.avgRating ?? 0) > 0
                                      ? '${person.avgRating!.toStringAsFixed(1)}★ avg'
                                      : 'Unrated',
                                  style: const TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w600,
                                    color: AppColors.textSecondary,
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    );
                  }).toList(),
                ),
              ),
            ],
          ],
        ],
      ),
    );
  }

  // Slide 3: Favorite Genres & All Genres Watched
  Widget _buildGenresSlide(YearReviewData review) {
    final favs = review.genres.favoriteGenres;
    final all = review.genres.allGenres;

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _SlideEyebrow(
            label: 'SLIDE 3 OF 5 · FAVORITE & ALL GENRES',
            title: 'Your ${review.year} Genre DNA',
            subtitle:
                '${all.length} distinct ${all.length == 1 ? 'genre' : 'genres'} explored this year, topped by ${favs.isNotEmpty ? favs.first.name : 'your favorites'}.',
          ),
          const SizedBox(height: 16),
          if (all.isEmpty)
            _EmptySlideState(
              icon: Icons.category_outlined,
              title: 'No Genres Recorded Yet',
              message:
                  'Log watched movies and series in ${review.year} to unlock your favorite and complete genre breakdown.',
            )
          else ...[
            _SectionCard(
              title: 'Top Favorite Genres',
              child: Column(
                children: favs.asMap().entries.map((entry) {
                  final i = entry.key;
                  final g = entry.value;
                  return Padding(
                    padding: EdgeInsets.only(bottom: i == favs.length - 1 ? 0 : 12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Row(
                              children: [
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                  decoration: BoxDecoration(
                                    color: i == 0 ? AppColors.primary : AppColors.surfaceElevated,
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  child: Text(
                                    '#${i + 1}',
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w900,
                                      fontSize: 12,
                                      color: AppColors.textPrimary,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Text(
                                  g.name,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w800,
                                    fontSize: 15,
                                    color: AppColors.textPrimary,
                                  ),
                                ),
                              ],
                            ),
                            Text(
                              '${g.count} watched (${g.percentage}%) · ${(g.avgRating ?? 0) > 0 ? '${g.avgRating!.toStringAsFixed(1)}★' : '—'}',
                              style: const TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w700,
                                color: AppColors.textSecondary,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(999),
                          child: LinearProgressIndicator(
                            value: (g.percentage / 100).clamp(0.06, 1.0),
                            minHeight: 8,
                            backgroundColor: AppColors.surfaceElevated,
                            valueColor: AlwaysStoppedAnimation<Color>(
                              i == 0 ? AppColors.primary : AppColors.primaryDark,
                            ),
                          ),
                        ),
                      ],
                    ),
                  );
                }).toList(),
              ),
            ),
            const SizedBox(height: 14),
            _SectionCard(
              title: 'All ${all.length} Genres You Watched',
              child: Wrap(
                spacing: 8,
                runSpacing: 8,
                children: all.map((g) {
                  return Container(
                    padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
                    decoration: BoxDecoration(
                      color: AppColors.surfaceElevated,
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(color: AppColors.border),
                    ),
                    child: Text(
                      '${g.name} · ${g.count}${(g.avgRating ?? 0) > 0 ? ' (${g.avgRating!.toStringAsFixed(1)}★)' : ''}',
                      style: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        color: AppColors.textPrimary,
                      ),
                    ),
                  );
                }).toList(),
              ),
            ),
          ],
        ],
      ),
    );
  }

  // Slide 4: Favorite Shows & Movies (Top Rated)
  Widget _buildFavoritesSlide(YearReviewData review) {
    final List<YearReviewFavoriteItem> items;
    switch (_favoriteFilter) {
      case _FavoriteFilter.movie:
        items = review.favorites.topMovies;
        break;
      case _FavoriteFilter.tv:
        items = review.favorites.topShows;
        break;
      case _FavoriteFilter.all:
        items = review.favorites.topRatedOverall;
        break;
    }

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _SlideEyebrow(
            label: 'SLIDE 4 OF 5 · FAVORITE MOVIES & SHOWS',
            title: 'Your Top-Rated Favorites',
            subtitle: 'Highest-rated movies and series from your ${review.year} watches.',
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              _FilterPill(
                label: 'Overall (${review.favorites.topRatedOverall.length})',
                selected: _favoriteFilter == _FavoriteFilter.all,
                onTap: () => setState(() => _favoriteFilter = _FavoriteFilter.all),
              ),
              const SizedBox(width: 8),
              _FilterPill(
                label: 'Movies (${review.favorites.topMovies.length})',
                selected: _favoriteFilter == _FavoriteFilter.movie,
                onTap: () => setState(() => _favoriteFilter = _FavoriteFilter.movie),
              ),
              const SizedBox(width: 8),
              _FilterPill(
                label: 'Series (${review.favorites.topShows.length})',
                selected: _favoriteFilter == _FavoriteFilter.tv,
                onTap: () => setState(() => _favoriteFilter = _FavoriteFilter.tv),
              ),
            ],
          ),
          const SizedBox(height: 14),
          if (items.isEmpty)
            _EmptySlideState(
              icon: Icons.star_outline_rounded,
              title: 'No Rated Titles Yet',
              message:
                  'Rate the titles you watch in ${review.year} on our 10-point scale to spotlight them here.',
            )
          else
            Column(
              children: items.asMap().entries.map((entry) {
                final idx = entry.key;
                final item = entry.value;
                return Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: InkWell(
                    onTap: () => context.push('/details/${item.mediaType}/${item.tmdbId}'),
                    borderRadius: BorderRadius.circular(16),
                    child: Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: idx == 0 ? AppColors.primary.withValues(alpha: 0.2) : AppColors.surface,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(
                          color: idx == 0 ? AppColors.primaryDark : AppColors.border,
                        ),
                      ),
                      child: Row(
                        children: [
                          Container(
                            width: 28,
                            height: 28,
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: idx == 0 ? AppColors.primary : AppColors.surfaceElevated,
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              '#${idx + 1}',
                              style: const TextStyle(
                                fontWeight: FontWeight.w900,
                                fontSize: 12,
                                color: AppColors.textPrimary,
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          TMDBPosterImage(
                            posterPath: item.posterPath,
                            width: 48,
                            height: 70,
                            borderRadius: 10,
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  item.title,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w800,
                                    fontSize: 14.5,
                                    color: AppColors.textPrimary,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  item.mediaType == 'tv' ? 'TV Series' : 'Movie',
                                  style: const TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                    color: AppColors.textSecondary,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                            decoration: BoxDecoration(
                              color: AppColors.primary,
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: Text(
                              item.rating != null ? '${item.rating!.toStringAsFixed(1)}★' : '★',
                              style: const TextStyle(
                                fontWeight: FontWeight.w900,
                                fontSize: 13,
                                color: AppColors.textPrimary,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              }).toList(),
            ),
        ],
      ),
    );
  }

  // Slide 5: Share Studio
  Widget _buildShareStudioSlide(YearReviewData review) {
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _SlideEyebrow(
            label: 'SLIDE 5 OF 5 · SHARE YOUR REWIND',
            title: 'Share as a Story, Post, or Link',
            subtitle:
                'Export any of your ${review.year} review cards directly to Instagram Stories, download/share a social post image, or send your live link.',
          ),
          const SizedBox(height: 16),
          Center(
            child: SizedBox(
              width: 245,
              child: YearReviewShareCard(
                review: review,
                kind: YearReviewCardKind.summary,
                format: YearReviewExportFormat.story,
              ),
            ),
          ),
          const SizedBox(height: 16),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              onPressed: () => showYearReviewShareSheet(
                context,
                review: review,
                initialKind: YearReviewCardKind.summary,
                initialFormat: YearReviewExportFormat.story,
              ),
              icon: const Icon(Icons.camera_alt_outlined),
              label: const Text('Share to Instagram Story (9:16)'),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primary,
                foregroundColor: AppColors.textPrimary, // Golden Contrast Rule
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                textStyle: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14.5),
              ),
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () => showYearReviewShareSheet(
                    context,
                    review: review,
                    initialKind: YearReviewCardKind.summary,
                    initialFormat: YearReviewExportFormat.post,
                  ),
                  icon: const Icon(Icons.crop_portrait_rounded, size: 18),
                  label: const Text('Post Card (4:5)'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppColors.textPrimary,
                    backgroundColor: AppColors.surface,
                    side: const BorderSide(color: AppColors.border),
                    padding: const EdgeInsets.symmetric(vertical: 13),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                    textStyle: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () => _copyShareLink(review),
                  icon: const Icon(Icons.link_rounded, size: 18),
                  label: const Text('Copy Link'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppColors.textPrimary,
                    backgroundColor: AppColors.surface,
                    side: const BorderSide(color: AppColors.border),
                    padding: const EdgeInsets.symmetric(vertical: 13),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                    textStyle: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildAllCardsGallery(YearReviewData review) {
    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
      itemCount: YearReviewCardKind.values.length,
      separatorBuilder: (_, __) => const SizedBox(height: 18),
      itemBuilder: (context, index) {
        final kind = YearReviewCardKind.values[index];
        return Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: AppColors.border),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      kind.label,
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w900,
                        color: AppColors.textPrimary,
                      ),
                    ),
                  ),
                  ElevatedButton.icon(
                    onPressed: () => showYearReviewShareSheet(
                      context,
                      review: review,
                      initialKind: kind,
                    ),
                    icon: const Icon(Icons.ios_share_rounded, size: 16),
                    label: const Text('Share'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.primary,
                      foregroundColor: AppColors.textPrimary,
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                      textStyle: const TextStyle(fontWeight: FontWeight.w800, fontSize: 12.5),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Center(
                child: SizedBox(
                  width: 260,
                  child: YearReviewShareCard(
                    review: review,
                    kind: kind,
                    format: YearReviewExportFormat.post,
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  void _openUserProfile(String userId) {
    if (userId.trim().isEmpty) return;
    context.push('/profile/$userId');
  }
}

class _SlideEyebrow extends StatelessWidget {
  final String label;
  final String title;
  final String subtitle;

  const _SlideEyebrow({
    required this.label,
    required this.title,
    required this.subtitle,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
          decoration: BoxDecoration(
            color: AppColors.primary,
            borderRadius: BorderRadius.circular(999),
          ),
          child: Text(
            label,
            style: const TextStyle(
              fontSize: 10.5,
              fontWeight: FontWeight.w900,
              letterSpacing: 0.9,
              color: AppColors.textPrimary, // Golden Contrast Rule
            ),
          ),
        ),
        const SizedBox(height: 8),
        Text(
          title,
          style: const TextStyle(
            fontSize: 23,
            fontWeight: FontWeight.w900,
            color: AppColors.textPrimary,
            height: 1.15,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          subtitle,
          style: const TextStyle(
            fontSize: 13.5,
            color: AppColors.textSecondary,
            height: 1.35,
          ),
        ),
      ],
    );
  }
}

class _MetricCard extends StatelessWidget {
  final String label;
  final String value;
  final String sub;
  final IconData icon;
  final bool highlight;

  const _MetricCard({
    required this.label,
    required this.value,
    required this.sub,
    required this.icon,
    this.highlight = false,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: highlight ? AppColors.primary : AppColors.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: highlight ? AppColors.primaryDark : AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Row(
            children: [
              Icon(icon, size: 17, color: AppColors.textPrimary),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    color: highlight ? AppColors.textPrimary : AppColors.textSecondary,
                  ),
                ),
              ),
            ],
          ),
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.w900,
              color: AppColors.textPrimary,
            ),
          ),
          Text(
            sub,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: highlight ? AppColors.textPrimary : AppColors.textSecondary,
            ),
          ),
        ],
      ),
    );
  }
}

class _SectionCard extends StatelessWidget {
  final String title;
  final Widget child;
  final Widget? trailing;

  const _SectionCard({
    required this.title,
    required this.child,
    this.trailing,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  title,
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w900,
                    color: AppColors.textPrimary,
                  ),
                ),
              ),
              if (trailing != null) trailing!,
            ],
          ),
          const SizedBox(height: 12),
          child,
        ],
      ),
    );
  }
}

class _InfluencerSpotlightCard extends StatelessWidget {
  final String badge;
  final YearReviewInfluencer influencer;
  final String headlineMetric;
  final String subMetric;
  final IconData icon;
  final bool highlighted;
  final VoidCallback onTap;

  const _InfluencerSpotlightCard({
    required this.badge,
    required this.influencer,
    required this.headlineMetric,
    required this.subMetric,
    required this.icon,
    required this.highlighted,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final name = _resolvedName(influencer.displayName, influencer.username);
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(18),
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: highlighted ? AppColors.primary.withValues(alpha: 0.25) : AppColors.surface,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: highlighted ? AppColors.primaryDark : AppColors.border,
          ),
        ),
        child: Row(
          children: [
            WHAvatar(
              imageUrl: influencer.profilePictureUrl,
              name: name,
              radius: 24,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(icon, size: 14, color: AppColors.textPrimary),
                      const SizedBox(width: 4),
                      Text(
                        badge,
                        style: const TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w900,
                          letterSpacing: 0.8,
                          color: AppColors.textSecondary,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 3),
                  Text(
                    '$name (@${influencer.username})',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 15.5,
                      fontWeight: FontWeight.w900,
                      color: AppColors.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    headlineMetric,
                    style: const TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w800,
                      color: AppColors.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subMetric,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 12,
                      color: AppColors.textSecondary,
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

class _FilterPill extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _FilterPill({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(999),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 8),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: selected ? AppColors.primary : AppColors.surface,
            borderRadius: BorderRadius.circular(999),
            border: Border.all(color: selected ? AppColors.primaryDark : AppColors.border),
          ),
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w800,
              color: AppColors.textPrimary,
            ),
          ),
        ),
      ),
    );
  }
}

class _EmptySlideState extends StatelessWidget {
  final IconData icon;
  final String title;
  final String message;

  const _EmptySlideState({
    required this.icon,
    required this.title,
    required this.message,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        children: [
          Icon(icon, size: 36, color: AppColors.textSecondary),
          const SizedBox(height: 10),
          Text(
            title,
            style: const TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w800,
              color: AppColors.textPrimary,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            message,
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 13.5,
              color: AppColors.textSecondary,
              height: 1.4,
            ),
          ),
        ],
      ),
    );
  }
}
