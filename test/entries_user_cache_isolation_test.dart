import 'dart:async';
import 'dart:convert';
import 'package:dio/dio.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:watchhive_mobile/core/api/api_client.dart';
import 'package:watchhive_mobile/core/auth/auth_manager.dart';
import 'package:watchhive_mobile/core/services/offline_storage_service.dart';
import 'package:watchhive_mobile/features/entries/repositories/entries_repository.dart';
import 'package:watchhive_mobile/features/entries/screens/entries_screen.dart';
import 'package:watchhive_mobile/shared/models/entry.dart';

class _FakeAuthManager extends AuthManager {
  @override
  Future<String?> getAccessToken() async => 'token';
}

class _MockAdapter implements HttpClientAdapter {
  final Future<ResponseBody> Function(RequestOptions options) handler;
  _MockAdapter(this.handler);

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<List<int>>? requestStream,
    Future<void>? cancelFuture,
  ) =>
      handler(options);

  @override
  void close({bool force = false}) {}
}

ApiClient _makeMockApi(
  Future<Map<String, dynamic>> Function(RequestOptions options) onRequest,
) {
  final dio = Dio(BaseOptions(baseUrl: 'https://example.test/api/v1'));
  dio.httpClientAdapter = _MockAdapter((options) async {
    final data = await onRequest(options);
    return ResponseBody.fromString(
      jsonEncode(data),
      200,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  });
  return ApiClient(_FakeAuthManager(), dio: dio);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() {
    dotenv.testLoad(fileInput: 'API_BASE_URL=http://localhost:3000/api');
  });

  group('Entries Cache User Isolation Tests', () {
    test('Visiting another user profile (getEntries with foreign userId) never caches their entries locally', () async {
      final storage = OfflineStorageService();
      final api = _makeMockApi((options) async {
        expect(options.queryParameters['userId'], 'friend_42');
        return {
          'entries': [
            {
              'id': 'foreign_1',
              'userId': 'friend_42',
              'tmdbId': 550,
              'title': 'Fight Club (Friend)',
              'type': 'MOVIE',
              'isWatching': false,
              'watchedAt': '2026-12-01T00:00:00.000Z',
              'createdAt': '2026-12-01T00:00:00.000Z',
            },
          ],
          'pagination': {'total': 1, 'limit': 20, 'offset': 0, 'hasMore': false},
        };
      });

      final repo = EntriesRepository(api, storage, null, 'me_user_1');
      final res = await repo.getEntries(userId: 'friend_42', isWatching: false);
      expect(res.entries.length, 1);

      final ownCached = await storage.getCachedEntries();
      expect(ownCached, isEmpty);
    });

    test('getEntryById for another user does not insert foreign entry into local cache', () async {
      final storage = OfflineStorageService();
      final api = _makeMockApi((options) async => {
            'entry': {
              'id': 'foreign_2',
              'userId': 'friend_99',
              'tmdbId': 603,
              'title': 'The Matrix (Friend)',
              'type': 'MOVIE',
              'isWatching': false,
              'watchedAt': '2026-12-01T00:00:00.000Z',
              'createdAt': '2026-12-01T00:00:00.000Z',
            },
          });

      final repo = EntriesRepository(api, storage, null, 'me_user_1');
      final entry = await repo.getEntryById('foreign_2');
      expect(entry.userId, 'friend_99');

      expect(await storage.getCachedEntries(), isEmpty);
    });

    test('EntriesNotifier never flashes pre-existing foreign cached entries while network request is in flight', () async {
      final storage = OfflineStorageService();
      final now = DateTime.now();

      // Pre-populate dirty cache from an older build containing both a foreign entry and own entry
      await storage.cacheEntries([
        Entry(
          id: 'foreign_stale_1',
          userId: 'other_person',
          tmdbId: 111,
          title: 'Stranger Show',
          type: 'MOVIE',
          isWatching: false,
          watchedAt: now,
          createdAt: now,
        ),
        Entry(
          id: 'my_own_1',
          userId: 'me_user_1',
          tmdbId: 222,
          title: 'My Own Movie',
          type: 'MOVIE',
          isWatching: false,
          watchedAt: now.subtract(const Duration(hours: 1)),
          createdAt: now.subtract(const Duration(hours: 1)),
        ),
      ]);

      final networkCompleter = Completer<Map<String, dynamic>>();
      final api = _makeMockApi((_) => networkCompleter.future);
      final repo = EntriesRepository(api, storage, null, 'me_user_1');

      final notifier = EntriesNotifier(
        repo,
        isWatching: false,
        currentUserId: 'me_user_1',
      );

      // Let _initEntries read the local cache before the network request completes
      await Future.delayed(const Duration(milliseconds: 25));

      expect(notifier.state.entries.map((e) => e.id).toList(), equals(['my_own_1']));
      expect(notifier.state.entries.any((e) => e.userId == 'other_person'), isFalse);

      // Complete network fetch with own entries; foreign stale entry is purged from SQLite/memory
      networkCompleter.complete({
        'entries': [
          {
            'id': 'my_own_1',
            'userId': 'me_user_1',
            'tmdbId': 222,
            'title': 'My Own Movie',
            'type': 'MOVIE',
            'isWatching': false,
            'watchedAt': now.toIso8601String(),
            'createdAt': now.toIso8601String(),
          },
        ],
        'pagination': {'total': 1, 'limit': 20, 'offset': 0, 'hasMore': false},
      });
      await Future.delayed(const Duration(milliseconds: 25));

      final cachedAfterSync = await storage.getCachedEntries();
      expect(cachedAfterSync.map((e) => e.id).toList(), equals(['my_own_1']));
    });
  });
}
