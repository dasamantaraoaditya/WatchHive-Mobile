import 'user.dart';

class Entry {
  final String id;
  final String userId;
  final String? suggestedByUserId;
  final User? suggestedByUser;
  final int tmdbId;
  final String title;
  final String type; // MOVIE | TV_SHOW | EPISODE
  final DateTime watchedAt;
  final double? rating;
  final String? review;
  final List<String> tags;
  final bool isRewatch;
  final bool isWatching;
  final DateTime? startedAt;
  final DateTime? completedAt;
  final String? watchLocation;
  final DateTime createdAt;
  final User? user;
  final int likesCount;
  final int commentsCount;
  final bool isLiked;
  final bool isCommented;
  final String? posterPath;
  final String? backdropPath;
  final bool isSuggestion;
  final String? suggestionReason;
  final bool isNews;
  final String? newsCategory;
  final String? newsBadgeLabel;
  final String? newsHeadline;
  final String? newsSummary;
  final String? newsSourceLabel;
  final String? newsReleaseDate;
  final int? newsSeasonNumber;
  final int? newsEpisodeNumber;
  final String? newsPreferenceTag;
  final DateTime? updatedAt;
  final DateTime? loggedAt;
  final bool isImported;
  final bool isPendingSync;
  final bool postToFeed;
  final bool hasExactWatchDate;
  final int? currentSeason;
  final List<int> seasons;
  final int? currentEpisode;
  final int? progressSeconds;
  final int? totalRuntimeSeconds;
  final int totalEpisodesWatched;
  final int? totalEpisodesCount;
  final List<User> watchBuddies;

  const Entry({
    required this.id,
    required this.userId,
    this.suggestedByUserId,
    this.suggestedByUser,
    required this.tmdbId,
    required this.title,
    required this.type,
    required this.watchedAt,
    this.rating,
    this.review,
    this.tags = const [],
    this.isRewatch = false,
    this.isWatching = false,
    this.startedAt,
    this.completedAt,
    this.currentSeason,
    this.seasons = const [],
    this.currentEpisode,
    this.progressSeconds,
    this.totalRuntimeSeconds,
    this.totalEpisodesWatched = 0,
    this.totalEpisodesCount,
    this.watchBuddies = const [],
    this.watchLocation,
    required this.createdAt,
    this.updatedAt,
    this.loggedAt,
    this.isImported = false,
    this.isPendingSync = false,
    this.postToFeed = true,
    this.hasExactWatchDate = true,
    this.user,
    this.likesCount = 0,
    this.commentsCount = 0,
    this.isLiked = false,
    this.isCommented = false,
    this.posterPath,
    this.backdropPath,
    this.isSuggestion = false,
    this.suggestionReason,
    this.isNews = false,
    this.newsCategory,
    this.newsBadgeLabel,
    this.newsHeadline,
    this.newsSummary,
    this.newsSourceLabel,
    this.newsReleaseDate,
    this.newsSeasonNumber,
    this.newsEpisodeNumber,
    this.newsPreferenceTag,
  });

  /// Computes the effective canonical logging timestamp.
  /// Uses server-provided [loggedAt] when present, falling back to legacy activity semantics.
  DateTime get effectiveLoggedAt {
    final now = DateTime.now();
    if (loggedAt != null) {
      return loggedAt!.isAfter(now) ? now : loggedAt!;
    }
    final isCompletedWatchingUpdate = !isWatching &&
        completedAt != null &&
        (startedAt != null || completedAt!.difference(createdAt).inSeconds > 2);

    final DateTime raw;
    if (isWatching) {
      raw = startedAt ?? createdAt;
    } else if (isCompletedWatchingUpdate) {
      raw = completedAt!;
    } else {
      raw = createdAt;
    }
    return raw.isAfter(now) ? now : raw;
  }

  /// Alias used for feed sorting and timestamp display.
  DateTime get activityDate => effectiveLoggedAt;

