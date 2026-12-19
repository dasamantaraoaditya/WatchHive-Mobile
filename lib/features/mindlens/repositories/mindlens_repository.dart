import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/api/api_client.dart';
import '../../../core/services/offline_storage_service.dart';

final mindLensRepositoryProvider = Provider<MindLensRepository>((ref) {
  return MindLensRepository(
    ref.read(apiClientProvider),
    ref.read(offlineStorageServiceProvider),
  );
});

class MindLensRepository {
  final ApiClient _api;
  final OfflineStorageService _storage;

  MindLensRepository(this._api, [OfflineStorageService? storage])
      : _storage = storage ?? OfflineStorageService();

  Future<Map<String, dynamic>?> getCachedInsights() =>
      _storage.getCachedMindLensInsights();

  bool _shouldUseCacheFallback(dynamic e) {
    if (e is DioException) {
      final status = e.response?.statusCode;
      if (status != null && (status == 401 || status == 403)) return false;
      return true;
    }
    return false;
  }

  Future<Map<String, dynamic>> getInsights() async {
    try {
      final response = await _api.get('/mindlens/insights');
      final data = response.data as Map<String, dynamic>;
      _storage.cacheMindLensInsights(data);
      return data;
    } catch (e) {
      if (_shouldUseCacheFallback(e)) {
        final cached = await _storage.getCachedMindLensInsights();
        if (cached != null) return cached;
      }
      rethrow;
    }
  }
}
