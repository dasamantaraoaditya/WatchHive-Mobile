import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/intl.dart';
import 'package:watchhive_mobile/features/entries/repositories/entries_repository.dart';
import 'package:watchhive_mobile/features/entries/screens/add_entry_sheet.dart';
import 'package:watchhive_mobile/features/search/repositories/search_repository.dart';
import 'package:watchhive_mobile/shared/models/entry.dart';
import 'package:watchhive_mobile/shared/models/user.dart';

class _StubEntriesRepository implements EntriesRepository {
  Map<String, dynamic>? lastCreatedPayload;

  @override
  Future<({bool hasWatched, int watchCount, Entry? existingEntry})> checkPreviousWatch(
    int tmdbId, {
    int? season,
    List<int>? seasons,
  }) async {
    return (hasWatched: false, watchCount: 0, existingEntry: null);
  }

  @override
  Future<Entry> createEntry(Map<String, dynamic> data) async {
    lastCreatedPayload = Map<String, dynamic>.from(data);
    return Entry(
      id: 'new-entry-1',
      userId: 'user-1',
      tmdbId: (data['tmdbId'] as num?)?.toInt() ?? 0,
      title: data['title']?.toString() ?? 'Movie',
      type: data['type']?.toString() ?? 'MOVIE',
      watchedAt: DateTime.now(),
      createdAt: DateTime.now(),
    );
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _StubSearchRepository implements SearchRepository {
  @override
  Future<Map<String, dynamic>> getMovieDetails(int tmdbId) async => {
        'id': tmdbId,
        'title': 'Fight Club',
        'poster_path': '/poster.jpg',
      };

  @override
  Future<Map<String, dynamic>> getTvDetails(int tmdbId) async => {
        'id': tmdbId,
        'name': 'Severance',
        'poster_path': '/poster.jpg',
        'number_of_seasons': 2,
      };

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  group('AddEntrySheet Date & Time Selection Tests', () {
    testWidgets('renders Watched Date and Watched Time tiles with formatted strings', (tester) async {
      await tester.pumpWidget(
        const ProviderScope(
          child: MaterialApp(
            home: Scaffold(
              body: AddEntrySheet(),
            ),
          ),
        ),
      );

      await tester.pump();

      // Verify Section Headers for both Started and Completed
      expect(find.text('Started Watching'), findsOneWidget);
      expect(find.text("Don't know when I started watching"), findsOneWidget);
      expect(find.text('Completed Watching'), findsOneWidget);
      expect(find.text('Date and time of your screening'), findsOneWidget);
      expect(find.text('Now'), findsOneWidget);

      // Verify Date and Time tiles exist
      expect(find.text('Watched Date'), findsOneWidget);
      expect(find.text('Watched Time'), findsOneWidget);

      // Verify format matches current date/time
      final todayStr = DateFormat('MMM dd, yyyy').format(DateTime.now());
      expect(find.text(todayStr), findsOneWidget);
    });

    testWidgets('renders Started Date and Started Time in watching mode', (tester) async {
      await tester.pumpWidget(
        const ProviderScope(
          child: MaterialApp(
            home: Scaffold(
              body: AddEntrySheet(prefillIsWatching: true),
            ),
          ),
        ),
      );

      await tester.pump();

      expect(find.text('Started Watching'), findsOneWidget);
      expect(find.text('Started Date'), findsOneWidget);
      expect(find.text('Started Time'), findsOneWidget);
    });

    testWidgets('preserves and displays existing entry date and time when editing', (tester) async {
      final specificDate = DateTime(2025, 12, 25, 20, 45); // Dec 25, 2025 at 8:45 PM

      final mockEntry = Entry(
        id: 'entry-123',
        userId: 'user-1',
        tmdbId: 0,
        title: 'Fight Club',
        type: 'MOVIE',
        watchedAt: specificDate,
        createdAt: specificDate,
        tags: ['classic'],
        isRewatch: false,
        isWatching: false,
      );

      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            home: Scaffold(
              body: AddEntrySheet(editEntry: mockEntry),
            ),
          ),
        ),
      );

      await tester.pump();

      expect(find.text(DateFormat('MMM dd, yyyy').format(specificDate)), findsOneWidget);
      expect(find.text(DateFormat('h:mm a').format(specificDate)), findsOneWidget);
    });

    testWidgets('renders friendly Close button beside Save Changes and dismisses sheet on tap', (tester) async {
      final mockEntry = Entry(
        id: 'entry-123',
        userId: 'user-1',
        tmdbId: 0,
        title: 'Interstellar',
        type: 'MOVIE',
        watchedAt: DateTime.now(),
        createdAt: DateTime.now(),
      );

      bool sheetDismissed = false;

      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            home: Builder(
              builder: (context) => Scaffold(
                body: ElevatedButton(
                  onPressed: () async {
                    await showModalBottomSheet(
                      context: context,
                      isScrollControlled: true,
                      builder: (_) => AddEntrySheet(editEntry: mockEntry),
                    );
                    sheetDismissed = true;
                  },
                  child: const Text('Open Sheet'),
                ),
              ),
            ),
          ),
        ),
      );

