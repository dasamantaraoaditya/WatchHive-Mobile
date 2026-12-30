import 'user.dart';

class Suggestion {
  final String id;
  final String fromUserId;
  final String toUserId;
  final int tmdbId;
  final String mediaType;
  final String? message;
  final String status;
  final String createdAt;
  final User? recipient;

  Suggestion({
    required this.id,
    required this.fromUserId,
    required this.toUserId,
    required this.tmdbId,
    required this.mediaType,
    this.message,
    required this.status,
    required this.createdAt,
    this.recipient,
  });

  factory Suggestion.fromJson(Map<String, dynamic> json) {
    return Suggestion(
      id: json['id']?.toString() ?? '',
      fromUserId: json['fromUserId']?.toString() ?? '',
      toUserId: json['toUserId']?.toString() ?? '',
      tmdbId: (json['tmdbId'] as num?)?.toInt() ?? 0,
      mediaType: json['mediaType']?.toString() ?? 'movie',
      message: json['message']?.toString(),
      status: json['status']?.toString() ?? 'pending',
      createdAt: json['createdAt']?.toString() ?? '',
      recipient: json['recipient'] != null
          ? User.fromJson(json['recipient'] as Map<String, dynamic>)
          : null,
    );
  }
}

class GroupedSuggestion {
  final int tmdbId;
  final String mediaType;
  final List<Suggestion> suggestions;
  final List<User> suggestors;
  final List<User> recipients;

  GroupedSuggestion({
    required this.tmdbId,
    required this.mediaType,
    required this.suggestions,
    required this.suggestors,
    this.recipients = const [],
  });

  factory GroupedSuggestion.fromJson(Map<String, dynamic> json) {
    return GroupedSuggestion(
      tmdbId: (json['tmdbId'] as num?)?.toInt() ?? 0,
      mediaType: json['mediaType']?.toString() ?? 'movie',
      suggestions: (json['suggestions'] as List<dynamic>?)
              ?.map((s) => Suggestion.fromJson(s as Map<String, dynamic>))
              .toList() ??
          [],
      suggestors: (json['suggestors'] as List<dynamic>?)
              ?.map((u) => User.fromJson(u as Map<String, dynamic>))
              .toList() ??
          [],
      recipients: (json['recipients'] as List<dynamic>?)
              ?.map((u) => User.fromJson(u as Map<String, dynamic>))
              .toList() ??
          [],
    );
  }
}

class SuggestorCounts {
  final int watching;
  final int history;
  final int watchlist;
  final int suggestions;
  final int total;

  const SuggestorCounts({
    this.watching = 0,
    this.history = 0,
    this.watchlist = 0,
    this.suggestions = 0,
    this.total = 0,
  });

  factory SuggestorCounts.fromJson(Map<String, dynamic> json) {
    return SuggestorCounts(
      watching: (json['watching'] as num?)?.toInt() ?? 0,
      history: (json['history'] as num?)?.toInt() ?? 0,
      watchlist: (json['watchlist'] as num?)?.toInt() ?? 0,
      suggestions: (json['suggestions'] as num?)?.toInt() ?? 0,
      total: (json['total'] as num?)?.toInt() ?? 0,
    );
  }
}

class SuggestorSummary {
  final User user;
  final bool isFollowing;
  final bool isFriend;
  final SuggestorCounts counts;

  const SuggestorSummary({
    required this.user,
    this.isFollowing = false,
    this.isFriend = true,
    required this.counts,
  });

  factory SuggestorSummary.fromJson(Map<String, dynamic> json) {
    return SuggestorSummary(
      user: User.fromJson((json['user'] as Map<String, dynamic>?) ?? const {}),
      isFollowing: json['isFollowing'] as bool? ?? false,
      isFriend: json['isFriend'] as bool? ?? true,
      counts: SuggestorCounts.fromJson(
        (json['counts'] as Map<String, dynamic>?) ?? const {},
      ),
    );
  }
}