  String get typeLabel => switch (type) {
        'MOVIE' => 'Movie',
        'TV_SHOW' => 'TV Show',
        'EPISODE' => 'Episode',
        _ => type,
      };

  factory Entry.fromJson(Map<String, dynamic> json) {
    final isWrapper = json.containsKey('data') && json['data'] is Map<String, dynamic>;
    final itemType = json['type']?.toString();
    final Map<String, dynamic> dataMap = isWrapper
        ? json['data'] as Map<String, dynamic>
        : json;
    final newsMetaMap = json['newsMeta'] is Map<String, dynamic>
        ? json['newsMeta'] as Map<String, dynamic>
        : (dataMap['newsMeta'] is Map<String, dynamic> ? dataMap['newsMeta'] as Map<String, dynamic> : null);
    final isNews = itemType == 'NEWS' || dataMap['isNews'] == true || newsMetaMap != null;
    final isSuggestion = !isNews && (itemType == 'SUGGESTION' || dataMap['isSuggestion'] == true || json.containsKey('reason'));
    final isEditorial = isNews || isSuggestion;
    final badgeFromMeta = newsMetaMap?['badgeLabel']?.toString();
    final reason = json['reason']?.toString() ??
        dataMap['suggestionReason']?.toString() ??
        (isNews ? badgeFromMeta : null) ??
        (isSuggestion ? '✨ Recommended for You' : null);

    final countData = dataMap['_count'] as Map<String, dynamic>?;
    final mediaData = dataMap['media'] is Map<String, dynamic> ? dataMap['media'] as Map<String, dynamic> : null;

    final rawTmdbId = dataMap['tmdbId'] ??
        dataMap['tmdb_id'] ??
        dataMap['mediaId'] ??
        dataMap['media_id'] ??
        mediaData?['tmdbId'] ??
        mediaData?['tmdb_id'] ??
        mediaData?['id'] ??
        (dataMap['id'] is int ? dataMap['id'] : null);
    final parsedTmdbId = rawTmdbId is int
        ? rawTmdbId
        : int.tryParse(rawTmdbId?.toString() ?? '0') ?? 0;

    final titleStr = (dataMap['title'] as String?) ??
        (dataMap['name'] as String?) ??
        (dataMap['media_title'] as String?) ??
        (mediaData?['title'] as String?) ??
        (mediaData?['name'] as String?) ??
        (mediaData?['original_title'] as String?) ??
        (mediaData?['original_name'] as String?) ??
        (dataMap['movieTitle'] as String?) ??
        'Untitled';

    final isLiked = dataMap['isLiked'] == true || json['isLiked'] == true;
    final isCommented = dataMap['isCommented'] == true || json['isCommented'] == true;

    final likes = (dataMap['likesCount'] as num?)?.toInt() ??
        (countData?['likes'] as num?)?.toInt() ??
        0;

    final comments = (dataMap['commentsCount'] as num?)?.toInt() ??
        (countData?['comments'] as num?)?.toInt() ??
        0;

    final parsedWatchedAt = dataMap['watchedAt'] != null
        ? DateTime.tryParse(dataMap['watchedAt'].toString())?.toLocal()
        : null;
    final parsedCompletedAt = dataMap['completedAt'] != null
        ? DateTime.tryParse(dataMap['completedAt'].toString())?.toLocal()
        : null;
    final rawLoggedAt = dataMap['loggedAt'] ?? dataMap['logged_at'];
    final parsedLoggedAt = rawLoggedAt != null
        ? DateTime.tryParse(rawLoggedAt.toString())?.toLocal()
        : null;
    final isWatchingVal = dataMap['isWatching'] as bool? ?? false;
    final isUnspecifiedDate = dataMap['unspecifiedDate'] == true;
    final hasExactWatchDate = !isUnspecifiedDate &&
        ((dataMap['watchedAt'] != null && dataMap['watchedAt'].toString().isNotEmpty) ||
            (!isWatchingVal && parsedCompletedAt != null));
    final effectiveWatchedAt = parsedWatchedAt ??
        (!isWatchingVal && !isUnspecifiedDate && parsedCompletedAt != null ? parsedCompletedAt : null) ??
        parsedLoggedAt ??
        (json['timestamp'] != null ? DateTime.tryParse(json['timestamp'].toString())?.toLocal() : null) ??
        DateTime.now();

    return Entry(
      id: json['id']?.toString() ?? dataMap['id']?.toString() ?? '',
      userId: dataMap['userId']?.toString() ?? '',
      suggestedByUserId: dataMap['suggestedByUserId']?.toString(),
      suggestedByUser: dataMap['suggestedByUser'] != null
          ? User.fromJson(dataMap['suggestedByUser'] as Map<String, dynamic>)
          : null,
      tmdbId: parsedTmdbId,
      title: titleStr,
      type: dataMap['type'] as String? ?? (dataMap['media_type']?.toString().toUpperCase() == 'TV' ? 'TV_SHOW' : 'MOVIE'),
      watchedAt: effectiveWatchedAt,
      hasExactWatchDate: hasExactWatchDate,
      rating: dataMap['rating'] != null
          ? double.tryParse(dataMap['rating'].toString())
          : (isEditorial && dataMap['vote_average'] != null ? double.tryParse(dataMap['vote_average'].toString()) : null),
      review: dataMap['review'] as String? ??
          (isNews
              ? (newsMetaMap?['summary']?.toString() ?? dataMap['newsSummary']?.toString() ?? dataMap['overview']?.toString())
              : (isSuggestion && dataMap['overview'] != null ? dataMap['overview'].toString() : null)),
      tags: (dataMap['tags'] as List<dynamic>?)?.map((e) => e.toString()).toList() ?? [],
      isRewatch: dataMap['isRewatch'] as bool? ?? false,
      isWatching: isWatchingVal,
      startedAt: dataMap['startedAt'] != null
          ? DateTime.tryParse(dataMap['startedAt'].toString())?.toLocal()
          : null,
      completedAt: parsedCompletedAt,
      currentSeason: (dataMap['currentSeason'] as num?)?.toInt() ?? (dataMap['current_season'] as num?)?.toInt(),
      seasons: (dataMap['seasons'] as List<dynamic>?)
              ?.map((e) => (e as num).toInt())
              .toList() ??
          ((dataMap['currentSeason'] as num?) != null
              ? [(dataMap['currentSeason'] as num).toInt()]
              : const []),
      currentEpisode: (dataMap['currentEpisode'] as num?)?.toInt() ?? (dataMap['current_episode'] as num?)?.toInt(),
      progressSeconds: (dataMap['progressSeconds'] as num?)?.toInt() ?? (dataMap['progress_seconds'] as num?)?.toInt(),
      totalRuntimeSeconds: (dataMap['totalRuntimeSeconds'] as num?)?.toInt() ?? (dataMap['total_runtime_seconds'] as num?)?.toInt(),
      totalEpisodesWatched: (dataMap['totalEpisodesWatched'] as num?)?.toInt() ?? (dataMap['total_episodes_watched'] as num?)?.toInt() ?? 0,
      totalEpisodesCount: (dataMap['totalEpisodesCount'] as num?)?.toInt() ?? (dataMap['total_episodes_count'] as num?)?.toInt(),
      watchLocation: dataMap['watchLocation'] as String?,
      createdAt: dataMap['createdAt'] != null
          ? (DateTime.tryParse(dataMap['createdAt'].toString())?.toLocal() ?? DateTime.now())
          : (json['timestamp'] != null
              ? (DateTime.tryParse(json['timestamp'].toString())?.toLocal() ?? (isEditorial ? DateTime.fromMillisecondsSinceEpoch(0) : DateTime.now()))
              : (isEditorial ? DateTime.fromMillisecondsSinceEpoch(0) : DateTime.now())),
      updatedAt: dataMap['updatedAt'] != null
          ? DateTime.tryParse(dataMap['updatedAt'].toString())?.toLocal()
          : (json['timestamp'] != null
              ? DateTime.tryParse(json['timestamp'].toString())?.toLocal()
              : null),
      loggedAt: parsedLoggedAt,
      isImported: dataMap['isImported'] == true ||
          dataMap['is_imported'] == true ||
          json['isImported'] == true ||
          (dataMap['tags'] as List<dynamic>?)?.contains('imported') == true,
      isPendingSync: dataMap['isPendingSync'] == true ||
          dataMap['is_pending_sync'] == true ||
          json['isPendingSync'] == true,
      user: dataMap['user'] != null
          ? User.fromJson(dataMap['user'] as Map<String, dynamic>)
          : null,
      likesCount: likes,
      commentsCount: comments,
      isLiked: isLiked,
      isCommented: isCommented,
      posterPath: (dataMap['posterPath'] as String?) ??
          (dataMap['poster_path'] as String?) ??
          (dataMap['poster'] as String?) ??
          (mediaData?['poster_path'] as String?) ??
          (mediaData?['posterPath'] as String?) ??
          (dataMap['backdropPath'] as String?) ??
          (dataMap['backdrop_path'] as String?) ??
          (mediaData?['backdrop_path'] as String?),
      backdropPath: (dataMap['backdropPath'] as String?) ??
          (dataMap['backdrop_path'] as String?) ??
          (mediaData?['backdrop_path'] as String?) ??
          (mediaData?['backdropPath'] as String?) ??
          (dataMap['posterPath'] as String?) ??
          (dataMap['poster_path'] as String?),
      isSuggestion: isSuggestion,
      suggestionReason: reason,
      isNews: isNews,
      newsCategory: newsMetaMap?['category']?.toString() ?? dataMap['newsCategory']?.toString(),
      newsBadgeLabel: newsMetaMap?['badgeLabel']?.toString() ?? dataMap['newsBadgeLabel']?.toString(),
      newsHeadline: newsMetaMap?['headline']?.toString() ?? dataMap['newsHeadline']?.toString(),
      newsSummary: newsMetaMap?['summary']?.toString() ?? dataMap['newsSummary']?.toString(),
      newsSourceLabel: newsMetaMap?['sourceLabel']?.toString() ?? dataMap['newsSourceLabel']?.toString(),
      newsReleaseDate: newsMetaMap?['releaseDate']?.toString() ?? dataMap['newsReleaseDate']?.toString(),
      newsSeasonNumber: (newsMetaMap?['seasonNumber'] as num?)?.toInt() ?? (dataMap['newsSeasonNumber'] as num?)?.toInt(),
      newsEpisodeNumber: (newsMetaMap?['episodeNumber'] as num?)?.toInt() ?? (dataMap['newsEpisodeNumber'] as num?)?.toInt(),
      newsPreferenceTag: newsMetaMap?['preferenceTag']?.toString() ?? dataMap['newsPreferenceTag']?.toString(),
      postToFeed: dataMap['postToFeed'] as bool? ?? dataMap['post_to_feed'] as bool? ?? true,
      watchBuddies: (dataMap['watchBuddies'] as List<dynamic>?)
              ?.whereType<Map<String, dynamic>>()
              .map((e) => User.fromJson(e))
              .toList() ??
          const [],
    );
  }

