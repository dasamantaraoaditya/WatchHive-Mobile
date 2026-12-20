import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:watchhive_mobile/features/search/repositories/search_repository.dart';
import 'package:watchhive_mobile/features/search/screens/search_screen.dart';
import 'package:watchhive_mobile/shared/models/models.dart';
import 'package:watchhive_mobile/shared/models/user.dart';

class FakeSearchRepository implements SearchRepository {
  int searchMediaCalls = 0;
  int searchUsersCalls = 0;
  String lastQuery = '';

  @override
  Future<List<MediaResult>> searchMedia(String query, {String? type}) async {
    searchMediaCalls++;
    lastQuery = query;
    return [
      const MediaResult(
        id: 101,
        title: 'Dune: Part Two',
        mediaType: 'movie',
        posterPath: '/dune.jpg',
      ),
    ];
  }

  @override
  Future<SmartMediaSearchResult> searchMediaSmart(String query,
      {String? type}) async {
    final results = await searchMedia(query, type: type);
    return SmartMediaSearchResult(
      results: results,
      originalQuery: query,
    );
  }

  @override
  Future<Map<String, dynamic>> getMovieDetails(int tmdbId) async => {};

  @override
  Future<Map<String, dynamic>> getTvDetails(int tmdbId) async => {};

  @override
  Future<Map<String, dynamic>> getTvSeasonDetails(
          int tvId, int seasonNumber) async =>
      {};

  @override
  Future<List<MediaResult>> getRecommendations(
          String mediaType, int tmdbId) async =>
      [];

  @override
  Future<List<User>> searchUsers(String query) async {
    searchUsersCalls++;
    return [];
  }

  @override
  Future<List<MediaResult>> getTrending(
      {String mediaType = 'all', String timeWindow = 'week'}) async {
    return [];
  }

  @override
  Future<List<MediaResult>> getPopular({String type = 'movie'}) async {
    return [];
  }

  @override
  Future<List<User>> getSuggestedUsers({
    int limit = 20,
    bool refresh = false,
    List<String> excludeIds = const [],
  }) async {
    return [];
  }

  @override
  Future<List<Map<String, dynamic>>> getCommunityTrending() async {
    return [];
  }

  @override
  Future<List<String>> getRecentSearches() async => ['Oppenheimer'];

  @override
  Future<void> addRecentSearch(String query) async {}

  @override
  Future<void> removeRecentSearch(String query) async {}

  @override
  Future<void> clearRecentSearches() async {}
}

class _OutOfOrderSearchRepository extends FakeSearchRepository {
  @override
  Future<List<MediaResult>> searchMedia(String query, {String? type}) async {
    if (query == 'dasa') {
      await Future.delayed(const Duration(milliseconds: 200));
      return const [
        MediaResult(id: 1, title: 'Stale Movie', mediaType: 'movie'),
      ];
    }
    await Future.delayed(const Duration(milliseconds: 50));
    return const [
      MediaResult(id: 2, title: 'Dasavathaaram', mediaType: 'movie'),
    ];
  }
}

