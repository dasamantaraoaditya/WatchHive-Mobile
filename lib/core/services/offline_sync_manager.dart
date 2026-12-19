import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../api/api_client.dart';
import '../api/api_endpoints.dart';
import '../utils/error_handler.dart';
import '../../shared/models/entry.dart';
import 'connectivity_service.dart';
import 'offline_storage_service.dart';

enum SyncStatus { idle, syncing, completed, error }

class OfflineSyncState {
  final SyncStatus status;
  final int pendingCount;
  final int syncedCount;
  final String? message;
  final DateTime? lastSyncedAt;

  const OfflineSyncState({
    this.status = SyncStatus.idle,
    this.pendingCount = 0,
    this.syncedCount = 0,
    this.message,
    this.lastSyncedAt,
  });

  OfflineSyncState copyWith({
    SyncStatus? status,
    int? pendingCount,
    int? syncedCount,
    String? message,
    DateTime? lastSyncedAt,
  }) =>
      OfflineSyncState(
        status: status ?? this.status,
        pendingCount: pendingCount ?? this.pendingCount,
        syncedCount: syncedCount ?? this.syncedCount,
        message: message,
        lastSyncedAt: lastSyncedAt ?? this.lastSyncedAt,
      );
}

final offlineSyncManagerProvider =
    StateNotifierProvider<OfflineSyncManager, OfflineSyncState>((ref) {
  final storage = ref.read(offlineStorageServiceProvider);
  final api = ref.read(apiClientProvider);
  final connectivity = ref.read(connectivityServiceProvider.notifier);

  final manager = OfflineSyncManager(storage, api, connectivity);

  // Auto-sync when connectivity is restored
  connectivity.onReconnected = () {
    debugPrint('[OfflineSyncManager] Device came back online! Triggering auto-sync...');
    manager.syncPending();
  };

  return manager;
});

class OfflineSyncManager extends StateNotifier<OfflineSyncState> {
  final OfflineStorageService _storage;
  final ApiClient _api;
  final ConnectivityNotifier _connectivity;
  bool _isSyncing = false;

  OfflineSyncManager(this._storage, this._api, this._connectivity)
      : super(const OfflineSyncState()) {
    refreshPendingCount();
  }

  static String formatBannerFailureSummary(int remainingCount) {
    if (remainingCount <= 1) {
      return '1 entry could not be synced. Tap to review or edit it.';
    }
    return '$remainingCount entries could not be synced. Tap to review or edit them.';
  }

  Future<void> refreshPendingCount() async {
    final items = await _storage.getPendingSyncActions();
    final count = items.length;
    final hasErrors = items.any((it) => it.lastError != null && it.lastError!.trim().isNotEmpty);
    state = state.copyWith(
      pendingCount: count,
      status: count == 0
          ? SyncStatus.idle
          : (hasErrors && state.status != SyncStatus.syncing ? SyncStatus.error : state.status),
      message: count == 0
          ? null
          : (hasErrors ? formatBannerFailureSummary(count) : state.message),
    );
  }

  Map<String, dynamic>? _asMap(dynamic value) {
    if (value is Map<String, dynamic>) return value;
    if (value is Map) return Map<String, dynamic>.from(value);
    return null;
  }

