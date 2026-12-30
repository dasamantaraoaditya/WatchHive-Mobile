import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:watchhive_mobile/core/config/web_urls.dart';
import 'package:watchhive_mobile/features/rankings/models/ranking_stack.dart';
import 'package:watchhive_mobile/features/share/widgets/ranking_story_card.dart';

List<RankedItem> _makeRankedItems(int count) {
  return List.generate(count, (idx) {
    final rank = idx + 1;
    return RankedItem(
      id: 'item-$rank',
      listId: 'stack-anime-1',
      tmdbId: 1000 + rank,
      mediaType: 'tv',
      orderIndex: idx,
      title: 'Top Anime Series #$rank: Extended Edition Title',
      releaseDate: '2023-04-01',
      localRating: 10.0 - (idx * 0.5),
    );
  });
}

void main() {
  group('WebUrls ranking deep links', () {
    test('userRankings supports optional stackId query parameter', () {
      expect(
        WebUrls.userRankings('user-42'),
        'https://www.watchershive.com/watch-hive/profile/user-42?tab=rankings',
      );
      expect(
        WebUrls.userRankings('user-42', stackId: 'stack-99'),
        'https://www.watchershive.com/watch-hive/profile/user-42?tab=rankings&stackId=stack-99',
      );
      expect(
        WebUrls.rankingStack('stack-99'),
        'https://www.watchershive.com/watch-hive/rankings/stack-99',
      );
    });
  });

  group('Ranking story helpers', () {
    test('computeRankingCollageRows preserves all 1..10 items cleanly', () {
      for (var count = 1; count <= 10; count++) {
        final input = List.generate(count, (i) => i + 1);
        final rows = computeRankingCollageRows(input);
        expect(rows.expand((r) => r).toList(), input);
        expect(rows.length, inInclusiveRange(1, 3));
      }
    });

    test('buildRankingLeaderboardShareText formats numbered medals and link', () {
      final items = _makeRankedItems(4);
      final text = buildRankingLeaderboardShareText(
        stackName: 'Top Anime',
        items: items,
        shareUrl: 'https://watchershive.com/watch-hive/profile/u1?tab=rankings&stackId=s1',
        ownerDisplayName: 'Aditya',
        ownerUsername: 'aditya',
      );

      expect(text, contains('🏆 Aditya\'s "Top Anime" Rankings on WatchersHive 🐝'));
      expect(text, contains('🥇 #1 Top Anime Series #1: Extended Edition Title (2023) (★ 10.0)'));
      expect(text, contains('🥈 #2 Top Anime Series #2: Extended Edition Title (2023) (★ 9.5)'));
      expect(text, contains('🥉 #3 Top Anime Series #3: Extended Edition Title (2023) (★ 9.0)'));
      expect(text, contains('#4 #4 Top Anime Series #4: Extended Edition Title (2023) (★ 8.5)'));
      expect(text, contains('View full stack: https://watchershive.com/watch-hive/profile/u1?tab=rankings&stackId=s1'));
    });
  });

  group('RankingStoryCard widget rendering', () {
    testWidgets('renders 10-item Leaderboard layout without overflow', (tester) async {
      final items = _makeRankedItems(10);
      final stack = RankingStack(
        id: 'stack-anime-1',
        userId: 'user-1',
        name: 'Top 10 Anime of All Time',
        description: 'My curated anime essentials',
        items: items,
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Center(
              child: SizedBox(
                width: 360,
                height: 640,
                child: RankingStoryCard(
                  stack: stack,
                  items: items,
                  style: RankingShareStyle.leaderboard,
                  ownerDisplayName: 'Aditya',
                  ownerUsername: 'aditya',
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump();

      expect(find.text('🏆 TOP RANKINGS'), findsOneWidget);
      expect(find.text('Top 10 Anime of All Time'), findsOneWidget);
      expect(find.text('#1'), findsOneWidget);
      expect(find.text('#10'), findsOneWidget);
      expect(find.text('watchershive.com'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('renders 10-item Collage layout without overflow', (tester) async {
      final items = _makeRankedItems(10);
      final stack = RankingStack(
        id: 'stack-movies-1',
        userId: 'user-1',
        name: 'Top 10 Sci-Fi Movies',
        items: items,
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Center(
              child: SizedBox(
                width: 360,
                height: 640,
                child: RankingStoryCard(
                  stack: stack,
                  items: items,
                  style: RankingShareStyle.collage,
                  ownerUsername: 'aditya',
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump();

      expect(find.text('🎞️ TOP PICKS COLLAGE'), findsOneWidget);
      expect(find.text('Top 10 Sci-Fi Movies'), findsOneWidget);
      expect(find.text('🥇 #1'), findsOneWidget);
      expect(find.text('#10'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}
