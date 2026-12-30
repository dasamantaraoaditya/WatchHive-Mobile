import 'package:flutter_test/flutter_test.dart';
import 'package:watchhive_mobile/core/utils/playback_time.dart';

void main() {
  group('Playback time helpers', () {
    test('splits and combines H:MM:SS cleanly', () {
      final hms = splitSecondsToHms(4325);
      expect(hms.hours, 1);
      expect(hms.minutes, 12);
      expect(hms.seconds, 5);
      expect(hmsToSeconds(1, 12, 5), 4325);
      expect(hmsToSeconds(-1, 15, 0), 900);
    });

    test('formats compact timestamps and clock strings accurately', () {
      expect(formatPlaybackTimestamp(4320), '1h 12m');
      expect(formatPlaybackTimestamp(3600), '1h');
      expect(formatPlaybackTimestamp(1680), '28m');
      expect(formatPlaybackTimestamp(195), '3m 15s');
      expect(formatPlaybackClock(4325), '1:12:05');
      expect(formatPlaybackClock(1695), '28:15');
    });

    test('computes clamped playback ratios', () {
      expect(computePlaybackRatio(3600, 7200), 0.5);
      expect(computePlaybackRatio(9000, 7200), 1.0);
      expect(computePlaybackRatio(0, 7200), isNull);
      expect(computePlaybackRatio(1200, null), isNull);
    });
  });
}
