import '../../../core/api/api_endpoints.dart';

class YearReviewUser {
  final String id;
  final String username;
  final String? displayName;
  final String? profilePictureUrl;
  final int level;
  final int xp;
  final int watchStreak;

  const YearReviewUser({
    required this.id,
    required this.username,
    this.displayName,
    this.profilePictureUrl,
    this.level = 1,
    this.xp = 0,
    this.watchStreak = 0,
  });

  factory YearReviewUser.fromJson(Map<String, dynamic> json) {
    final rawAvatar = json['profilePictureUrl'] as String?;
    return YearReviewUser(
      id: json['id']?.toString() ?? '',
      username: json['username']?.toString() ?? 'watcher',
      displayName: json['displayName'] as String?,
      profilePictureUrl: ApiEndpoints.resolveAvatarUrl(rawAvatar),
      level: (json['level'] as num?)?.toInt() ?? 1,
      xp: (json['xp'] as num?)?.toInt() ?? 0,
      watchStreak: (json['watchStreak'] as num?)?.toInt() ?? 0,
    );
  }
}

class YearReviewTopMonth {
  final String month;
  final int count;

  const YearReviewTopMonth({required this.month, required this.count});

  factory YearReviewTopMonth.fromJson(Map<String, dynamic> json) {
    return YearReviewTopMonth(
      month: json['month']?.toString() ?? '',
      count: (json['count'] as num?)?.toInt() ?? 0,
    );
  }
}

class YearReviewSummary {
  final int totalWatches;
  final int moviesCount;
  final int tvShowsCount;
  final int rewatchesCount;
  final int ratedCount;
  final double averageRating;
  final int activeMonths;
  final YearReviewTopMonth? topMonth;

  const YearReviewSummary({
    this.totalWatches = 0,
    this.moviesCount = 0,
    this.tvShowsCount = 0,
    this.rewatchesCount = 0,
    this.ratedCount = 0,
    this.averageRating = 0,
    this.activeMonths = 0,
    this.topMonth,
  });

  factory YearReviewSummary.fromJson(Map<String, dynamic> json) {
    return YearReviewSummary(
      totalWatches: (json['totalWatches'] as num?)?.toInt() ?? 0,
      moviesCount: (json['moviesCount'] as num?)?.toInt() ?? 0,
      tvShowsCount: (json['tvShowsCount'] as num?)?.toInt() ?? 0,
      rewatchesCount: (json['rewatchesCount'] as num?)?.toInt() ?? 0,
      ratedCount: (json['ratedCount'] as num?)?.toInt() ?? 0,
      averageRating: (json['averageRating'] as num?)?.toDouble() ?? 0,
      activeMonths: (json['activeMonths'] as num?)?.toInt() ?? 0,
      topMonth: json['topMonth'] is Map<String, dynamic>
          ? YearReviewTopMonth.fromJson(json['topMonth'] as Map<String, dynamic>)
          : null,
    );
  }
}

class YearReviewBestPick {
  final int tmdbId;
  final String title;
  final String mediaType;
  final double? rating;
  final String? posterPath;

  const YearReviewBestPick({
    required this.tmdbId,
    required this.title,
    this.mediaType = 'movie',
    this.rating,
    this.posterPath,
  });

  factory YearReviewBestPick.fromJson(Map<String, dynamic> json) {
    return YearReviewBestPick(
      tmdbId: (json['tmdbId'] as num?)?.toInt() ?? 0,
      title: json['title']?.toString() ?? '',
      mediaType: json['mediaType']?.toString() ?? 'movie',
      rating: (json['rating'] as num?)?.toDouble(),
      posterPath: json['posterPath'] as String?,
    );
  }
}

class YearReviewInfluencer {
  final String userId;
  final String username;
  final String? displayName;
  final String? profilePictureUrl;
  final int suggestedCount;
  final int watchedCount;
  final int conversionRate;
  final double? avgRating;
  final int trustScore;
  final String badge;
  final List<String> sampleTitles;
  final YearReviewBestPick? bestPick;

  const YearReviewInfluencer({
    required this.userId,
    required this.username,
    this.displayName,
    this.profilePictureUrl,
    this.suggestedCount = 0,
    this.watchedCount = 0,
    this.conversionRate = 0,
    this.avgRating,
    this.trustScore = 0,
    this.badge = 'Film Friend',
    this.sampleTitles = const [],
    this.bestPick,
  });

