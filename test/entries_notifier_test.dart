import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:watchhive_mobile/core/api/api_client.dart';
import 'package:watchhive_mobile/core/auth/auth_manager.dart';
import 'package:watchhive_mobile/features/entries/repositories/entries_repository.dart';
import 'package:watchhive_mobile/features/entries/screens/entries_screen.dart';
import 'package:watchhive_mobile/shared/models/entry.dart';
import 'package:watchhive_mobile/shared/models/models.dart';

class FakeAuthManager extends AuthManager {}

class FakeEntriesRepository extends EntriesRepository {
  FakeEntriesRepository() : super(ApiClient(FakeAuthManager()));

  final List<Entry> mockDatabase = [
    Entry(
      id: '1',
      userId: 'u1',
      tmdbId: 101,
      title: 'Currently Watching Movie',
      type: 'MOVIE',
      isWatching: true,
      isRewatch: false,
      watchedAt: DateTime.now(),
      tags: const [],
      createdAt: DateTime.now(),
    ),
    Entry(
      id: '2',
      userId: 'u1',
      tmdbId: 102,
      title: 'Watched Movie in History',
      type: 'MOVIE',
      isWatching: false,
      isRewatch: false,
      rating: 4.5,
      watchedAt: DateTime.now(),
      tags: const [],
      createdAt: DateTime.now(),
    ),
  ];

  @override
  Future<({List<Entry> entries, Pagination pagination})> getEntries({
    String? type,
    String? search,
    bool? isWatching,
    String? suggestedByUserId,
    String sortBy = 'watchedAt',
    String order = 'desc',
    int limit = 20,
    int offset = 0,
    String? userId,
    int? tmdbId,
  }) async {
    var items = mockDatabase.where((e) {
      if (isWatching != null && e.isWatching != isWatching) return false;
      if (type != null && e.type != type) return false;
      if (tmdbId != null && e.tmdbId != tmdbId) return false;
      if (suggestedByUserId != null) {
        if (suggestedByUserId == 'any') {
          if (e.suggestedByUserId == null || e.suggestedByUserId!.isEmpty) return false;
        } else if (e.suggestedByUserId != suggestedByUserId) {
          return false;
        }
      }
      return true;
    }).toList();

    return (
      entries: items,
      pagination: const Pagination(limit: 20, total: 2, offset: 0, hasMore: false),
    );
  }

  @override
  Future<void> deleteEntry(String id) async {
    mockDatabase.removeWhere((e) => e.id == id);
  }
}

