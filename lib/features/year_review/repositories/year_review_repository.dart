import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/api/api_client.dart';
import '../../../core/api/api_endpoints.dart';
import '../models/year_review.dart';

final yearReviewRepositoryProvider = Provider<YearReviewRepository>((ref) {
  return YearReviewRepository(ref.read(apiClientProvider));
});

class YearReviewRepository {
  final ApiClient _client;

  YearReviewRepository(this._client);

  Future<YearReviewData> getMyYearReview({int? year}) async {
    final res = await _client.get(
      ApiEndpoints.yearReview,
      queryParameters: year != null ? {'year': year} : null,
    );
    return YearReviewData.fromJson(Map<String, dynamic>.from(res.data as Map));
  }

  Future<YearReviewData> getPublicYearReview(
    String identifier, {
    int? year,
    String? token,
  }) async {
    final params = <String, dynamic>{};
    if (year != null) params['year'] = year;
    if (token != null && token.isNotEmpty) params['token'] = token;

    final res = await _client.get(
      ApiEndpoints.publicYearReview(identifier),
      queryParameters: params.isNotEmpty ? params : null,
    );
    return YearReviewData.fromJson(Map<String, dynamic>.from(res.data as Map));
  }
}
