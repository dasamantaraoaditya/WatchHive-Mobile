import 'dart:async';
import 'package:flutter_test/flutter_test.dart';
import 'package:watchhive_mobile/core/services/offline_storage_service.dart';
import 'package:watchhive_mobile/features/feed/providers/feed_provider.dart';
import 'package:watchhive_mobile/features/feed/repositories/feed_repository.dart';
import 'package:watchhive_mobile/shared/models/entry.dart';
import 'package:watchhive_mobile/shared/models/models.dart';
import 'package:watchhive_mobile/shared/models/smart_suggest.dart';
import 'package:watchhive_mobile/shared/models/user.dart';

class _CountingFeedRepo implements FeedRepository {
  int getFeedCalls = 0;
  final List<Entry> entries;

  _CountingFeedRepo(this.entries);

  @override
  Future<List<Entry>> getCachedFeed() async => entries;

  @override
  Future<({List<Entry> entries, Pagination pagination})> getFeed({
    int limit = 20,
    int offset = 0,
  }) async {
    getFeedCalls++;
    return (
      entries: entries,
      pagination: Pagination(
        offset: offset,
        limit: limit,
        total: entries.length,
        hasMore: false,
      ),
    );
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('SmartSuggest Offline SWR Cache', () {
    test('round-trips SmartSuggestResponse via OfflineStorageService', () async {
      final storage = OfflineStorageService();
      final response = SmartSuggestResponse(
        mode: 'social',
        lastWatchedTitle: 'Interstellar',
        lastWatchedGenre: 'Sci-Fi',
        items: [
          SmartSuggestItem(
            tmdbId: 693134,
            title: 'Dune: Part Two',
            mediaType: 'movie',
            posterPath: '/dune2.jpg',
            backdropPath: '/dune2_bg.jpg',
            overview: 'Epic sequel',
            releaseDate: '2024-03-01',
            voteAverage: 8.3,
            voteCount: 4500,
            score: 92,
            badges: const [
              SmartSuggestBadge(type: 'friend_pick', label: 'Friend Pick'),
            ],
            genreNames: const ['Sci-Fi', 'Adventure'],
          ),
        ],
      );

      await storage.cacheSmartSuggest('user-1:social', response.toJson());
      final cachedRaw = await storage.getCachedSmartSuggest('user-1:social');
      expect(cachedRaw, isNotNull);

      final hydrated = SmartSuggestResponse.fromJson(cachedRaw!);
      expect(hydrated.mode, 'social');
      expect(hydrated.lastWatchedTitle, 'Interstellar');
      expect(hydrated.items.length, 1);
      expect(hydrated.items.first.tmdbId, 693134);
      expect(hydrated.items.first.title, 'Dune: Part Two');
      expect(hydrated.items.first.badges.first.label, 'Friend Pick');
    });
  });

  group('FeedNotifier Boot & Arrival Throttling', () {
    test('deduplicates immediate onArrivedAtFeed calls within 60s unless stale or forced', () async {
      final entry = Entry(
        id: 'e1',
        userId: 'u1',
        tmdbId: 100,
        title: 'Arrival',
        type: 'MOVIE',
        watchedAt: DateTime(2026, 1, 1),
        createdAt: DateTime(2026, 1, 1),
        updatedAt: DateTime(2026, 1, 1),
        user: User(id: 'u1', username: 'test', createdAt: DateTime(2026, 1, 1)),
      );

      final repo = _CountingFeedRepo([entry]);
      final notifier = FeedNotifier(repo);

      // Immediate arrival call during initialization should NOT trigger duplicate fetch
      notifier.onArrivedAtFeed();
      await Future.delayed(const Duration(milliseconds: 25));
      expect(repo.getFeedCalls, 1);

      // Routine arrival within 60s cooldown should NOT refetch
      notifier.onArrivedAtFeed();
      await Future.delayed(const Duration(milliseconds: 15));
      expect(repo.getFeedCalls, 1);

      // Explicit markStale() or force: true DOES refetch silently/explicitly
      notifier.markStale();
      notifier.onArrivedAtFeed();
      await Future.delayed(const Duration(milliseconds: 15));
      expect(repo.getFeedCalls, 2);

      notifier.onArrivedAtFeed(force: true);
      await Future.delayed(const Duration(milliseconds: 15));
      expect(repo.getFeedCalls, 3);
    });
  });
}
