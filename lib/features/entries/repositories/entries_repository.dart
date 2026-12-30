import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/api/api_client.dart';
import '../../../core/api/api_endpoints.dart';
import '../../../core/services/connectivity_service.dart';
import '../../../core/services/offline_storage_service.dart';
import '../../auth/providers/auth_provider.dart';
import '../../../shared/models/entry.dart';
import '../../../shared/models/models.dart';

final entriesRepositoryProvider = Provider<EntriesRepository>((ref) {
  final currentUserId = ref.watch(
    authStateProvider.select((s) => s.valueOrNull?.user?.id),
  );
  return EntriesRepository(
    ref.read(apiClientProvider),
    ref.read(offlineStorageServiceProvider),
    ref.read(connectivityServiceProvider.notifier),
    currentUserId,
  );
});

class EntriesRepository {
  final ApiClient _api;
  final OfflineStorageService _storage;
  final ConnectivityNotifier? _connectivity;
  final String? _currentUserId;

  EntriesRepository(
    this._api, [
    OfflineStorageService? storage,
    this._connectivity,
    this._currentUserId,
  ]) : _storage = storage ?? OfflineStorageService();

  List<String>? get _ownUserIds =>
      (_currentUserId != null && _currentUserId.isNotEmpty)
          ? [_currentUserId, 'me']
          : null;

  bool _isNetworkError(dynamic e) {
    if (e is DioException) {
      final status = e.response?.statusCode;
      if (status != null && status >= 500) {
        return true;
      }
      return e.type == DioExceptionType.connectionError ||
          e.type == DioExceptionType.connectionTimeout ||
          e.type == DioExceptionType.sendTimeout ||
          e.type == DioExceptionType.receiveTimeout ||
          e.error.toString().toLowerCase().contains('socket') ||
          e.error.toString().toLowerCase().contains('network') ||
          e.error.toString().toLowerCase().contains('failed host lookup');
    }
    final str = e.toString().toLowerCase();
    return str.contains('socketexception') ||
        str.contains('network') ||
        str.contains('connection refused') ||
        str.contains('offline');
  }

  Future<List<Entry>> getCachedEntries({
    bool? isWatching,
    String? type,
    String? userId,
    List<String>? userIds,
  }) =>
      _storage.getCachedEntries(
        isWatching: isWatching,
        type: type,
        userId: userId,
        userIds: userIds ?? (userId == null ? _ownUserIds : null),
      );

  Future<({List<Entry> entries, Pagination pagination})> getEntries({
    String? type,
    String? search,
    bool? isWatching,
    String? suggestedByUserId,
    String sortBy = 'loggedAt',
    String order = 'desc',
    int limit = 20,
    int offset = 0,
    String? userId,
    int? tmdbId,
  }) async {
    try {
      final response = await _api.get(
        ApiEndpoints.entries,
        queryParameters: {
          if (type != null) 'type': type,
          if (search != null) 'search': search,
          if (isWatching != null) 'isWatching': isWatching,
          if (suggestedByUserId != null) 'suggestedByUserId': suggestedByUserId,
          if (userId != null) 'userId': userId,
          if (tmdbId != null) 'tmdbId': tmdbId,
          'sortBy': sortBy,
          'order': order,
          'limit': limit,
          'offset': offset,
        },
      );
      final data = response.data as Map<String, dynamic>;
      final parsedEntries = (data['entries'] as List<dynamic>)
          .map((e) => Entry.fromJson(e as Map<String, dynamic>))
          .toList();

      final isOwnEntriesQuery = userId == null ||
          (_currentUserId != null &&
              _currentUserId.isNotEmpty &&
              userId == _currentUserId);
      if (offset == 0 && search == null && suggestedByUserId == null && isOwnEntriesQuery) {
        _storage.cacheEntries(parsedEntries, isWatching: isWatching);
        final ownerId = (_currentUserId != null && _currentUserId.isNotEmpty)
            ? _currentUserId
            : (parsedEntries.isNotEmpty ? parsedEntries.first.userId : null);
        if (ownerId != null && ownerId.isNotEmpty && ownerId != 'me') {
          _storage.purgeForeignCachedEntries(ownerId);
        }
      }

      return (
        entries: parsedEntries,
        pagination: Pagination.fromJson(data['pagination'] as Map<String, dynamic>),
      );
    } catch (e) {
      // Check for cached entries fallback on offline/network errors
      if (_isNetworkError(e) || _connectivity?.isOnline == false) {
        var cached = await _storage.getCachedEntries(
          isWatching: isWatching,
          type: type,
          userId: userId,
          userIds: userId == null ? _ownUserIds : null,
        );
        if (suggestedByUserId != null) {
          cached = cached.where((entry) {
            if (suggestedByUserId == 'any') {
              return entry.suggestedByUserId != null && entry.suggestedByUserId!.isNotEmpty;
            }
            return entry.suggestedByUserId == suggestedByUserId;
          }).toList();
        }

        if (cached.isNotEmpty) {
          return (
            entries: cached,
            pagination: Pagination(
              total: cached.length,
              limit: cached.length,
              offset: 0,
              hasMore: false,
            ),
          );
        }
      }
      rethrow;
    }
  }

