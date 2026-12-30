import 'package:flutter_dotenv/flutter_dotenv.dart';

class ApiEndpoints {
  static String get baseUrl =>
      const String.fromEnvironment('WATCHHIVE_API_URL').isNotEmpty
          ? const String.fromEnvironment('WATCHHIVE_API_URL')
          : (dotenv.isInitialized ? (dotenv.env['WATCHHIVE_API_URL'] ?? 'https://watchhive-api-production.up.railway.app/api/v1') : 'https://watchhive-api-production.up.railway.app/api/v1');

  static String get tmdbImageBase =>
      const String.fromEnvironment('TMDB_IMAGE_BASE_URL').isNotEmpty
          ? const String.fromEnvironment('TMDB_IMAGE_BASE_URL')
          : (dotenv.isInitialized ? (dotenv.env['TMDB_IMAGE_BASE_URL'] ?? 'https://image.tmdb.org/t/p/w500') : 'https://image.tmdb.org/t/p/w500');

  static String tmdbPoster(String? path) {
    if (path == null || path.isEmpty) return '';
    if (path.startsWith('http://') || path.startsWith('https://')) return path;
    final base = tmdbImageBase.endsWith('/')
        ? tmdbImageBase.substring(0, tmdbImageBase.length - 1)
        : tmdbImageBase;
    final cleanPath = path.startsWith('/') ? path : '/$path';
    return '$base$cleanPath';
  }

  static String resolveTmdbPosterUrl(String? path) => tmdbPoster(path);

  static String tmdbBackdrop(String? path) {
    if (path == null || path.isEmpty) return '';
    if (path.startsWith('http://') || path.startsWith('https://')) return path;
    final cleanPath = path.startsWith('/') ? path : '/$path';
    return 'https://image.tmdb.org/t/p/w780$cleanPath';
  }

  static String resolveAvatarUrl(String? path) {
    if (path == null || path.trim().isEmpty) return '';
    final trimmed = path.trim();

    if (trimmed.startsWith('http://') || trimmed.startsWith('https://')) {
      final avatarMatch = RegExp(r'avatars/([^?&#]+)').firstMatch(trimmed);
      if (avatarMatch != null && (trimmed.contains('storageapi.dev') || trimmed.contains('amazonaws.com') || trimmed.contains('railway.app'))) {
        final filename = avatarMatch.group(1);
        final cleanBase = baseUrl.endsWith('/') ? baseUrl.substring(0, baseUrl.length - 1) : baseUrl;
        return '$cleanBase/avatars/$filename';
      }
      return trimmed;
    }

    String filename = trimmed;
    if (filename.startsWith('/uploads/avatars/')) {
      filename = filename.replaceFirst('/uploads/avatars/', '');
    } else if (filename.startsWith('uploads/avatars/')) {
      filename = filename.replaceFirst('uploads/avatars/', '');
    } else if (filename.startsWith('/uploads/')) {
      filename = filename.replaceFirst('/uploads/', '');
    } else if (filename.startsWith('avatars/')) {
      filename = filename.replaceFirst('avatars/', '');
    } else if (filename.startsWith('/avatars/')) {
      filename = filename.replaceFirst('/avatars/', '');
    } else if (filename.startsWith('/')) {
      filename = filename.substring(1);
    }

    final cleanBase = baseUrl.endsWith('/') ? baseUrl.substring(0, baseUrl.length - 1) : baseUrl;
    return '$cleanBase/avatars/$filename';
  }

  // Auth
  static const String login = '/auth/login';
  static const String register = '/auth/register';
  static const String requestEmailOtp = '/auth/email-code/request';
  static const String verifyEmailOtp = '/auth/email-code/verify';
  static const String verifyEmail = '/auth/verify-email';
  static const String resendVerification = '/auth/resend-verification';
  static const String googleAuth = '/auth/google';
  static const String appleAuth = '/auth/apple';
  static const String refreshToken = '/auth/refresh';
  static const String logout = '/auth/logout';
  static const String forgotPassword = '/auth/forgot-password';
  static const String resetPassword = '/auth/reset-password';
  static const String setPassword = '/auth/set-password';

