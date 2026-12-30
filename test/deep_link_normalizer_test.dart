import 'package:flutter_test/flutter_test.dart';
import 'package:watchhive_mobile/core/router/app_router.dart';

void main() {
  group('Deep Link Normalization & Routing Tests', () {
    test('Normalizes custom scheme watchershive://details/movie/550', () {
      final uri = Uri.parse('watchershive://details/movie/550');
      expect(normalizeIncomingRoute(uri), equals('/details/movie/550'));
    });

    test('Normalizes custom scheme watchershive://movie/550 with query parameters', () {
      final uri = Uri.parse('watchershive://movie/550?suggestedByUserId=user123');
      expect(
        normalizeIncomingRoute(uri),
        equals('/details/movie/550?suggestedByUserId=user123'),
      );
    });

    test('Normalizes custom scheme watchershive://profile/abc-123', () {
      final uri = Uri.parse('watchershive://profile/abc-123');
      expect(normalizeIncomingRoute(uri), equals('/profile/abc-123'));
    });

    test('Normalizes custom scheme watchershive://user/abc-123', () {
      final uri = Uri.parse('watchershive://user/abc-123');
      expect(normalizeIncomingRoute(uri), equals('/profile/abc-123'));
    });

    test('Normalizes web URL /watch-hive/details/movie/550', () {
      final uri = Uri.parse('https://watchershive.com/watch-hive/details/movie/550?ref=friend');
      expect(normalizeIncomingRoute(uri), equals('/details/movie/550?ref=friend'));
    });

    test('Normalizes web URL /watch-hive/profile/xyz-789', () {
      final uri = Uri.parse('https://watchhive-web.vercel.app/watch-hive/profile/xyz-789');
      expect(normalizeIncomingRoute(uri), equals('/profile/xyz-789'));
    });

    test('Normalizes web URL /user/xyz-789 to /profile/xyz-789', () {
      final uri = Uri.parse('https://watchershive.com/user/xyz-789');
      expect(normalizeIncomingRoute(uri), equals('/profile/xyz-789'));
    });

    test('Normalizes custom scheme with full web path watchershive://watchershive.com/watch-hive/details/movie/550', () {
      final uri = Uri.parse('watchershive://watchershive.com/watch-hive/details/movie/550');
      expect(normalizeIncomingRoute(uri), equals('/details/movie/550'));
    });

    test('Normalizes custom scheme watchershive:///watch-hive/profile/123', () {
      final uri = Uri.parse('watchershive:///watch-hive/profile/123');
      expect(normalizeIncomingRoute(uri), equals('/profile/123'));
    });

    test('Normalizes direct web movie/tv links to /details routes', () {
      expect(
        normalizeIncomingRoute(Uri.parse('https://www.watchershive.com/movie/550')),
        equals('/details/movie/550'),
      );
      expect(
        normalizeIncomingRoute(Uri.parse('https://watchershive.com/tv/1399?ref=share')),
        equals('/details/tv/1399?ref=share'),
      );
    });

    test('Normalizes web rankings and year-review universal links', () {
      expect(
        normalizeIncomingRoute(Uri.parse('https://www.watchershive.com/watch-hive/rankings/stack-123')),
        equals('/rankings/stack-123'),
      );
      expect(
        normalizeIncomingRoute(Uri.parse('https://www.watchershive.com/watch-hive/year-review/2026/aditya')),
        equals('/year-review/2026/aditya'),
      );
    });

    test('Normalizes custom scheme /watch-hive prefix, mindlens, and privacy routes', () {
      expect(
        normalizeIncomingRoute(Uri.parse('watchershive://watch-hive/details/movie/550?source=qr')),
        equals('/details/movie/550?source=qr'),
      );
      expect(
        normalizeIncomingRoute(Uri.parse('watchershive://watch-hive/privacy')),
        equals('/privacy-policy'),
      );
      expect(
        normalizeIncomingRoute(Uri.parse('watchershive://watch-hive')),
        equals('/feed'),
      );
      expect(
        normalizeIncomingRoute(Uri.parse('watchershive://mindlens')),
        equals('/mindlens'),
      );
    });

    test('Pending deep link is consumed and reset', () {
      // First ensure clean state
      consumePendingDeepLink();
      expect(consumePendingDeepLink(), isNull);
    });
  });
}
