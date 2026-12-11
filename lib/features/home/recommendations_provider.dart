import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/providers/app_providers.dart';
import '../../core/providers/settings_provider.dart';
import '../../models/manga.dart';

/// A recommended series with a short reason and (when available) a summary.
class Recommendation {
  const Recommendation({required this.manga, required this.reason});

  final Manga manga;
  final String reason;
}

/// Builds "Recommended for you" from the user's own taste: the genres they
/// save and read the most. With no history yet it falls back to the highest
/// rated series on the active source. Summaries are fetched from each
/// series' detail page so every card shows title + summary.
class RecommendationsNotifier extends AsyncNotifier<List<Recommendation>> {
  static const int _count = 8;

  @override
  Future<List<Recommendation>> build() async {
    ref.watch(activeSourceIdProvider);
    ref.watch(settingsProvider.select((s) => s.hideAdult));
    return _fetch();
  }

  Future<void> refresh() async {
    state = const AsyncLoading();
    state = await AsyncValue.guard(_fetch);
  }

  Future<List<Recommendation>> _fetch() async {
    final api = ref.read(activeSourceProvider);
    final repo = ref.read(repositoryProvider);
    final hideAdult = ref.read(settingsProvider).hideAdult;

    final library = await repo.getLibraryItems();
    final history = await repo.getHistory(limit: 50);
    final known = <String>{
      for (final l in library) l.mangaUrl,
      for (final h in history) h.mangaUrl,
    };

    // Count genres across everything the user saved or read.
    final counts = <String, int>{};
    for (final item in library) {
      final raw = item.genres;
      if (raw == null || raw.isEmpty) continue;
      for (final g in raw.split(',')) {
        final name = g.trim();
        if (name.isEmpty) continue;
        counts[name] = (counts[name] ?? 0) + (item.favorite ? 2 : 1);
      }
    }
    final topGenres = counts.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));

    Future<List<Manga>> guarded(Future<List<Manga>> f) async {
      try {
        final list = await f.timeout(const Duration(seconds: 20));
        return hideAdult ? list.where((m) => !m.isAdult).toList() : list;
      } catch (_) {
        return const <Manga>[];
      }
    }

    final picked = <Recommendation>[];
    final seen = <String>{...known};

    void add(List<Manga> list, String reason, int max) {
      var taken = 0;
      for (final m in list) {
        if (taken >= max || picked.length >= _count) break;
        if (!seen.add(m.url)) continue;
        picked.add(Recommendation(manga: m, reason: reason));
        taken++;
      }
    }

    if (topGenres.isNotEmpty) {
      try {
        final genres = await api.fetchGenres().timeout(const Duration(seconds: 15));
        final bySlug = {
          for (final g in genres) g.name.toLowerCase(): g.slug,
        };
        final lookups = <MapEntry<String, Future<List<Manga>>>>[];
        for (final entry in topGenres.take(2)) {
          final slug = bySlug[entry.key.toLowerCase()];
          if (slug == null) continue;
          lookups.add(MapEntry(
            entry.key,
            guarded(api.fetchArchive(SortOrder.rating, genreSlug: slug)),
          ));
        }
        for (final l in lookups) {
          add(await l.value, 'Because you like ${l.key}', 4);
        }
      } catch (_) {
        // Fall through to the generic fallbacks below.
      }
    }

    if (picked.length < _count) {
      final results = await Future.wait([
        guarded(api.fetchArchive(SortOrder.rating, page: 1)),
        guarded(api.fetchArchive(SortOrder.trending, page: 1)),
      ]);
      add(results[0], 'Top rated', _count);
      add(results[1], 'Trending now', _count);
    }

    if (picked.isEmpty) return const <Recommendation>[];

    // Fetch summaries (and fuller genre lists) in parallel; failures just
    // leave the card without a summary.
    final enriched = await Future.wait(picked.map((r) async {
      if ((r.manga.summary ?? '').trim().isNotEmpty) return r;
      try {
        final detail = await api
            .fetchMangaDetail(r.manga.url)
            .timeout(const Duration(seconds: 12));
        final d = detail.manga;
        return Recommendation(
          manga: r.manga.copyWith(
            summary: d.summary,
            genres: d.genres.isNotEmpty ? d.genres : null,
            status: d.status,
            rating: r.manga.rating ?? d.rating,
            coverUrl: r.manga.coverUrl ?? d.coverUrl,
          ),
          reason: r.reason,
        );
      } catch (_) {
        return r;
      }
    }));
    return enriched;
  }
}

final recommendationsProvider =
    AsyncNotifierProvider<RecommendationsNotifier, List<Recommendation>>(
  RecommendationsNotifier.new,
);
