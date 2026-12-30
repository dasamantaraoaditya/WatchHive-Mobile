class PlaybackHms {
  final int hours;
  final int minutes;
  final int seconds;

  const PlaybackHms({
    required this.hours,
    required this.minutes,
    required this.seconds,
  });
}

int clampPlaybackSeconds(int? seconds, {int maxSeconds = 86400}) {
  if (seconds == null || seconds <= 0) return 0;
  return seconds > maxSeconds ? maxSeconds : seconds;
}

PlaybackHms splitSecondsToHms(int? totalSeconds) {
  final safe = clampPlaybackSeconds(totalSeconds);
  final hours = safe ~/ 3600;
  final minutes = (safe % 3600) ~/ 60;
  final seconds = safe % 60;
  return PlaybackHms(hours: hours, minutes: minutes, seconds: seconds);
}

int hmsToSeconds(int hours, int minutes, [int seconds = 0]) {
  final h = hours < 0 ? 0 : hours;
  final m = minutes < 0 ? 0 : minutes;
  final s = seconds < 0 ? 0 : seconds;
  return clampPlaybackSeconds(h * 3600 + m * 60 + s);
}

/// Formats seconds as a crisp human badge label (e.g. "1h 12m", "28m", "3m 15s").
String formatPlaybackTimestamp(int? totalSeconds) {
  final safe = clampPlaybackSeconds(totalSeconds);
  if (safe <= 0) return '0m';
  final hms = splitSecondsToHms(safe);
  if (hms.hours > 0) {
    return hms.minutes > 0 ? '${hms.hours}h ${hms.minutes}m' : '${hms.hours}h';
  }
  if (hms.minutes > 0) {
    return (hms.seconds > 0 && hms.minutes < 10)
        ? '${hms.minutes}m ${hms.seconds}s'
        : '${hms.minutes}m';
  }
  return '${hms.seconds}s';
}

/// Formats seconds in clock notation (e.g. "1:12:05" or "28:15").
String formatPlaybackClock(int? totalSeconds) {
  final safe = clampPlaybackSeconds(totalSeconds);
  final hms = splitSecondsToHms(safe);
  String pad(int n) => n.toString().padLeft(2, '0');
  if (hms.hours > 0) {
    return '${hms.hours}:${pad(hms.minutes)}:${pad(hms.seconds)}';
  }
  return '${hms.minutes}:${pad(hms.seconds)}';
}

double? computePlaybackRatio(int? progressSeconds, int? totalRuntimeSeconds) {
  if (progressSeconds == null ||
      progressSeconds <= 0 ||
      totalRuntimeSeconds == null ||
      totalRuntimeSeconds <= 0) {
    return null;
  }
  final ratio = progressSeconds / totalRuntimeSeconds;
  if (ratio <= 0) return null;
  return ratio > 1.0 ? 1.0 : ratio;
}