  Future<Entry> createEntry(Map<String, dynamic> data) async {
    try {
      final response = await _api.post(ApiEndpoints.entries, data: data);
      final body = response.data is Map
          ? Map<String, dynamic>.from(response.data as Map)
          : throw const FormatException('Unexpected response while saving entry.');
      final entryMap = body['entry'] is Map
          ? Map<String, dynamic>.from(body['entry'] as Map)
          : body;
      final entry = Entry.fromJson(entryMap);
      await _storage.insertOrUpdateCachedEntry(entry);
      return entry;
    } catch (e) {
      final isOffline = _isNetworkError(e) || (_connectivity?.isOnline == false);
      if (isOffline) {
        final tempId = 'offline_${DateTime.now().millisecondsSinceEpoch}';
        final offlineEntry = Entry(
          id: tempId,
          userId: data['userId']?.toString() ?? 'me',
          tmdbId: (data['tmdbId'] as num?)?.toInt() ?? 0,
          title: data['title']?.toString() ?? 'Offline Watch',
          type: data['type']?.toString() ?? 'MOVIE',
          watchedAt: data['watchedAt'] != null
              ? DateTime.tryParse(data['watchedAt'].toString())?.toLocal() ?? DateTime.now()
              : DateTime.now(),
          rating: (data['rating'] as num?)?.toDouble(),
          review: data['review']?.toString(),
          tags: (data['tags'] as List<dynamic>?)?.map((t) => t.toString()).toList() ?? const [],
          isRewatch: data['isRewatch'] == true,
          isWatching: data['isWatching'] == true,
          startedAt: data['startedAt'] != null ? DateTime.tryParse(data['startedAt'].toString())?.toLocal() : null,
          completedAt: data['completedAt'] != null ? DateTime.tryParse(data['completedAt'].toString())?.toLocal() : null,
          watchLocation: data['watchLocation']?.toString(),
          createdAt: DateTime.now(),
          updatedAt: DateTime.now(),
          loggedAt: DateTime.now(),
          isPendingSync: true,
          posterPath: data['posterPath']?.toString() ?? data['poster_path']?.toString(),
          backdropPath: data['backdropPath']?.toString() ?? data['backdrop_path']?.toString(),
        );

        await _storage.enqueueSyncAction(
          action: 'CREATE_ENTRY',
          entityId: tempId,
          payload: data,
        );

        await _storage.insertOrUpdateCachedEntry(offlineEntry);
        return offlineEntry;
      }
      rethrow;
    }
  }

