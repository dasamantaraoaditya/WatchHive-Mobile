import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/error_handler.dart';
import '../../../shared/models/user.dart';
import '../../../shared/widgets/shared_widgets.dart';
import '../providers/watchlist_provider.dart';
import '../providers/suggestors_provider.dart';
import '../repositories/entries_repository.dart';
import '../screens/add_entry_sheet.dart';
import '../screens/entries_screen.dart';
import '../providers/continue_watching_provider.dart';
import 'wh_entry_grid_card.dart';


import '../../search/repositories/search_repository.dart';
import '../../auth/providers/auth_provider.dart';
import '../../../core/utils/share_helper.dart';
import '../../feed/providers/feed_provider.dart';

class WatchlistTab extends ConsumerStatefulWidget {
  const WatchlistTab({super.key});

  @override
  ConsumerState<WatchlistTab> createState() => _WatchlistTabState();
}

class _WatchlistTabState extends ConsumerState<WatchlistTab> {
  String? _watchlistId;
  String _searchQuery = '';
  String? _typeFilter;
  String? _suggestedByFilter;
  String _sortBy = 'recent-desc';

  static const _watchlistSortOptions = [
    WHSortOption(value: 'recent-desc', label: 'Recently Added'),
    WHSortOption(value: 'recent-asc', label: 'Oldest Added'),
    WHSortOption(value: 'title-asc', label: 'Title: A-Z'),
    WHSortOption(value: 'title-desc', label: 'Title: Z-A'),
  ];

  @override
  void initState() {
    super.initState();
    _fetchWatchlist();
  }

  Future<void> _fetchWatchlist() async {
    ref.read(watchlistProvider.notifier).refresh();
  }

  Future<void> _removeItem({
    required int tmdbId,
    required String title,
    String? itemId,
    String? mediaType,
  }) async {
    final isTv = (mediaType ?? '').toLowerCase().contains('tv');
    String effectiveTitle = title.trim();

    if ((effectiveTitle.isEmpty || effectiveTitle == 'Untitled' || effectiveTitle.toLowerCase() == 'this title') && tmdbId > 0) {
      try {
        final searchRepo = ref.read(searchRepositoryProvider);
        final details = isTv
            ? await searchRepo.getTvDetails(tmdbId)
            : await searchRepo.getMovieDetails(tmdbId);
        final realTitle = (details['title'] as String?) ??
            (details['name'] as String?) ??
            (details['original_title'] as String?) ??
            (details['original_name'] as String?);
        if (realTitle != null && realTitle.trim().isNotEmpty) {
          effectiveTitle = realTitle.trim();
        }
      } catch (_) {}
    }

    final cleanTitle = effectiveTitle.isNotEmpty && effectiveTitle != 'Untitled' && effectiveTitle.toLowerCase() != 'this title'
        ? effectiveTitle
        : (isTv ? 'this TV show' : 'this movie');

    if (!mounted) return;

    final confirm = await WHAlert.confirm(
      context,
      title: 'Remove "$cleanTitle"?',
      message: 'Are you sure you want to remove "$cleanTitle" from your watchlist?',
      confirmText: 'Remove',
      severity: WHAlertSeverity.danger,
      icon: Icons.bookmark_remove_rounded,
    );

    if (!confirm || !mounted) return;

    try {
      await ref.read(watchlistProvider.notifier).removeFromWatchlist(
        tmdbId > 0 ? tmdbId : itemId,
        listId: _watchlistId,
      );
      if (mounted) {
        WHAlert.showSuccess(context, 'Removed "$cleanTitle" from Watchlist');
      }
    } catch (e) {
      if (mounted) {
        WHAlert.showError(context, AppErrorHandler.toUserFriendlyMessage(e, action: 'Failed to remove "$cleanTitle"'));
      }
    }
  }

