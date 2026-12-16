import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/api/api_client.dart';
import '../models/ranking_stack.dart';

final rankingsRepositoryProvider = Provider<RankingsRepository>((ref) {
  return RankingsRepository(ref.read(apiClientProvider));
});

class RankingsRepository {
  final ApiClient _api;
  static final Map<String, ({String title, String? posterPath, String? backdropPath, String? releaseDate, double? voteAverage})> _tmdbCache = {};

  RankingsRepository(this._api);

  Future<List<RankingStack>> getMyRankingStacks([String? userId]) async {
    if (userId != null && userId.isNotEmpty) {
      try {
        final enriched = await getUserRankings(userId);
        if (enriched.isNotEmpty) return enriched;
      } catch (_) {}
    }

    final response = await _api.get('/lists');
    final data = response.data;
    if (data is! List) return [];
    
    final rawStacks = data
        .where((e) => e is Map<String, dynamic> && e['type'] == 'RANKING_STACK')
        .map((e) => RankingStack.fromJson(e as Map<String, dynamic>))
        .toList();

    // If items are empty in list summary, fetch each stack's ranked items
    final enrichedStacks = await Future.wait(
      rawStacks.map((stack) async {
        if (stack.items.isNotEmpty) return stack;
        try {
          final res = await getRankedStack(stack.id);
          return stack.copyWith(items: res.items);
        } catch (_) {
          return stack;
        }
      }),
    );

    return enrichedStacks;
  }

  Future<({RankingStack stack, List<RankedItem> items})> getRankedStack(String listId, {String? genre}) async {
    final query = genre != null && genre.isNotEmpty ? '?genre=$genre' : '';
    final response = await _api.get('/lists/$listId/ranked$query');
    final data = response.data as Map<String, dynamic>;

    final listJson = data['list'] as Map<String, dynamic>? ?? {};
    final rawItems = data['items'] as List<dynamic>? ?? [];

    final seen = <int>{};
    final uniqueItems = <RankedItem>[];
    for (final itemJson in rawItems) {
      if (itemJson is Map<String, dynamic>) {
        final item = RankedItem.fromJson(itemJson);
        if (!seen.contains(item.tmdbId)) {
          seen.add(item.tmdbId);
          uniqueItems.add(item);
        }
      }
    }

    // Enrich missing TMDB data (posters, titles, release dates)
    final enrichedItems = await Future.wait(
      uniqueItems.map((item) async {
        if (item.title != null &&
            item.title!.isNotEmpty &&
            !item.title!.startsWith('Movie #') &&
            !item.title!.startsWith('Media #') &&
            item.posterPath != null &&
            item.posterPath!.isNotEmpty) {
          return item;
        }

        final cacheKey = '${item.mediaType}_${item.tmdbId}';
        if (_tmdbCache.containsKey(cacheKey)) {
          final cached = _tmdbCache[cacheKey]!;
          return item.copyWith(
            title: item.title?.isNotEmpty == true && !item.title!.startsWith('Movie #') ? item.title : cached.title,
            posterPath: item.posterPath ?? cached.posterPath,
            backdropPath: item.backdropPath ?? cached.backdropPath,
            releaseDate: item.releaseDate ?? cached.releaseDate,
            voteAverage: item.voteAverage ?? cached.voteAverage,
          );
        }

        try {
          final isTv = item.mediaType.toLowerCase().contains('tv');
          Map<String, dynamic> tmdb = {};
          try {
            final res = await _api.get('/tmdb/${isTv ? "tv" : "movie"}/${item.tmdbId}');
            tmdb = res.data as Map<String, dynamic>? ?? {};
          } catch (_) {
            try {
              final res = await _api.get('/tmdb/${isTv ? "movie" : "tv"}/${item.tmdbId}');
              tmdb = res.data as Map<String, dynamic>? ?? {};
            } catch (_) {}
          }
          final title = (tmdb['title'] as String?) ??
              (tmdb['name'] as String?) ??
              (tmdb['original_title'] as String?) ??
              (tmdb['original_name'] as String?) ??
              'Media #${item.tmdbId}';
          final posterPath = (tmdb['poster_path'] as String?) ?? (tmdb['backdrop_path'] as String?);
          final backdropPath = tmdb['backdrop_path'] as String?;
          final releaseDate = tmdb['release_date'] as String? ?? tmdb['first_air_date'] as String?;
          final voteAverage = (tmdb['vote_average'] as num?)?.toDouble();

          _tmdbCache[cacheKey] = (
            title: title,
            posterPath: posterPath,
            backdropPath: backdropPath,
            releaseDate: releaseDate,
            voteAverage: voteAverage,
          );

          return item.copyWith(
            title: (item.title?.isNotEmpty == true && !item.title!.startsWith('Movie #') && !item.title!.startsWith('Media #')) ? item.title : title,
            posterPath: item.posterPath ?? posterPath,
            backdropPath: item.backdropPath ?? backdropPath,
            releaseDate: item.releaseDate ?? releaseDate,
            voteAverage: item.voteAverage ?? voteAverage,
          );
        } catch (_) {
          return item;
        }
      }),
    );

    final stack = RankingStack.fromJson(listJson).copyWith(items: enrichedItems);
    return (stack: stack, items: enrichedItems);
  }

