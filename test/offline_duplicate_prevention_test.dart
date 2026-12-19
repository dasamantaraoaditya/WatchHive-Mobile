import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:dio/dio.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:watchhive_mobile/core/api/api_client.dart';
import 'package:watchhive_mobile/core/auth/auth_manager.dart';
import 'package:watchhive_mobile/core/services/connectivity_service.dart';
import 'package:watchhive_mobile/core/services/offline_storage_service.dart';
import 'package:watchhive_mobile/features/entries/repositories/entries_repository.dart';
import 'package:watchhive_mobile/features/entries/screens/entries_screen.dart';

class _OfflineConnectivity implements Connectivity {
  @override
  Future<List<ConnectivityResult>> checkConnectivity() async =>
      const [ConnectivityResult.none];

  @override
  Stream<List<ConnectivityResult>> get onConnectivityChanged =>
      const Stream.empty();
}

class _FakeAuthManager extends AuthManager {
  @override
  Future<String?> getAccessToken() async => 'token';
}

class _FailingAdapter implements HttpClientAdapter {
  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<List<int>>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    throw DioException(
      requestOptions: options,
      type: DioExceptionType.connectionError,
      error: 'Offline device',
    );
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() {
    dotenv.testLoad(fileInput: 'API_BASE_URL=http://localhost:3000/api');
  });

  test('offline add then edit + refresh keeps exactly 1 card without duplicates', () async {
    final storage = OfflineStorageService();
    final connectivity = ConnectivityNotifier(_OfflineConnectivity());
    final api = ApiClient(_FakeAuthManager())
      ..dioForTesting.httpClientAdapter = _FailingAdapter();
    final repo = EntriesRepository(api, storage, connectivity);

    final notifier = EntriesNotifier(repo, isWatching: false);
    await Future.delayed(const Duration(milliseconds: 30));
    expect(notifier.state.entries, isEmpty);

    // 1. Add entry while offline
    final created = await repo.createEntry({
      'tmdbId': 550,
      'title': 'Fight Club',
      'type': 'MOVIE',
      'isWatching': false,
      'rating': 8.5,
    });
    notifier.addEntry(created);
    await notifier.refresh();

    expect(notifier.state.entries.length, 1);
    expect(notifier.state.entries.first.id, created.id);
    expect(notifier.state.entries.first.rating, 8.5);

    // 2. Edit the same pending offline entry while still offline
    final edited = await repo.updateEntry(created.id, {
      'tmdbId': 550,
      'title': 'Fight Club',
      'type': 'MOVIE',
      'isWatching': false,
      'rating': 9.5,
      'review': 'Updated review offline',
    });
    notifier.updateEntry(edited);
    await notifier.refresh();

    expect(notifier.state.entries.length, 1);
    expect(notifier.state.entries.first.id, created.id);
    expect(notifier.state.entries.first.rating, 9.5);
    expect(notifier.state.entries.first.review, 'Updated review offline');

    // Only 1 pending sync queue item should exist
    final queue = await storage.getPendingSyncActions();
    expect(queue.length, 1);
    expect(queue.first.entityId, created.id);

    connectivity.dispose();
  });

  test('repeated offline edits to a synced entry coalesce into 1 queue action and 1 card', () async {
    final storage = OfflineStorageService();
    final connectivity = ConnectivityNotifier(_OfflineConnectivity());
    final api = ApiClient(_FakeAuthManager())
      ..dioForTesting.httpClientAdapter = _FailingAdapter();
    final repo = EntriesRepository(api, storage, connectivity);

    final notifier = EntriesNotifier(repo, isWatching: false);
    await Future.delayed(const Duration(milliseconds: 30));

    final edit1 = await repo.updateEntry('server_entry_42', {
      'tmdbId': 27205,
      'title': 'Inception',
      'type': 'MOVIE',
      'isWatching': false,
      'rating': 9.0,
    });
    notifier.updateEntry(edit1);
    await notifier.refresh();
    expect(notifier.state.entries.length, 1);

    final edit2 = await repo.updateEntry('server_entry_42', {
      'tmdbId': 27205,
      'title': 'Inception',
      'type': 'MOVIE',
      'isWatching': false,
      'rating': 10.0,
    });
    notifier.updateEntry(edit2);
    await notifier.refresh();
    expect(notifier.state.entries.length, 1);
    expect(notifier.state.entries.first.rating, 10.0);

    final queue = await storage.getPendingSyncActions();
    expect(queue.length, 1);
    expect(queue.first.action, 'UPDATE_ENTRY');
    expect(queue.first.entityId, 'server_entry_42');
    expect(queue.first.payload['rating'], 10.0);

    connectivity.dispose();
  });
}
