import 'dart:async';
import 'dart:typed_data';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:watchhive_mobile/core/api/api_client.dart';
import 'package:watchhive_mobile/core/auth/auth_manager.dart';
import 'package:watchhive_mobile/features/auth/providers/auth_provider.dart';
import 'package:watchhive_mobile/features/auth/repositories/auth_repository.dart';
import 'package:watchhive_mobile/shared/models/user.dart';

class MockAuthRepoThrowingNetworkError extends AuthRepository {
  MockAuthRepoThrowingNetworkError(AuthManager authManager)
      : super(ApiClient(authManager), authManager);

  @override
  Future<User> getMe() async {
    throw DioException(
      type: DioExceptionType.connectionError,
      requestOptions: RequestOptions(path: '/auth/me'),
      error: 'Network connection lost',
    );
  }
}

class MockAuthRepoThrowing401 extends AuthRepository {
  MockAuthRepoThrowing401(AuthManager authManager)
      : super(ApiClient(authManager), authManager);

  @override
  Future<User> getMe() async {
    throw DioException(
      type: DioExceptionType.badResponse,
      requestOptions: RequestOptions(path: '/auth/me'),
      response: Response(
        statusCode: 401,
        requestOptions: RequestOptions(path: '/auth/me'),
      ),
    );
  }
}

class MockAuthRepoSuccess extends AuthRepository {
  MockAuthRepoSuccess(AuthManager authManager)
      : super(ApiClient(authManager), authManager);