      // Open the sheet
      await tester.tap(find.text('Open Sheet'));
      await tester.pumpAndSettle();

      // Verify Save Changes button and friendly Close button are both visible
      expect(find.text('Save Changes'), findsOneWidget);
      expect(find.text('Close'), findsOneWidget);

      // Tap the friendly Close button
      await tester.tap(find.text('Close'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));

      // Verify the sheet closed
      expect(sheetDismissed, isTrue);
      expect(find.text('Save Changes ✨'), findsNothing);
    });

    test('normalizeEntryType converts lowercase and shorthand media types to canonical enum values', () {
      expect(AddEntrySheet.normalizeEntryType('movie'), equals('MOVIE'));
      expect(AddEntrySheet.normalizeEntryType('MOVIE'), equals('MOVIE'));
      expect(AddEntrySheet.normalizeEntryType('film'), equals('MOVIE'));
      expect(AddEntrySheet.normalizeEntryType('tv'), equals('TV_SHOW'));
      expect(AddEntrySheet.normalizeEntryType('TV'), equals('TV_SHOW'));
      expect(AddEntrySheet.normalizeEntryType('tv_show'), equals('TV_SHOW'));
      expect(AddEntrySheet.normalizeEntryType('series'), equals('TV_SHOW'));
      expect(AddEntrySheet.normalizeEntryType('episode'), equals('EPISODE'));
      expect(AddEntrySheet.normalizeEntryType(null), equals('MOVIE'));
    });

    testWidgets('prefills movie card cleanly and submits canonical MOVIE type + ISO date when opened with lowercase prefillType', (tester) async {
      final stubEntries = _StubEntriesRepository();
      final stubSearch = _StubSearchRepository();
      final suggestor = User(
        id: '11111111-1111-4111-8111-111111111111',
        username: 'friend_user',
        createdAt: DateTime.now(),
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            entriesRepositoryProvider.overrideWithValue(stubEntries),
            searchRepositoryProvider.overrideWithValue(stubSearch),
          ],
          child: MaterialApp(
            home: Scaffold(
              body: AddEntrySheet(
                prefillTmdbId: 550,
                prefillType: 'movie',
                prefillTitle: 'Fight Club',
                prefillSuggestor: suggestor,
                prefillSuggestedByUserId: suggestor.id,
              ),
            ),
          ),
        ),
      );

      await tester.pumpAndSettle();

      expect(find.text('Fight Club'), findsOneWidget);
      expect(find.text('🎬 MOVIE'), findsOneWidget);

      await tester.tap(find.text('Log Watch'));
      await tester.pumpAndSettle();

      expect(stubEntries.lastCreatedPayload, isNotNull);
      expect(stubEntries.lastCreatedPayload!['type'], equals('MOVIE'));
      expect(stubEntries.lastCreatedPayload!['tmdbId'], equals(550));
      expect(stubEntries.lastCreatedPayload!['watchedAt'], isNotNull);
      expect(DateTime.tryParse(stubEntries.lastCreatedPayload!['watchedAt'].toString()), isNotNull);
    });
  });
}