  factory YearReviewInfluencer.fromJson(Map<String, dynamic> json) {
    final rawAvatar = json['profilePictureUrl'] as String?;
    return YearReviewInfluencer(
      userId: json['userId']?.toString() ?? '',
      username: json['username']?.toString() ?? '',
      displayName: json['displayName'] as String?,
      profilePictureUrl: ApiEndpoints.resolveAvatarUrl(rawAvatar),
      suggestedCount: (json['suggestedCount'] as num?)?.toInt() ?? 0,
      watchedCount: (json['watchedCount'] as num?)?.toInt() ?? 0,
      conversionRate: (json['conversionRate'] as num?)?.toInt() ?? 0,
      avgRating: (json['avgRating'] as num?)?.toDouble(),
      trustScore: (json['trustScore'] as num?)?.toInt() ?? 0,
      badge: json['badge']?.toString() ?? 'Film Friend',
      sampleTitles: (json['sampleTitles'] as List<dynamic>?)
              ?.map((e) => e.toString())
              .toList() ??
          const [],
      bestPick: json['bestPick'] is Map<String, dynamic>
          ? YearReviewBestPick.fromJson(json['bestPick'] as Map<String, dynamic>)
          : null,
    );
  }
}

class YearReviewInfluencersSection {
  final int totalSuggestionsReceived;
  final int totalSuggestionsWatched;
  final YearReviewInfluencer? mostSuggestedBy;
  final YearReviewInfluencer? bestSuggester;
  final List<YearReviewInfluencer> topInfluencers;

  const YearReviewInfluencersSection({
    this.totalSuggestionsReceived = 0,
    this.totalSuggestionsWatched = 0,
    this.mostSuggestedBy,
    this.bestSuggester,
    this.topInfluencers = const [],
  });

  factory YearReviewInfluencersSection.fromJson(Map<String, dynamic> json) {
    return YearReviewInfluencersSection(
      totalSuggestionsReceived: (json['totalSuggestionsReceived'] as num?)?.toInt() ?? 0,
      totalSuggestionsWatched: (json['totalSuggestionsWatched'] as num?)?.toInt() ?? 0,
      mostSuggestedBy: json['mostSuggestedBy'] is Map<String, dynamic>
          ? YearReviewInfluencer.fromJson(json['mostSuggestedBy'] as Map<String, dynamic>)
          : null,
      bestSuggester: json['bestSuggester'] is Map<String, dynamic>
          ? YearReviewInfluencer.fromJson(json['bestSuggester'] as Map<String, dynamic>)
          : null,
      topInfluencers: (json['topInfluencers'] as List<dynamic>?)
              ?.whereType<Map<String, dynamic>>()
              .map(YearReviewInfluencer.fromJson)
              .toList() ??
          const [],
    );
  }
}

class YearReviewGenreStat {
  final String name;
  final int count;
  final int percentage;
  final double? avgRating;

  const YearReviewGenreStat({
    required this.name,
    this.count = 0,
    this.percentage = 0,
    this.avgRating,
  });

  factory YearReviewGenreStat.fromJson(Map<String, dynamic> json) {
    return YearReviewGenreStat(
      name: json['name']?.toString() ?? '',
      count: (json['count'] as num?)?.toInt() ?? 0,
      percentage: (json['percentage'] as num?)?.toInt() ?? 0,
      avgRating: (json['avgRating'] as num?)?.toDouble(),
    );
  }
}

class YearReviewGenresSection {
  final List<YearReviewGenreStat> favoriteGenres;
  final List<YearReviewGenreStat> allGenres;

  const YearReviewGenresSection({
    this.favoriteGenres = const [],
    this.allGenres = const [],
  });

  factory YearReviewGenresSection.fromJson(Map<String, dynamic> json) {
    return YearReviewGenresSection(
      favoriteGenres: (json['favoriteGenres'] as List<dynamic>?)
              ?.whereType<Map<String, dynamic>>()
              .map(YearReviewGenreStat.fromJson)
              .toList() ??
          const [],
      allGenres: (json['allGenres'] as List<dynamic>?)
              ?.whereType<Map<String, dynamic>>()
              .map(YearReviewGenreStat.fromJson)
              .toList() ??
          const [],
    );
  }
}