  Future<Entry> updateEntry(String id, Map<String, dynamic> data) async {
    if (id.startsWith('offline_')) {
      try {
        final response = await _api.post(ApiEndpoints.entries, data: data);
        final body = response.data is Map
            ? Map<String, dynamic>.from(response.data as Map)
            : throw const FormatException('Unexpected response while saving entry.');
        final entryMap = body['entry'] is Map
            ? Map<String, dynamic>.from(body['entry'] as Map)
            : body;
        final synced = Entry.fromJson(entryMap);
        await _storage.removeSyncActionsForEntity(id);
        await _storage.removeCachedEntry(id);
        await _storage.insertOrUpdateCachedEntry(synced);
        return synced;
      } catch (e) {
        if (_isNetworkError(e) || (_connectivity?.isOnline == false)) {
          final updated = _buildOfflineEntryFromData(id, data);
          final updatedExisting = await _storage.updatePendingCreateForEntity(id, data);
          if (!updatedExisting) {
            await _storage.enqueueSyncAction(
              action: 'CREATE_ENTRY',
              entityId: id,
              payload: data,
            );
          }
          await _storage.insertOrUpdateCachedEntry(updated);
          return updated;
        }
        rethrow;
      }
    }

    try {
      final response = await _api.put(ApiEndpoints.entry(id), data: data);
      final body = response.data is Map
          ? Map<String, dynamic>.from(response.data as Map)
          : throw const FormatException('Unexpected response while updating entry.');
      final entryMap = body['entry'] is Map
          ? Map<String, dynamic>.from(body['entry'] as Map)
          : body;
      final entry = Entry.fromJson(entryMap);
      await _storage.insertOrUpdateCachedEntry(entry);
      return entry;
    } catch (e) {
      if (_isNetworkError(e) || (_connectivity?.isOnline == false)) {
        Entry? existing;
        try {
          existing = await getEntryById(id);
        } catch (_) {}

        final now = DateTime.now();
        final isCompleting = existing != null &&
            existing.isWatching &&
            (data['isWatching'] == false || data['rating'] != null);
        final updated = (existing != null)
            ? existing.copyWith(
                rating: (data['rating'] as num?)?.toDouble() ?? existing.rating,
                review: data['review']?.toString() ?? existing.review,
                watchLocation: data['watchLocation']?.toString() ?? existing.watchLocation,
                tags: (data['tags'] as List<dynamic>?)?.map((t) => t.toString()).toList() ?? existing.tags,
                isRewatch: data['isRewatch'] ?? existing.isRewatch,
                isWatching: data['isWatching'] ?? existing.isWatching,
                loggedAt: isCompleting ? now : existing.loggedAt,
                isPendingSync: true,
              )
            : Entry(
                id: id,
                userId: 'me',
                tmdbId: (data['tmdbId'] as num?)?.toInt() ?? 0,
                title: data['title']?.toString() ?? 'Watch Entry',
                type: data['type']?.toString() ?? 'MOVIE',
                watchedAt: now,
                createdAt: now,
                loggedAt: now,
                isPendingSync: true,
              );

        final updatedExisting = await _storage.updatePendingActionForEntity(
          id,
          'UPDATE_ENTRY',
          data,
        );
        if (!updatedExisting) {
          await _storage.enqueueSyncAction(
            action: 'UPDATE_ENTRY',
            entityId: id,
            payload: data,
          );
        }
        await _storage.insertOrUpdateCachedEntry(updated);
        return updated;
      }
      rethrow;
    }
  }