  Future<RankingStack> createRankingStack({
    required String name,
    String? description,
    bool isPublic = true,
  }) async {
    final response = await _api.post(
      '/lists',
      data: {
        'name': name.trim(),
        'description': description?.trim(),
        'type': 'RANKING_STACK',
        'isPublic': isPublic,
      },
    );
    return RankingStack.fromJson(response.data as Map<String, dynamic>);
  }

  Future<RankingStack> updateRankingStack(
    String listId, {
    String? name,
    String? description,
    bool? isPublic,
  }) async {
    final response = await _api.patch(
      '/lists/$listId',
      data: {
        if (name != null) 'name': name.trim(),
        if (description != null) 'description': description.trim(),
        if (isPublic != null) 'isPublic': isPublic,
      },
    );
    return RankingStack.fromJson(response.data as Map<String, dynamic>);
  }

  Future<void> deleteRankingStack(String listId) async {
    await _api.delete('/lists/$listId');
  }

  Future<RankedItem> addItemToStack({
    required String listId,
    required int tmdbId,
    String mediaType = 'movie',
    String? suggestedByUserId,
  }) async {
    final response = await _api.post(
      '/lists/$listId/items',
      data: {
        'tmdbId': tmdbId,
        'mediaType': mediaType,
        if (suggestedByUserId != null) 'suggestedByUserId': suggestedByUserId,
      },
    );
    return RankedItem.fromJson(response.data as Map<String, dynamic>);
  }

  Future<void> removeItemFromStack({
    required String listId,
    required int tmdbId,
  }) async {
    await _api.delete('/lists/$listId/items/$tmdbId');
  }

  Future<void> reorderStack({
    required String listId,
    required List<({int tmdbId, int orderIndex})> items,
  }) async {
    await _api.patch(
      '/lists/$listId/reorder',
      data: {
        'items': items.map((e) => {'tmdbId': e.tmdbId, 'orderIndex': e.orderIndex}).toList(),
      },
    );
  }

  Future<List<RankingStack>> getUserRankings(String userId) async {
    final response = await _api.get('/lists/user/$userId/rankings');
    final data = response.data;
    if (data is! List) return [];
    final stacks = data.map((e) => RankingStack.fromJson(e as Map<String, dynamic>)).toList();

    // Ensure all items in stacks have TMDB posters and titles
    final enrichedStacks = await Future.wait(
      stacks.map((stack) async {
        final enrichedItems = await Future.wait(
          stack.items.map((item) async {
            if (item.title != null &&
                item.title!.isNotEmpty &&
                !item.title!.startsWith('Movie #') &&
                !item.title!.startsWith('Media #') &&
                item.posterPath != null &&
                item.posterPath!.isNotEmpty) {
              return item;
            }
            final cacheKey = '${item.mediaType}_${item.tmdbId}';
            if (_tmdbCache.containsKey(cacheKey)) {
              final cached = _tmdbCache[cacheKey]!;
              return item.copyWith(
                title: item.title?.isNotEmpty == true && !item.title!.startsWith('Movie #') ? item.title : cached.title,
                posterPath: item.posterPath ?? cached.posterPath,
                backdropPath: item.backdropPath ?? cached.backdropPath,
                releaseDate: item.releaseDate ?? cached.releaseDate,
                voteAverage: item.voteAverage ?? cached.voteAverage,
              );
            }
            try {
              final type = item.mediaType == 'tv' ? 'tv' : 'movie';
              final res = await _api.get('/tmdb/$type/${item.tmdbId}');
              final tmdb = res.data as Map<String, dynamic>? ?? {};
              final title = tmdb['title'] as String? ?? tmdb['name'] as String? ?? 'Media #${item.tmdbId}';
              final posterPath = tmdb['poster_path'] as String?;
              final backdropPath = tmdb['backdrop_path'] as String?;
              final releaseDate = tmdb['release_date'] as String? ?? tmdb['first_air_date'] as String?;
              final voteAverage = (tmdb['vote_average'] as num?)?.toDouble();

              _tmdbCache[cacheKey] = (
                title: title,
                posterPath: posterPath,
                backdropPath: backdropPath,
                releaseDate: releaseDate,
                voteAverage: voteAverage,
              );

              return item.copyWith(
                title: (item.title?.isNotEmpty == true && !item.title!.startsWith('Movie #')) ? item.title : title,
                posterPath: item.posterPath ?? posterPath,
                backdropPath: item.backdropPath ?? backdropPath,
                releaseDate: item.releaseDate ?? releaseDate,
                voteAverage: item.voteAverage ?? voteAverage,
              );
            } catch (_) {
              return item;
            }
          }),
        );
        return stack.copyWith(items: enrichedItems);
      }),
    );

    return enrichedStacks;
  }
}

