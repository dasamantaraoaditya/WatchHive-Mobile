import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/error_handler.dart';
import '../../../shared/models/suggestion.dart';
import '../../../shared/models/user.dart';
import '../../../shared/models/smart_suggest.dart';
import '../../../shared/widgets/shared_widgets.dart';
import '../../search/repositories/search_repository.dart';
import '../../feed/widgets/smart_suggest_deck_sheet.dart';
import '../../auth/providers/auth_provider.dart';
import '../../profile/widgets/add_friends_sheet.dart';
import '../repositories/suggestions_repository.dart';
import '../providers/suggestors_provider.dart';
import 'suggestion_card.dart';
import 'smart_suggest_grid_card.dart';

class SuggestionsTab extends ConsumerStatefulWidget {
  final Function(int tmdbId, String mediaType, User? suggestor)? onTapMedia;

  const SuggestionsTab({super.key, this.onTapMedia});

  @override
  ConsumerState<SuggestionsTab> createState() => _SuggestionsTabState();
}

class _SuggestionsTabState extends ConsumerState<SuggestionsTab> {
  int _selectedSubTab = 0; // 0: Received Suggestions, 1: SmartSuggest, 2: Suggested Items
  late final PageController _pageController;
  String _smartMode = 'social';
  List<SmartSuggestItem> _smartItems = [];
  bool _isSmartLoading = true;
  List<GroupedSuggestion> _receivedGroups = [];
  List<GroupedSuggestion> _sentGroups = [];
  bool _isLoading = true;
  String? _error;
  String _searchQuery = '';
  String _sortBy = 'recent-desc';
  String? _suggestedByFilter;

  static const _suggestionsSortOptions = [
    WHSortOption(value: 'recent-desc', label: 'Recently Suggested'),
    WHSortOption(value: 'recent-asc', label: 'Oldest Suggested'),
    WHSortOption(value: 'title-asc', label: 'Title: A-Z'),
    WHSortOption(value: 'title-desc', label: 'Title: Z-A'),
  ];