  Future<void> _logWatchlistItem(Map<String, dynamic> item, {String? resolvedTitle}) async {
    final itemId = item['id'] as String?;
    final tmdbId = (item['tmdbId'] as num?)?.toInt() ?? 0;
    final isTv = (item['mediaType'] as String? ?? 'movie').toLowerCase().contains('tv');
    final suggestedByUser = item['suggestedByUser'] as Map<String, dynamic>?;
    final suggestedByUserId = item['suggestedByUserId'] as String? ?? suggestedByUser?['id'] as String?;
    final suggestorUsername = suggestedByUser?['username'] as String? ?? item['suggestedByUsername'] as String?;

    User? parsedSuggestor;
    if (suggestedByUser != null) {
      try {
        parsedSuggestor = User.fromJson(suggestedByUser);
      } catch (_) {
        parsedSuggestor = User(
          id: suggestedByUserId ?? '',
          username: suggestorUsername ?? '',
          displayName: suggestedByUser['displayName'] as String?,
          profilePictureUrl: suggestedByUser['profilePictureUrl'] as String?,
          createdAt: DateTime.now(),
        );
      }
    } else if (suggestorUsername != null || suggestedByUserId != null) {
      parsedSuggestor = User(
        id: suggestedByUserId ?? '',
        username: suggestorUsername ?? '',
        createdAt: DateTime.now(),
      );
    }

    String effectiveTitle = (resolvedTitle != null && resolvedTitle.trim().isNotEmpty && resolvedTitle != 'Untitled' && resolvedTitle.toLowerCase() != 'this title')
        ? resolvedTitle.trim()
        : ((item['title'] as String?)?.trim() ?? '');

    if ((effectiveTitle.isEmpty || effectiveTitle == 'Untitled' || effectiveTitle.toLowerCase() == 'this title') && tmdbId > 0) {
      try {
        final searchRepo = ref.read(searchRepositoryProvider);
        final details = isTv
            ? await searchRepo.getTvDetails(tmdbId)
            : await searchRepo.getMovieDetails(tmdbId);
        final realTitle = (details['title'] as String?) ??
            (details['name'] as String?) ??
            (details['original_title'] as String?) ??
            (details['original_name'] as String?);
        if (realTitle != null && realTitle.trim().isNotEmpty) {
          effectiveTitle = realTitle.trim();
          item['title'] = effectiveTitle;
        }
      } catch (_) {}
    }

    final cleanTitle = effectiveTitle.isNotEmpty && effectiveTitle != 'Untitled' && effectiveTitle.toLowerCase() != 'this title'
        ? effectiveTitle
        : (isTv ? 'this TV show' : 'this movie');

    if (!mounted) return;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useRootNavigator: true,
      backgroundColor: Colors.transparent,
      builder: (_) => AddEntrySheet(
        prefillTmdbId: tmdbId > 0 ? tmdbId : null,
        prefillType: isTv ? 'TV_SHOW' : 'MOVIE',
        prefillTitle: effectiveTitle.isNotEmpty && effectiveTitle != 'Untitled' && effectiveTitle.toLowerCase() != 'this title'
            ? effectiveTitle
            : null,
        prefillPosterPath: (item['posterPath'] ?? item['poster_path']) as String?,
        prefillSuggestor: parsedSuggestor,
        prefillSuggestedByUserId: suggestedByUserId ?? parsedSuggestor?.id,
        onSuccess: () {
          ref.read(watchlistProvider.notifier).removeFromWatchlist(
            tmdbId > 0 ? tmdbId : itemId,
            listId: _watchlistId,
          );
          if (mounted) {
            WHAlert.showSuccess(context, 'Logged and removed "$cleanTitle" from Watchlist.');
          }
        },
      ),
    );
  }

  Future<void> _addToCurrentlyWatching(Map<String, dynamic> item, {String? resolvedTitle}) async {
    final tmdbId = (item['tmdbId'] as num?)?.toInt() ?? 0;
    final isTv = (item['mediaType'] as String? ?? 'movie').toLowerCase().contains('tv');

    String effectiveTitle = (resolvedTitle != null && resolvedTitle.trim().isNotEmpty && resolvedTitle != 'Untitled' && resolvedTitle.toLowerCase() != 'this title')
        ? resolvedTitle.trim()
        : ((item['title'] as String?)?.trim() ?? '');

    if ((effectiveTitle.isEmpty || effectiveTitle == 'Untitled' || effectiveTitle.toLowerCase() == 'this title') && tmdbId > 0) {
      try {
        final searchRepo = ref.read(searchRepositoryProvider);
        final details = isTv
            ? await searchRepo.getTvDetails(tmdbId)
            : await searchRepo.getMovieDetails(tmdbId);
        final realTitle = (details['title'] as String?) ??
            (details['name'] as String?) ??
            (details['original_title'] as String?) ??
            (details['original_name'] as String?);
        if (realTitle != null && realTitle.trim().isNotEmpty) {
          effectiveTitle = realTitle.trim();
          item['title'] = effectiveTitle;
        }
      } catch (_) {}
    }

    final cleanTitle = effectiveTitle.isNotEmpty && effectiveTitle != 'Untitled' && effectiveTitle.toLowerCase() != 'this title'
        ? effectiveTitle
        : (isTv ? 'this TV show' : 'this movie');

    if (!mounted) return;

    final confirm = await WHAlert.confirm(
      context,
      title: 'Move to Currently Watching',
      message: 'Would you like to move "$cleanTitle" to your Currently Watching log?',
      confirmText: 'Move to Watching',
      severity: WHAlertSeverity.primary,
      icon: Icons.play_circle_outline_rounded,
    );

    if (!confirm || !mounted) return;

    try {
      final mediaType = isTv ? 'TV_SHOW' : 'MOVIE';
      final itemId = item['id'] as String?;
      final suggestedByUser = item['suggestedByUser'] as Map<String, dynamic>?;
      final suggestedByUserId = item['suggestedByUserId'] as String? ?? suggestedByUser?['id'] as String?;

      final entry = await ref.read(entriesRepositoryProvider).createEntry({
        'tmdbId': tmdbId,
        'title': effectiveTitle.isNotEmpty && effectiveTitle != 'Untitled' && effectiveTitle.toLowerCase() != 'this title' ? effectiveTitle : cleanTitle,
        'type': mediaType,
        'isWatching': true,
        'startedAt': DateTime.now().toUtc().toIso8601String(),
        if (suggestedByUserId != null) 'suggestedByUserId': suggestedByUserId,
      });

      ref.read(entriesProvider(true).notifier).addEntry(entry);
      ref.read(entriesProvider(true).notifier).refresh();
      ref.read(entriesProvider(false).notifier).refresh();
      ref.read(continueWatchingProvider.notifier).refresh();
      ref.read(feedProvider.notifier).prependEntry(entry);

      await ref.read(watchlistProvider.notifier).removeFromWatchlist(
        tmdbId > 0 ? tmdbId : itemId,
        listId: _watchlistId,
      );
      if (mounted) {
        final currentUser = ref.read(authStateProvider).value?.user;
        final posterPath = (item['poster_path'] ?? item['posterPath'])?.toString();
        WHAlert.showSuccessWithAction(
          context,
          message: 'Moved "$cleanTitle" to Currently Watching.',
          actionLabel: 'Share',
          actionIcon: Icons.share_rounded,
          onAction: () {
            ShareHelper.shareCompletedWatch(
              context: context,
              title: cleanTitle,
              posterPath: posterPath,
              tmdbId: tmdbId > 0 ? tmdbId : null,
              mediaType: isTv ? 'tv' : 'movie',
              userDisplayName: currentUser?.displayName ?? currentUser?.username,
              username: currentUser?.username,
              userAvatarUrl: currentUser?.profilePictureUrl,
              shareMode: StoryShareMode.watching,
            );
          },
        );
      }
    } catch (e) {
      if (mounted) {
        WHAlert.showError(context, AppErrorHandler.toUserFriendlyMessage(e, action: 'Failed to add to currently watching'));
      }
    }
  }


  List<WHSuggestorOption> _buildWatchlistSuggestorOptions(
    List<Map<String, dynamic>> items,
    List<WHSuggestorOption> apiSuggestors,
  ) {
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
    for (final item in items) {
      final sMap = item['suggestedByUser'] as Map<String, dynamic>?;
      final sId = (sMap?['id'] as String?) ?? (item['suggestedByUserId'] as String?);
      if (sId == null || sId.isEmpty) continue;
      final existing = map[sId];
      if (existing != null) {
        map[sId] = WHSuggestorOption(
          id: existing.id,
          username: existing.username,
          displayName: existing.displayName,
          profilePictureUrl: existing.profilePictureUrl,
          count: existing.count + 1,
          totalCount: existing.totalCount,
          isFollowing: existing.isFollowing,
          isFriend: existing.isFriend,
        );
      } else if (sMap != null) {
        map[sId] = WHSuggestorOption(
          id: sId,
          username: (sMap['username'] as String?) ?? '',
          displayName: sMap['displayName'] as String?,
          profilePictureUrl: sMap['profilePictureUrl'] as String?,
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

  @override
  Widget build(BuildContext context) {
    final wlState = ref.watch(watchlistProvider);
    final suggestorsAsync = ref.watch(suggestorsProvider);
    final items = wlState.items;
    final isLoading = wlState.isLoading;
    final error = wlState.error;
    _watchlistId = wlState.watchlistId;

    final watchlistSuggestors = _buildWatchlistSuggestorOptions(
      items,
      mapSuggestorsForScope(suggestorsAsync.valueOrNull ?? const [], 'watchlist'),
    );

    final filteredItems = items.where((raw) {
      final item = raw;
      if (_typeFilter != null) {
        final rawType = (item['type'] ?? item['mediaType'] ?? item['media_type'] ?? '')
            .toString()
            .toUpperCase();
        if (_typeFilter == 'MOVIE' && !rawType.contains('MOVIE')) return false;
        if (_typeFilter == 'TV_SHOW' && (!rawType.contains('TV') && !rawType.contains('SERIES'))) return false;
      }
      if (_suggestedByFilter != null) {
        final sMap = item['suggestedByUser'] as Map<String, dynamic>?;
        final suggestorId = (sMap?['id'] as String?) ?? (item['suggestedByUserId'] as String?);
        if (_suggestedByFilter == 'any') {
          if (suggestorId == null || suggestorId.isEmpty) return false;
        } else if (suggestorId != _suggestedByFilter) {
          return false;
        }
      }
      if (_searchQuery.isEmpty) return true;
      final title = (item['title'] as String? ?? '').toLowerCase();
      final user = item['suggestedByUser'] as Map<String, dynamic>?;
      final suggestor = (user?['username'] as String? ?? item['suggestedByUsername'] as String? ?? '').toLowerCase();
      final q = _searchQuery.toLowerCase();
      return title.contains(q) || suggestor.contains(q);
    }).toList();

    filteredItems.sort((a, b) {
      final parts = _sortBy.split('-');
      final field = parts[0];
      final order = parts.length > 1 ? parts[1] : 'desc';

      if (field == 'recent') {
        final aDateRaw = a['addedAt'] ?? a['createdAt'] ?? a['updatedAt'];
        final bDateRaw = b['addedAt'] ?? b['createdAt'] ?? b['updatedAt'];
        final aDate = aDateRaw is DateTime ? aDateRaw : (aDateRaw is String ? DateTime.tryParse(aDateRaw) : null);
        final bDate = bDateRaw is DateTime ? bDateRaw : (bDateRaw is String ? DateTime.tryParse(bDateRaw) : null);
        final aMillis = aDate?.millisecondsSinceEpoch ?? 0;
        final bMillis = bDate?.millisecondsSinceEpoch ?? 0;
        return order == 'desc' ? bMillis.compareTo(aMillis) : aMillis.compareTo(bMillis);
      } else if (field == 'title') {
        final aTitle = (a['title'] as String? ?? '').toLowerCase();
        final bTitle = (b['title'] as String? ?? '').toLowerCase();
        return order == 'desc' ? bTitle.compareTo(aTitle) : aTitle.compareTo(bTitle);
      }
      return 0;
    });

    final hasActiveFilter =
        _searchQuery.trim().isNotEmpty || _typeFilter != null || _suggestedByFilter != null;

    return Column(
      children: [
        WHFilterBar(
          search: _searchQuery,
          onSearchChanged: (val) => setState(() => _searchQuery = val),
          placeholder: 'Search your watchlist...',
          sortBy: _sortBy,
          sortOptions: _watchlistSortOptions,
          onSortChanged: (val) => setState(() => _sortBy = val),
          typeFilter: _typeFilter,
          onTypeFilterChanged: (val) => setState(() => _typeFilter = val),
          suggestedByFilter: _suggestedByFilter,
          onSuggestedByFilterChanged: (val) => setState(() => _suggestedByFilter = val),
          suggestorOptions: watchlistSuggestors,
          isSuggestorsLoading: suggestorsAsync.isLoading,
          count: filteredItems.length,
          countLabel: hasActiveFilter ? 'Matching Titles' : 'Saved Titles',
        ),
        Expanded(
          child: isLoading && items.isEmpty
              ? const WHSkeletonGrid(
                  padding: EdgeInsets.fromLTRB(16, 6, 16, 16),
                )
              : error != null && items.isEmpty
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.all(32),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            const Icon(Icons.cloud_off_rounded, size: 48, color: AppColors.textMuted),
                            const SizedBox(height: 14),
                            const Text(
                              'Could not load your Watchlist',
                              style: TextStyle(fontFamily: 'Inter', fontSize: 16, fontWeight: FontWeight.bold, color: AppColors.textPrimary),
                            ),
                            const SizedBox(height: 8),
                            Text(
                              error,
                              textAlign: TextAlign.center,
                              style: const TextStyle(fontSize: 13, color: AppColors.textMuted, height: 1.4),
                            ),
                            const SizedBox(height: 18),
                            ElevatedButton.icon(
                              onPressed: () => ref.read(watchlistProvider.notifier).refresh(),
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
                  : filteredItems.isEmpty
                      ? RefreshIndicator(
                          onRefresh: () => ref.read(watchlistProvider.notifier).refresh(),
                          color: AppColors.primary,
                          child: SingleChildScrollView(
                            physics: const AlwaysScrollableScrollPhysics(),
                            child: Container(
                              alignment: Alignment.center,
                              padding: const EdgeInsets.all(32),
                              height: MediaQuery.of(context).size.height * 0.60,
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Icon(
                                    hasActiveFilter ? Icons.search_off_rounded : Icons.bookmark_border,
                                    size: 48,
                                    color: AppColors.textMuted,
                                  ),
                                  const SizedBox(height: 12),
                                  Text(
                                    hasActiveFilter ? 'No matching watchlist items' : 'Your Watchlist is empty',
                                    style: const TextStyle(fontFamily: 'Inter', fontSize: 16, fontWeight: FontWeight.bold, color: AppColors.textPrimary),
                                  ),
                                  const SizedBox(height: 6),
                                  Text(
                                    _searchQuery.isNotEmpty
                                        ? 'No items in your watchlist match "$_searchQuery"'
                                        : hasActiveFilter
                                            ? 'No saved titles match the selected filters.'
                                            : 'Save movies & shows you want to watch later.',
                                    style: const TextStyle(color: AppColors.textMuted, fontSize: 13),
                                    textAlign: TextAlign.center,
                                  ),
                                  if (hasActiveFilter) ...[
                                    const SizedBox(height: 16),
                                    OutlinedButton.icon(
                                      onPressed: () {
                                        setState(() {
                                          _searchQuery = '';
                                          _typeFilter = null;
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
                          ),
                        )
                      : RefreshIndicator(
                          onRefresh: () => ref.read(watchlistProvider.notifier).refresh(),
                          color: AppColors.primary,
                          child: CustomScrollView(
                            physics: const AlwaysScrollableScrollPhysics(),
                            slivers: [
                              SliverPadding(
                                padding: const EdgeInsets.fromLTRB(16, 6, 16, 16),
                                sliver: SliverGrid(
                                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                                    crossAxisCount: 2,
                                    mainAxisSpacing: 14,
                                    crossAxisSpacing: 14,
                                    childAspectRatio: 0.63,
                                  ),
                                  delegate: SliverChildBuilderDelegate(
                                    (ctx, i) {
                                      final item = filteredItems[i];
                                      final itemId = item['id'] as String;
                                      final tmdbId = (item['tmdbId'] as num?)?.toInt() ?? 0;
                                      final title = item['title'] as String? ?? 'Untitled';
                                      final posterPath = item['posterPath'] as String?;
                                      final mediaType = item['mediaType'] == 'tv' ? 'tv' : 'movie';
                                      final suggestedByUser = item['suggestedByUser'] as Map<String, dynamic>?;
                                      final suggestorUsername = suggestedByUser?['username'] as String? ?? item['suggestedByUsername'] as String?;
                                      final addedAtRaw = item['addedAt'] ?? item['createdAt'] ?? item['updatedAt'];
                                      final addedAt = addedAtRaw is DateTime
                                          ? addedAtRaw
                                          : (addedAtRaw is String && addedAtRaw.isNotEmpty ? DateTime.tryParse(addedAtRaw) : null);

                                      return WHEntryGridCard(
                                        tmdbId: tmdbId,
                                        title: title,
                                        initialPosterPath: posterPath,
                                        mediaType: mediaType,
                                        mode: WHEntryCardMode.watchlist,
                                        addedAt: addedAt,
                                        suggestedByUsername: suggestorUsername,
                                        suggestedByAvatarUrl: suggestedByUser?['profilePictureUrl'] as String?,
                                        onTap: () {
                                          if (tmdbId > 0) {
                                            User? parsedSuggestor;
                                            if (suggestedByUser != null) {
                                              try {
                                                parsedSuggestor = User.fromJson(suggestedByUser);
                                              } catch (_) {
                                                parsedSuggestor = User(
                                                  id: item['suggestedByUserId'] as String? ?? suggestedByUser['id'] as String? ?? '',
                                                  username: suggestorUsername ?? '',
                                                  displayName: suggestedByUser['displayName'] as String?,
                                                  profilePictureUrl: suggestedByUser['profilePictureUrl'] as String?,
                                                  createdAt: DateTime.now(),
                                                );
                                              }
                                            } else if (suggestorUsername != null || item['suggestedByUserId'] != null) {
                                              parsedSuggestor = User(
                                                id: item['suggestedByUserId'] as String? ?? '',
                                                username: suggestorUsername ?? '',
                                                createdAt: DateTime.now(),
                                              );
                                            }

                                            context.push(
                                              '/details/$mediaType/$tmdbId',
                                              extra: {
                                                'suggestedByUser': parsedSuggestor,
                                                'suggestedByUserId': (item['suggestedByUserId'] as String?) ?? parsedSuggestor?.id,
                                              },
                                            );
                                          }
                                        },
                                        onMoveToWatchingWithTitle: (resolvedTitle) => _addToCurrentlyWatching(
                                          item,
                                          resolvedTitle: resolvedTitle.isNotEmpty && resolvedTitle != 'Untitled' ? resolvedTitle : title,
                                        ),
                                        onMoveToWatching: () => _addToCurrentlyWatching(item, resolvedTitle: title),
                                        onMarkWatchedWithTitle: (resolvedTitle) => _logWatchlistItem(
                                          item,
                                          resolvedTitle: resolvedTitle.isNotEmpty && resolvedTitle != 'Untitled' ? resolvedTitle : title,
                                        ),
                                        onMarkWatched: () => _logWatchlistItem(item, resolvedTitle: title),
                                        onDeleteWithTitle: (resolvedTitle) => _removeItem(
                                          tmdbId: tmdbId,
                                          title: resolvedTitle.isNotEmpty && resolvedTitle != 'Untitled' ? resolvedTitle : title,
                                          itemId: itemId,
                                          mediaType: mediaType,
                                        ),
                                        onDelete: () => _removeItem(
                                          tmdbId: tmdbId,
                                          title: title,
                                          itemId: itemId,
                                          mediaType: mediaType,
                                        ),
                                      );
                                    },
                                    childCount: filteredItems.length,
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
        ),
      ],
    );
  }
}