  Entry copyWith({
    String? id,
    String? userId,
    String? suggestedByUserId,
    User? suggestedByUser,
    int? tmdbId,
    String? title,
    String? type,
    DateTime? watchedAt,
    double? rating,
    String? review,
    List<String>? tags,
    bool? isRewatch,
    bool? isWatching,
    DateTime? startedAt,
    DateTime? completedAt,
    int? currentSeason,
    List<int>? seasons,
    int? currentEpisode,
    int? totalEpisodesWatched,
    int? totalEpisodesCount,
    List<User>? watchBuddies,
    String? watchLocation,
    DateTime? createdAt,
    DateTime? updatedAt,
    DateTime? loggedAt,
    bool? isImported,
    bool? isPendingSync,
    User? user,
    int? likesCount,
    int? commentsCount,
    bool? isLiked,
    bool? isCommented,
    String? posterPath,
    String? backdropPath,
    bool? isSuggestion,
    String? suggestionReason,
    bool? isNews,
    String? newsCategory,
    String? newsBadgeLabel,
    String? newsHeadline,
    String? newsSummary,
    String? newsSourceLabel,
    String? newsReleaseDate,
    int? newsSeasonNumber,
    int? newsEpisodeNumber,
    int? progressSeconds,
    bool clearProgressSeconds = false,
    int? totalRuntimeSeconds,
    String? newsPreferenceTag,
    bool? postToFeed,
    bool? hasExactWatchDate,
  }) {
    return Entry(
      id: id ?? this.id,
      userId: userId ?? this.userId,
      suggestedByUserId: suggestedByUserId ?? this.suggestedByUserId,
      suggestedByUser: suggestedByUser ?? this.suggestedByUser,
      tmdbId: tmdbId ?? this.tmdbId,
      title: title ?? this.title,
      type: type ?? this.type,
      watchedAt: watchedAt ?? this.watchedAt,
      rating: rating ?? this.rating,
      review: review ?? this.review,
      tags: tags ?? this.tags,
      isRewatch: isRewatch ?? this.isRewatch,
      isWatching: isWatching ?? this.isWatching,
      startedAt: startedAt ?? this.startedAt,
      completedAt: completedAt ?? this.completedAt,
      currentSeason: currentSeason ?? this.currentSeason,
      seasons: seasons ?? this.seasons,
      currentEpisode: currentEpisode ?? this.currentEpisode,
      progressSeconds: clearProgressSeconds ? null : (progressSeconds ?? this.progressSeconds),
      totalRuntimeSeconds: totalRuntimeSeconds ?? this.totalRuntimeSeconds,
      totalEpisodesWatched: totalEpisodesWatched ?? this.totalEpisodesWatched,
      totalEpisodesCount: totalEpisodesCount ?? this.totalEpisodesCount,
      watchBuddies: watchBuddies ?? this.watchBuddies,
      watchLocation: watchLocation ?? this.watchLocation,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      loggedAt: loggedAt ?? this.loggedAt,
      isImported: isImported ?? this.isImported,
      isPendingSync: isPendingSync ?? this.isPendingSync,
      postToFeed: postToFeed ?? this.postToFeed,
      hasExactWatchDate: hasExactWatchDate ?? this.hasExactWatchDate,
      user: user ?? this.user,
      likesCount: likesCount ?? this.likesCount,
      commentsCount: commentsCount ?? this.commentsCount,
      isLiked: isLiked ?? this.isLiked,
      isCommented: isCommented ?? this.isCommented,
      posterPath: posterPath ?? this.posterPath,
      backdropPath: backdropPath ?? this.backdropPath,
      isSuggestion: isSuggestion ?? this.isSuggestion,
      suggestionReason: suggestionReason ?? this.suggestionReason,
      isNews: isNews ?? this.isNews,
      newsCategory: newsCategory ?? this.newsCategory,
      newsBadgeLabel: newsBadgeLabel ?? this.newsBadgeLabel,
      newsHeadline: newsHeadline ?? this.newsHeadline,
      newsSummary: newsSummary ?? this.newsSummary,
      newsSourceLabel: newsSourceLabel ?? this.newsSourceLabel,
      newsReleaseDate: newsReleaseDate ?? this.newsReleaseDate,
      newsSeasonNumber: newsSeasonNumber ?? this.newsSeasonNumber,
      newsEpisodeNumber: newsEpisodeNumber ?? this.newsEpisodeNumber,
      newsPreferenceTag: newsPreferenceTag ?? this.newsPreferenceTag,
    );
  }

