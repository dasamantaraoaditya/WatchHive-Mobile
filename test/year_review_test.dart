import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:watchhive_mobile/core/config/web_urls.dart';
import 'package:watchhive_mobile/features/year_review/models/year_review.dart';
import 'package:watchhive_mobile/features/year_review/repositories/year_review_repository.dart';
import 'package:watchhive_mobile/features/year_review/screens/year_review_screen.dart';
import 'package:watchhive_mobile/features/year_review/widgets/year_review_share_card.dart';
import 'package:watchhive_mobile/shared/widgets/wh_skeleton.dart';

class _FakeYearReviewRepository implements YearReviewRepository {
  final Future<YearReviewData> Function(int? year) onFetchMy;

  _FakeYearReviewRepository({required this.onFetchMy});

  @override
  Future<YearReviewData> getMyYearReview({int? year}) => onFetchMy(year);

  @override
  Future<YearReviewData> getPublicYearReview(
    String identifier, {
    int? year,
    String? token,
  }) {
    return onFetchMy(year);
  }
}

YearReviewData _sampleReview({int year = 2026}) {
  return YearReviewData.fromJson({
    'year': year,
    'availableYears': [2026, 2025],
    'user': {
      'id': 'user-1',
      'username': 'cinephile',
      'displayName': 'Aarav Mehta',
      'profilePictureUrl': null,
    },
    'summary': {
      'totalWatches': 42,
      'moviesCount': 28,
      'tvShowsCount': 14,
      'rewatchesCount': 4,
      'ratedCount': 38,
      'averageRating': 8.4,
      'activeMonths': 11,
      'topMonth': {'month': 'Nov', 'count': 9},
    },
    'influencers': {
      'totalSuggestionsReceived': 15,
      'totalSuggestionsWatched': 10,
      'mostSuggestedBy': {
        'userId': 'friend-1',
        'username': 'riya_k',
        'displayName': 'Riya Kapoor',
        'suggestedCount': 6,
        'watchedCount': 4,
        'avgRating': 8.6,
        'bestPick': {
          'tmdbId': 550,
          'mediaType': 'movie',
          'title': 'Fight Club',
          'rating': 9.0,
        },
      },
      'bestSuggester': {
        'userId': 'friend-2',
        'username': 'kabir_m',
        'displayName': 'Kabir Malhotra',
        'suggestedCount': 4,
        'watchedCount': 3,
        'avgRating': 9.4,
        'bestPick': {
          'tmdbId': 1396,
          'mediaType': 'tv',
          'title': 'Breaking Bad',
          'rating': 9.8,
        },
      },
      'topInfluencers': [
        {
          'userId': 'friend-1',
          'username': 'riya_k',
          'displayName': 'Riya Kapoor',
          'suggestedCount': 6,
          'watchedCount': 4,
          'avgRating': 8.6,
        },
        {
          'userId': 'friend-2',
          'username': 'kabir_m',
          'displayName': 'Kabir Malhotra',
          'suggestedCount': 4,
          'watchedCount': 3,
          'avgRating': 9.4,
        },
      ],
    },
    'genres': {
      'favoriteGenres': [
        {'name': 'Drama', 'count': 18, 'percentage': 43, 'avgRating': 8.8},
        {'name': 'Sci-Fi', 'count': 12, 'percentage': 29, 'avgRating': 8.5},
        {'name': 'Thriller', 'count': 8, 'percentage': 19, 'avgRating': 8.1},
      ],
      'allGenres': [
        {'name': 'Drama', 'count': 18, 'percentage': 43, 'avgRating': 8.8},
        {'name': 'Sci-Fi', 'count': 12, 'percentage': 29, 'avgRating': 8.5},
        {'name': 'Thriller', 'count': 8, 'percentage': 19, 'avgRating': 8.1},
        {'name': 'Comedy', 'count': 4, 'percentage': 10, 'avgRating': 7.5},
      ],
    },
    'favorites': {
      'topRatedOverall': [
        {'tmdbId': 1396, 'mediaType': 'tv', 'title': 'Breaking Bad', 'rating': 9.8},
        {'tmdbId': 693134, 'mediaType': 'movie', 'title': 'Dune: Part Two', 'rating': 9.5},
      ],
      'topMovies': [
        {'tmdbId': 693134, 'mediaType': 'movie', 'title': 'Dune: Part Two', 'rating': 9.5},
      ],
      'topShows': [
        {'tmdbId': 1396, 'mediaType': 'tv', 'title': 'Breaking Bad', 'rating': 9.8},
      ],
    },
    'shareToken': 'signed.token.123',
  });
}

