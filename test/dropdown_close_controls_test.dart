import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:watchhive_mobile/core/api/api_client.dart';
import 'package:watchhive_mobile/core/auth/auth_manager.dart';
import 'package:watchhive_mobile/features/entries/screens/add_entry_sheet.dart';
import 'package:watchhive_mobile/features/entries/widgets/add_to_watchlist_sheet.dart';
import 'package:watchhive_mobile/features/profile/repositories/user_repository.dart';
import 'package:watchhive_mobile/features/search/repositories/search_repository.dart';
import 'package:watchhive_mobile/shared/models/user.dart';

class _FakeAuthManager extends AuthManager {}

class _FakeUserRepository extends UserRepository {
  _FakeUserRepository() : super(ApiClient(_FakeAuthManager()));

  @override
  Future<User> getCurrentUser() async {
    return User(
      id: 'me-1',
      username: 'me',
      displayName: 'Me User',
      createdAt: DateTime(2026, 1, 1),
    );
  }

  @override
  Future<List<User>> getFollowers(String userId, {int limit = 100, String? query}) async {
    return [
      User(
        id: 'follower-1',
        username: 'cinephile_maya',
        displayName: 'Maya Chen',
        createdAt: DateTime(2026, 1, 1),
      ),
    ];
  }

  @override
  Future<List<User>> getTaggableFriends({String? query, int limit = 15}) async {
    return [
      User(
        id: 'buddy-1',
        username: 'scifi_karan',
        displayName: 'Karan Mehta',
        createdAt: DateTime(2026, 1, 1),
      ),
    ];
  }
}

class _FakeSearchRepository extends SearchRepository {
  _FakeSearchRepository() : super(ApiClient(_FakeAuthManager()));

  @override
  Future<List<User>> searchUsers(String query) async => [];
}

void main() {
  testWidgets('AddEntrySheet Suggested By & Watching With dropdowns have close button that closes the list', (tester) async {
    final fakeUserRepo = _FakeUserRepository();
    final fakeSearchRepo = _FakeSearchRepository();

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          userRepositoryProvider.overrideWithValue(fakeUserRepo),
          searchRepositoryProvider.overrideWithValue(fakeSearchRepo),
        ],
        child: const MaterialApp(
          home: Scaffold(
            body: AddEntrySheet(prefillIsWatching: true),
          ),
        ),
      ),
    );

    await tester.pumpAndSettle();

    // 1. Open Suggested By dropdown by tapping the Suggested By field
    final suggestedByField = find.widgetWithText(TextField, 'Search follower username…');
    await tester.ensureVisible(suggestedByField);
    await tester.tap(suggestedByField);
    await tester.pumpAndSettle();

    expect(find.text('SUGGESTED BY'), findsOneWidget);
    expect(find.text('Maya Chen'), findsOneWidget);

    // Tap the Close list button inside Suggested By dropdown
    final closeButtons = find.byTooltip('Close list');
    expect(closeButtons, findsAtLeastNWidgets(1));
    await tester.tap(closeButtons.first);
    await tester.pumpAndSettle();

    expect(find.text('SUGGESTED BY'), findsNothing);
    expect(find.text('Maya Chen'), findsNothing);

    // 2. Open Watching With dropdown
    final buddyField = find.widgetWithText(TextField, 'Search friends to tag who you are watching with…');
    await tester.ensureVisible(buddyField);
    await tester.tap(buddyField);
    await tester.pumpAndSettle();

    expect(find.text('TAG FRIENDS'), findsOneWidget);
    expect(find.text('Karan Mehta'), findsOneWidget);

    await tester.tap(find.byTooltip('Close list').first);
    await tester.pumpAndSettle();

    expect(find.text('TAG FRIENDS'), findsNothing);
    expect(find.text('Karan Mehta'), findsNothing);
  });

  testWidgets('AddToWatchlistSheet Suggested By dropdown renders close button and closes on tap', (tester) async {
    final fakeUserRepo = _FakeUserRepository();
    final fakeSearchRepo = _FakeSearchRepository();

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          userRepositoryProvider.overrideWithValue(fakeUserRepo),
          searchRepositoryProvider.overrideWithValue(fakeSearchRepo),
        ],
        child: const MaterialApp(
          home: Scaffold(
            body: AddToWatchlistSheet(
              tmdbId: 157336,
              title: 'Interstellar',
              mediaType: 'movie',
            ),
          ),
        ),
      ),
    );

    await tester.pumpAndSettle();

    final searchField = find.widgetWithText(TextField, 'Search follower username…');
    await tester.tap(searchField);
    await tester.pumpAndSettle();

    expect(find.text('SUGGESTED BY'), findsOneWidget);
    expect(find.text('Maya Chen'), findsOneWidget);

    await tester.tap(find.byTooltip('Close list').first);
    await tester.pumpAndSettle();

    expect(find.text('SUGGESTED BY'), findsNothing);
    expect(find.text('Maya Chen'), findsNothing);
  });
}
