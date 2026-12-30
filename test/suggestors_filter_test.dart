import 'package:flutter_test/flutter_test.dart';
import 'package:watchhive_mobile/features/entries/providers/suggestors_provider.dart';
import 'package:watchhive_mobile/shared/models/suggestion.dart';
import 'package:watchhive_mobile/shared/models/user.dart';

void main() {
  group('Suggestor Filtering & Merging', () {
    test('preserves unfriended past suggestors and includes 0-count friends/following', () {
      final summaries = [
        SuggestorSummary(
          user: User(
            id: 'friend-0',
            username: 'bob',
            displayName: 'Bob',
            createdAt: DateTime(2026),
          ),
          isFollowing: true,
          isFriend: true,
          counts: const SuggestorCounts(total: 0),
        ),
        SuggestorSummary(
          user: User(
            id: 'ex-friend-1',
            username: 'alex',
            displayName: 'Alex',
            createdAt: DateTime(2026),
          ),
          isFollowing: false,
          isFriend: false,
          counts: const SuggestorCounts(history: 2, total: 2),
        ),
      ];

      final options = mapSuggestorsForScope(summaries, 'history');
      expect(options.length, 2);
      expect(options.first.id, 'ex-friend-1');
      expect(options.first.isFriend, isFalse);
      expect(options.first.count, 2);
      expect(options.last.id, 'friend-0');
      expect(options.last.isFriend, isTrue);
      expect(options.last.count, 0);

      // Merging loaded entry user not yet in summaries adds it cleanly
      final merged = mergeSuggestorUsers(options, [
        User(
          id: 'fresh-u3',
          username: 'dana',
          displayName: 'Dana',
          createdAt: DateTime(2026),
        ),
      ]);
      expect(merged.any((o) => o.id == 'fresh-u3'), isTrue);
    });
  });
}
