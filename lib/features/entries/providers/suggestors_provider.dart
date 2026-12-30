import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../shared/models/suggestion.dart';
import '../../../shared/models/user.dart';
import '../../../shared/widgets/wh_filter_bar.dart';
import '../../auth/providers/auth_provider.dart';
import '../repositories/suggestions_repository.dart';

final suggestorsProvider = FutureProvider<List<SuggestorSummary>>((ref) async {
  final userId = ref.watch(authStateProvider.select((s) => s.valueOrNull?.user?.id));
  if (userId == null || userId.isEmpty) return const [];
  try {
    return await ref.read(suggestionsRepositoryProvider).getSuggestors();
  } catch (_) {
    return const [];
  }
});

List<WHSuggestorOption> mapSuggestorsForScope(
  List<SuggestorSummary> summaries,
  String scope,
) {
  final mapped = summaries.map((s) {
    final count = switch (scope) {
      'watching' => s.counts.watching,
      'history' => s.counts.history,
      'watchlist' => s.counts.watchlist,
      'suggestions' => s.counts.suggestions,
      _ => s.counts.total,
    };
    return WHSuggestorOption(
      id: s.user.id,
      username: s.user.username,
      displayName: s.user.displayName,
      profilePictureUrl: s.user.profilePictureUrl,
      count: count,
      totalCount: s.counts.total,
      isFollowing: s.isFollowing,
      isFriend: s.isFriend,
    );
  }).toList();

  mapped.sort((a, b) {
    if (b.count != a.count) return b.count.compareTo(a.count);
    if (b.totalCount != a.totalCount) return b.totalCount.compareTo(a.totalCount);
    if (a.isFollowing != b.isFollowing) return a.isFollowing ? -1 : 1;
    final nameA = (a.displayName ?? a.username).toLowerCase();
    final nameB = (b.displayName ?? b.username).toLowerCase();
    return nameA.compareTo(nameB);
  });
  return mapped;
}

List<WHSuggestorOption> mergeSuggestorUsers(
  List<WHSuggestorOption> apiOptions,
  Iterable<User?> users,
) {
  final map = <String, WHSuggestorOption>{
    for (final s in apiOptions) s.id: s,
  };
  for (final u in users) {
    if (u == null || u.id.trim().isEmpty || map.containsKey(u.id)) continue;
    map[u.id] = WHSuggestorOption(
      id: u.id,
      username: u.username,
      displayName: u.displayName,
      profilePictureUrl: u.profilePictureUrl,
      count: 1,
      totalCount: 1,
      isFriend: true,
    );
  }
  final list = map.values.toList()
    ..sort((a, b) {
      if (b.count != a.count) return b.count.compareTo(a.count);
      if (b.totalCount != a.totalCount) return b.totalCount.compareTo(a.totalCount);
      if (a.isFollowing != b.isFollowing) return a.isFollowing ? -1 : 1;
      return (a.displayName ?? a.username)
          .toLowerCase()
          .compareTo((b.displayName ?? b.username).toLowerCase());
    });
  return list;
}