  /// Update or clear the paused playback timestamp ("where I left off") on an entry.
  Future<Entry> updateProgress(
    String id, {
    int? progressSeconds,
    int? totalRuntimeSeconds,
  }) async {
    final payload = <String, dynamic>{
      'progressSeconds': progressSeconds,
      if (totalRuntimeSeconds != null) 'totalRuntimeSeconds': totalRuntimeSeconds,
    };

    if (_connectivity?.isOnline == false) {
      final existing = await getEntryById(id);
      final updated = existing.copyWith(
        progressSeconds: progressSeconds,
        clearProgressSeconds: progressSeconds == null,
        totalRuntimeSeconds: totalRuntimeSeconds ?? existing.totalRuntimeSeconds,
        isPendingSync: true,
      );
      await _storage.insertOrUpdateCachedEntry(updated);
      if (!id.startsWith('offline_')) {
        await _storage.enqueueSyncAction(
          action: 'UPDATE_ENTRY',
          entityId: id,
          payload: payload,
        );
      }
      return updated;
    }

    try {
      final response = await _api.patch(ApiEndpoints.entryProgress(id), data: payload);
      final body = response.data is Map
          ? Map<String, dynamic>.from(response.data as Map)
          : throw const FormatException('Unexpected response while saving playback time.');
      final entryMap = body['entry'] is Map
          ? Map<String, dynamic>.from(body['entry'] as Map)
          : body;
      final entry = Entry.fromJson(entryMap);
      await _storage.insertOrUpdateCachedEntry(entry);
      return entry;
    } catch (e) {
      if (_isNetworkError(e) || (_connectivity?.isOnline == false)) {
        final existing = await getEntryById(id);
        final updated = existing.copyWith(
          progressSeconds: progressSeconds,
          clearProgressSeconds: progressSeconds == null,
          totalRuntimeSeconds: totalRuntimeSeconds ?? existing.totalRuntimeSeconds,
          isPendingSync: true,
        );
        await _storage.insertOrUpdateCachedEntry(updated);
        if (!id.startsWith('offline_')) {
          await _storage.enqueueSyncAction(
            action: 'UPDATE_ENTRY',
            entityId: id,
            payload: payload,
          );
        }
        return updated;
      }
      rethrow;
    }
  }

  Entry _buildOfflineEntryFromData(String id, Map<String, dynamic> data) {
    final now = DateTime.now();
    return Entry(
      id: id,
      userId: data['userId']?.toString() ?? 'me',
      tmdbId: (data['tmdbId'] as num?)?.toInt() ?? 0,
      title: data['title']?.toString() ?? 'Offline Watch',
      type: data['type']?.toString() ?? 'MOVIE',
      watchedAt: data['watchedAt'] != null
          ? DateTime.tryParse(data['watchedAt'].toString())?.toLocal() ?? now
          : now,
      rating: (data['rating'] as num?)?.toDouble(),
      review: data['review']?.toString(),
      tags: (data['tags'] as List<dynamic>?)?.map((t) => t.toString()).toList() ?? const [],
      isRewatch: data['isRewatch'] == true,
      isWatching: data['isWatching'] == true,
      startedAt: data['startedAt'] != null ? DateTime.tryParse(data['startedAt'].toString())?.toLocal() : null,
      completedAt: data['completedAt'] != null ? DateTime.tryParse(data['completedAt'].toString())?.toLocal() : null,
      currentSeason: (data['currentSeason'] as num?)?.toInt(),
      seasons: (data['seasons'] as List<dynamic>?)
              ?.whereType<num>()
              .map((s) => s.toInt())
              .toList() ??
          const [],
      watchLocation: data['watchLocation']?.toString(),
      createdAt: now,
      updatedAt: now,
      loggedAt: now,
      isPendingSync: true,
      posterPath: data['posterPath']?.toString() ?? data['poster_path']?.toString(),
      backdropPath: data['backdropPath']?.toString() ?? data['backdrop_path']?.toString(),
    );
  }

  Future<void> deleteEntry(String id) async {
    if (id.startsWith('offline_')) {
      await _storage.removeSyncActionsForEntity(id);
      await _storage.removeCachedEntry(id);
      return;
    }
    try {
      await _api.delete(ApiEndpoints.entry(id));
      await _storage.removeCachedEntry(id);
    } catch (e) {
      if (_isNetworkError(e) || (_connectivity?.isOnline == false)) {
        await _storage.enqueueSyncAction(
          action: 'DELETE_ENTRY',
          entityId: id,
          payload: {},
        );
        await _storage.removeCachedEntry(id);
        return;
      }
      rethrow;
    }
  }

