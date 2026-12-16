import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:watchhive_mobile/features/feed/widgets/year_review_announcement_banner.dart';
import 'package:watchhive_mobile/shared/models/user.dart';

void main() {
  group('YearReviewAnnouncementBanner', () {
    testWidgets('renders location & share directions and triggers callbacks', (tester) async {
      var opened = false;
      var dismissed = false;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: YearReviewAnnouncementBanner(
                year: 2026,
                onOpen: () => opened = true,
                onDismiss: () => dismissed = true,
              ),
            ),
          ),
        ),
      );

      expect(find.text('Your 2026 Year-End Review is Ready'), findsOneWidget);
      expect(find.textContaining('Profile → Show Your Year-End Review'), findsOneWidget);
      expect(find.textContaining('Swipe to Slide 5'), findsOneWidget);

      await tester.tap(find.text('View & Share 2026 Review'));
      await tester.pump();
      expect(opened, isTrue);

      await tester.tap(find.text('Got it'));
      await tester.pump();
      expect(dismissed, isTrue);
    });

    test('User.isAnnouncementDismissed checks preferences map accurately', () {
      final notSeen = User(
        id: 'u1',
        username: 'cinephile',
        createdAt: DateTime(2026),
        preferences: const {'genres': ['Drama']},
      );
      expect(notSeen.isAnnouncementDismissed('year_review_2026'), isFalse);

      final seen = notSeen.copyWith(
        preferences: const {
          'genres': ['Drama'],
          'dismissedAnnouncements': {'year_review_2026': true},
        },
      );
      expect(seen.isAnnouncementDismissed('year_review_2026'), isTrue);
    });
  });
}
