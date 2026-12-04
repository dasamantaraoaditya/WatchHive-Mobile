import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:watchhive_mobile/features/feed/providers/feed_provider.dart';
import 'package:watchhive_mobile/features/feed/widgets/wh_feed_card.dart';
import 'package:watchhive_mobile/features/entries/repositories/watchlist_repository.dart';
import 'package:watchhive_mobile/shared/models/entry.dart';
import 'package:watchhive_mobile/shared/models/user.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Mobile Feed News Model & Mixing Tests', () {
    test('Entry.fromJson parses NEWS wrapper and preserves newsMeta across toFullJson roundtrip', () {
      final rawJson = <String, dynamic>{
        'type': 'NEWS',
        'id': 'news-season-1399-s2-p1',
        'timestamp': '2026-12-03T10:00:00.000Z',
        'reason': '🆕 New Season Out',
        'newsMeta': {
          'category': 'NEW_SEASON',
          'badgeLabel': '🆕 NEW SEASON',
          'headline': 'Season 2 of Severance is out!',
          'summary': 'You logged Season 1 — Season 2 is ready to watch.',
          'sourceLabel': 'Watching Update',
          'releaseDate': '2026-11-28',
          'mediaType': 'tv',
          'tmdbId': 1399,
          'seasonNumber': 2,
          'episodeNumber': 1,
          'preferenceTag': 'Sci-Fi',
        },
        'data': {
          'id': 1399,
          'tmdbId': 1399,
          'title': 'Severance',
          'media_type': 'tv',
          'type': 'TV_SHOW',
          'poster_path': '/sev.jpg',
          'backdrop_path': '/sev-bg.jpg',
          'overview': 'Overview fallback',
          'vote_average': 8.7,
          'currentSeason': 2,
        },
      };

      final parsed = Entry.fromJson(rawJson);
      expect(parsed.isNews, isTrue);
      expect(parsed.isSuggestion, isFalse);
      expect(parsed.newsCategory, 'NEW_SEASON');
      expect(parsed.newsBadgeLabel, '🆕 NEW SEASON');
      expect(parsed.newsHeadline, 'Season 2 of Severance is out!');
      expect(parsed.newsSummary, 'You logged Season 1 — Season 2 is ready to watch.');
      expect(parsed.newsSourceLabel, 'Watching Update');
      expect(parsed.newsReleaseDate, '2026-11-28');
      expect(parsed.newsSeasonNumber, 2);
      expect(parsed.newsEpisodeNumber, 1);
      expect(parsed.newsPreferenceTag, 'Sci-Fi');
      expect(parsed.currentSeason, 2);

      // SQLite offline cache roundtrip via toFullJson -> fromJson
      final roundtrip = Entry.fromJson(parsed.toFullJson());
      expect(roundtrip.isNews, isTrue);
      expect(roundtrip.isSuggestion, isFalse);
      expect(roundtrip.newsCategory, 'NEW_SEASON');
      expect(roundtrip.newsHeadline, 'Season 2 of Severance is out!');
      expect(roundtrip.newsSeasonNumber, 2);
      expect(roundtrip.newsPreferenceTag, 'Sci-Fi');
    });

    test('mixFeedEntries keeps user posts on top and alternates NEWS and SUGGESTION deduplicated by tmdbId', () {
      final friend = User(
        id: 'friend-1',
        username: 'maya',
        displayName: 'Maya',
        email: 'maya@example.com',
        createdAt: DateTime(2025, 1, 1),
      );

      final userPost1 = Entry(
        id: 'u1',
        userId: 'friend-1',
        user: friend,
        tmdbId: 101,
        title: 'Friend Post 1',
        type: 'MOVIE',
        watchedAt: DateTime(2026, 12, 3),
        createdAt: DateTime(2026, 12, 3),
      );
      final userPost2 = Entry(
        id: 'u2',
        userId: 'friend-1',
        user: friend,
        tmdbId: 102,
        title: 'Friend Post 2',
        type: 'MOVIE',
        watchedAt: DateTime(2026, 12, 2),
        createdAt: DateTime(2026, 12, 2),
      );
      final userPost3 = Entry(
        id: 'u3',
        userId: 'friend-1',
        user: friend,
        tmdbId: 103,
        title: 'Friend Post 3',
        type: 'MOVIE',
        watchedAt: DateTime(2026, 12, 1),
        createdAt: DateTime(2026, 12, 1),
      );
      final userPost4 = Entry(
        id: 'u4',
        userId: 'friend-1',
        user: friend,
        tmdbId: 104,
        title: 'Friend Post 4',
        type: 'MOVIE',
        watchedAt: DateTime(2026, 11, 30),
        createdAt: DateTime(2026, 11, 30),
      );

      final news1 = Entry(
        id: 'news-1',
        userId: '',
        tmdbId: 9001,
        title: 'Show A',
        type: 'TV_SHOW',
        watchedAt: DateTime.now(),
        createdAt: DateTime.fromMillisecondsSinceEpoch(0),
        isNews: true,
        newsHeadline: 'Season 3 out!',
      );
      final duplicateNews = Entry(
        id: 'news-dup',
        userId: '',
        tmdbId: 9001,
        title: 'Show A',
        type: 'TV_SHOW',
        watchedAt: DateTime.now(),
        createdAt: DateTime.fromMillisecondsSinceEpoch(0),
        isNews: true,
        newsHeadline: 'Duplicate tmdbId',
      );
      final sugg1 = Entry(
        id: 'sugg-1',
        userId: '',
        tmdbId: 9002,
        title: 'Movie B',
        type: 'MOVIE',
        watchedAt: DateTime.now(),
        createdAt: DateTime.fromMillisecondsSinceEpoch(0),
        isSuggestion: true,
        suggestionReason: 'Trending',
      );

      final mixed = mixFeedEntries([news1, duplicateNews, sugg1, userPost4, userPost1, userPost2, userPost3]);

      // Never puts editorial cards above newest user post
      expect(mixed.first.id, 'u1');
      // Deduplicated by tmdbId
      expect(mixed.where((e) => e.id == 'news-dup'), isEmpty);
      // After 3 user posts, alternates NEWS first then SUGGESTION at end
      expect(mixed[3].id, 'news-1');
      expect(mixed.last.id, 'sugg-1');
    });

    testWidgets('WHFeedCard renders NEWS badge, headline, summary, and triggers dismiss callback', (tester) async {
      bool dismissed = false;

      final newsEntry = Entry(
        id: 'news-season-1399',
        userId: '',
        tmdbId: 1399,
        title: 'Severance',
        type: 'TV_SHOW',
        watchedAt: DateTime.now(),
        createdAt: DateTime.fromMillisecondsSinceEpoch(0),
        posterPath: '',
        backdropPath: '',
        review: 'You logged Season 1 — Season 2 is ready to watch.',
        isNews: true,
        newsCategory: 'NEW_SEASON',
        newsBadgeLabel: '🆕 NEW SEASON',
        newsHeadline: 'Season 2 of Severance is out!',
        newsSummary: 'You logged Season 1 — Season 2 is ready to watch.',
        newsSourceLabel: 'Watching Update',
        newsReleaseDate: '2026-11-28',
        newsSeasonNumber: 2,
        newsPreferenceTag: 'Sci-Fi',
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            isInWatchlistProvider(1399).overrideWithValue(const AsyncData(false)),
          ],
          child: MaterialApp(
            home: Scaffold(
              body: SingleChildScrollView(
                child: WHFeedCard(
                  entry: newsEntry,
                  isLiked: false,
                  isOwnEntry: false,
                  onLike: () {},
                  onUserTap: () {},
                  onMediaTap: () {},
                  onDismiss: () => dismissed = true,
                ),
              ),
            ),
          ),
        ),
      );

      await tester.pumpAndSettle();

      expect(find.textContaining('WatchersHive News'), findsOneWidget);
      expect(find.text('🆕 NEW SEASON'), findsOneWidget);
      expect(find.text('Season 2 of Severance is out!'), findsOneWidget);
      expect(find.text('View Details'), findsOneWidget);

      await tester.tap(find.byTooltip('Dismiss'));
      await tester.pump();
      expect(dismissed, isTrue);
    });
  });
}