  @override
  Future<User> getMe() async {
    return User(
      id: 'u1',
      username: 'moviebuff',
      email: 'buff@watchhive.com',
      createdAt: DateTime(2025, 1, 1),
    );
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    FlutterSecureStorage.setMockInitialValues({});
  });

  group('AuthManager Session Tests', () {
    test('hasValidSession returns false when storage is empty', () async {
      FlutterSecureStorage.setMockInitialValues({});
      final authManager = AuthManager();
      final hasSession = await authManager.hasValidSession();
      expect(hasSession, isFalse);
    });

    test('hasValidSession returns true when only refreshToken is present', () async {
      FlutterSecureStorage.setMockInitialValues({
        'wh_refresh_token': 'sample_valid_refresh_token_xyz',
      });
      final authManager = AuthManager();
      final hasSession = await authManager.hasValidSession();
      expect(hasSession, isTrue);
    });

    test('hasValidSession returns true when both tokens are present', () async {
      FlutterSecureStorage.setMockInitialValues({
        'wh_access_token': 'sample_access_token',
        'wh_refresh_token': 'sample_refresh_token',
      });
      final authManager = AuthManager();
      final hasSession = await authManager.hasValidSession();
      expect(hasSession, isTrue);
    });

    test('logout deletes both tokens from secure storage', () async {
      FlutterSecureStorage.setMockInitialValues({
        'wh_access_token': 'sample_access_token',
        'wh_refresh_token': 'sample_refresh_token',
      });
      final authManager = AuthManager();
      await authManager.logout();

      final access = await authManager.getAccessToken();
      final refresh = await authManager.getRefreshToken();
      final hasSession = await authManager.hasValidSession();

      expect(access, isNull);
      expect(refresh, isNull);
      expect(hasSession, isFalse);
    });

    test('refreshTokens returns TokenRefreshResult.invalidToken when no refresh token stored', () async {
      FlutterSecureStorage.setMockInitialValues({});
      final authManager = AuthManager();
      final result = await authManager.refreshTokens();
      expect(result, equals(TokenRefreshResult.invalidToken));
    });

    test('getRefreshToken uses and clears in-memory cache properly', () async {
      FlutterSecureStorage.setMockInitialValues({
        'wh_access_token': 'access_abc',
        'wh_refresh_token': 'refresh_xyz',
      });
      final authManager = AuthManager();

      // First read: reads from storage and warms in-memory cache
      final token1 = await authManager.getRefreshToken();
      expect(token1, equals('refresh_xyz'));

      // If storage were cleared underneath, memory cache still provides it
      await authManager.saveTokens(accessToken: 'new_access', refreshToken: 'new_refresh');
      expect(await authManager.getRefreshToken(), equals('new_refresh'));

      // On logout, memory cache is also cleared
      await authManager.logout();
      expect(await authManager.getRefreshToken(), isNull);
    });
  });

  group('AuthNotifier Session Resilience Tests', () {
    test('Does NOT logout user on network connection drops / offline', () async {
      FlutterSecureStorage.setMockInitialValues({
        'wh_access_token': 'access_123',
        'wh_refresh_token': 'refresh_123',
      });
      final authManager = AuthManager();

      final container = ProviderContainer(
        overrides: [
          authManagerProvider.overrideWithValue(authManager),
          authRepositoryProvider.overrideWithValue(
            MockAuthRepoThrowingNetworkError(authManager),
          ),
        ],
      );
      addTearDown(container.dispose);

      final authState = await container.read(authStateProvider.future);

      // User must remain authenticated so offline session is preserved
      expect(authState.isAuthenticated, isTrue);
      // Tokens must NOT be deleted
      final storedToken = await authManager.getAccessToken();
      expect(storedToken, equals('access_123'));
    });

    test('Logs out user when getMe returns unrecoverable 401 Unauthorized', () async {
      FlutterSecureStorage.setMockInitialValues({
        'wh_access_token': 'expired_access',
        'wh_refresh_token': 'expired_refresh',
      });
      final authManager = AuthManager();

      final container = ProviderContainer(
        overrides: [
          authManagerProvider.overrideWithValue(authManager),
          authRepositoryProvider.overrideWithValue(
            MockAuthRepoThrowing401(authManager),
          ),
        ],
      );
      addTearDown(container.dispose);

      final authState = await container.read(authStateProvider.future);

      expect(authState.isAuthenticated, isFalse);
      // Tokens must be wiped
      final storedToken = await authManager.getAccessToken();
      expect(storedToken, isNull);
    });

    test('Successfully authenticates user when getMe succeeds', () async {
      FlutterSecureStorage.setMockInitialValues({
        'wh_access_token': 'valid_access',
        'wh_refresh_token': 'valid_refresh',
      });
      final authManager = AuthManager();

      final container = ProviderContainer(
        overrides: [
          authManagerProvider.overrideWithValue(authManager),
          authRepositoryProvider.overrideWithValue(
            MockAuthRepoSuccess(authManager),
          ),
        ],
      );
      addTearDown(container.dispose);

      final authState = await container.read(authStateProvider.future);

      expect(authState.isAuthenticated, isTrue);
      expect(authState.user?.username, equals('moviebuff'));
    });

    test('Instantly restores authenticated session from cached user without blocking on network', () async {
      final cachedUser = User(
        id: 'u-cached',
        username: 'fastbuff',
        email: 'fast@watchhive.com',
        createdAt: DateTime(2025, 1, 1),
      );

      FlutterSecureStorage.setMockInitialValues({
        'wh_access_token': 'valid_access',
        'wh_refresh_token': 'valid_refresh',
      });
      final authManager = AuthManager();
      await authManager.saveUser(cachedUser);

      final container = ProviderContainer(
        overrides: [
          authManagerProvider.overrideWithValue(authManager),
          authRepositoryProvider.overrideWithValue(
            MockAuthRepoThrowingNetworkError(authManager),
          ),
        ],
      );
      addTearDown(container.dispose);

      final authState = await container.read(authStateProvider.future);

      expect(authState.isAuthenticated, isTrue);
      expect(authState.user?.id, equals('u-cached'));
      expect(authState.user?.username, equals('fastbuff'));
    });

    test('transitions AuthState to unauthenticated when AuthManager emits session expired', () async {
      final cachedUser = User(
        id: 'u-session',
        username: 'sessionuser',
        email: 'session@watchhive.com',
        createdAt: DateTime(2025, 1, 1),
      );
      FlutterSecureStorage.setMockInitialValues({
        'wh_access_token': 'valid_access',
        'wh_refresh_token': 'valid_refresh',
      });
      final authManager = AuthManager();
      await authManager.saveUser(cachedUser);

      final container = ProviderContainer(
        overrides: [
          authManagerProvider.overrideWithValue(authManager),
          authRepositoryProvider.overrideWithValue(MockAuthRepoSuccess(authManager)),
        ],
      );
      addTearDown(container.dispose);

      final initial = await container.read(authStateProvider.future);
      expect(initial.isAuthenticated, isTrue);

      await authManager.logout();
      await Future<void>.delayed(Duration.zero);

      final afterLogout = container.read(authStateProvider).value;
      expect(afterLogout?.isAuthenticated, isFalse);
    });
  });

  group('ApiClient 401 Single-Retry Guard Tests', () {
    test('retries at most once when refreshed token still gets 401 (no infinite loop)', () async {
      FlutterSecureStorage.setMockInitialValues({
        'wh_access_token': 'expired_token',
        'wh_refresh_token': 'valid_refresh',
      });
      final authManager = _MockRefreshAuthManager();
      final client = ApiClient(authManager);
      final adapter = _Always401Adapter();
      client.dioForTesting.httpClientAdapter = adapter;

      await expectLater(
        () => client.get('/feed'),
        throwsA(isA<DioException>()),
      );

      // 1 initial attempt + 1 post-refresh retry = 2 total HTTP requests (never recursive)
      expect(authManager.refreshCount, equals(1));
      expect(adapter.requestCount, equals(2));
    });

    test('concurrent 401s coalesce onto one refresh and stop after single retry each', () async {
      FlutterSecureStorage.setMockInitialValues({
        'wh_access_token': 'expired_token',
        'wh_refresh_token': 'valid_refresh',
      });
      final authManager = _MockRefreshAuthManager();
      final client = ApiClient(authManager);
      final adapter = _Always401Adapter();
      client.dioForTesting.httpClientAdapter = adapter;

      await Future.wait([
        client.get('/feed').catchError((_) => Response(requestOptions: RequestOptions(path: '/feed'))),
        client.get('/users/me').catchError((_) => Response(requestOptions: RequestOptions(path: '/users/me'))),
        client.get('/lists/watchlist').catchError((_) => Response(requestOptions: RequestOptions(path: '/lists/watchlist'))),
      ]);

      expect(authManager.refreshCount, equals(1));
      // 3 initial calls + 3 single retries = 6 requests total
      expect(adapter.requestCount, equals(6));
    });
  });
}

class _MockRefreshAuthManager extends AuthManager {
  int refreshCount = 0;

  @override
  Future<TokenRefreshResult> refreshTokens() async {
    refreshCount++;
    await Future<void>.delayed(const Duration(milliseconds: 10));
    await saveTokens(
      accessToken: 'refreshed_token_$refreshCount',
      refreshToken: 'new_refresh_$refreshCount',
    );
    return TokenRefreshResult.success;
  }
}

class _Always401Adapter implements HttpClientAdapter {
  int requestCount = 0;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requestCount++;
    return ResponseBody.fromString(
      '{"error":"Invalid or expired token"}',
      401,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}