  Future<Entry?> _syncItem(
    SyncQueueItem item, {
    Function(Entry syncedEntry, String temporaryId)? onEntrySynced,
  }) async {
    final cleanPayload = _cleanPayload(item.payload);

    switch (item.action) {
      case 'CREATE_ENTRY':
        // If logged offline with title only (tmdbId == 0), auto-resolve via TMDB now that we're online
        if ((cleanPayload['tmdbId'] == null || cleanPayload['tmdbId'] == 0) &&
            cleanPayload['title'] != null) {
          try {
            final searchRes = await _api.get(
              ApiEndpoints.tmdbSearch,
              queryParameters: {'query': cleanPayload['title'].toString().trim()},
            );
            final searchMap = _asMap(searchRes.data);
            final list = (searchMap?['results'] is List)
                ? (searchMap!['results'] as List<dynamic>)
                : const <dynamic>[];
            final first = list.isNotEmpty ? _asMap(list.first) : null;
            if (first != null) {
              cleanPayload['tmdbId'] = (first['id'] as num?)?.toInt() ?? 0;
              final mediaType = first['media_type']?.toString().toUpperCase();
              if (mediaType == 'TV') {
                cleanPayload['type'] = 'TV_SHOW';
              } else if (mediaType == 'MOVIE') {
                cleanPayload['type'] = 'MOVIE';
              }
              if (first['poster_path'] != null) {
                cleanPayload['posterPath'] = first['poster_path'];
              }
              if (first['backdrop_path'] != null) {
                cleanPayload['backdropPath'] = first['backdrop_path'];
              }
            }
          } catch (lookupErr) {
            debugPrint('[OfflineSyncManager] Could not auto-resolve TMDb ID: $lookupErr');
          }
        }

        final response = await _api.post(
          ApiEndpoints.entries,
          data: cleanPayload,
        );
        final data = _asMap(response.data);
        final createdJson = data != null ? (_asMap(data['entry']) ?? data) : null;
        if (createdJson == null) {
          throw const FormatException('Unexpected response format while saving entry.');
        }
        final realEntry = Entry.fromJson(createdJson);

        // Replace temporary entry in cache with real backend entry
        await _storage.removeCachedEntry(item.entityId);
        await _storage.insertOrUpdateCachedEntry(realEntry);
        await _storage.removeSyncAction(item.queueId);

        onEntrySynced?.call(realEntry, item.entityId);
        return realEntry;

      case 'UPDATE_ENTRY':
        // If an offline-only draft had an UPDATE queued instead of updating CREATE, post as new entry.
        if (item.entityId.startsWith('offline_')) {
          final response = await _api.post(ApiEndpoints.entries, data: cleanPayload);
          final data = _asMap(response.data);
          final createdJson = data != null ? (_asMap(data['entry']) ?? data) : null;
          if (createdJson == null) {
            throw const FormatException('Unexpected response format while saving entry.');
          }
          final realEntry = Entry.fromJson(createdJson);
          await _storage.removeCachedEntry(item.entityId);
          await _storage.insertOrUpdateCachedEntry(realEntry);
          await _storage.removeSyncAction(item.queueId);
          onEntrySynced?.call(realEntry, item.entityId);
          return realEntry;
        }

        final response = await _api.put(
          ApiEndpoints.entry(item.entityId),
          data: cleanPayload,
        );
        final data = _asMap(response.data);
        final updatedJson = data != null ? (_asMap(data['entry']) ?? data) : null;
        if (updatedJson == null) {
          throw const FormatException('Unexpected response format while updating entry.');
        }
        final updatedEntry = Entry.fromJson(updatedJson);

        await _storage.insertOrUpdateCachedEntry(updatedEntry);
        await _storage.removeSyncAction(item.queueId);
        return updatedEntry;

      case 'DELETE_ENTRY':
        if (!item.entityId.startsWith('offline_')) {
          await _api.delete(ApiEndpoints.entry(item.entityId));
        }
        await _storage.removeCachedEntry(item.entityId);
        await _storage.removeSyncAction(item.queueId);
        return null;

      case 'ADD_WATCHLIST_ITEM':
        final listId = item.payload['listId'] as String?;
        String? actualListId = (listId != null && listId != 'cached_watchlist') ? listId : null;
        if (actualListId == null) {
          final wlRes = await _api.get(ApiEndpoints.lists);
          final wlMap = _asMap(wlRes.data);
          final dynamic rawLists = wlMap != null ? wlMap['lists'] : wlRes.data;
          if (rawLists is List) {
            for (final candidate in rawLists) {
              final m = _asMap(candidate);
              if (m != null && m['type'] == 'WATCHLIST' && m['id'] != null) {
                actualListId = m['id'].toString();
                break;
              }
            }
          }
        }
        if (actualListId != null) {
          await _api.post(ApiEndpoints.listItems(actualListId), data: cleanPayload);
        }
        await _storage.removeSyncAction(item.queueId);
        return null;

      case 'REMOVE_WATCHLIST_ITEM':
        final listId = item.payload['listId'] as String?;
        String? actualListId = (listId != null && listId != 'cached_watchlist') ? listId : null;
        if (actualListId == null) {
          final wlRes = await _api.get(ApiEndpoints.lists);
          final wlMap = _asMap(wlRes.data);
          final dynamic rawLists = wlMap != null ? wlMap['lists'] : wlRes.data;
          if (rawLists is List) {
            for (final candidate in rawLists) {
              final m = _asMap(candidate);
              if (m != null && m['type'] == 'WATCHLIST' && m['id'] != null) {
                actualListId = m['id'].toString();
                break;
              }
            }
          }
        }
        final itemId = item.payload['itemId']?.toString() ?? item.entityId;
        if (actualListId != null && itemId.isNotEmpty) {
          await _api.delete('${ApiEndpoints.listItems(actualListId)}/$itemId');
        }
        await _storage.removeSyncAction(item.queueId);
        return null;

      default:
        await _storage.removeSyncAction(item.queueId);
        return null;
    }
  }