void main() {
  setUpAll(() {
    dotenv.testLoad(fileInput: 'API_BASE_URL=http://localhost:3000/api');
  });

  group('EntriesNotifier and entriesProvider Tests', () {
    late FakeEntriesRepository fakeRepo;

    setUp(() {
      fakeRepo = FakeEntriesRepository();
    });

    test('Currently Watching notifier loads only isWatching=true entries on init', () async {
      final notifier = EntriesNotifier(fakeRepo, isWatching: true);
      // Wait for async loadEntries triggered in constructor
      await Future.delayed(const Duration(milliseconds: 50));

      expect(notifier.state.isLoading, false);
      expect(notifier.state.entries.length, 1);
      expect(notifier.state.entries.first.title, 'Currently Watching Movie');
      expect(notifier.state.entries.first.isWatching, true);
    });

    test('Watch History notifier loads only isWatching=false entries on init', () async {
      final notifier = EntriesNotifier(fakeRepo, isWatching: false);
      // Wait for async loadEntries triggered in constructor
      await Future.delayed(const Duration(milliseconds: 50));

      expect(notifier.state.isLoading, false);
      expect(notifier.state.entries.length, 1);
      expect(notifier.state.entries.first.title, 'Watched Movie in History');
      expect(notifier.state.entries.first.isWatching, false);
    });

    test('addEntry adds to matching isWatching notifier and removes from non-matching', () async {
      final watchingNotifier = EntriesNotifier(fakeRepo, isWatching: true);
      final historyNotifier = EntriesNotifier(fakeRepo, isWatching: false);
      await Future.delayed(const Duration(milliseconds: 50));

      final newWatching = Entry(
        id: '3',
        userId: 'u1',
        tmdbId: 103,
        title: 'New Active Show',
        type: 'TV_SHOW',
        isWatching: true,
        isRewatch: false,
        watchedAt: DateTime.now(),
        tags: const [],
        createdAt: DateTime.now(),
      );

      watchingNotifier.addEntry(newWatching);
      historyNotifier.addEntry(newWatching);

      expect(watchingNotifier.state.entries.any((e) => e.id == '3'), true);
      expect(historyNotifier.state.entries.any((e) => e.id == '3'), false);
    });

    test('updateEntry transitions movie from watching to history correctly', () async {
      final watchingNotifier = EntriesNotifier(fakeRepo, isWatching: true);
      final historyNotifier = EntriesNotifier(fakeRepo, isWatching: false);
      await Future.delayed(const Duration(milliseconds: 50));

      // Movie 1 was watching = true. Now user finishes it (isWatching = false)
      final finishedEntry = Entry(
        id: '1',
        userId: 'u1',
        tmdbId: 101,
        title: 'Currently Watching Movie',
        type: 'MOVIE',
        isWatching: false,
        isRewatch: false,
        rating: 5.0,
        watchedAt: DateTime.now(),
        tags: const [],
        createdAt: DateTime.now(),
      );

      watchingNotifier.updateEntry(finishedEntry);
      historyNotifier.updateEntry(finishedEntry);

      // Removed from watching tab
      expect(watchingNotifier.state.entries.any((e) => e.id == '1'), false);
      // Added to history tab
      expect(historyNotifier.state.entries.any((e) => e.id == '1'), true);
    });

    test('deleteEntry removes entry from state', () async {
      final watchingNotifier = EntriesNotifier(fakeRepo, isWatching: true);
      await Future.delayed(const Duration(milliseconds: 50));

      expect(watchingNotifier.state.entries.length, 1);
      await watchingNotifier.deleteEntry('1');
      expect(watchingNotifier.state.entries.isEmpty, true);
    });

    test('setSort passes completedAt sortBy and order accurately', () async {
      final historyNotifier = EntriesNotifier(fakeRepo, isWatching: false);
      await Future.delayed(const Duration(milliseconds: 50));

      historyNotifier.setSort('completedAt', 'desc');
      await Future.delayed(const Duration(milliseconds: 50));
      expect(historyNotifier.state.sortBy, 'completedAt');
      expect(historyNotifier.state.order, 'desc');

      historyNotifier.setSort('completedAt', 'asc');
      await Future.delayed(const Duration(milliseconds: 50));
      expect(historyNotifier.state.sortBy, 'completedAt');
      expect(historyNotifier.state.order, 'asc');
    });

    test('setSuggestedByFilter filters and clears cleanly', () async {
      const friendId = '11111111-1111-4111-8111-111111111111';
      fakeRepo.mockDatabase.add(
        Entry(
          id: '3',
          userId: 'user1',
          tmdbId: 300,
          title: 'Friend Pick',
          type: 'MOVIE',
          isWatching: false,
          isRewatch: false,
          watchedAt: DateTime.now(),
          suggestedByUserId: friendId,
          createdAt: DateTime.now(),
        ),
      );
      final historyNotifier = EntriesNotifier(fakeRepo, isWatching: false);
      await Future.delayed(const Duration(milliseconds: 50));
      expect(historyNotifier.state.entries.length, 2);

      historyNotifier.setSuggestedByFilter(friendId);
      await Future.delayed(const Duration(milliseconds: 50));
      expect(historyNotifier.state.suggestedByFilter, friendId);
      expect(historyNotifier.state.entries.map((e) => e.id).toList(), ['3']);

      historyNotifier.setSuggestedByFilter(null);
      await Future.delayed(const Duration(milliseconds: 50));
      expect(historyNotifier.state.suggestedByFilter, isNull);
      expect(historyNotifier.state.entries.length, 2);
    });
  });
}
