import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:watchhive_mobile/core/api/api_client.dart';
import 'package:watchhive_mobile/core/auth/auth_manager.dart';
import 'package:watchhive_mobile/features/entries/repositories/entries_repository.dart';
import 'package:watchhive_mobile/features/entries/repositories/suggestions_repository.dart';
import 'package:watchhive_mobile/features/entries/screens/add_entry_sheet.dart';
import 'package:watchhive_mobile/features/profile/repositories/user_repository.dart';
import 'package:watchhive_mobile/features/search/repositories/search_repository.dart';
import 'package:watchhive_mobile/shared/models/entry.dart';
import 'package:watchhive_mobile/shared/models/models.dart';
import 'package:watchhive_mobile/shared/models/suggestion.dart';
import 'package:watchhive_mobile/shared/models/user.dart';

class _FakeAuthManager extends AuthManager {}

class _FakeUserRepository extends UserRepository {
  _FakeUserRepository() : super(ApiClient(_FakeAuthManager()));

  @override
  Future<User> getCurrentUser() async => User(
        id: 'me-1',
        username: 'aditya',
        displayName: 'Aditya D',
        createdAt: DateTime(2026, 1, 1),
      );

  @override
  Future<List<User>> getFollowers(String userId, {int limit = 100, String? query}) async => [];

  @override
  Future<List<User>> getTaggableFriends({String? query, int limit = 15}) async => [];
}

class _FakeSearchRepository extends SearchRepository {
  _FakeSearchRepository() : super(ApiClient(_FakeAuthManager()));

  @override
  Future<List<MediaResult>> searchMedia(String query, {String? type}) async => const [
        MediaResult(
          id: 125988,
          title: 'Silo',
          mediaType: 'tv',
          releaseDate: '2023-05-05',
          overview: 'In a ruined and toxic future, thousands live in a giant silo.',
          voteAverage: 8.2,
        ),
      ];

  @override
  Future<Map<String, dynamic>> getTvDetails(int tmdbId) async => {
        'id': tmdbId,
        'name': 'Silo',
        'number_of_seasons': 2,
        'seasons': [
          {'season_number': 1},
          {'season_number': 2},
        ],
      };
}

class _FakeEntriesRepository extends EntriesRepository {
  _FakeEntriesRepository() : super(ApiClient(_FakeAuthManager()));

  @override
  Future<({bool hasWatched, int watchCount, Entry? existingEntry})> checkPreviousWatch(
    int tmdbId, {
    int? season,
    List<int>? seasons,
  }) async {
    return (hasWatched: false, watchCount: 0, existingEntry: null);
  }
}

class _FakeSuggestionsRepository extends SuggestionsRepository {
  _FakeSuggestionsRepository() : super(ApiClient(_FakeAuthManager()));

  @override
  Future<List<GroupedSuggestion>> getMySuggestions() async => [];
}

void main() {
  testWidgets('AddEntrySheet keeps selected TV series card and season chips visible on screen after selection', (tester) async {
    tester.view.physicalSize = const Size(600, 650);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          userRepositoryProvider.overrideWithValue(_FakeUserRepository()),
          searchRepositoryProvider.overrideWithValue(_FakeSearchRepository()),
          entriesRepositoryProvider.overrideWithValue(_FakeEntriesRepository()),
          suggestionsRepositoryProvider.overrideWithValue(_FakeSuggestionsRepository()),
        ],
        child: const MaterialApp(
          home: Scaffold(
            body: AddEntrySheet(),
          ),
        ),
      ),
    );

    await tester.pumpAndSettle();

    final searchField = find.widgetWithText(
      TextField,
      'Search title (e.g. Inception, Dune, Succession)…',
    );
    await tester.tap(searchField);
    await tester.enterText(searchField, 'Silo');
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pumpAndSettle();

    expect(find.text('Silo'), findsAtLeastNWidgets(1));
    await tester.tap(find.text('Silo').last);
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pumpAndSettle();

    // Both the selected series title/badge AND the SEASONS selector must remain visible inside the viewport
    expect(find.text('📺 TV SERIES'), findsOneWidget);
    expect(find.text('SEASONS'), findsOneWidget);
    expect(find.text('S1'), findsOneWidget);
    expect(find.text('S2'), findsOneWidget);

    final badgeTop = tester.getTopLeft(find.text('📺 TV SERIES')).dy;
    final seasonsTop = tester.getTopLeft(find.text('SEASONS')).dy;
    expect(badgeTop, greaterThanOrEqualTo(0));
    expect(seasonsTop, greaterThanOrEqualTo(0));
    expect(seasonsTop, lessThan(650));

    // Selecting S1 updates the selected season summary right inside the visible card
    await tester.tap(find.text('S1'));
    await tester.pumpAndSettle();
    expect(find.text('Selected: 1 season (S1)'), findsOneWidget);
  });
}