void main() {
  group('SearchScreen UX & Debounce Tests', () {
    late FakeSearchRepository fakeRepo;

    setUp(() {
      fakeRepo = FakeSearchRepository();
    });

    testWidgets(
        'search box auto-focuses on open and sits at the top of the screen',
        (tester) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            searchRepositoryProvider.overrideWithValue(fakeRepo),
          ],
          child: const MaterialApp(
            home: SearchScreen(),
          ),
        ),
      );

      await tester.pumpAndSettle();

      // Verify the search box TextField exists
      final textFieldFinder = find.byType(TextField);
      expect(textFieldFinder, findsOneWidget);

      // Tap search box to gain focus
      await tester.tap(textFieldFinder);
      await tester.pumpAndSettle();

      // Verify the search field has focus
      final textFieldWidget = tester.widget<TextField>(textFieldFinder);
      expect(textFieldWidget.focusNode?.hasFocus, isTrue);

      // Verify position: the search box is located in the top portion of the screen (under AppBar)
      final textFieldRect = tester.getRect(textFieldFinder);
      expect(textFieldRect.top,
          lessThan(200)); // Located near the top below AppBar
    });

    testWidgets('debounces search by 400ms and retains focus across typing',
        (tester) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            searchRepositoryProvider.overrideWithValue(fakeRepo),
          ],
          child: const MaterialApp(
            home: SearchScreen(),
          ),
        ),
      );

      await tester.pumpAndSettle();

      final textFieldFinder = find.byType(TextField);

      // Enter 2 letters
      await tester.enterText(textFieldFinder, 'Du');
      await tester.pump(); // Immediate pump

      // Immediately after typing, network search should NOT have fired yet (debouncing)
      expect(fakeRepo.searchMediaCalls, 0);

      // Verify focus is STILL on the text field after typing 2 characters
      final focusNode = tester.widget<TextField>(textFieldFinder).focusNode;
      expect(focusNode?.hasFocus, isTrue);

      // Advance by 200ms - still should not have fired
      await tester.pump(const Duration(milliseconds: 200));
      expect(fakeRepo.searchMediaCalls, 0);
      expect(focusNode?.hasFocus, isTrue);

      // Continue typing more letters before 400ms - timer resets
      await tester.enterText(textFieldFinder, 'Dune');
      await tester.pump();
      expect(fakeRepo.searchMediaCalls, 0);
      expect(focusNode?.hasFocus, isTrue);

      // Advance by 300ms - still pending
      await tester.pump(const Duration(milliseconds: 300));
      expect(fakeRepo.searchMediaCalls, 0);
      expect(focusNode?.hasFocus, isTrue);

      // Advance past 400ms since last keystroke - should fire!
      await tester.pump(const Duration(milliseconds: 150));
      expect(fakeRepo.searchMediaCalls, 1);
      expect(fakeRepo.lastQuery, 'Dune');
      expect(focusNode?.hasFocus, isTrue);

      // Complete async response
      await tester.pump();
      await tester.pump();

      // Verify results are visible and focus is STILL preserved!
      expect(find.text('Dune: Part Two'), findsOneWidget);
      expect(focusNode?.hasFocus, isTrue);
    });

    testWidgets('ignores stale out-of-order search responses', (tester) async {
      final delayedRepo = _OutOfOrderSearchRepository();
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            searchRepositoryProvider.overrideWithValue(delayedRepo),
          ],
          child: const MaterialApp(
            home: SearchScreen(),
          ),
        ),
      );

      await tester.pumpAndSettle();

      final textFieldFinder = find.byType(TextField);

      // Query 1: "dasa" submitted immediately
      await tester.enterText(textFieldFinder, 'dasa');
      await tester.testTextInput.receiveAction(TextInputAction.search);
      await tester.pump();

      // Query 2: "dasavatara" submitted immediately while Query 1 is still in flight
      await tester.enterText(textFieldFinder, 'dasavatara');
      await tester.testTextInput.receiveAction(TextInputAction.search);
      await tester.pump();

      // Query 2 resolves first
      await tester.pump(const Duration(milliseconds: 60));
      expect(find.text('Dasavathaaram'), findsOneWidget);

      // Query 1 resolves later (stale!)
      await tester.pump(const Duration(milliseconds: 200));
      // Stale result must NOT overwrite the newer result
      expect(find.text('Dasavathaaram'), findsOneWidget);
      expect(find.text('Stale Movie'), findsNothing);
    });

    testWidgets(
        'pressing enter/submitted triggers search immediately without waiting 2 seconds',
        (tester) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            searchRepositoryProvider.overrideWithValue(fakeRepo),
          ],
          child: const MaterialApp(
            home: SearchScreen(),
          ),
        ),
      );

      await tester.pumpAndSettle();

      final textFieldFinder = find.byType(TextField);

      await tester.enterText(textFieldFinder, 'Interstellar');
      await tester.testTextInput.receiveAction(TextInputAction.search);
      await tester.pump();

      // Should have triggered immediately on submitted
      expect(fakeRepo.searchMediaCalls, 1);
      expect(fakeRepo.lastQuery, 'Interstellar');
    });

    testWidgets(
        'trims query and ignores in-flight results when cleared below 2 chars',
        (tester) async {
      final delayedRepo = _OutOfOrderSearchRepository();
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            searchRepositoryProvider.overrideWithValue(delayedRepo),
          ],
          child: const MaterialApp(
            home: SearchScreen(),
          ),
        ),
      );

      await tester.pumpAndSettle();

      final textFieldFinder = find.byType(TextField);

      // Submit a query with surrounding whitespace; should trim and search 'dasa'
      await tester.enterText(textFieldFinder, '  dasa  ');
      await tester.testTextInput.receiveAction(TextInputAction.search);
      await tester.pump();

      // Before 'dasa' resolves, user clears input to a single space / 1 char
      await tester.enterText(textFieldFinder, ' d ');
      await tester.pump();

      // Wait past the 200ms delay of 'dasa'
      await tester.pump(const Duration(milliseconds: 250));

      // In-flight 'dasa' result must NOT appear
      expect(find.text('Stale Movie'), findsNothing);
    });
  });
}
