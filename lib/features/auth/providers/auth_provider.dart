import 'dart:async';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/auth/auth_manager.dart';
import '../../../core/notifications/push_notification_service.dart';
import '../../../core/services/offline_storage_service.dart';
import '../../../shared/models/user.dart';
import '../../notifications/repositories/push_repository.dart';
import '../../profile/repositories/user_repository.dart';
import '../../onboarding/services/onboarding_service.dart';
import '../repositories/auth_repository.dart';

// Auth state model
class AuthState {
  final User? user;
  final bool isAuthenticated;
  final bool isLoading;
  final String? error;

  const AuthState({
    this.user,
    this.isAuthenticated = false,
    this.isLoading = false,
    this.error,
  });

  AuthState copyWith({
    User? user,
    bool? isAuthenticated,
    bool? isLoading,
    String? error,
  }) =>
      AuthState(
        user: user ?? this.user,
        isAuthenticated: isAuthenticated ?? this.isAuthenticated,
        isLoading: isLoading ?? this.isLoading,
        error: error,
      );
}

// Async state provider that initializes auth on app start
final authStateProvider =
    AsyncNotifierProvider<AuthNotifier, AuthState>(AuthNotifier.new);

class AuthNotifier extends AsyncNotifier<AuthState> {
  @override
  Future<AuthState> build() async {
    final authManager = ref.read(authManagerProvider);
    final hasSession = await authManager.hasValidSession();

    // Keep AuthState aligned if background interceptor invalidates an unrecoverable session
    final sessionExpiredSub = authManager.onSessionExpired.listen((_) {
      if (state.value?.isAuthenticated == true) {
        state = const AsyncData(AuthState(isAuthenticated: false));
      }
    });

    // Listen to token refresh events throughout the notifier lifecycle
    final tokenSubscription =
        PushNotificationService.instance.onTokenRefresh.listen((token) async {
      final auth = state.value;
      if (auth != null && auth.isAuthenticated && token.isNotEmpty) {
        debugPrint('[AuthNotifier] Token refreshed/retrieved, registering to backend...');
        try {
          await ref.read(pushRepositoryProvider).registerDeviceToken(token);
        } catch (e) {
          debugPrint('[AuthNotifier] Failed to sync refreshed token: $e');
        }
      }
    });
    ref.onDispose(() {
      sessionExpiredSub.cancel();
      tokenSubscription.cancel();
    });

    if (!hasSession) return const AuthState(isAuthenticated: false);

    // 1. Fast Path: If we have a cached user profile, restore session IMMEDIATELY (<15ms)
    final cachedUser = await authManager.getCachedUser();
    if (cachedUser != null) {
      ref.read(onboardingServiceProvider).markPrompted();
      final resolvedUser = await ref
          .read(onboardingServiceProvider)
          .resolveUserWithPreferences(cachedUser);
      // Optimistic instant auth! User enters app immediately.
      // Refresh profile & follow stats in the background, and verify session validity.
      unawaited(_refreshUserInBackground());
      return AuthState(user: resolvedUser, isAuthenticated: true);
    }

    // 2. Fallback Path: Tokens exist but no cached user (e.g. app upgrade or storage reset)
    try {
      ref.read(onboardingServiceProvider).markPrompted();
      final user = await ref.read(authRepositoryProvider).getMe();
      final resolvedUser = await ref
          .read(onboardingServiceProvider)
          .resolveUserWithPreferences(user);
      await authManager.saveUser(resolvedUser);
      unawaited(syncDeviceToken());
      return AuthState(user: resolvedUser, isAuthenticated: true);
    } catch (e) {
      // Only logout if explicitly unauthorized (401/403) and refresh failed
      if (e is DioException &&
          (e.response?.statusCode == 401 || e.response?.statusCode == 403)) {
        await authManager.logout();
        return const AuthState(isAuthenticated: false);
      }
      // For network errors / connection drops / offline mode,
      // keep the user authenticated so saved tokens are never wiped!
      unawaited(syncDeviceToken());
      return const AuthState(isAuthenticated: true);
    }
  }

  Future<void> _refreshUserInBackground() async {
    final authManager = ref.read(authManagerProvider);
    try {
      final user = await ref.read(authRepositoryProvider).getMe();
      final resolvedUser = await ref
          .read(onboardingServiceProvider)
          .resolveUserWithPreferences(user);
      await authManager.saveUser(resolvedUser);
      state = AsyncData(
        state.value?.copyWith(user: resolvedUser, isAuthenticated: true) ??
            AuthState(user: resolvedUser, isAuthenticated: true),
      );
      unawaited(syncDeviceToken());
    } catch (e) {
      if (e is DioException &&
          (e.response?.statusCode == 401 || e.response?.statusCode == 403)) {
        await authManager.logout();
        state = const AsyncData(AuthState(isAuthenticated: false));
      } else {
        unawaited(syncDeviceToken());
      }
    }
  }

  Future<void> syncDeviceToken() async {
    try {
      final token = await PushNotificationService.instance.getOrFetchToken();
      if (token != null && token.isNotEmpty) {
        debugPrint('[AuthNotifier] Syncing FCM device token with backend...');
        await ref.read(pushRepositoryProvider).registerDeviceToken(token);
      }
    } catch (e) {
      debugPrint('[AuthNotifier] Token sync skipped or failed: $e');
    }
  }