  @override
  void initState() {
    super.initState();
    _pageController = PageController(initialPage: _selectedSubTab);
    _fetchSuggestions();
    _fetchSmartSuggestions();
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  void _onTabSelected(int index) {
    if (_selectedSubTab == index) return;
    HapticFeedback.selectionClick();
    setState(() {
      _selectedSubTab = index;
    });
    _pageController.animateToPage(
      index,
      duration: const Duration(milliseconds: 250),
      curve: Curves.easeInOutCubic,
    );
    if (index == 1 && _smartItems.isEmpty) {
      _fetchSmartSuggestions();
    }
  }

  Future<void> _fetchSmartSuggestions({bool regenerate = false}) async {
    setState(() => _isSmartLoading = true);
    try {
      final repo = ref.read(suggestionsRepositoryProvider);
      final user = ref.read(authStateProvider).value?.user;
      final res = await repo.getSmartSuggestions(
        mode: _smartMode,
        limit: 16,
        languages: user?.savedLanguages,
        genres: user?.savedGenres,
        excludeIds: regenerate ? _smartItems.map((e) => e.tmdbId).toList() : null,
        seed: regenerate ? DateTime.now().millisecondsSinceEpoch : null,
      );
      if (mounted) {
        setState(() {
          _smartItems = res.items;
          _isSmartLoading = false;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() => _isSmartLoading = false);
      }
    }
  }

  Future<void> _fetchSuggestions({bool showLoading = true}) async {
    if (showLoading) {
      setState(() {
        _isLoading = true;
        _error = null;
      });
    }
    try {
      final repo = ref.read(suggestionsRepositoryProvider);
      final receivedFuture = repo.getMySuggestions().catchError((e) {
        return <GroupedSuggestion>[];
      });
      final sentFuture = repo.getSentSuggestions().catchError((e) {
        return <GroupedSuggestion>[];
      });

      final results = await Future.wait([receivedFuture, sentFuture]);
      if (mounted) {
        setState(() {
          _receivedGroups = results[0];
          _sentGroups = results[1];
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          if (showLoading) _error = AppErrorHandler.toUserFriendlyMessage(e);
          _isLoading = false;
        });
      }
    }
  }

  Widget _buildSubTabButton({
    required int index,
    required IconData icon,
    required String label,
    required String badgeText,
    bool isAi = false,
  }) {
    final isSelected = _selectedSubTab == index;
    return GestureDetector(
      onTap: () => _onTabSelected(index),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        curve: Curves.easeInOut,
        padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 9),
        decoration: BoxDecoration(
          color: isSelected ? AppColors.surfaceElevated : Colors.transparent,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: isSelected ? AppColors.primary.withValues(alpha: 0.6) : AppColors.border,
            width: isSelected ? 1.2 : 0.8,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              icon,
              size: 14,
              color: isSelected ? AppColors.primary : AppColors.textMuted,
            ),
            const SizedBox(width: 4),
            Text(
              label,
              style: TextStyle(
                fontFamily: 'Inter',
                fontSize: 11,
                fontWeight: isSelected ? FontWeight.w800 : FontWeight.w600,
                color: isSelected ? AppColors.textPrimary : AppColors.textMuted,
              ),
            ),
            const SizedBox(width: 5),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
              decoration: BoxDecoration(
                color: isAi
                    ? AppColors.primary
                    : (isSelected
                        ? AppColors.primary.withValues(alpha: 0.15)
                        : AppColors.surfaceElevated),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                badgeText,
                style: TextStyle(
                  fontFamily: 'Inter',
                  fontSize: 9,
                  fontWeight: FontWeight.w900,
                  color: isAi
                      ? AppColors.textPrimary
                      : (isSelected ? AppColors.primaryDark : AppColors.textMuted),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSmartModeChip(String modeKey, String label, IconData icon) {
    final isSelected = _smartMode == modeKey;
    return GestureDetector(
      onTap: () {
        if (_smartMode != modeKey) {
          HapticFeedback.selectionClick();
          setState(() {
            _smartMode = modeKey;
          });
          _fetchSmartSuggestions();
        }
      },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: isSelected ? AppColors.primary : AppColors.surfaceElevated,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: isSelected ? AppColors.primary : AppColors.border,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              size: 13,
              color: isSelected ? AppColors.textPrimary : AppColors.textSecondary,
            ),
            const SizedBox(width: 4),
            Text(
              label,
              style: TextStyle(
                fontFamily: 'Inter',
                fontSize: 10,
                fontWeight: isSelected ? FontWeight.w900 : FontWeight.w700,
                color: isSelected ? AppColors.textPrimary : AppColors.textSecondary,
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        // Sub-tabs Toggle: Received Suggestions vs SmartSuggest vs Suggested Items & Suggest to Friends Action
        _buildTopTabsRow(),

        Expanded(
          child: PageView(
            controller: _pageController,
            onPageChanged: (index) {
              HapticFeedback.selectionClick();
              setState(() {
                _selectedSubTab = index;
              });
              if (index == 1 && _smartItems.isEmpty) {
                _fetchSmartSuggestions();
              }
            },
            children: [
              _buildSuggestionsGroupView(isSent: false),
              _buildSmartSuggestView(),
              _buildSuggestionsGroupView(isSent: true),
            ],
          ),
        ),
      ],
    );
  }

  List<WHSuggestorOption> _mergeSuggestors({
    required List<WHSuggestorOption> apiSuggestors,
    required Iterable<User> users,
  }) {
    final map = <String, WHSuggestorOption>{};
    for (final s in apiSuggestors) {
      map[s.id] = WHSuggestorOption(
        id: s.id,
        username: s.username,
        displayName: s.displayName,
        profilePictureUrl: s.profilePictureUrl,
        count: 0,
        totalCount: s.totalCount,
        isFollowing: s.isFollowing,
        isFriend: s.isFriend,
      );
    }
    for (final u in users) {
      if (u.id.isEmpty) continue;
      final existing = map[u.id];
      if (existing != null) {
        map[u.id] = WHSuggestorOption(
          id: existing.id,
          username: existing.username,
          displayName: existing.displayName,
          profilePictureUrl: existing.profilePictureUrl,
          count: existing.count + 1,
          totalCount: existing.totalCount,
          isFollowing: existing.isFollowing,
          isFriend: existing.isFriend,
        );
      } else {
        map[u.id] = WHSuggestorOption(
          id: u.id,
          username: u.username,
          displayName: u.displayName,
          profilePictureUrl: u.profilePictureUrl,
          count: 1,
          totalCount: 1,
        );
      }
    }
    final list = map.values.toList()
      ..sort((a, b) {
        if (b.count != a.count) return b.count.compareTo(a.count);
        if (b.totalCount != a.totalCount) return b.totalCount.compareTo(a.totalCount);
        return (a.displayName ?? a.username)
            .toLowerCase()
            .compareTo((b.displayName ?? b.username).toLowerCase());
      });
    return list;
  }

  Widget _buildSmartSuggestView() {
    final suggestorsAsync = ref.watch(suggestorsProvider);
    final smartSuggestors = _mergeSuggestors(
      apiSuggestors: mapSuggestorsForScope(suggestorsAsync.valueOrNull ?? const [], 'suggestions'),
      users: _smartItems.map((it) => it.suggestedBy).whereType<User>(),
    );

    final filteredSmartItems = _smartItems.where((it) {
      if (_suggestedByFilter != null) {
        if (_suggestedByFilter == 'any') {
          if (it.suggestedBy == null || it.suggestedBy!.id.isEmpty) return false;
        } else if (it.suggestedBy?.id != _suggestedByFilter) {
          return false;
        }
      }
      if (_searchQuery.isEmpty) return true;
      final q = _searchQuery.toLowerCase();
      final title = it.title.toLowerCase();
      final overview = (it.overview ?? '').toLowerCase();
      final genres = it.genreNames.map((g) => g.toLowerCase()).join(' ');
      return title.contains(q) || overview.contains(q) || genres.contains(q);
    }).toList();

    return RefreshIndicator(
      onRefresh: () async {
        await _fetchSmartSuggestions(regenerate: true);
      },
      color: AppColors.primary,
      child: Column(
        children: [
          // Mode Selector & Launch Deck Banner
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 6, 16, 6),
            child: Row(
              children: [
                Expanded(
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        _buildSmartModeChip('social', 'Hive Mind', Icons.group),
                        const SizedBox(width: 6),
                        _buildSmartModeChip('watchlist', 'Watchlist Gems', Icons.bookmark),
                        const SizedBox(width: 6),
                        _buildSmartModeChip('explore', 'Explore', Icons.explore),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                InkWell(
                  onTap: _isSmartLoading ? null : () {
                    HapticFeedback.lightImpact();
                    _fetchSmartSuggestions(regenerate: true);
                  },
                  borderRadius: BorderRadius.circular(10),
                  child: Container(
                    padding: const EdgeInsets.all(6),
                    decoration: BoxDecoration(
                      color: AppColors.surface,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: AppColors.border),
                    ),
                    child: const Icon(Icons.refresh, size: 16, color: AppColors.textPrimary),
                  ),
                ),
                const SizedBox(width: 6),
                InkWell(
                  onTap: () {
                    HapticFeedback.lightImpact();
                    SmartSuggestDeckSheet.show(context, initialMode: _smartMode);
                  },
                  borderRadius: BorderRadius.circular(10),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    decoration: BoxDecoration(
                      color: AppColors.primary.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: AppColors.primary.withValues(alpha: 0.3)),
                    ),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.style, size: 14, color: AppColors.primaryDark),
                        SizedBox(width: 4),
                        Text(
                          'Deck',
                          style: TextStyle(
                            fontFamily: 'Inter',
                            fontSize: 11,
                            fontWeight: FontWeight.w900,
                            color: AppColors.primaryDark,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),

          // Filter & Search Bar
          WHFilterBar(
            search: _searchQuery,
            onSearchChanged: (val) => setState(() => _searchQuery = val.trim()),
            placeholder: 'Search smart recommendations…',
            sortBy: _sortBy,
            sortOptions: _suggestionsSortOptions,
            onSortChanged: (val) => setState(() => _sortBy = val),
            suggestedByFilter: _suggestedByFilter,
            onSuggestedByFilterChanged: (val) => setState(() => _suggestedByFilter = val),
            suggestorOptions: smartSuggestors,
            isSuggestorsLoading: suggestorsAsync.isLoading,
            count: filteredSmartItems.length,
            countLabel: 'Smart Recommendations',
            isLoading: _isSmartLoading,
          ),

          Expanded(
            child: _isSmartLoading
                ? const WHSkeletonGrid(
                    padding: EdgeInsets.fromLTRB(16, 8, 16, 16),
                  )
                : filteredSmartItems.isEmpty
                    ? Center(
                        child: Padding(
                          padding: const EdgeInsets.all(32),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Container(
                                padding: const EdgeInsets.all(20),
                                decoration: BoxDecoration(
                                  color: Colors.amber.withValues(alpha: 0.1),
                                  shape: BoxShape.circle,
                                  border: Border.all(color: Colors.amber.withValues(alpha: 0.2)),
                                ),
                                child: const Icon(
                                  Icons.psychology,
                                  size: 48,
                                  color: Colors.amber,
                                ),
                              ),
                              const SizedBox(height: 16),
                              Text(
                                (_searchQuery.isNotEmpty || _suggestedByFilter != null)
                                    ? 'No Matching Recommendations'
                                    : 'Building Your Taste Graph',
                                style: const TextStyle(
                                  fontFamily: 'Inter',
                                  color: AppColors.textPrimary,
                                  fontSize: 16,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              const SizedBox(height: 8),
                              Text(
                                (_searchQuery.isNotEmpty || _suggestedByFilter != null)
                                    ? 'No smart recommendations match your current filters.'
                                    : 'SmartSuggest learns from your logged entries and friend network. Log a few more watches to see personalized recommendations!',
                                textAlign: TextAlign.center,
                                style: const TextStyle(
                                  fontFamily: 'Inter',
                                  color: AppColors.textMuted,
                                  fontSize: 13,
                                  height: 1.4,
                                ),
                              ),
                              if (_searchQuery.isNotEmpty || _suggestedByFilter != null) ...[
                                const SizedBox(height: 16),
                                OutlinedButton.icon(
                                  onPressed: () {
                                    setState(() {
                                      _searchQuery = '';
                                      _suggestedByFilter = null;
                                    });
                                  },
                                  icon: const Icon(Icons.clear_all_rounded, size: 18),
                                  style: OutlinedButton.styleFrom(
                                    foregroundColor: AppColors.textPrimary,
                                    side: const BorderSide(color: AppColors.primary, width: 1.5),
                                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                                  ),
                                  label: const Text('Clear All Filters', style: TextStyle(fontWeight: FontWeight.w800)),
                                ),
                              ],
                            ],
                          ),
                        ),
                      )
                    : CustomScrollView(
                        key: const PageStorageKey('smart_suggestions_scroll'),
                        physics: const AlwaysScrollableScrollPhysics(),
                        slivers: [
                          SliverPadding(
                            padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                            sliver: SliverGrid(
                              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                                crossAxisCount: 2,
                                mainAxisSpacing: 14,
                                crossAxisSpacing: 14,
                                childAspectRatio: 0.63,
                              ),
                              delegate: SliverChildBuilderDelegate(
                                (ctx, i) => SmartSuggestGridCard(
                                  item: filteredSmartItems[i],
                                  onLogged: _fetchSmartSuggestions,
                                ),
                                childCount: filteredSmartItems.length,
                              ),
                            ),
                          ),
                          const SliverToBoxAdapter(
                            child: Padding(
                              padding: EdgeInsets.only(bottom: 80),
                              child: WHBeeLoadingFooter(
                                isLoadingMore: false,
                                hasMore: false,
                              ),
                            ),
                          ),
                        ],
                      ),
          ),
        ],
      ),
    );
  }

  Widget _buildSuggestionsGroupView({required bool isSent}) {
    final suggestorsAsync = ref.watch(suggestorsProvider);
    final receivedSuggestors = !isSent
        ? _mergeSuggestors(
            apiSuggestors: mapSuggestorsForScope(suggestorsAsync.valueOrNull ?? const [], 'suggestions'),
            users: _receivedGroups.expand((g) {
              final seen = <String>{};
              return g.suggestors.where((u) => seen.add(u.id));
            }),
          )
        : const <WHSuggestorOption>[];

    final currentList = isSent ? _sentGroups : _receivedGroups;
    final filteredGroups = currentList.where((g) {
      if (!isSent && _suggestedByFilter != null && _suggestedByFilter != 'any') {
        if (!g.suggestors.any((s) => s.id == _suggestedByFilter)) {
          return false;
        }
      }
      if (_searchQuery.isEmpty) return true;
      final q = _searchQuery.toLowerCase();
      final tmdbStr = g.tmdbId.toString();
      final names = !isSent
          ? g.suggestors.map((s) => '${s.displayName} ${s.username}').join(' ').toLowerCase()
          : g.recipients.map((r) => '${r.displayName} ${r.username}').join(' ').toLowerCase();
      final mediaType = g.mediaType == 'tv' ? 'tv' : 'movie';
      final cachedDetails = ref.watch(tmdbMediaDetailsProvider((tmdbId: g.tmdbId, mediaType: mediaType))).value;
      final title = ((cachedDetails?['title'] ?? cachedDetails?['name'] ?? '') as String).toLowerCase();
      return tmdbStr.contains(q) || names.contains(q) || title.contains(q);
    }).toList();

    filteredGroups.sort((a, b) {
      final parts = _sortBy.split('-');
      final field = parts[0];
      final order = parts.length > 1 ? parts[1] : 'desc';

      if (field == 'recent') {
        final dateA = DateTime.tryParse(a.suggestions.firstOrNull?.createdAt ?? '')?.millisecondsSinceEpoch ?? 0;
        final dateB = DateTime.tryParse(b.suggestions.firstOrNull?.createdAt ?? '')?.millisecondsSinceEpoch ?? 0;
        return order == 'desc' ? dateB.compareTo(dateA) : dateA.compareTo(dateB);
      } else if (field == 'title') {
        final mediaTypeA = a.mediaType == 'tv' ? 'tv' : 'movie';
        final mediaTypeB = b.mediaType == 'tv' ? 'tv' : 'movie';
        final detailsA = ref.watch(tmdbMediaDetailsProvider((tmdbId: a.tmdbId, mediaType: mediaTypeA))).value;
        final detailsB = ref.watch(tmdbMediaDetailsProvider((tmdbId: b.tmdbId, mediaType: mediaTypeB))).value;
        final titleA = ((detailsA?['title'] ?? detailsA?['name'] ?? 'Movie #${a.tmdbId}') as String).toLowerCase();
        final titleB = ((detailsB?['title'] ?? detailsB?['name'] ?? 'Movie #${b.tmdbId}') as String).toLowerCase();
        return order == 'desc' ? titleB.compareTo(titleA) : titleA.compareTo(titleB);
      }
      return 0;
    });

    return RefreshIndicator(
      onRefresh: _fetchSuggestions,
      color: AppColors.primary,
      child: Column(
        children: [
          // Filter & Search Bar
          WHFilterBar(
            search: _searchQuery,
            onSearchChanged: (val) => setState(() => _searchQuery = val.trim()),
            placeholder: !isSent
                ? 'Search received recommendations…'
                : 'Search items you suggested…',
            sortBy: _sortBy,
            sortOptions: _suggestionsSortOptions,
            onSortChanged: (val) => setState(() => _sortBy = val),
            suggestedByFilter: !isSent ? _suggestedByFilter : null,
            onSuggestedByFilterChanged: !isSent
                ? (val) => setState(() => _suggestedByFilter = val)
                : null,
            suggestorOptions: receivedSuggestors,
            isSuggestorsLoading: !isSent && suggestorsAsync.isLoading,
            count: filteredGroups.length,
            countLabel: (_searchQuery.isNotEmpty || (!isSent && _suggestedByFilter != null))
                ? (!isSent ? 'Matching Suggestions' : 'Matching Items')
                : (!isSent ? 'Titles Suggested' : 'Items Suggested'),
            isLoading: _isLoading,
          ),

          Expanded(
            child: _isLoading
                ? const WHSkeletonGrid(
                    padding: EdgeInsets.fromLTRB(16, 8, 16, 16),
                  )
                : _error != null
                    ? Center(
                        child: Padding(
                          padding: const EdgeInsets.all(32),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              const Icon(Icons.cloud_off_rounded, size: 48, color: AppColors.textMuted),
                              const SizedBox(height: 14),
                              const Text(
                                'Could not load suggestions',
                                style: TextStyle(fontFamily: 'Inter', fontSize: 16, fontWeight: FontWeight.bold, color: AppColors.textPrimary),
                              ),
                              const SizedBox(height: 8),
                              Text(
                                _error!,
                                textAlign: TextAlign.center,
                                style: const TextStyle(fontSize: 13, color: AppColors.textMuted, height: 1.4),
                              ),
                              const SizedBox(height: 18),
                              ElevatedButton.icon(
                                onPressed: _fetchSuggestions,
                                icon: const Icon(Icons.refresh_rounded, size: 18),
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: AppColors.primary,
                                  foregroundColor: Colors.black,
                                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                                  padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                                ),
                                label: const Text('Tap to Retry', style: TextStyle(fontWeight: FontWeight.bold)),
                              ),
                            ],
                          ),
                        ),
                      )
                    : filteredGroups.isEmpty
                        ? Center(
                            child: Padding(
                              padding: const EdgeInsets.all(32),
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Container(
                                    padding: const EdgeInsets.all(20),
                                    decoration: BoxDecoration(
                                      color: Colors.amber.withValues(alpha: 0.1),
                                      shape: BoxShape.circle,
                                      border: Border.all(color: Colors.amber.withValues(alpha: 0.2)),
                                    ),
                                    child: Icon(
                                      !isSent ? Icons.lightbulb_outline_rounded : Icons.send_rounded,
                                      size: 48,
                                      color: Colors.amber,
                                    ),
                                  ),
                                  const SizedBox(height: 16),
                                  Text(
                                    _searchQuery.isNotEmpty
                                        ? 'No matches for "$_searchQuery"'
                                        : (!isSent && _suggestedByFilter != null)
                                            ? 'No suggestions from this friend'
                                            : (!isSent ? 'No Received Suggestions' : 'No Suggested Items Yet'),
                                    style: const TextStyle(
                                      fontFamily: 'Inter',
                                      color: AppColors.textPrimary,
                                      fontSize: 16,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                  const SizedBox(height: 8),
                                  Text(
                                    _searchQuery.isNotEmpty
                                        ? 'Try searching by a different name or ID'
                                        : (!isSent && _suggestedByFilter != null)
                                            ? 'No suggestions match your selected friend filter.'
                                            : (!isSent
                                                ? 'When your friends recommend movies or TV shows to you, they will show up here!'
                                                : 'You haven\'t recommended any titles to friends yet. Spread your cinema taste!'),
                                    textAlign: TextAlign.center,
                                    style: const TextStyle(
                                      fontFamily: 'Inter',
                                      color: AppColors.textMuted,
                                      fontSize: 13,
                                      height: 1.4,
                                    ),
                                  ),
                                  const SizedBox(height: 18),
                                  Wrap(
                                    alignment: WrapAlignment.center,
                                    spacing: 10,
                                    runSpacing: 8,
                                    children: [
                                      if (_searchQuery.isNotEmpty || (!isSent && _suggestedByFilter != null))
                                        OutlinedButton.icon(
                                          onPressed: () {
                                            setState(() {
                                              _searchQuery = '';
                                              if (!isSent) _suggestedByFilter = null;
                                            });
                                          },
                                          icon: const Icon(Icons.clear_all_rounded, size: 18),
                                          style: OutlinedButton.styleFrom(
                                            foregroundColor: AppColors.textPrimary,
                                            side: const BorderSide(color: AppColors.primary, width: 1.5),
                                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                                            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                                          ),
                                          label: const Text('Clear All Filters', style: TextStyle(fontWeight: FontWeight.bold)),
                                        )
                                      else
                                        OutlinedButton.icon(
                                          onPressed: () {
                                            final currentUser = ref.read(authStateProvider).value?.user;
                                            if (currentUser != null) {
                                              AddFriendsSheet.show(context, user: currentUser);
                                            } else {
                                              context.push('/search');
                                            }
                                          },
                                          icon: const Icon(Icons.person_search_rounded, size: 16, color: AppColors.primary),
                                          style: OutlinedButton.styleFrom(
                                            foregroundColor: AppColors.textPrimary,
                                            side: const BorderSide(color: AppColors.primary, width: 1.5),
                                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                                            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                                          ),
                                          label: const Text('Find Friends', style: TextStyle(fontWeight: FontWeight.bold)),
                                        ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                          )
                        : CustomScrollView(
                            key: PageStorageKey(isSent ? 'sent_suggestions_scroll' : 'received_suggestions_scroll'),
                            physics: const AlwaysScrollableScrollPhysics(),
                            slivers: [
                              SliverPadding(
                                padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                                sliver: SliverGrid(
                                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                                    crossAxisCount: 2,
                                    mainAxisSpacing: 14,
                                    crossAxisSpacing: 14,
                                    childAspectRatio: 0.63,
                                  ),
                                  delegate: SliverChildBuilderDelegate(
                                    (ctx, i) => SuggestionCard(
                                      group: filteredGroups[i],
                                      isSent: isSent,
                                      onRemove: () {
                                        final targetTmdbId = filteredGroups[i].tmdbId;
                                        setState(() {
                                          if (isSent) {
                                            _sentGroups.removeWhere((g) => g.tmdbId == targetTmdbId);
                                          } else {
                                            _receivedGroups.removeWhere((g) => g.tmdbId == targetTmdbId);
                                          }
                                        });
                                      },
                                      onRefresh: () => _fetchSuggestions(showLoading: false),
                                      onTapMedia: widget.onTapMedia,
                                    ),
                                    childCount: filteredGroups.length,
                                  ),
                                ),
                              ),
                              const SliverToBoxAdapter(
                                child: Padding(
                                  padding: EdgeInsets.only(bottom: 80),
                                  child: WHBeeLoadingFooter(
                                    isLoadingMore: false,
                                    hasMore: false,
                                  ),
                                ),
                              ),
                            ],
                          ),
          ),
        ],
      ),
    );
  }

  Widget _buildTopTabsRow() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 6),
      child: Row(
        children: [
          Expanded(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  _buildSubTabButton(
                    index: 0,
                    icon: Icons.inbox_rounded,
                    label: 'Suggestions',
                    badgeText: '${_receivedGroups.length}',
                  ),
                  const SizedBox(width: 6),
                  _buildSubTabButton(
                    index: 1,
                    icon: Icons.psychology,
                    label: 'SmartSuggest',
                    badgeText: 'AI',
                    isAi: true,
                  ),
                  const SizedBox(width: 6),
                  _buildSubTabButton(
                    index: 2,
                    icon: Icons.send_rounded,
                    label: 'Suggested',
                    badgeText: '${_sentGroups.length}',
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
