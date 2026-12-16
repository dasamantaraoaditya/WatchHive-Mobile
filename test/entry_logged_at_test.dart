import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:watchhive_mobile/features/entries/widgets/wh_entry_grid_card.dart';
import 'package:watchhive_mobile/shared/models/entry.dart';
import 'package:watchhive_mobile/shared/widgets/wh_filter_bar.dart';

void main() {
  group('Entry.loggedAt model parsing & effectiveLoggedAt', () {
    test('parses explicit loggedAt and treats unspecifiedDate without watchedAt accurately', () {
      final entry = Entry.fromJson({
        'id': 'e1',
        'userId': 'u1',
        'tmdbId': 550,
        'title': 'Fight Club',
        'type': 'MOVIE',
        'watchedAt': null,
        'unspecifiedDate': true,
        'loggedAt': '2026-04-10T14:30:00.000Z',
        'createdAt': '2026-04-01T10:00:00.000Z',
      });

      expect(entry.hasExactWatchDate, isFalse);
      expect(entry.loggedAt, isNotNull);
      expect(entry.loggedAt!.toUtc(), DateTime.utc(2026, 4, 10, 14, 30));
      expect(entry.activityDate.toUtc(), DateTime.utc(2026, 4, 10, 14, 30));
      expect(entry.toFullJson()['loggedAt'], '2026-04-10T14:30:00.000Z');
      expect(entry.toJson().containsKey('loggedAt'), isFalse);
    });

    test('falls back to completedAt when watching transitioned cleanly without loggedAt', () {
      final entry = Entry.fromJson({
        'id': 'e2',
        'userId': 'u1',
        'tmdbId': 603,
        'title': 'The Matrix',
        'type': 'MOVIE',
        'isWatching': false,
        'startedAt': '2026-04-01T10:00:00.000Z',
        'completedAt': '2026-04-05T18:00:00.000Z',
        'createdAt': '2026-04-01T10:00:00.000Z',
      });

      expect(entry.loggedAt, isNull);
      expect(entry.effectiveLoggedAt.toUtc(), DateTime.utc(2026, 4, 5, 18, 0));
    });
  });

  group('WHEntryGridCard & WHFilterBar loggedAt UI', () {
    testWidgets('shows Date not set alongside Logged date and time in history mode', (tester) async {
      final logged = DateTime(2026, 4, 10, 14, 30);

      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            home: Scaffold(
              body: SizedBox(
                width: 200,
                height: 320,
                child: WHEntryGridCard(
                  tmdbId: 0,
                  title: 'Inception',
                  mediaType: 'movie',
                  mode: WHEntryCardMode.history,
                  watchedAt: null,
                  loggedAt: logged,
                  onTap: () {},
                ),
              ),
            ),
          ),
        ),
      );

      await tester.pump();

      expect(find.text('Date not set'), findsOneWidget);
      expect(find.textContaining('Logged Apr 10'), findsOneWidget);
    });

    testWidgets('WHFilterBar distinguishes logged and newly/oldest watched short labels', (tester) async {
      String selected = 'loggedAt-desc';

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: WHFilterBar(
              sortBy: selected,
              onSortChanged: (val) => selected = val,
              sortOptions: const [
                WHSortOption(value: 'loggedAt-desc', label: 'Recently Logged'),
                WHSortOption(value: 'loggedAt-asc', label: 'Oldest Logged'),
                WHSortOption(value: 'completedAt-desc', label: 'Newly Watched'),
                WHSortOption(value: 'completedAt-asc', label: 'Oldest Watched'),
              ],
            ),
          ),
        ),
      );

      await tester.pump();

      expect(find.text('RECENT LOG'), findsOneWidget);

      await tester.tap(find.text('RECENT LOG'));
      await tester.pumpAndSettle();

      expect(find.text('Recently Logged'), findsOneWidget);
      expect(find.text('Oldest Logged'), findsOneWidget);
      expect(find.text('Newly Watched'), findsOneWidget);
      expect(find.text('Oldest Watched'), findsOneWidget);
    });

    testWidgets('shows logged date with schedule icon in currently watching mode', (tester) async {
      final started = DateTime(2026, 5, 1);
      final logged = DateTime(2026, 5, 12, 16, 45);

      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            home: Scaffold(
              body: SizedBox(
                width: 200,
                height: 320,
                child: WHEntryGridCard(
                  tmdbId: 0,
                  title: 'Severance',
                  mediaType: 'tv',
                  mode: WHEntryCardMode.watching,
                  startedAt: started,
                  loggedAt: logged,
                  onTap: () {},
                ),
              ),
            ),
          ),
        ),
      );

      await tester.pump();

      expect(find.byIcon(Icons.play_circle_outline_rounded), findsOneWidget);
      expect(find.text('May 1, 2026'), findsOneWidget);
      expect(find.byIcon(Icons.schedule_rounded), findsOneWidget);
      expect(find.textContaining('Logged May 12'), findsOneWidget);
    });
  });
}