  Map<String, dynamic> toJson() => {
        'tmdbId': tmdbId,
        'title': title,
        'type': type,
        'watchedAt': hasExactWatchDate ? watchedAt.toUtc().toIso8601String() : null,
        if (rating != null) 'rating': rating,
        if (review != null) 'review': review,
        'tags': tags,
        'isRewatch': isRewatch,
        'isWatching': isWatching,
        'postToFeed': postToFeed,
        if (startedAt != null) 'startedAt': startedAt!.toUtc().toIso8601String(),
        if (completedAt != null) 'completedAt': completedAt!.toUtc().toIso8601String(),
        if (currentSeason != null) 'currentSeason': currentSeason,
        if (seasons.isNotEmpty) 'seasons': seasons,
        if (currentEpisode != null) 'currentEpisode': currentEpisode,
        if (progressSeconds != null) 'progressSeconds': progressSeconds,
        if (totalRuntimeSeconds != null) 'totalRuntimeSeconds': totalRuntimeSeconds,
        if (watchLocation != null) 'watchLocation': watchLocation,
        if (suggestedByUserId != null) 'suggestedByUserId': suggestedByUserId,
      };

  Map<String, dynamic> toFullJson() => {
        'id': id,
        'userId': userId,
        if (suggestedByUserId != null) 'suggestedByUserId': suggestedByUserId,
        if (suggestedByUser != null) 'suggestedByUser': suggestedByUser!.toJson(),
        'tmdbId': tmdbId,
        'title': title,
        'type': type,
        'watchedAt': hasExactWatchDate ? watchedAt.toUtc().toIso8601String() : null,
        if (rating != null) 'rating': rating,
        if (review != null) 'review': review,
        'tags': tags,
        'isRewatch': isRewatch,
        'isWatching': isWatching,
        'postToFeed': postToFeed,
        if (startedAt != null) 'startedAt': startedAt!.toUtc().toIso8601String(),
        if (completedAt != null) 'completedAt': completedAt!.toUtc().toIso8601String(),
        if (currentSeason != null) 'currentSeason': currentSeason,
        if (seasons.isNotEmpty) 'seasons': seasons,
        if (currentEpisode != null) 'currentEpisode': currentEpisode,
        if (progressSeconds != null) 'progressSeconds': progressSeconds,
        if (totalRuntimeSeconds != null) 'totalRuntimeSeconds': totalRuntimeSeconds,
        if (watchLocation != null) 'watchLocation': watchLocation,
        'createdAt': createdAt.toUtc().toIso8601String(),
        'loggedAt': effectiveLoggedAt.toUtc().toIso8601String(),
        if (updatedAt != null) 'updatedAt': updatedAt!.toUtc().toIso8601String(),
        'isImported': isImported,
        'isPendingSync': isPendingSync,
        if (user != null) 'user': user!.toJson(),
        'likesCount': likesCount,
        'commentsCount': commentsCount,
        'isLiked': isLiked,
        'isCommented': isCommented,
        if (posterPath != null) 'posterPath': posterPath,
        if (backdropPath != null) 'backdropPath': backdropPath,
        'isSuggestion': isSuggestion,
        if (suggestionReason != null) 'suggestionReason': suggestionReason,
        'isNews': isNews,
        if (newsCategory != null) 'newsCategory': newsCategory,
        if (newsBadgeLabel != null) 'newsBadgeLabel': newsBadgeLabel,
        if (newsHeadline != null) 'newsHeadline': newsHeadline,
        if (newsSummary != null) 'newsSummary': newsSummary,
        if (newsSourceLabel != null) 'newsSourceLabel': newsSourceLabel,
        if (newsReleaseDate != null) 'newsReleaseDate': newsReleaseDate,
        if (newsSeasonNumber != null) 'newsSeasonNumber': newsSeasonNumber,
        if (newsEpisodeNumber != null) 'newsEpisodeNumber': newsEpisodeNumber,
        if (newsPreferenceTag != null) 'newsPreferenceTag': newsPreferenceTag,
        if (watchBuddies.isNotEmpty) 'watchBuddies': watchBuddies.map((u) => u.toJson()).toList(),
      };
}