  Future<Entry> getEntryById(String id) async {
    try {
      final response = await _api.get(ApiEndpoints.entry(id));
      final body = response.data as Map<String, dynamic>;
      final entryData = body.containsKey('entry') ? body['entry'] : body;
      final entry = Entry.fromJson(entryData as Map<String, dynamic>);
      if (_currentUserId == null ||
          _currentUserId.isEmpty ||
          entry.userId == _currentUserId) {
        await _storage.insertOrUpdateCachedEntry(entry);
      }
      return entry;
    } catch (e) {
      final cached = await _storage.getCachedEntries();
      for (final item in cached) {
        if (item.id == id) return item;
      }
      rethrow;
    }
  }

  Future<Map<String, dynamic>> getStats() async {
    final response = await _api.get(ApiEndpoints.entryStats);
    final data = response.data as Map<String, dynamic>;
    return data['stats'] as Map<String, dynamic>;
  }

  Future<Entry?> getEntryForTmdbId(int tmdbId, {String? userId, String? title}) async {
    try {
      final res = await getEntries(
        userId: userId,
        tmdbId: tmdbId,
        limit: 10,
      );
      if (res.entries.isNotEmpty) {
        return res.entries.first;
      }
      return null;
    } catch (_) {
      // Fallback to local cache search
      final cached = await _storage.getCachedEntries(userId: userId);
      for (final entry in cached) {
        if (entry.tmdbId == tmdbId) return entry;
      }
      return null;
    }
  }

  Future<({Entry? userEntry, List<Entry> friendsEntries})> getMediaSocialEntries(int tmdbId) async {
    try {
      final response = await _api.get(ApiEndpoints.mediaSocial(tmdbId));
      final data = response.data as Map<String, dynamic>;
      final userEntryJson = data['userEntry'] as Map<String, dynamic>?;
      final friendsJson = data['friendsEntries'] as List<dynamic>? ?? [];

      return (
        userEntry: userEntryJson != null ? Entry.fromJson(userEntryJson) : null,
        friendsEntries: friendsJson.map((e) => Entry.fromJson(e as Map<String, dynamic>)).toList(),
      );
    } catch (_) {
      return (
        userEntry: null,
        friendsEntries: <Entry>[],
      );
    }
  }

  Future<({bool hasWatched, int watchCount, Entry? existingEntry})> checkPreviousWatch(int tmdbId, {int? season, List<int>? seasons}) async {
    try {
      final response = await _api.get(
        ApiEndpoints.checkEntry(tmdbId),
        queryParameters: {
          if (seasons != null && seasons.isNotEmpty)
            'seasons': seasons.join(',')
          else if (season != null)
            'season': season,
        },
      );
      final data = response.data as Map<String, dynamic>;
      final hasWatched = data['hasWatched'] == true;
      final watchCount = (data['watchCount'] as num?)?.toInt() ?? 0;
      Entry? existingEntry;
      if (data['existingEntry'] != null) {
        existingEntry = Entry.fromJson(data['existingEntry'] as Map<String, dynamic>);
      }
      return (
        hasWatched: hasWatched,
        watchCount: watchCount,
        existingEntry: existingEntry,
      );
    } catch (e) {
      try {
        final cached = await _storage.getCachedEntries(
          isWatching: false,
          userIds: _ownUserIds,
        );
        final match = cached.where((e) => e.tmdbId == tmdbId && !e.isWatching).toList();
        if (match.isNotEmpty) {
          return (
            hasWatched: true,
            watchCount: match.length,
            existingEntry: match.first,
          );
        }
      } catch (_) {}
      return (hasWatched: false, watchCount: 0, existingEntry: null);
    }
  }
}