  Future<void> login({required String email, required String password}) async {
    state = const AsyncLoading();
    try {
      final rawUser = await ref.read(authRepositoryProvider).login(
            email: email,
            password: password,
          );
      final user = await ref
          .read(onboardingServiceProvider)
          .resolveUserWithPreferences(rawUser);
      await ref.read(authManagerProvider).saveUser(user);
      unawaited(syncDeviceToken());
      unawaited(_refreshUserInBackground());
      state = AsyncData(AuthState(user: user, isAuthenticated: true));
    } catch (e, st) {
      state = AsyncError(e, st);
      rethrow;
    }
  }

  Future<Map<String, dynamic>> register({
    required String username,
    required String email,
    required String password,
  }) async {
    try {
      final res = await ref.read(authRepositoryProvider).register(
            username: username,
            email: email,
            password: password,
          );
      return res;
    } catch (e, st) {
      state = AsyncError(e, st);
      rethrow;
    }
  }

  Future<Map<String, dynamic>> requestEmailOtp(String email) async {
    try {
      final res = await ref.read(authRepositoryProvider).requestEmailOtp(email);
      return res;
    } catch (e, st) {
      state = AsyncError(e, st);
      rethrow;
    }
  }

  Future<void> verifyEmailOtp({
    required String email,
    required String code,
  }) async {
    state = const AsyncLoading();
    try {
      final rawUser = await ref.read(authRepositoryProvider).verifyEmailOtp(
            email: email,
            code: code,
          );
      final user = await ref
          .read(onboardingServiceProvider)
          .resolveUserWithPreferences(rawUser);
      await ref.read(authManagerProvider).saveUser(user);
      unawaited(syncDeviceToken());
      unawaited(_refreshUserInBackground());
      state = AsyncData(AuthState(user: user, isAuthenticated: true));
    } catch (e, st) {
      state = AsyncError(e, st);
      rethrow;
    }
  }

  Future<void> verifyEmail({
    required String token,
    String? email,
  }) async {
    state = const AsyncLoading();
    try {
      final rawUser = await ref.read(authRepositoryProvider).verifyEmail(
            token: token,
            email: email,
          );
      final user = await ref
          .read(onboardingServiceProvider)
          .resolveUserWithPreferences(rawUser);
      await ref.read(authManagerProvider).saveUser(user);
      unawaited(syncDeviceToken());
      unawaited(_refreshUserInBackground());
      state = AsyncData(AuthState(user: user, isAuthenticated: true));
    } catch (e, st) {
      state = AsyncError(e, st);
      rethrow;
    }
  }

  Future<void> resendVerification(String email) async {
    await ref.read(authRepositoryProvider).resendVerification(email);
  }

  Future<void> googleSignIn(String idToken) async {
    state = const AsyncLoading();
    try {
      final rawUser = await ref.read(authRepositoryProvider).googleSignIn(idToken);
      final user = await ref
          .read(onboardingServiceProvider)
          .resolveUserWithPreferences(rawUser);
      await ref.read(authManagerProvider).saveUser(user);
      unawaited(syncDeviceToken());
      unawaited(_refreshUserInBackground());
      state = AsyncData(AuthState(user: user, isAuthenticated: true));
    } catch (e, st) {
      state = AsyncError(e, st);
      rethrow;
    }
  }

  Future<void> appleSignIn({
    required String identityToken,
    required String userIdentifier,
    String? email,
    String? givenName,
    String? familyName,
  }) async {
    state = const AsyncLoading();
    try {
      final rawUser = await ref.read(authRepositoryProvider).appleSignIn(
            identityToken: identityToken,
            userIdentifier: userIdentifier,
            email: email,
            givenName: givenName,
            familyName: familyName,
          );
      final user = await ref
          .read(onboardingServiceProvider)
          .resolveUserWithPreferences(rawUser);
      await ref.read(authManagerProvider).saveUser(user);
      unawaited(syncDeviceToken());
      unawaited(_refreshUserInBackground());
      state = AsyncData(AuthState(user: user, isAuthenticated: true));
    } catch (e, st) {
      state = AsyncError(e, st);
      rethrow;
    }
  }

  Future<void> logout() async {
    final token = PushNotificationService.instance.currentToken;
    if (token != null && token.isNotEmpty) {
      try {
        await ref.read(pushRepositoryProvider).unregisterDeviceToken(token);
      } catch (_) {}
    }
    await ref.read(authRepositoryProvider).logout();
    await ref.read(offlineStorageServiceProvider).clearAllCache();
    state = const AsyncData(AuthState(isAuthenticated: false));
  }

  Future<void> deleteAccount() async {
    final token = PushNotificationService.instance.currentToken;
    if (token != null && token.isNotEmpty) {
      try {
        await ref.read(pushRepositoryProvider).unregisterDeviceToken(token);
      } catch (_) {}
    }
    await ref.read(userRepositoryProvider).deleteAccount();
    await ref.read(authManagerProvider).logout();
    await ref.read(offlineStorageServiceProvider).clearAllCache();
    state = const AsyncData(AuthState(isAuthenticated: false));
  }

  void updateUser(User updatedUser) {
    // Preserve existing preferences so server fetches with missing preference schemas never wipe them out
    final existingUser = state.value?.user;
    var finalUser = updatedUser;
    if (!finalUser.hasSubstantivePreferences && existingUser?.hasSubstantivePreferences == true) {
      finalUser = finalUser.copyWith(
        preferences: existingUser!.preferences,
        hasCompletedOnboarding: existingUser.hasCompletedOnboarding,
      );
    }
    unawaited(ref.read(authManagerProvider).saveUser(finalUser));
    state = AsyncData(
      state.value!.copyWith(user: finalUser, isAuthenticated: true),
    );
  }
}
