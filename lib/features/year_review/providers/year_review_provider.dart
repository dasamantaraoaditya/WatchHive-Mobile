import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../models/year_review.dart';
import '../repositories/year_review_repository.dart';

class YearReviewRequest {
  final int year;
  final String? identifier;
  final String? token;

  const YearReviewRequest({
    required this.year,
    this.identifier,
    this.token,
  });

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        other is YearReviewRequest &&
            other.year == year &&
            other.identifier == identifier &&
            other.token == token;
  }

  @override
  int get hashCode => Object.hash(year, identifier, token);
}

final yearReviewProvider = FutureProvider.autoDispose.family<YearReviewData, YearReviewRequest>((ref, req) async {
  final repo = ref.read(yearReviewRepositoryProvider);
  if (req.identifier != null && req.identifier!.trim().isNotEmpty) {
    return repo.getPublicYearReview(
      req.identifier!.trim(),
      year: req.year,
      token: req.token,
    );
  }
  return repo.getMyYearReview(year: req.year);
});