void main() {
  group('YearReviewData & URLs', () {
    test('parses JSON response accurately', () {
      final data = _sampleReview();
      expect(data.year, 2026);
      expect(data.user.displayName, 'Aarav Mehta');
      expect(data.summary.totalWatches, 42);
      expect(data.influencers.mostSuggestedBy?.username, 'riya_k');
      expect(data.influencers.bestSuggester?.username, 'kabir_m');
      expect(data.genres.favoriteGenres.length, 3);
      expect(data.genres.allGenres.length, 4);
      expect(data.favorites.topMovies.first.title, 'Dune: Part Two');
      expect(data.favorites.topShows.first.title, 'Breaking Bad');
      expect(data.shareToken, 'signed.token.123');
    });

    test('WebUrls.yearReview encodes username and token', () {
      final url = WebUrls.yearReview(2026, 'cinephile', token: 'tok 1');
      expect(
        url,
        '${WebUrls.baseUrl}/watch-hive/year-review/2026/cinephile?token=tok%201',
      );
    });
  });

  group('YearReviewScreen Widget Tests', () {
    testWidgets('shows WHSkeleton loading state before data resolves', (tester) async {
      final completer = Completer<YearReviewData>();
      final repo = _FakeYearReviewRepository(onFetchMy: (_) => completer.future);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            yearReviewRepositoryProvider.overrideWithValue(repo),
          ],
          child: const MaterialApp(
            home: YearReviewScreen(initialYear: 2026),
          ),
        ),
      );

      expect(find.byType(WHSkeleton), findsOneWidget);
      expect(find.byType(WHSkeletonBox), findsWidgets);

      completer.complete(_sampleReview());
      await tester.pumpAndSettle();
      expect(find.text('2026 Year-End Review'), findsOneWidget);
    });

    testWidgets('navigates all 5 slides and verifies influencers, genres, favorites, and share UI', (tester) async {
      final repo = _FakeYearReviewRepository(
        onFetchMy: (year) async => _sampleReview(year: year ?? 2026),
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            yearReviewRepositoryProvider.overrideWithValue(repo),
          ],
          child: const MaterialApp(
            home: YearReviewScreen(initialYear: 2026),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Slide 1: Overview
      expect(find.textContaining('Cinema Story'), findsOneWidget);
      expect(find.text('42'), findsOneWidget);

      // Move to Slide 2: Top Influencers
      await tester.tap(find.byTooltip('Next Slide'));
      await tester.pumpAndSettle();
      expect(find.text('SUGGESTED YOU THE MOST'), findsOneWidget);
      expect(find.text('Riya Kapoor (@riya_k)'), findsOneWidget);
      expect(find.text('BEST SUGGESTIONS OF 2026'), findsOneWidget);
      expect(find.text('Kabir Malhotra (@kabir_m)'), findsOneWidget);

      // Move to Slide 3: Favorite & All Genres
      await tester.tap(find.byTooltip('Next Slide'));
      await tester.pumpAndSettle();
      expect(find.text('Top Favorite Genres'), findsOneWidget);
      expect(find.text('All 4 Genres You Watched'), findsOneWidget);
      expect(find.textContaining('Comedy'), findsOneWidget);

      // Move to Slide 4: Favorite Movies & Shows + filter toggle
      await tester.tap(find.byTooltip('Next Slide'));
      await tester.pumpAndSettle();
      expect(find.text('Breaking Bad'), findsOneWidget);
      expect(find.text('Dune: Part Two'), findsOneWidget);

      await tester.tap(find.textContaining('Movies (1)'));
      await tester.pumpAndSettle();
      expect(find.text('Dune: Part Two'), findsOneWidget);
      expect(find.text('Breaking Bad'), findsNothing);

      await tester.tap(find.textContaining('Series (1)'));
      await tester.pumpAndSettle();
      expect(find.text('Breaking Bad'), findsOneWidget);
      expect(find.text('Dune: Part Two'), findsNothing);

      // Move to Slide 5: Share Studio
      await tester.tap(find.byTooltip('Next Slide'));
      await tester.pumpAndSettle();
      expect(find.text('Share to Instagram Story (9:16)'), findsOneWidget);
      expect(find.text('Post Card (4:5)'), findsOneWidget);
      expect(find.text('Copy Link'), findsOneWidget);

      // Switch to All Cards View
      await tester.tap(find.byTooltip('All Cards View'));
      await tester.pumpAndSettle();
      expect(find.byType(YearReviewShareCard), findsWidgets);
    });

    testWidgets('masks raw DioException errors behind user-friendly text', (tester) async {
      final repo = _FakeYearReviewRepository(
        onFetchMy: (_) async => throw DioException(
          type: DioExceptionType.badResponse,
          requestOptions: RequestOptions(path: '/stats/year-review'),
          response: Response(
            requestOptions: RequestOptions(path: '/stats/year-review'),
            statusCode: 404,
          ),
        ),
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            yearReviewRepositoryProvider.overrideWithValue(repo),
          ],
          child: const MaterialApp(
            home: YearReviewScreen(initialYear: 2026),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Unable to load Year-End Review'), findsOneWidget);
      expect(find.textContaining('DioException'), findsNothing);
      expect(find.textContaining('validateStatus'), findsNothing);
      expect(find.textContaining('could not be found'), findsOneWidget);
    });
  });
}
