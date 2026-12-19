import 'dart:async';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:watchhive_mobile/core/api/api_client.dart';
import 'package:watchhive_mobile/core/auth/auth_manager.dart';
import 'package:watchhive_mobile/core/services/connectivity_service.dart';
import 'package:watchhive_mobile/core/services/offline_storage_service.dart';
import 'package:watchhive_mobile/features/mindlens/repositories/mindlens_repository.dart';

class _StubConnectivity implements Connectivity {
  List<ConnectivityResult> nextResults = [ConnectivityResult.wifi];
  final _controller = StreamController<List<ConnectivityResult>>.broadcast();

  @override
  Future<List<ConnectivityResult>> checkConnectivity() async => nextResults;

  @override
  Stream<List<ConnectivityResult>> get onConnectivityChanged => _controller.stream;

  void emit(List<ConnectivityResult> results) => _controller.add(results);

  void close() => _controller.close();
}

class _FakeAuthManager extends AuthManager {
  @override
  Future<String?> getAccessToken() async => 'test-token';
}

class _TransientFailThenOkAdapter implements HttpClientAdapter {
  int attempts = 0;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<List<int>>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    attempts++;
    if (attempts == 1) {
      throw DioException(
        requestOptions: options,
        type: DioExceptionType.connectionError,
        error: 'Simulated cold-start socket drop',
      );
    }
    return ResponseBody.fromString('{"status":"ok"}', 200, headers: {
      Headers.contentTypeHeader: [Headers.jsonContentType],
    });
  }

  @override
  void close({bool force = false}) {}
}

class _AlwaysFailAdapter implements HttpClientAdapter {
  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<List<int>>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    throw DioException(
      requestOptions: options,
      type: DioExceptionType.connectionError,
      error: 'Simulated offline network',
    );
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('ConnectivityNotifier Cold-Start Reconciliation', () {
    test('treats VPN as online and reportReachable clears transient offline state', () async {
      final stub = _StubConnectivity()..nextResults = [ConnectivityResult.none];
      var reconnectedCount = 0;
      final notifier = ConnectivityNotifier(stub)
        ..onReconnected = () => reconnectedCount++;

      await Future.delayed(const Duration(milliseconds: 20));
      expect(notifier.isOnline, isFalse);

      // Successful HTTP response immediately reconciles false offline state
      notifier.reportReachable();
      expect(notifier.isOnline, isTrue);
      expect(reconnectedCount, 1);

      // VPN connectivity event keeps device online
      stub.emit([ConnectivityResult.vpn]);
      await Future.delayed(const Duration(milliseconds: 10));
      expect(notifier.isOnline, isTrue);
      expect(notifier.state.connectionType, 'VPN');

      notifier.dispose();
      stub.close();
    });
  });

  group('ApiClient Cold-Start Retry & Reachability', () {
    test('retries transient GET connectionError once and invokes onReachable', () async {
      var reachableCalls = 0;
      final api = ApiClient(
        _FakeAuthManager(),
        onReachable: () => reachableCalls++,
      );
      final adapter = _TransientFailThenOkAdapter();
      api.dioForTesting.httpClientAdapter = adapter;

      final response = await api.get('/feed');
      expect(response.statusCode, 200);
      expect(adapter.attempts, 2);
      expect(reachableCalls, 1);
    });
  });

  group('MindLensRepository Offline Cache Fallback', () {
    test('returns cached insights on cold-start connection failure', () async {
      final storage = OfflineStorageService();
      await storage.cacheMindLensInsights({
        'personality': 'Sci-Fi Explorer',
        'topGenres': ['Sci-Fi', 'Thriller'],
      });

      final api = ApiClient(_FakeAuthManager());
      api.dioForTesting.httpClientAdapter = _AlwaysFailAdapter();

      final repo = MindLensRepository(api, storage);
      final data = await repo.getInsights();
      expect(data['personality'], 'Sci-Fi Explorer');
    });
  });
}