  // Entries
  static const String entries = '/entries';
  static String entry(String id) => '/entries/$id';
  static String entryProgress(String id) => '/entries/$id/progress';
  static String showProgressBookmark(int tmdbId) => '/shows/$tmdbId/progress';
  static String checkEntry(int tmdbId) => '/entries/check/$tmdbId';
  static String mediaSocial(int tmdbId) => '/entries/media/$tmdbId/social';
  static const String entryStats = '/entries/stats/summary';
  static String compareEntries(String userId) => '/entries/compare/$userId';

  // Feed
  static const String feed = '/feed';

  // Users
  static const String me = '/users/me';
  static const String userPreferences = '/users/me/preferences';
  static const String dismissAnnouncement = '/users/me/announcements/dismiss';
  static const String deleteAccount = '/users/me';
  static String user(String id) => '/users/$id';
  static const String searchUsers = '/users/search';
  static const String suggestedUsers = '/users/suggested';
  static const String taggableFriends = '/users/taggable-friends';
  static const String myAvatar = '/users/me/avatar';
  static String updateAvatar(String id) => '/users/$id/avatar';
  static String updateProfile(String id) => '/users/$id';
  static String userWatchlist(String id) => '/users/$id/watchlist';
  static String blockUser(String id) => '/users/$id/block';
  static const String myBlocks = '/users/me/blocks';

  // Moderation (Apple Guideline 1.2)
  static const String reports = '/reports';


  // TMDB
  static const String tmdbSearch = '/tmdb/search/multi';
  static String tmdbMovie(int id) => '/tmdb/movie/$id';
  static String tmdbTv(int id) => '/tmdb/tv/$id';
  static String tmdbTrending({String mediaType = 'all', String timeWindow = 'week'}) =>
      '/tmdb/trending/$mediaType/$timeWindow';
  static const String tmdbPopular = '/tmdb/popular';
  static const String tmdbPopularTv = '/tmdb/popular/tv';
  static const String feedTrending = '/feed/trending';


  // Follows
  static const String follows = '/follows';
  static String followUser(String id) => '/follows/$id';
  static String followers(String id) => '/follows/$id/followers';
  static String following(String id) => '/follows/$id/following';
  static String followStatus(String id) => '/follows/$id/status';
  static String followStats(String id) => '/follows/stats/$id';
  static String acceptFollowRequest(String id) => '/follows/requests/$id/accept';
  static String rejectFollowRequest(String id) => '/follows/requests/$id/reject';
  static const String pendingFollowRequests = '/follows/requests/pending';

  // Likes
  static String likeEntry(String id) => '/likes/$id';

  // Comments
  static String comments(String entryId) => '/comments/$entryId';
  static String comment(String id) => '/comments/$id';

  // Notifications
  static const String notifications = '/notifications';
  static const String markAllNotificationsRead = '/notifications/read-all';
  static String markNotificationRead(String id) => '/notifications/$id/read';

  // Suggestions
  static const String suggestions = '/suggestions';
  static const String sentSuggestions = '/suggestions/sent';
  static const String suggestors = '/suggestions/suggestors';

  // Lists (Watchlist & Rankings)
  static const String lists = '/lists';
  static String list(String id) => '/lists/$id';
  static String listItems(String id) => '/lists/$id/items';
  static String userRankings(String userId) => '/lists/user/$userId/rankings';

  // Stats
  static const String stats = '/stats';
  static const String detailedStats = '/stats/detailed';
  static const String yearReview = '/stats/year-review';
  static String publicYearReview(String identifier) => '/stats/year-review/public/$identifier';

  // Data management
  static const String dataExport = '/data/export';
  static const String dataImport = '/data/import';

  // Push Notifications
  static const String pushSubscribe = '/push/subscribe';
  static const String pushUnsubscribe = '/push/unsubscribe';
  static const String registerDeviceToken = '/push/device-token';
  static const String unregisterDeviceToken = '/push/device-token';
  static const String testPush = '/push/test';

  // Health & App Updates
  static const String health = '/health';
  static const String appVersion = '/app/version';
}
