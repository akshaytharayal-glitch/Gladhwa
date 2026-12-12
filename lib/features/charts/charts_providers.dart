import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/anilist/anilist_api.dart';

final aniApiProvider = Provider<AniListApi>((ref) => AniListApi());

/// Which bottom-navigation tab is showing (lets any screen jump to a tab).
final shellIndexProvider = StateProvider<int>((ref) => 0);

/// Which Charts tab is showing (0 trending, 1 popular, 2 top rated, 3 upcoming).
final chartsTabProvider = StateProvider<int>((ref) => 0);

/// Country filter for charts: KR manhwa, CN manhua, JP manga.
final chartCountryProvider = StateProvider<String>((ref) => 'KR');

enum ChartKind { trending, popular, topRated, upcoming }

@immutable
class ChartQuery {
  const ChartQuery(this.kind, this.country);

  final ChartKind kind;
  final String country;

  @override
  bool operator ==(Object other) =>
      other is ChartQuery && other.kind == kind && other.country == country;

  @override
  int get hashCode => Object.hash(kind, country);
}

final chartProvider =
    FutureProvider.family<List<AniMedia>, ChartQuery>((ref, q) {
  final api = ref.watch(aniApiProvider);
  switch (q.kind) {
    case ChartKind.trending:
      return api.fetchList(sort: AniSort.trending, country: q.country);
    case ChartKind.popular:
      return api.fetchList(sort: AniSort.popular, country: q.country);
    case ChartKind.topRated:
      // A popularity floor keeps one-vote series from topping the list.
      return api.fetchList(
        sort: AniSort.score,
        country: q.country,
        minPopularity: 5000,
      );
    case ChartKind.upcoming:
      return api.fetchList(
        sort: AniSort.popular,
        country: q.country,
        status: 'NOT_YET_RELEASED',
      );
  }
});

final aniSearchProvider =
    FutureProvider.family<List<AniMedia>, String>((ref, query) {
  return ref.watch(aniApiProvider).search(query);
});

/// AniList entry matching a source series title (null when none is close).
final aniMatchProvider = FutureProvider.family<AniMedia?, String>((ref, title) {
  return ref.watch(aniApiProvider).matchTitle(title);
});
