import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/theme/app_colors.dart';
import '../../../shared/models/models.dart';
import '../../../shared/models/user.dart';
import '../../../shared/widgets/shared_widgets.dart';
import '../repositories/search_repository.dart';
import '../../profile/repositories/user_repository.dart';
import '../../../core/utils/error_handler.dart';
import '../../onboarding/widgets/screen_guide_dialog.dart';
import '../../auth/providers/auth_provider.dart';

enum TrendingFilter {
  forYou('For You ✨', 'all', 'for_you'),
  allTrending('All Trending', 'all', 'trending'),
  trendingMovies('Movies', 'movie', 'trending'),
  trendingTv('TV Shows', 'tv', 'trending'),
  popularMovies('Popular Movies', 'movie', 'popular'),
  popularTv('Popular TV', 'tv', 'popular');

  final String label;
  final String mediaType;
  final String category; // 'for_you' | 'trending' | 'popular'
  const TrendingFilter(this.label, this.mediaType, this.category);
}

class SearchScreen extends ConsumerStatefulWidget {
  final int initialTab;
  const SearchScreen({super.key, this.initialTab = 0});

  @override
  ConsumerState<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends ConsumerState<SearchScreen>
    with SingleTickerProviderStateMixin {
  final _searchController = TextEditingController();
  final _focusNode = FocusNode();
  late final TabController _tabController;
  Timer? _debounceTimer;

  List<MediaResult> _mediaResults = [];
  String? _smartCorrectedQuery;
  List<User> _userResults = [];
  List<MediaResult> _discoveryMedia = [];
  List<User> _suggestedUsers = [];
  final Set<String> _seenSuggestedIds = {};
  List<Map<String, dynamic>> _communityBuzz = [];
  List<String> _recentSearches = [];

  TrendingFilter _selectedFilter = TrendingFilter.allTrending;
  bool _isSearching = false;
  bool _isDiscoveryLoading = true;
  bool _isSuggestedUsersLoading = true;
  String _query = '';
  int _searchRequestId = 0;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(
      length: 2,
      vsync: this,
      initialIndex: widget.initialTab.clamp(0, 1),
    );
    _loadInitialDiscovery();
    _focusNode.addListener(() {
      if (mounted) setState(() {});
    });
    if (widget.initialTab == 1) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          _focusNode.requestFocus();
        }
      });
    }
  }

  Future<void> _loadInitialDiscovery() async {
    final user = ref.read(authStateProvider).value?.user;
    if (user != null && user.hasSubstantivePreferences) {
      _selectedFilter = TrendingFilter.forYou;
    } else {
      _selectedFilter = TrendingFilter.allTrending;
    }
    _loadDiscoveryMedia(_selectedFilter);
    _loadSuggestedUsers();
    _loadCommunityBuzz();
    _loadRecentSearches();
  }

  Future<void> _loadRecentSearches() async {
    final list = await ref.read(searchRepositoryProvider).getRecentSearches();
    if (mounted) {
      setState(() => _recentSearches = list);
    }
  }

  Future<void> _loadCommunityBuzz() async {
    final list =
        await ref.read(searchRepositoryProvider).getCommunityTrending();
    if (mounted) {
      setState(() => _communityBuzz = list);
    }
  }

  Future<void> _loadDiscoveryMedia(TrendingFilter filter) async {
    setState(() {
      _selectedFilter = filter;
      _isDiscoveryLoading = true;
    });

    try {
      final repo = ref.read(searchRepositoryProvider);
      final List<MediaResult> results;

      if (filter.category == 'for_you') {
        final trending = await repo.getTrending(mediaType: 'all', timeWindow: 'week');
        final popMovies = await repo.getPopular(type: 'movie');
        final popTv = await repo.getPopular(type: 'tv');

        final user = ref.read(authStateProvider).value?.user;
        final preferredLangs = user?.savedLanguages.map((l) => l.toLowerCase()).toSet() ?? {};
        final preferredGenres = user?.savedGenreIds.toSet() ?? {};

        final map = <int, MediaResult>{};
        for (final m in [...trending, ...popMovies, ...popTv]) {
          map[m.id] = m;
        }

        final matched = <MediaResult>[];
        final others = <MediaResult>[];

        for (final m in map.values) {
          final langMatch = m.originalLanguage != null && preferredLangs.contains(m.originalLanguage);
          final genreMatch = m.genreIds.any((id) => preferredGenres.contains(id));
          if (langMatch || genreMatch) {
            matched.add(m);
          } else {
            others.add(m);
          }
        }

        matched.sort((a, b) => (b.voteAverage ?? 0).compareTo(a.voteAverage ?? 0));
        results = matched.isNotEmpty ? [...matched, ...others] : others;
      } else if (filter.category == 'popular') {
        results = await repo.getPopular(type: filter.mediaType);
      } else {
        results = await repo.getTrending(
            mediaType: filter.mediaType, timeWindow: 'week');
      }

      if (mounted) {
        setState(() {
          _discoveryMedia = results;
          _isDiscoveryLoading = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _isDiscoveryLoading = false);
    }
  }

  Future<void> _loadSuggestedUsers({bool refresh = false}) async {
    if (refresh && mounted) {
      setState(() => _isSuggestedUsersLoading = true);
    }
    try {
      final results = await ref.read(searchRepositoryProvider).getSuggestedUsers(
            refresh: refresh,
            excludeIds: refresh ? _seenSuggestedIds.toList() : const [],
          );
      if (mounted) {
        final ids = results.map((u) => u.id).toList();
        final hasUnseen = ids.any((id) => !_seenSuggestedIds.contains(id));
        if (!hasUnseen) {
          _seenSuggestedIds
            ..clear()
            ..addAll(ids);
        } else {
          _seenSuggestedIds.addAll(ids);
        }
        setState(() {
          _suggestedUsers = results;
          _isSuggestedUsersLoading = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _isSuggestedUsersLoading = false);
    }
  }

  void _onQueryChanged(String query) {
    setState(() {
      _query = query;
    });

    _debounceTimer?.cancel();

    final trimmed = query.trim();
    if (trimmed.length < 2) {
      _searchRequestId++;
      setState(() {
        _mediaResults = [];
        _userResults = [];
        _smartCorrectedQuery = null;
        _isSearching = false;
      });
      return;
    }

    setState(() => _isSearching = true);

    _debounceTimer = Timer(const Duration(milliseconds: 400), () {
      _executeSearch(trimmed);
    });
  }

  Future<void> _executeSearch(String trimmedQuery) async {
    if (!mounted) return;
    final requestId = ++_searchRequestId;
    setState(() => _isSearching = true);
    try {
      final repo = ref.read(searchRepositoryProvider);
      final futures = await Future.wait([
        repo.searchMediaSmart(trimmedQuery),
        repo.searchUsers(trimmedQuery),
      ]);
      if (!mounted || requestId != _searchRequestId) return;
      final smartMedia = futures[0] as SmartMediaSearchResult;
      setState(() {
        _mediaResults = smartMedia.results;
        _smartCorrectedQuery =
            smartMedia.isSmartCorrected ? smartMedia.correctedQuery : null;
        _userResults = futures[1] as List<User>;
        _isSearching = false;
      });
    } catch (_) {
      if (!mounted || requestId != _searchRequestId) return;
      setState(() {
        _mediaResults = [];
        _smartCorrectedQuery = null;
        _userResults = [];
        _isSearching = false;
      });
    }
  }

  void _onSubmittedSearch(String query) {
    _debounceTimer?.cancel();
    _focusNode.unfocus();
    final trimmed = query.trim();
    if (trimmed.isNotEmpty) {
      ref.read(searchRepositoryProvider).addRecentSearch(trimmed);
      _loadRecentSearches();
    }
    if (trimmed.length >= 2) {
      _executeSearch(trimmed);
    }
  }

  void _selectSearchTerm(String term) {
    _searchController.text = term;
    _searchController.selection = TextSelection.fromPosition(
      TextPosition(offset: term.length),
    );
    setState(() {
      _query = term;
    });
    _onSubmittedSearch(term);
    _focusNode.unfocus();
  }

  @override
  void dispose() {
    _debounceTimer?.cancel();
    _searchController.dispose();
    _focusNode.dispose();
    _tabController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final showResults = _query.trim().length >= 2;

    return PopScope(
      canPop: _query.trim().isEmpty && !_focusNode.hasFocus,
      onPopInvokedWithResult: (didPop, result) {
        if (didPop) return;
        if (_focusNode.hasFocus) {
          _focusNode.unfocus();
          return;
        }
        if (_query.trim().isNotEmpty) {
          _debounceTimer?.cancel();
          _searchController.clear();
          _onQueryChanged('');
        }
      },
      child: Scaffold(
        backgroundColor: AppColors.background,
        appBar: AppBar(
          backgroundColor: AppColors.background,
          elevation: 0,
          scrolledUnderElevation: 0,
          leading: (showResults || _focusNode.hasFocus)
              ? IconButton(
                  icon: const Icon(Icons.arrow_back_ios_new_rounded,
                      color: AppColors.textPrimary, size: 20),
                  tooltip: 'Clear search',
                  onPressed: () {
                    _focusNode.unfocus();
                    if (_query.isNotEmpty) {
                      _debounceTimer?.cancel();
                      _searchController.clear();
                      _onQueryChanged('');
                    }
                  },
                )
              : (Navigator.of(context).canPop()
                  ? IconButton(
                      icon: const Icon(Icons.arrow_back_ios_new_rounded,
                          color: AppColors.textPrimary, size: 20),
                      tooltip: 'Back',
                      onPressed: () {
                        if (Navigator.of(context).canPop()) {
                          Navigator.of(context).pop();
                        }
                      },
                    )
                  : null),
          title: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(7),
                decoration: BoxDecoration(
                  color: AppColors.primary.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(
                  showResults ? Icons.search_rounded : Icons.explore_rounded,
                  color: AppColors.primary,
                  size: 20,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  showResults ? 'Results for "$_query"' : 'Explore & Search',
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontFamily: 'Inter',
                    fontSize: 18,
                    fontWeight: FontWeight.w900,
                    color: AppColors.textPrimary,
                  ),
                ),
              ),
            ],
          ),
          actions: [
            IconButton(
              icon: const Icon(Icons.qr_code_scanner_rounded,
                  color: AppColors.primary),
              tooltip: 'Scan Hive Code / Movie',
              onPressed: () {
                _focusNode.unfocus();
                context.push('/scanner');
              },
            ),
            IconButton(
              icon: const Icon(Icons.help_outline_rounded,
                  color: AppColors.textSecondary),
              tooltip: 'About Explore & Search',
              onPressed: () {
                _focusNode.unfocus();
                ScreenGuideDialog.show(context, ScreenGuideType.search);
              },
            ),
            const SizedBox(width: 4),
          ],
        ),
        body: GestureDetector(
          behavior: HitTestBehavior.translucent,
          onTap: () {
            if (_focusNode.hasFocus) {
              _focusNode.unfocus();
            }
          },
          child: Column(
            children: [
              _buildTopSearchBox(),
              if (showResults)
                Container(
                  decoration: const BoxDecoration(
                    color: AppColors.background,
                    border: Border(
                      bottom: BorderSide(
                          color: AppColors.border, width: 0.8),
                    ),
                  ),
                  child: TabBar(
                    controller: _tabController,
                    indicatorColor: AppColors.primary,
                    indicatorWeight: 3,
                    labelColor: AppColors.primary,
                    unselectedLabelColor: AppColors.textMuted,
                    labelStyle: const TextStyle(
                      fontFamily: 'Inter',
                      fontWeight: FontWeight.w800,
                      fontSize: 13,
                    ),
                    tabs: [
                      Tab(
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            const Icon(Icons.movie_outlined, size: 16),
                            const SizedBox(width: 6),
                            Text('Movies & Shows (${_mediaResults.length})'),
                          ],
                        ),
                      ),
                      Tab(
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            const Icon(Icons.people_alt_outlined, size: 16),
                            const SizedBox(width: 6),
                            Text('Friends & People (${_userResults.length})'),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              Expanded(
                child: showResults
                    ? TabBarView(
                        controller: _tabController,
                        children: [
                          _isSearching
                              ? const WHSkeletonMediaSearchList(count: 6)
                              : _MediaResultsList(
                                  results: _mediaResults,
                                  correctedQuery: _smartCorrectedQuery,
                                  onSelectMedia: (m) => ref
                                      .read(searchRepositoryProvider)
                                      .addRecentSearch(m.title),
                                ),
                          _isSearching
                              ? const WHSkeletonUserList(count: 6)
                              : _UserResultsList(
                                  users: _userResults,
                                  onSelectUser: (u) => ref
                                      .read(searchRepositoryProvider)
                                      .addRecentSearch(u.username),
                                ),
                        ],
                      )
                    : _DiscoveryView(
                        discoveryMedia: _discoveryMedia,
                        suggestedUsers: _suggestedUsers,
                        communityBuzz: _communityBuzz,
                        recentSearches: _recentSearches,
                        selectedFilter: _selectedFilter,
                        isDiscoveryLoading: _isDiscoveryLoading,
                        isSuggestedUsersLoading: _isSuggestedUsersLoading,
                        onFilterChanged: _loadDiscoveryMedia,
                        onRefreshUsers: () => _loadSuggestedUsers(refresh: true),
                        onSelectRecentSearch: _selectSearchTerm,
                        onRemoveRecentSearch: (query) async {
                          await ref
                              .read(searchRepositoryProvider)
                              .removeRecentSearch(query);
                          _loadRecentSearches();
                        },
                        onClearRecentSearches: () async {
                          await ref
                              .read(searchRepositoryProvider)
                              .clearRecentSearches();
                          _loadRecentSearches();
                        },
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildTopSearchBox() {
    final hasFocus = _focusNode.hasFocus;
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 6, 16, 10),
      decoration: const BoxDecoration(
        color: AppColors.background,
        border: Border(
          bottom: BorderSide(color: AppColors.border, width: 0.8),
        ),
      ),
      child: Row(
        children: [
          Expanded(
            child: Container(
              decoration: BoxDecoration(
                color: AppColors.surfaceElevated,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: hasFocus ? AppColors.primary : AppColors.border,
                  width: hasFocus ? 1.4 : 1.0,
                ),
              ),
              child: TextField(
                controller: _searchController,
                focusNode: _focusNode,
                autofocus: false,
                onChanged: _onQueryChanged,
                onSubmitted: _onSubmittedSearch,
                textInputAction: TextInputAction.search,
                style: const TextStyle(
                  fontFamily: 'Inter',
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                  color: AppColors.textPrimary,
                ),
                decoration: InputDecoration(
                  hintText: 'Search movies, shows, friends & people...',
                  hintStyle: const TextStyle(
                    fontFamily: 'Inter',
                    color: AppColors.textMuted,
                    fontSize: 14,
                  ),
                  border: InputBorder.none,
                  prefixIcon: Icon(
                    Icons.search_rounded,
                    color: hasFocus ? AppColors.primary : AppColors.textMuted,
                    size: 22,
                  ),
                  suffixIcon: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (_query.isEmpty && !hasFocus)
                        IconButton(
                          icon: const Icon(Icons.qr_code_scanner_rounded,
                              color: AppColors.primary, size: 21),
                          tooltip: 'Scan QR Code',
                          onPressed: () {
                            _focusNode.unfocus();
                            context.push('/scanner');
                          },
                        ),
                      if (_isSearching)
                        const Padding(
                          padding: EdgeInsets.symmetric(horizontal: 8),
                          child: WHBeeSpinner(size: 16),
                        ),
                      if (_query.isNotEmpty)
                        IconButton(
                          icon: const Icon(Icons.clear_rounded,
                              color: AppColors.textMuted, size: 20),
                          tooltip: 'Clear',
                          onPressed: () {
                            _debounceTimer?.cancel();
                            _searchController.clear();
                            _onQueryChanged('');
                          },
                        ),
                      if (hasFocus)
                        IconButton(
                          icon: const Icon(Icons.keyboard_hide_rounded,
                              color: AppColors.primary, size: 22),
                          tooltip: 'Hide keyboard',
                          onPressed: () => _focusNode.unfocus(),
                        ),
                    ],
                  ),
                  contentPadding: const EdgeInsets.symmetric(
                      horizontal: 16, vertical: 12),
                ),
              ),
            ),
          ),
          if (hasFocus || _query.isNotEmpty) ...[
            const SizedBox(width: 8),
            GestureDetector(
              onTap: () {
                _focusNode.unfocus();
                if (_query.isNotEmpty) {
                  _debounceTimer?.cancel();
                  _searchController.clear();
                  _onQueryChanged('');
                }
              },
              behavior: HitTestBehavior.opaque,
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
                child: const Text(
                  'Cancel',
                  style: TextStyle(
                    fontFamily: 'Inter',
                    fontWeight: FontWeight.w700,
                    fontSize: 14,
                    color: AppColors.primary,
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _MediaResultsList extends StatelessWidget {
  final List<MediaResult> results;
  final Function(MediaResult) onSelectMedia;
  final String? correctedQuery;

  const _MediaResultsList({
    required this.results,
    required this.onSelectMedia,
    this.correctedQuery,
  });

  @override
  Widget build(BuildContext context) {
    if (results.isEmpty) {
      return const Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.movie_filter_outlined,
                size: 48, color: AppColors.textMuted),
            SizedBox(height: 12),
            Text('No movies or series found',
                style: TextStyle(
                    fontFamily: 'Inter',
                    fontWeight: FontWeight.bold,
                    fontSize: 16,
                    color: AppColors.textPrimary)),
            SizedBox(height: 4),
            Text('Try searching with another title or keyword',
                style: TextStyle(fontSize: 13, color: AppColors.textMuted)),
          ],
        ),
      );
    }
    return ListView.builder(
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      padding: const EdgeInsets.all(16),
      itemCount: results.length + (correctedQuery != null ? 1 : 0),
      itemBuilder: (context, i) {
        if (correctedQuery != null && i == 0) {
          return Container(
            margin: const EdgeInsets.only(bottom: 12),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: AppColors.primary.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(14),
              border:
                  Border.all(color: AppColors.primary.withValues(alpha: 0.25)),
            ),
            child: Row(
              children: [
                const Icon(Icons.auto_awesome_rounded,
                    color: AppColors.primary, size: 16),
                const SizedBox(width: 10),
                Expanded(
                  child: RichText(
                    text: TextSpan(
                      style: const TextStyle(
                          fontFamily: 'Inter',
                          fontSize: 13,
                          color: AppColors.textPrimary),
                      children: [
                        const TextSpan(text: 'Showing nearest results for '),
                        TextSpan(
                          text: '"$correctedQuery"',
                          style: const TextStyle(
                              fontWeight: FontWeight.w700,
                              color: AppColors.primary),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          );
        }

        final index = correctedQuery != null ? i - 1 : i;
        final media = results[index];
        return _MediaTile(
          media: media,
          onTap: () {
            onSelectMedia(media);
            context.push('/details/${media.mediaType}/${media.id}');
          },
        );
      },
    );
  }
}

class _UserResultsList extends StatelessWidget {
  final List<User> users;
  final Function(User) onSelectUser;

  const _UserResultsList({
    required this.users,
    required this.onSelectUser,
  });

  @override
  Widget build(BuildContext context) {
    if (users.isEmpty) {
      return const Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.person_search_rounded,
                size: 48, color: AppColors.textMuted),
            SizedBox(height: 12),
            Text('No friends or people found',
                style: TextStyle(
                    fontFamily: 'Inter',
                    fontWeight: FontWeight.bold,
                    fontSize: 16,
                    color: AppColors.textPrimary)),
            SizedBox(height: 4),
            Text('Try searching by friend\'s name or @username',
                style: TextStyle(fontSize: 13, color: AppColors.textMuted)),
          ],
        ),
      );
    }
    return ListView.builder(
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      itemCount: users.length,
      itemBuilder: (context, i) {
        final user = users[i];
        return _UserTile(
          user: user,
          onTap: () {
            onSelectUser(user);
            context.push('/profile/${user.id}');
          },
        );
      },
    );
  }
}

class _UserTile extends StatelessWidget {
  final User user;
  final VoidCallback onTap;

  const _UserTile({
    required this.user,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        color: AppColors.cardBg,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.border),
      ),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            children: [
              WHAvatar(
                  imageUrl: user.profilePictureUrl,
                  name: user.name,
                  radius: 24),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            user.name,
                            style: const TextStyle(
                              fontFamily: 'Inter',
                              fontSize: 15,
                              fontWeight: FontWeight.w700,
                              color: AppColors.textPrimary,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        if (user.isPrivate) ...[
                          const SizedBox(width: 6),
                          const Icon(Icons.lock_outline_rounded,
                              size: 14, color: AppColors.textMuted),
                        ],
                      ],
                    ),
                    const SizedBox(height: 2),
                    Row(
                      children: [
                        Text(
                          '@${user.username}',
                          style: const TextStyle(
                            fontFamily: 'Inter',
                            fontSize: 12,
                            fontWeight: FontWeight.w500,
                            color: AppColors.primary,
                          ),
                        ),
                        if (user.isFollower) ...[
                          const SizedBox(width: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1.5),
                            decoration: BoxDecoration(
                              color: AppColors.primary.withValues(alpha: 0.15),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: const Text(
                              'Follows you',
                              style: TextStyle(
                                fontFamily: 'Inter',
                                fontSize: 9.5,
                                fontWeight: FontWeight.w700,
                                color: AppColors.primary,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                    if (user.bio != null && user.bio!.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(
                        user.bio!,
                        style: const TextStyle(
                            fontSize: 12, color: AppColors.textMuted),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ],
                ),
              ),
              const Icon(Icons.chevron_right_rounded,
                  color: AppColors.textMuted),
            ],
          ),
        ),
      ),
    );
  }
}

class _DiscoveryView extends StatelessWidget {
  final List<MediaResult> discoveryMedia;
  final List<User> suggestedUsers;
  final List<Map<String, dynamic>> communityBuzz;
  final List<String> recentSearches;
  final TrendingFilter selectedFilter;
  final bool isDiscoveryLoading;
  final bool isSuggestedUsersLoading;
  final Function(TrendingFilter) onFilterChanged;
  final VoidCallback onRefreshUsers;
  final Function(String) onSelectRecentSearch;
  final Function(String) onRemoveRecentSearch;
  final VoidCallback onClearRecentSearches;

  const _DiscoveryView({
    required this.discoveryMedia,
    required this.suggestedUsers,
    required this.communityBuzz,
    required this.recentSearches,
    required this.selectedFilter,
    required this.isDiscoveryLoading,
    required this.isSuggestedUsersLoading,
    required this.onFilterChanged,
    required this.onRefreshUsers,
    required this.onSelectRecentSearch,
    required this.onRemoveRecentSearch,
    required this.onClearRecentSearches,
  });

  @override
  Widget build(BuildContext context) {
    return CustomScrollView(
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      slivers: [
        // 1. Recent Searches Section (if any)
        if (recentSearches.isNotEmpty) ...[
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
            sliver: SliverToBoxAdapter(
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Row(
                    children: [
                      Icon(Icons.history_rounded,
                          size: 18, color: AppColors.textMuted),
                      SizedBox(width: 6),
                      Text(
                        'Recent Searches',
                        style: TextStyle(
                          fontFamily: 'Inter',
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          color: AppColors.textPrimary,
                        ),
                      ),
                    ],
                  ),
                  GestureDetector(
                    onTap: onClearRecentSearches,
                    child: const Text(
                      'Clear All',
                      style: TextStyle(
                        fontFamily: 'Inter',
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: AppColors.primary,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          SliverToBoxAdapter(
            child: SizedBox(
              height: 38,
              child: ListView.builder(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                itemCount: recentSearches.length,
                itemBuilder: (context, i) {
                  final term = recentSearches[i];
                  return Container(
                    margin: const EdgeInsets.only(right: 8),
                    child: InputChip(
                      label: Text(
                        term,
                        style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: AppColors.textPrimary),
                      ),
                      backgroundColor: AppColors.surface,
                      selectedColor: AppColors.primary.withValues(alpha: 0.2),
                      side: const BorderSide(color: AppColors.border),
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(20)),
                      onPressed: () => onSelectRecentSearch(term),
                      onDeleted: () => onRemoveRecentSearch(term),
                      deleteIcon: const Icon(Icons.close_rounded,
                          size: 14, color: AppColors.textMuted),
                    ),
                  );
                },
              ),
            ),
          ),
        ],

        // 2. Suggested Friends & People Section
        if (suggestedUsers.isNotEmpty || isSuggestedUsersLoading) ...[
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(16, 20, 16, 10),
            sliver: SliverToBoxAdapter(
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Row(
                    children: [
                      Icon(Icons.stars_rounded, color: AppColors.primary, size: 20),
                      SizedBox(width: 8),
                      Text(
                        'Friends & People to Follow',
                        style: TextStyle(
                          fontFamily: 'Inter',
                          fontSize: 17,
                          fontWeight: FontWeight.w800,
                          color: AppColors.textPrimary,
                        ),
                      ),
                    ],
                  ),
                  if (!isSuggestedUsersLoading && suggestedUsers.isNotEmpty)
                    InkWell(
                      onTap: onRefreshUsers,
                      borderRadius: BorderRadius.circular(8),
                      child: const Padding(
                        padding: EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.refresh_rounded,
                                size: 15, color: AppColors.textMuted),
                            SizedBox(width: 4),
                            Text(
                              'Refresh',
                              style: TextStyle(
                                fontFamily: 'Inter',
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: AppColors.textMuted,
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
          if (isSuggestedUsersLoading)
            const SliverToBoxAdapter(
              child: WHSkeletonSuggestedUsersHorizontal(),
            )
          else
            SliverToBoxAdapter(
              child: SizedBox(
                height: 178,
                child: ListView.builder(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  itemCount: suggestedUsers.length,
                  itemBuilder: (context, i) {
                    final user = suggestedUsers[i];
                    return _SuggestedUserCard(
                        user: user, onRefresh: onRefreshUsers);
                  },
                ),
              ),
            ),
        ],

        // 3. Community Buzz Topics (if any)
        if (communityBuzz.isNotEmpty) ...[
          const SliverPadding(
            padding: EdgeInsets.fromLTRB(16, 20, 16, 10),
            sliver: SliverToBoxAdapter(
              child: Row(
                children: [
                  Icon(Icons.trending_up_rounded,
                      color: AppColors.primary, size: 20),
                  SizedBox(width: 8),
                  Text(
                    'Popular in the Community',
                    style: TextStyle(
                      fontFamily: 'Inter',
                      fontSize: 17,
                      fontWeight: FontWeight.w800,
                      color: AppColors.textPrimary,
                    ),
                  ),
                ],
              ),
            ),
          ),
          SliverToBoxAdapter(
            child: SizedBox(
              height: 42,
              child: ListView.builder(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                itemCount: communityBuzz.length,
                itemBuilder: (context, i) {
                  final item = communityBuzz[i];
                  final title = item['title']?.toString() ?? '';
                  final contextText = item['context']?.toString() ?? 'Trending';
                  return Container(
                    margin: const EdgeInsets.only(right: 8),
                    child: ActionChip(
                      avatar: const Icon(Icons.bolt_rounded,
                          size: 14, color: AppColors.primary),
                      label: Text(
                        '$title · $contextText',
                        style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: AppColors.textPrimary),
                      ),
                      backgroundColor: AppColors.surface,
                      side: const BorderSide(color: AppColors.border),
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(20)),
                      onPressed: () => onSelectRecentSearch(title),
                    ),
                  );
                },
              ),
            ),
          ),
        ],

        // 4. Trending & Popular Media Section
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(16, 24, 16, 8),
          sliver: SliverToBoxAdapter(
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Row(
                  children: [
                    Icon(Icons.local_fire_department_rounded,
                        color: Colors.deepOrangeAccent, size: 22),
                    SizedBox(width: 8),
                    Text(
                      'Trending & Popular',
                      style: TextStyle(
                        fontFamily: 'Inter',
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                        color: AppColors.textPrimary,
                      ),
                    ),
                  ],
                ),
                if (discoveryMedia.isNotEmpty)
                  Text(
                    '${discoveryMedia.length} titles',
                    style: const TextStyle(
                      fontFamily: 'Inter',
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: AppColors.textMuted,
                    ),
                  ),
              ],
            ),
          ),
        ),

        // Filter Chips Row
        SliverToBoxAdapter(
          child: SizedBox(
            height: 46,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              children: TrendingFilter.values.map((filter) {
                final isSelected = selectedFilter == filter;
                return Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ChoiceChip(
                    label: Text(filter.label),
                    selected: isSelected,
                    onSelected: (_) => onFilterChanged(filter),
                    selectedColor: AppColors.primary,
                    backgroundColor: AppColors.surface,
                    labelStyle: TextStyle(
                      fontFamily: 'Inter',
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color:
                          isSelected ? Colors.black : AppColors.textSecondary,
                    ),
                    side: BorderSide(
                      color: isSelected ? AppColors.primary : AppColors.border,
                    ),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(20)),
                  ),
                );
              }).toList(),
            ),
          ),
        ),
        const SliverToBoxAdapter(child: SizedBox(height: 12)),

        // Discovery Media Grid
        if (isDiscoveryLoading)
          SliverPadding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            sliver: SliverGrid(
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 2,
                crossAxisSpacing: 14,
                mainAxisSpacing: 14,
                childAspectRatio: 0.63,
              ),
              delegate: SliverChildBuilderDelegate(
                (_, __) => const WHSkeleton(child: WHSkeletonCard()),
                childCount: 6,
              ),
            ),
          )
        else if (discoveryMedia.isEmpty)
          SliverFillRemaining(
            hasScrollBody: false,
            child: Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Icon(Icons.movie_creation_outlined,
                      size: 48, color: AppColors.textMuted),
                  const SizedBox(height: 12),
                  const Text('No trending titles available',
                      style: TextStyle(
                          fontFamily: 'Inter',
                          fontWeight: FontWeight.bold,
                          fontSize: 16,
                          color: AppColors.textPrimary)),
                  const SizedBox(height: 4),
                  TextButton.icon(
                    onPressed: () => onFilterChanged(selectedFilter),
                    icon: const Icon(Icons.refresh_rounded,
                        color: AppColors.primary, size: 18),
                    label: const Text('Retry Loading',
                        style: TextStyle(
                            color: AppColors.primary,
                            fontWeight: FontWeight.bold)),
                  ),
                ],
              ),
            ),
          )
        else
          SliverPadding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            sliver: SliverGrid.builder(
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 2,
                mainAxisSpacing: 12,
                crossAxisSpacing: 12,
                childAspectRatio: 0.65,
              ),
              itemCount: discoveryMedia.length,
              itemBuilder: (context, i) {
                final media = discoveryMedia[i];
                return _MediaPosterCard(
                  media: media,
                  onTap: () {
                    onSelectRecentSearch(media.title);
                    context.push('/details/${media.mediaType}/${media.id}');
                  },
                );
              },
            ),
          ),
        const SliverPadding(padding: EdgeInsets.only(bottom: 100)),
      ],
    );
  }
}

class _SuggestedUserCard extends ConsumerStatefulWidget {
  final User user;
  final VoidCallback onRefresh;
  const _SuggestedUserCard({required this.user, required this.onRefresh});

  @override
  ConsumerState<_SuggestedUserCard> createState() => _SuggestedUserCardState();
}

class _SuggestedUserCardState extends ConsumerState<_SuggestedUserCard> {
  bool _isFollowing = false;
  bool _isRequested = false;
  bool _isLoading = false;

  @override
  void initState() {
    super.initState();
    _isFollowing = widget.user.isFollowing;
    _isRequested = widget.user.isRequested;
  }

  @override
  void didUpdateWidget(covariant _SuggestedUserCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.user.isFollowing != widget.user.isFollowing) {
      _isFollowing = widget.user.isFollowing;
    }
    if (oldWidget.user.isRequested != widget.user.isRequested) {
      _isRequested = widget.user.isRequested;
    }
  }

  Future<void> _toggleFollow() async {
    setState(() => _isLoading = true);
    try {
      if (_isFollowing || _isRequested) {
        await ref.read(userRepositoryProvider).unfollowUser(widget.user.id);
        final wasRequested = _isRequested;
        setState(() {
          _isFollowing = false;
          _isRequested = false;
        });
        if (mounted) {
          WHAlert.showInfo(
              context,
              wasRequested
                  ? 'Follow request cancelled'
                  : 'Unfollowed @${widget.user.username}');
        }
      } else {
        final res =
            await ref.read(userRepositoryProvider).followUser(widget.user.id);
        final status = res['status']?.toString().toLowerCase();
        final isPrivate = widget.user.isPrivate ||
            widget.user.privacyLevel == 'FOLLOWERS_ONLY' ||
            widget.user.privacyLevel == 'PRIVATE';
        final isReq = status == 'requested' || (status == null && isPrivate);
        setState(() {
          if (isReq) {
            _isRequested = true;
            _isFollowing = false;
          } else {
            _isFollowing = true;
            _isRequested = false;
          }
        });
        if (mounted) {
          if (isReq) {
            WHAlert.showSuccess(
                context, 'Follow request sent to @${widget.user.username}.');
          } else {
            WHAlert.showSuccess(context, 'Following @${widget.user.username}.');
          }
        }
      }
    } catch (e) {
      if (mounted) {
        WHAlert.showError(
          context,
          AppErrorHandler.toUserFriendlyMessage(
            e,
            defaultMessage: 'Could not update follow status. Please try again.',
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: () => context.push('/profile/${widget.user.id}'),
      child: Container(
        width: 140,
        margin: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: AppColors.border),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.04),
              blurRadius: 8,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            WHAvatar(
                imageUrl: widget.user.profilePictureUrl,
                name: widget.user.name,
                radius: 22),
            const SizedBox(height: 6),
            Text(
              widget.user.name,
              style: const TextStyle(
                fontFamily: 'Inter',
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: AppColors.textPrimary,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            Text(
              '@${widget.user.username.length > 10 ? '${widget.user.username.substring(0, 10)}...' : widget.user.username}',
              style: const TextStyle(
                fontFamily: 'Inter',
                fontSize: 10,
                color: AppColors.textMuted,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            if (widget.user.suggestionReason != null && widget.user.suggestionReason!.isNotEmpty) ...[
              const SizedBox(height: 3),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                decoration: BoxDecoration(
                  color: AppColors.primary.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      widget.user.suggestionReason!.contains('mutual')
                          ? Icons.group_outlined
                          : widget.user.suggestionReason!.contains('Follows')
                              ? Icons.how_to_reg_outlined
                              : widget.user.suggestionReason!.contains('movie') || widget.user.suggestionReason!.contains('taste')
                                  ? Icons.movie_outlined
                                  : Icons.stars_rounded,
                      size: 10,
                      color: AppColors.primary,
                    ),
                    const SizedBox(width: 3),
                    Flexible(
                      child: Text(
                        widget.user.suggestionReason!,
                        style: const TextStyle(
                          fontFamily: 'Inter',
                          fontSize: 9,
                          fontWeight: FontWeight.w700,
                          color: AppColors.textPrimary,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 6),
            SizedBox(
              width: double.infinity,
              height: 26,
              child: ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: _isFollowing
                      ? AppColors.surfaceElevated
                      : _isRequested
                          ? Colors.amber.shade100
                          : AppColors.primary,
                  foregroundColor: _isFollowing
                      ? AppColors.textPrimary
                      : _isRequested
                          ? Colors.amber.shade900
                          : Colors.black,
                  elevation: 0,
                  padding: EdgeInsets.zero,
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(8)),
                ),
                onPressed: _isLoading ? null : _toggleFollow,
                child: _isLoading
                    ? const WHBeeSpinner(size: 12)
                    : Text(
                        _isFollowing
                            ? 'Following'
                            : _isRequested
                                ? 'Requested'
                                : 'Follow',
                        style: const TextStyle(
                          fontFamily: 'Inter',
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _MediaPosterCard extends ConsumerWidget {
  final MediaResult media;
  final VoidCallback onTap;
  const _MediaPosterCard({required this.media, required this.onTap});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(authStateProvider).value?.user;
    final preferredLangs = user?.savedLanguages.map((l) => l.toLowerCase()).toSet() ?? {};
    final preferredGenres = user?.savedGenreIds.toSet() ?? {};
    final match = (media.originalLanguage != null && preferredLangs.contains(media.originalLanguage)) ||
        media.genreIds.any((g) => preferredGenres.contains(g));

    return GestureDetector(
      onTap: onTap,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(16),
        child: Stack(
          fit: StackFit.expand,
          children: [
            TMDBPosterImage(
              posterPath: media.posterPath,
              width: double.infinity,
              height: double.infinity,
              borderRadius: 0,
            ),
            // Top badges (Media type, Taste Match, & Rating)
            Positioned(
              top: 8,
              left: 8,
              right: 8,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        padding:
                            const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.65),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          media.mediaType == 'tv' ? 'TV' : 'MOVIE',
                          style: const TextStyle(
                            fontFamily: 'Inter',
                            fontSize: 9,
                            fontWeight: FontWeight.w900,
                            color: Colors.white,
                            letterSpacing: 0.5,
                          ),
                        ),
                      ),
                      if (match) ...[
                        const SizedBox(width: 4),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 3),
                          decoration: BoxDecoration(
                            color: AppColors.primary,
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: const Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.auto_awesome, size: 9, color: Colors.black),
                              SizedBox(width: 2),
                              Text(
                                'TASTE',
                                style: TextStyle(
                                  fontFamily: 'Inter',
                                  fontSize: 8.5,
                                  fontWeight: FontWeight.w900,
                                  color: Colors.black,
                                  letterSpacing: 0.4,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ],
                  ),
                  if (media.voteAverage != null && media.voteAverage! > 0)
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 6, vertical: 3),
                      decoration: BoxDecoration(
                        color: AppColors.primary,
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.star_rounded,
                              size: 10, color: Colors.black),
                          const SizedBox(width: 2),
                          Text(
                            media.voteAverage!.toStringAsFixed(1),
                            style: const TextStyle(
                              fontFamily: 'Inter',
                              fontSize: 9,
                              fontWeight: FontWeight.w900,
                              color: Colors.black,
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
            // Bottom Gradient overlay
            Container(
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  stops: [0.45, 1.0],
                  colors: [Colors.transparent, Color(0xEE000000)],
                ),
              ),
            ),
            // Title & Year
            Positioned(
              bottom: 10,
              left: 10,
              right: 10,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    media.title,
                    style: const TextStyle(
                      fontFamily: 'Inter',
                      fontSize: 13,
                      fontWeight: FontWeight.w800,
                      color: Colors.white,
                      shadows: [Shadow(blurRadius: 6, color: Colors.black87)],
                    ),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  if (media.year.isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text(
                      media.year,
                      style: const TextStyle(
                        fontFamily: 'Inter',
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: Colors.white70,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _MediaTile extends StatelessWidget {
  final MediaResult media;
  final VoidCallback onTap;
  const _MediaTile({required this.media, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: Row(
          children: [
            TMDBPosterImage(
                posterPath: media.posterPath, width: 56, height: 80),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    media.title,
                    style: const TextStyle(
                        fontFamily: 'Inter',
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        color: AppColors.textPrimary),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '${media.mediaType == "movie" ? "Movie" : "TV Series"} · ${media.year}',
                    style: const TextStyle(
                        fontSize: 12, color: AppColors.textMuted),
                  ),
                  if (media.voteAverage != null && media.voteAverage! > 0) ...[
                    const SizedBox(height: 4),
                    WHRatingStars(rating: media.voteAverage),
                  ],
                ],
              ),
            ),
            const Icon(Icons.chevron_right_rounded, color: AppColors.textMuted),
          ],
        ),
      ),
    );
  }
}
