import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:watchhive_mobile/features/profile/widgets/add_friends_sheet.dart';
import 'package:watchhive_mobile/features/search/repositories/search_repository.dart';
import 'package:watchhive_mobile/shared/models/models.dart';
import 'package:watchhive_mobile/shared/models/user.dart';

class MockSearchRepository implements SearchRepository {
  final List<({bool refresh, List<String> excludeIds})> calls = [];
  List<User> Function({required bool refresh, required List<String> excludeIds})?
      onGetSuggestedUsers;

  @override
  Future<List<User>> getSuggestedUsers({
    int limit = 20,
    bool refresh = false,
    List<String> excludeIds = const [],
  }) async {
    calls.add((refresh: refresh, excludeIds: excludeIds));
    if (onGetSuggestedUsers != null) {
      return onGetSuggestedUsers!(refresh: refresh, excludeIds: excludeIds);
    }
    return [];
  }

  @override
  Future<List<MediaResult>> searchMedia(String query, {String? type}) async => [];

  @override
  Future<SmartMediaSearchResult> searchMediaSmart(String query, {String? type}) async =>
      SmartMediaSearchResult(results: [], originalQuery: query);

  @override
  Future<Map<String, dynamic>> getMovieDetails(int tmdbId) async => {};

  @override
  Future<Map<String, dynamic>> getTvDetails(int tmdbId) async => {};

  @override
  Future<Map<String, dynamic>> getTvSeasonDetails(int tvId, int seasonNumber) async => {};

  @override
  Future<List<MediaResult>> getRecommendations(String mediaType, int tmdbId) async => [];

  @override
  Future<List<User>> searchUsers(String query) async => [];

  @override
  Future<List<MediaResult>> getTrending({String mediaType = 'all', String timeWindow = 'week'}) async => [];

  @override
  Future<List<MediaResult>> getPopular({String type = 'movie'}) async => [];

  @override
  Future<List<Map<String, dynamic>>> getCommunityTrending() async => [];

  @override
  Future<List<String>> getRecentSearches() async => [];

  @override
  Future<void> addRecentSearch(String query) async {}

  @override
  Future<void> removeRecentSearch(String query) async {}

  @override
  Future<void> clearRecentSearches() async {}
}

void main() {
  final testUser = User(
    id: 'user-123',
    username: 'cinephile_sam',
    email: 'sam@watchhive.test',
    displayName: 'Sam Cinema',
    followersCount: 12,
    followingCount: 8,
    createdAt: DateTime.now(),
  );

  group('Profile Add Friends Sheet Tests', () {
    testWidgets('AddFriendsSheet renders all primary actions: Search, Invite, QR Code', (tester) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            searchRepositoryProvider.overrideWithValue(MockSearchRepository()),
          ],
          child: MaterialApp(
            home: Scaffold(
              body: AddFriendsSheet(user: testUser),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Verify Header
      expect(find.text('Add Friends to Your Hive'), findsOneWidget);
      expect(find.text('Connect, share suggestions & compare taste'), findsOneWidget);

      // Verify Action Cards
      expect(find.text('Search Friends & People'), findsOneWidget);
      expect(find.text('Find friends by name or @username'), findsOneWidget);

      expect(find.text('Invite Friends'), findsOneWidget);
      expect(find.text('Share your personal invite link'), findsOneWidget);

      expect(find.text('My Hive Code'), findsOneWidget);
      expect(find.text('Show QR for friends to scan'), findsOneWidget);

      expect(find.text('Scan QR Code'), findsOneWidget);
      expect(find.text('Open camera to follow friend'), findsOneWidget);

      // Verify Section Header
      expect(find.text('Suggested Friends'), findsOneWidget);
    });

    testWidgets('Tapping Refresh passes refresh=true and excludeIds and shows new suggestions',
        (tester) async {
      final batch1 = List.generate(
        5,
        (i) => User(
          id: 'u-${i + 1}',
          username: 'cinephile_${i + 1}',
          displayName: 'Cinephile ${i + 1}',
          createdAt: DateTime(2026, 1, 1),
        ),
      );
      final batch2 = List.generate(
        5,
        (i) => User(
          id: 'u-${i + 6}',
          username: 'cinephile_${i + 6}',
          displayName: 'Cinephile ${i + 6}',
          createdAt: DateTime(2026, 1, 1),
        ),
      );

      final repo = MockSearchRepository()
        ..onGetSuggestedUsers = ({required refresh, required excludeIds}) {
          if (!refresh) return batch1;
          return batch2;
        };

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            searchRepositoryProvider.overrideWithValue(repo),
          ],
          child: MaterialApp(
            home: Scaffold(
              body: AddFriendsSheet(user: testUser),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Cinephile 1'), findsOneWidget);
      expect(find.text('Cinephile 6'), findsNothing);
      expect(repo.calls.length, 1);
      expect(repo.calls.first.refresh, isFalse);

      // Tap Refresh
      final refreshButton = find.text('Refresh');
      await tester.ensureVisible(refreshButton);
      await tester.tap(refreshButton);
      await tester.pumpAndSettle();

      expect(repo.calls.length, 2);
      expect(repo.calls.last.refresh, isTrue);
      expect(
        repo.calls.last.excludeIds,
        containsAll(['u-1', 'u-2', 'u-3', 'u-4', 'u-5']),
      );
      expect(find.text('Cinephile 6'), findsOneWidget);
      expect(find.text('Cinephile 1'), findsNothing);
    });
  });
}