  /// Process all pending offline sync actions
  Future<void> syncPending({
    Function(Entry syncedEntry, String temporaryId)? onEntrySynced,
  }) async {
    if (_isSyncing) return;

    final isOnline = await _connectivity.checkConnection();
    if (!isOnline) {
      state = state.copyWith(
        status: SyncStatus.error,
        message: 'You appear to be offline. Connect to sync your pending changes.',
      );
      return;
    }

    final items = await _storage.getPendingSyncActions();
    if (items.isEmpty) {
      state = state.copyWith(
        status: SyncStatus.idle,
        pendingCount: 0,
        message: null,
      );
      return;
    }

    _isSyncing = true;
    state = state.copyWith(
      status: SyncStatus.syncing,
      pendingCount: items.length,
      syncedCount: 0,
      message: 'Syncing ${items.length} offline ${items.length == 1 ? 'change' : 'changes'}...',
    );

    int successCount = 0;

    for (final item in items) {
      try {
        await _syncItem(item, onEntrySynced: onEntrySynced);
        successCount++;
      } catch (e) {
        final friendly = AppErrorHandler.toUserFriendlyMessage(
          e,
          defaultMessage: 'This entry could not sync right now. Try editing it or retrying.',
        );
        debugPrint('[OfflineSyncManager] Error syncing ${item.action} (${item.queueId}): $e');
        await _storage.updateSyncActionError(item.queueId, friendly);
      }
    }

    _isSyncing = false;
    final remainingCount = await _storage.getPendingCount();

    if (remainingCount == 0) {
      state = state.copyWith(
        status: SyncStatus.completed,
        pendingCount: 0,
        syncedCount: successCount,
        message: 'All offline changes synced! 🐝✨',
        lastSyncedAt: DateTime.now(),
      );
      Future.delayed(const Duration(seconds: 4), () {
        if (mounted && state.status == SyncStatus.completed) {
          state = state.copyWith(status: SyncStatus.idle, message: null);
        }
      });
    } else {
      state = state.copyWith(
        status: SyncStatus.error,
        pendingCount: remainingCount,
        syncedCount: successCount,
        message: formatBannerFailureSummary(remainingCount),
      );
    }
  }

