import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/api/api_client.dart';
import '../../../core/api/api_endpoints.dart';
import '../../../core/services/offline_storage_service.dart';
import '../../../shared/models/suggestion.dart';
import '../../../shared/models/smart_suggest.dart';

final suggestionsRepositoryProvider = Provider<SuggestionsRepository>((ref) {
  return SuggestionsRepository(
    ref.read(apiClientProvider),
    ref.read(offlineStorageServiceProvider),
  );
});

class SuggestionsRepository {
  final ApiClient _api;
  final OfflineStorageService _storage;

  SuggestionsRepository(this._api, [OfflineStorageService? storage])
      : _storage = storage ?? OfflineStorageService();

  Future<List<GroupedSuggestion>> getMySuggestions() async {
    final response = await _api.get('/suggestions/me');
    final list = response.data as List<dynamic>;
    return list.map((item) => GroupedSuggestion.fromJson(item as Map<String, dynamic>)).toList();
  }

  Future<List<GroupedSuggestion>> getSentSuggestions() async {
    final response = await _api.get(ApiEndpoints.sentSuggestions);
    final list = response.data as List<dynamic>;
    return list.map((item) => GroupedSuggestion.fromJson(item as Map<String, dynamic>)).toList();
  }

  Future<List<SuggestorSummary>> getSuggestors() async {
    final response = await _api.get(ApiEndpoints.suggestors);
    final data = response.data;
    final list = (data is Map<String, dynamic> ? data['suggestors'] : null) as List<dynamic>? ?? const [];
    return list
        .whereType<Map<String, dynamic>>()
        .map(SuggestorSummary.fromJson)
        .where((s) => s.user.id.isNotEmpty)
        .toList();
  }

  Future<void> sendSuggestion({
    String? toUserId,
    List<String>? toUserIds,
    required int tmdbId,
    required String title,
    String? mediaType,
    String? message,
  }) async {
    await _api.post(
      ApiEndpoints.suggestions,
      data: {
        if (toUserId != null) 'toUserId': toUserId,
        if (toUserIds != null) 'toUserIds': toUserIds,
        'tmdbId': tmdbId,
        'title': title,
        if (mediaType != null) 'mediaType': mediaType,
        if (message != null) 'message': message,
      },
    );
  }

  Future<void> deleteSuggestion(String id) async {
    await _api.delete('/suggestions/$id');
  }

  String _smartSuggestCacheKey(String userId, String mode) => '$userId:$mode';

  Future<SmartSuggestResponse?> getCachedSmartSuggestions({
    required String userId,
    String mode = 'social',
  }) async {
    if (userId.trim().isEmpty) return null;
    final raw = await _storage.getCachedSmartSuggest(_smartSuggestCacheKey(userId, mode));
    if (raw == null) return null;
    try {
      return SmartSuggestResponse.fromJson(raw);
    } catch (_) {
      return null;
    }
  }

  Future<SmartSuggestResponse> getSmartSuggestions({
    String mode = 'social',
    int limit = 10,
    List<String>? languages,
    List<String>? genres,
    List<int>? excludeIds,
    int? seed,
    String? cacheUserId,
  }) async {
    final queryParams = <String, dynamic>{
      'mode': mode,
      'limit': limit < 10 ? 10 : limit,
    };
    if (languages != null && languages.isNotEmpty) {
      queryParams['languages'] = languages.join(',');
    }
    if (genres != null && genres.isNotEmpty) {
      queryParams['genres'] = genres.join(',');
    }
    if (excludeIds != null && excludeIds.isNotEmpty) {
      queryParams['excludeIds'] = excludeIds.join(',');
    }
    if (seed != null) {
      queryParams['seed'] = seed;
    }

    final response = await _api.get(
      '/suggestions/smart-suggest',
      queryParameters: queryParams,
    );
    final parsed = SmartSuggestResponse.fromJson(response.data as Map<String, dynamic>);

    final isStandardQuery = (excludeIds == null || excludeIds.isEmpty) && seed == null;
    if (isStandardQuery && cacheUserId != null && cacheUserId.isNotEmpty && parsed.items.isNotEmpty) {
      _storage.cacheSmartSuggest(_smartSuggestCacheKey(cacheUserId, mode), parsed.toJson());
    }
    return parsed;
  }
}