class YearReviewFavoriteItem {
  final String id;
  final int tmdbId;
  final String title;
  final String type;
  final String mediaType;
  final double? rating;
  final String? posterPath;
  final String? backdropPath;
  final String? review;
  final bool isRewatch;
  final String watchedAt;
  final String? releaseYear;
  final String? suggestedByUsername;

  const YearReviewFavoriteItem({
    required this.id,
    required this.tmdbId,
    required this.title,
    this.type = 'MOVIE',
    this.mediaType = 'movie',
    this.rating,
    this.posterPath,
    this.backdropPath,
    this.review,
    this.isRewatch = false,
    this.watchedAt = '',
    this.releaseYear,
    this.suggestedByUsername,
  });

  factory YearReviewFavoriteItem.fromJson(Map<String, dynamic> json) {
    return YearReviewFavoriteItem(
      id: json['id']?.toString() ?? '',
      tmdbId: (json['tmdbId'] as num?)?.toInt() ?? 0,
      title: json['title']?.toString() ?? 'Untitled',
      type: json['type']?.toString() ?? 'MOVIE',
      mediaType: json['mediaType']?.toString() ?? 'movie',
      rating: (json['rating'] as num?)?.toDouble(),
      posterPath: json['posterPath'] as String?,
      backdropPath: json['backdropPath'] as String?,
      review: json['review'] as String?,
      isRewatch: json['isRewatch'] == true,
      watchedAt: json['watchedAt']?.toString() ?? '',
      releaseYear: json['releaseYear'] as String?,
      suggestedByUsername: json['suggestedByUsername'] as String?,
    );
  }
}

class YearReviewFavoritesSection {
  final List<YearReviewFavoriteItem> topRatedOverall;
  final List<YearReviewFavoriteItem> topMovies;
  final List<YearReviewFavoriteItem> topShows;

  const YearReviewFavoritesSection({
    this.topRatedOverall = const [],
    this.topMovies = const [],
    this.topShows = const [],
  });

  factory YearReviewFavoritesSection.fromJson(Map<String, dynamic> json) {
    return YearReviewFavoritesSection(
      topRatedOverall: (json['topRatedOverall'] as List<dynamic>?)
              ?.whereType<Map<String, dynamic>>()
              .map(YearReviewFavoriteItem.fromJson)
              .toList() ??
          const [],
      topMovies: (json['topMovies'] as List<dynamic>?)
              ?.whereType<Map<String, dynamic>>()
              .map(YearReviewFavoriteItem.fromJson)
              .toList() ??
          const [],
      topShows: (json['topShows'] as List<dynamic>?)
              ?.whereType<Map<String, dynamic>>()
              .map(YearReviewFavoriteItem.fromJson)
              .toList() ??
          const [],
    );
  }
}

class YearReviewData {
  final int year;
  final List<int> availableYears;
  final YearReviewUser user;
  final YearReviewSummary summary;
  final YearReviewInfluencersSection influencers;
  final YearReviewGenresSection genres;
  final YearReviewFavoritesSection favorites;
  final String? shareToken;

  const YearReviewData({
    required this.year,
    this.availableYears = const [],
    required this.user,
    required this.summary,
    required this.influencers,
    required this.genres,
    required this.favorites,
    this.shareToken,
  });

  factory YearReviewData.fromJson(Map<String, dynamic> json) {
    return YearReviewData(
      year: (json['year'] as num?)?.toInt() ?? DateTime.now().year,
      availableYears: (json['availableYears'] as List<dynamic>?)
              ?.map((e) => (e as num).toInt())
              .toList() ??
          const [],
      user: YearReviewUser.fromJson((json['user'] as Map<String, dynamic>?) ?? const {}),
      summary: YearReviewSummary.fromJson((json['summary'] as Map<String, dynamic>?) ?? const {}),
      influencers: YearReviewInfluencersSection.fromJson(
          (json['influencers'] as Map<String, dynamic>?) ?? const {}),
      genres: YearReviewGenresSection.fromJson(
          (json['genres'] as Map<String, dynamic>?) ?? const {}),
      favorites: YearReviewFavoritesSection.fromJson(
          (json['favorites'] as Map<String, dynamic>?) ?? const {}),
      shareToken: json['shareToken'] as String?,
    );
  }
}
