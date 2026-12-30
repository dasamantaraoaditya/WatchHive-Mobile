import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:watchhive_mobile/core/utils/instagram_share_helper.dart';
import 'package:watchhive_mobile/core/utils/share_helper.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
      const MethodChannel('dev.fluttercommunity.plus/share'),
      (MethodCall methodCall) async {
        return null;
      },
    );
  });

  group('ShareHelper Tests', () {
    test('shareCompletedWatch formats and invokes without throwing', () async {
      await expectLater(
        ShareHelper.shareCompletedWatch(
          title: 'Inception',
          rating: 9.5,
          review: 'Mind-bending masterpiece!',
          tmdbId: 27205,
          mediaType: 'movie',
          userDisplayName: 'Alice',
        ),
        completes,
      );
    });

    test('InstagramShareHelper handles non-iOS platform checks cleanly', () async {
      final isInstalled = await InstagramShareHelper.isInstagramInstalled();
      // On non-iOS test runner, safely evaluates to false without throwing
      expect(isInstalled, isFalse);

      final didShare = await InstagramShareHelper.shareToStoriesOnIos(
        pngBytes: Uint8List.fromList([1, 2, 3]),
        contentUrl: 'https://www.watchershive.com/movie/27205',
      );
      expect(didShare, isFalse);
    });
  });
}