  /// Retries syncing a single queued action by [queueId].
  /// Returns `true` if synced cleanly, `false` if it failed or is offline.
  Future<bool> syncSingleAction(
    String queueId, {
    Function(Entry syncedEntry, String temporaryId)? onEntrySynced,
  }) async {
    final isOnline = await _connectivity.checkConnection();
    if (!isOnline) {
      state = state.copyWith(
        status: SyncStatus.error,
        message: 'You appear to be offline. Your edit was saved locally.',
      );
      return false;
    }

    final items = await _storage.getPendingSyncActions();
    final idx = items.indexWhere((it) => it.queueId == queueId);
    if (idx < 0) return true;

    final item = items[idx];
    try {
      await _syncItem(item, onEntrySynced: onEntrySynced);
      final remaining = await _storage.getPendingCount();
      if (remaining == 0) {
        state = state.copyWith(
          status: SyncStatus.completed,
          pendingCount: 0,
          syncedCount: 1,
          message: 'Entry synced to your Hive! 🐝✨',
          lastSyncedAt: DateTime.now(),
        );
        Future.delayed(const Duration(seconds: 4), () {
          if (mounted && state.status == SyncStatus.completed) {
            state = state.copyWith(status: SyncStatus.idle, message: null);
          }
        });
      } else {
        await refreshPendingCount();
      }
      return true;
    } catch (e) {
      final friendly = AppErrorHandler.toUserFriendlyMessage(
        e,
        defaultMessage: 'This entry could not sync right now. Try editing it or retrying.',
      );
      debugPrint('[OfflineSyncManager] Error syncing single item ${item.queueId}: $e');
      await _storage.updateSyncActionError(item.queueId, friendly);
      final remaining = await _storage.getPendingCount();
      state = state.copyWith(
        status: SyncStatus.error,
        pendingCount: remaining,
        message: formatBannerFailureSummary(remaining),
      );
      return false;
    }
  }

  /// Updates an offline queue item's payload (and cached temporary entry) and attempts to sync immediately.
  /// Returns `true` if synced cleanly online, `false` if saved locally (still offline or server rejected).
  Future<bool> updateAndSyncAction(
    String queueId,
    String entityId,
    Map<String, dynamic> newPayload, {
    Function(Entry syncedEntry, String temporaryId)? onEntrySynced,
  }) async {
    await _storage.updateSyncActionPayload(queueId, newPayload);

    // Keep cached temporary entry in sync with edited payload so Entries tab reflects the edit immediately
    if (entityId.startsWith('offline_')) {
      final cachedEntry = Entry.fromJson({
        ...newPayload,
        'id': entityId,
        'userId': newPayload['userId']?.toString() ?? 'me',
        'isPendingSync': true,
      });
      await _storage.insertOrUpdateCachedEntry(cachedEntry);
    }

    return syncSingleAction(queueId, onEntrySynced: onEntrySynced);
  }

  Map<String, dynamic> _cleanPayload(Map<String, dynamic> raw) {
    final clean = Map<String, dynamic>.from(raw);
    clean.removeWhere((k, v) => v == null || (v is String && v.trim().isEmpty));
    if (clean.containsKey('rating') && (clean['rating'] == null || clean['rating'] == 0)) {
      clean.remove('rating');
    }
    if (clean['tmdbId'] is String) {
      clean['tmdbId'] = int.tryParse(clean['tmdbId'] as String) ?? 0;
    } else if (clean['tmdbId'] is num) {
      clean['tmdbId'] = (clean['tmdbId'] as num).toInt();
    }
    clean.remove('isPendingSync');
    clean.remove('id');
    return clean;
  }

  Future<void> discardAction(String queueId, {String? entityId}) async {
    await _storage.removeSyncAction(queueId);
    if (entityId != null && entityId.startsWith('offline_')) {
      await _storage.removeCachedEntry(entityId);
    }
    await refreshPendingCount();
  }

  Future<void> discardAllFailed() async {
    final items = await _storage.getPendingSyncActions();
    for (final item in items) {
      if (item.lastError != null) {
        await _storage.removeSyncAction(item.queueId);
        if (item.action == 'CREATE_ENTRY' && item.entityId.startsWith('offline_')) {
          await _storage.removeCachedEntry(item.entityId);
        }
      }
    }
    await refreshPendingCount();
  }
}
