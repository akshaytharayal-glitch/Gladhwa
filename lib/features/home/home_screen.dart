import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/providers/settings_provider.dart';
import '../../core/router/app_routes.dart';
import '../../core/widgets/animated_in.dart';
import '../../core/widgets/loaders.dart';
import '../../core/widgets/manga_card.dart';
import '../../core/widgets/manga_cover_image.dart';
import '../../models/manga.dart';
import '../browse/browse_screen.dart';
import '../settings/settings_screen.dart';
import 'home_data_provider.dart';
import 'recommendations_provider.dart';

const List<Color> _brandGradient = [
  Color(0xFF8E44E0),
  Color(0xFFFF6FA0),
  Color(0xFFFFB46B),
];

class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key});

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen> {
  Future<void> _refresh() async {
    unawaited(ref.read(recommendationsProvider.notifier).refresh());
    await ref.read(homeDataProvider.notifier).refresh();
  }

  @override
  Widget build(BuildContext context) {
    final home = ref.watch(homeDataProvider);
    final sections = ref.watch(settingsProvider).homeSections;

    return Scaffold(
      body: RefreshIndicator(
        onRefresh: _refresh,
        child: CustomScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          slivers: [
            SliverAppBar(
              floating: true,
              toolbarHeight: 64,
              titleSpacing: 20,
              title: Row(
                children: [
                  Image.asset('assets/icon/iconlogo.png', height: 38, width: 38),
                  const SizedBox(width: 10),
                  ShaderMask(
                    shaderCallback: (rect) => const LinearGradient(
                      colors: _brandGradient,
                    ).createShader(rect),
                    child: const Text(
                      'Gladhwa',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 26,
                        fontWeight: FontWeight.w900,
                        letterSpacing: -0.5,
                      ),
                    ),
                  ),
                ],
              ),
              actions: [
                IconButton.filledTonal(
                  tooltip: 'Settings',
                  icon: const Icon(Icons.settings_rounded),
                  onPressed: () {
                    Navigator.of(context).push(
                      MaterialPageRoute(builder: (_) => const SettingsScreen()),
                    );
                  },
                ),
                const SizedBox(width: 16),
              ],
            ),
            home.when(
              loading: () => const SliverToBoxAdapter(
                child: Padding(
                  padding: EdgeInsets.only(top: 8),
                  child: Column(
                    children: [
                      _HeroSkeleton(),
                      SizedBox(height: 24),
                      MangaRowSkeleton(itemCount: 5),
                    ],
                  ),
                ),
              ),
              error: (e, _) => SliverFillRemaining(
                child: EmptyState(
                  icon: Icons.cloud_off_rounded,
                  title: 'Could not load home',
                  message: '$e',
                  actionLabel: 'Retry',
                  onAction: _refresh,
                ),
              ),
              data: (data) {
                final children = <Widget>[];
                final heroSource = data.trending.isNotEmpty
                    ? data.trending
                    : (data.popular.isNotEmpty ? data.popular : data.latest);
                if (heroSource.isNotEmpty) {
                  children.add(_HeroCarousel(items: heroSource.take(6).toList()));
                }
                if (sections.contains('continueReading')) {
                  children.add(const _ContinueReadingSection());
                }
                if (sections.contains('recommended')) {
                  children.add(const _RecommendedSection());
                }
                if (sections.contains('trending') && data.trending.isNotEmpty) {
                  children.add(_MangaRowSection(
                    title: 'Trending Today',
                    subtitle: 'What everyone is reading right now',
                    icon: Icons.local_fire_department_rounded,
                    mangaList: data.trending.take(10).toList(),
                    ranked: true,
                    onSeeAll: () => _openBrowse(context, SortOrder.trending),
                  ));
                }
                if (sections.contains('hiddenGems') && data.hiddenGems.isNotEmpty) {
                  children.add(_MangaRowSection(
                    title: 'Hidden Gems',
                    subtitle: 'Highly rated, easy to miss',
                    icon: Icons.diamond_rounded,
                    mangaList: data.hiddenGems,
                    onSeeAll: () => _openBrowse(context, SortOrder.rating),
                  ));
                }
                if (sections.contains('popular') && data.popular.isNotEmpty) {
                  children.add(_MangaRowSection(
                    title: 'Most Popular',
                    icon: Icons.trending_up_rounded,
                    mangaList: data.popular,
                    onSeeAll: () => _openBrowse(context, SortOrder.views),
                  ));
                }
                if (sections.contains('dailySuggestions') &&
                    data.dailySuggestions.isNotEmpty) {
                  children.add(_MangaRowSection(
                    title: 'Daily Suggestions',
                    subtitle: 'A fresh mix every day',
                    icon: Icons.auto_awesome_rounded,
                    mangaList: data.dailySuggestions,
                  ));
                }
                if (sections.contains('latest') && data.latest.isNotEmpty) {
                  children.add(_LatestGridSection(
                    mangaList: data.latest,
                    onSeeAll: () => _openBrowse(context, SortOrder.latest),
                  ));
                }
                if (heroSource.isEmpty && children.length <= 2) {
                  return SliverFillRemaining(
                    child: EmptyState(
                      icon: Icons.cloud_off_rounded,
                      title: 'Could not load home',
                      message: 'Check your connection and try again.',
                      actionLabel: 'Retry',
                      onAction: _refresh,
                    ),
                  );
                }
                return SliverPadding(
                  padding: const EdgeInsets.only(bottom: 56),
                  sliver: SliverList.builder(
                    itemCount: children.length,
                    itemBuilder: (context, i) => FadeSlideIn(
                      delay: Duration(milliseconds: 70 * i),
                      child: children[i],
                    ),
                  ),
                );
              },
            ),
          ],
        ),
      ),
    );
  }

  void _openBrowse(BuildContext context, SortOrder order) {
    Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => BrowseScreen(initialSort: order)),
    );
  }
}

// ---------------------------------------------------------------------------
// Hero carousel
// ---------------------------------------------------------------------------

class _HeroSkeleton extends StatelessWidget {
  const _HeroSkeleton();

  @override
  Widget build(BuildContext context) {
    return const Padding(
      padding: EdgeInsets.symmetric(horizontal: 20),
      child: SkeletonBox(width: double.infinity, height: 380, borderRadius: 30),
    );
  }
}

class _HeroCarousel extends StatefulWidget {
  const _HeroCarousel({required this.items});

  final List<Manga> items;

  @override
  State<_HeroCarousel> createState() => _HeroCarouselState();
}

class _HeroCarouselState extends State<_HeroCarousel> {
  late final PageController _controller;
  Timer? _timer;
  double _page = 0;
  int _index = 0;

  @override
  void initState() {
    super.initState();
    _controller = PageController(viewportFraction: 0.86);
    _controller.addListener(() {
      final p = _controller.page ?? 0;
      if (p != _page && mounted) setState(() => _page = p);
    });
    _timer = Timer.periodic(const Duration(seconds: 5), (_) {
      if (!mounted || !_controller.hasClients || widget.items.length < 2) return;
      final next = (_index + 1) % widget.items.length;
      _controller.animateToPage(
        next,
        duration: const Duration(milliseconds: 650),
        curve: Curves.easeInOutCubic,
      );
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Column(
      children: [
        SizedBox(
          height: 392,
          child: PageView.builder(
            controller: _controller,
            itemCount: widget.items.length,
            onPageChanged: (i) => _index = i,
            itemBuilder: (context, i) {
              final delta = (_page - i).abs().clamp(0.0, 1.0);
              final scale = 1 - 0.07 * delta;
              return Transform.scale(
                scale: scale,
                child: Opacity(
                  opacity: 1 - 0.35 * delta,
                  child: _HeroSlide(manga: widget.items[i]),
                ),
              );
            },
          ),
        ),
        const SizedBox(height: 14),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            for (var i = 0; i < widget.items.length; i++)
              AnimatedContainer(
                duration: const Duration(milliseconds: 300),
                curve: Curves.easeOut,
                margin: const EdgeInsets.symmetric(horizontal: 3),
                height: 6,
                width: (_page.round() == i) ? 22 : 6,
                decoration: BoxDecoration(
                  color: (_page.round() == i)
                      ? scheme.primary
                      : scheme.outlineVariant,
                  borderRadius: BorderRadius.circular(6),
                ),
              ),
          ],
        ),
      ],
    );
  }
}

class _HeroSlide extends StatelessWidget {
  const _HeroSlide({required this.manga});

  final Manga manga;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
      child: PressScale(
        onTap: () => AppRoutes.openManga(context, manga),
        child: DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(30),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.28),
                blurRadius: 22,
                offset: const Offset(0, 10),
              ),
            ],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(30),
            child: Stack(
              fit: StackFit.expand,
              children: [
                MangaCoverImage(manga: manga, borderRadius: 0),
                const DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      stops: [0.35, 1],
                      colors: [Colors.transparent, Color(0xEE000000)],
                    ),
                  ),
                ),
                Positioned(
                  left: 20,
                  right: 20,
                  bottom: 20,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Row(
                        children: [
                          const _GlassChip(
                            icon: Icons.local_fire_department_rounded,
                            label: 'Trending',
                          ),
                          if ((manga.rating ?? 0) > 0) ...[
                            const SizedBox(width: 8),
                            _GlassChip(
                              icon: Icons.star_rounded,
                              label: manga.rating!.toStringAsFixed(1),
                            ),
                          ],
                        ],
                      ),
                      const SizedBox(height: 12),
                      Text(
                        manga.title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.headlineSmall?.copyWith(
                          color: Colors.white,
                          fontWeight: FontWeight.w900,
                          height: 1.1,
                          letterSpacing: -0.3,
                        ),
                      ),
                      if (manga.latestChapterTitle != null) ...[
                        const SizedBox(height: 6),
                        Text(
                          manga.latestChapterTitle!,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodyMedium
                              ?.copyWith(color: Colors.white70),
                        ),
                      ],
                      const SizedBox(height: 14),
                      FilledButton.icon(
                        onPressed: () => AppRoutes.openManga(context, manga),
                        icon: const Icon(Icons.auto_stories_rounded, size: 18),
                        label: const Text('Read now'),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _GlassChip extends StatelessWidget {
  const _GlassChip({required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.18),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: Colors.white.withValues(alpha: 0.25)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: Colors.white),
          const SizedBox(width: 4),
          Text(
            label,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 12,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Continue reading (resume where you left off)
// ---------------------------------------------------------------------------

class _ContinueReadingSection extends ConsumerWidget {
  const _ContinueReadingSection();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final continueReading = ref.watch(continueReadingProvider).value ?? const [];
    if (continueReading.isEmpty) return const SizedBox.shrink();
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SectionHeader(
          title: 'Continue Reading',
          subtitle: 'Pick up right where you left off',
          icon: Icons.play_circle_fill_rounded,
        ),
        SizedBox(
          height: 160,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 20),
            itemCount: continueReading.length,
            separatorBuilder: (_, __) => const SizedBox(width: 16),
            itemBuilder: (context, index) {
              final item = continueReading[index];
              final progress = item.totalPages > 0
                  ? ((item.pageIndex + 1) / item.totalPages).clamp(0.0, 1.0)
                  : 0.0;
              return SizedBox(
                width: 312,
                child: PressScale(
                  onTap: () {
                    AppRoutes.openReader(
                      context,
                      manga: item.manga,
                      chapterUrl: item.chapterUrl,
                      chapterTitle: item.chapterTitle,
                      initialPageIndex: item.pageIndex,
                    );
                  },
                  child: Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(28),
                      gradient: LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [
                          scheme.primaryContainer,
                          scheme.surfaceContainerHigh,
                        ],
                      ),
                    ),
                    child: Row(
                      children: [
                        SizedBox(
                          width: 90,
                          height: double.infinity,
                          child: MangaCoverImage(
                              manga: item.manga, borderRadius: 18),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Text(
                                item.manga.title,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.titleSmall?.copyWith(
                                  fontWeight: FontWeight.w800,
                                  height: 1.2,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                item.chapterTitle,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.bodySmall?.copyWith(
                                    color: scheme.primary,
                                    fontWeight: FontWeight.w600),
                              ),
                              const SizedBox(height: 12),
                              ClipRRect(
                                borderRadius: BorderRadius.circular(6),
                                child: LinearProgressIndicator(
                                  value: progress,
                                  minHeight: 6,
                                ),
                              ),
                              const SizedBox(height: 8),
                              Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      'Page ${item.pageIndex + 1} of ${item.totalPages}',
                                      style: theme.textTheme.labelSmall
                                          ?.copyWith(
                                              color: scheme.onSurfaceVariant),
                                    ),
                                  ),
                                  Icon(Icons.play_circle_fill_rounded,
                                      color: scheme.primary, size: 28),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// Recommended (title + summary)
// ---------------------------------------------------------------------------

class _RecommendedSection extends ConsumerWidget {
  const _RecommendedSection();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final recs = ref.watch(recommendationsProvider);
    return recs.when(
      loading: () => const Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SectionHeader(
            title: 'Recommended for You',
            subtitle: 'Picked from what you read and save',
            icon: Icons.auto_awesome_rounded,
          ),
          Padding(
            padding: EdgeInsets.symmetric(horizontal: 20),
            child: SkeletonBox(
                width: double.infinity, height: 220, borderRadius: 28),
          ),
        ],
      ),
      error: (_, __) => const SizedBox.shrink(),
      data: (list) {
        if (list.isEmpty) return const SizedBox.shrink();
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SectionHeader(
              title: 'Recommended for You',
              subtitle: 'Picked from what you read and save',
              icon: Icons.auto_awesome_rounded,
              trailing: IconButton(
                tooltip: 'Shuffle picks',
                icon: const Icon(Icons.refresh_rounded),
                onPressed: () =>
                    ref.read(recommendationsProvider.notifier).refresh(),
              ),
            ),
            _RecommendationPager(items: list),
          ],
        );
      },
    );
  }
}

class _RecommendationPager extends StatefulWidget {
  const _RecommendationPager({required this.items});

  final List<Recommendation> items;

  @override
  State<_RecommendationPager> createState() => _RecommendationPagerState();
}

class _RecommendationPagerState extends State<_RecommendationPager> {
  final PageController _controller = PageController(viewportFraction: 0.9);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 232,
      child: PageView.builder(
        controller: _controller,
        padEnds: false,
        itemCount: widget.items.length,
        itemBuilder: (context, i) => Padding(
          padding: EdgeInsets.only(left: i == 0 ? 20 : 6, right: 6),
          child: _RecommendationCard(rec: widget.items[i]),
        ),
      ),
    );
  }
}

class _RecommendationCard extends StatelessWidget {
  const _RecommendationCard({required this.rec});

  final Recommendation rec;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final manga = rec.manga;
    final summary = (manga.summary ?? '').trim();
    return PressScale(
      onTap: () => AppRoutes.openManga(context, manga),
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: scheme.surfaceContainerLow,
          borderRadius: BorderRadius.circular(28),
          border: Border.all(
              color: scheme.outlineVariant.withValues(alpha: 0.5)),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(
              width: 108,
              child: MangaCoverImage(manga: manga, borderRadius: 20),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                    decoration: BoxDecoration(
                      color: scheme.primaryContainer,
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Text(
                      rec.reason,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: scheme.onPrimaryContainer,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    manga.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w800,
                      height: 1.15,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Expanded(
                    child: Text(
                      summary.isEmpty
                          ? 'Tap to read the synopsis and start the first chapter.'
                          : summary,
                      maxLines: 4,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                        height: 1.35,
                      ),
                    ),
                  ),
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      if ((manga.rating ?? 0) > 0) ...[
                        const Icon(Icons.star_rounded,
                            size: 16, color: Colors.amber),
                        const SizedBox(width: 3),
                        Text(
                          manga.rating!.toStringAsFixed(1),
                          style: theme.textTheme.labelMedium
                              ?.copyWith(fontWeight: FontWeight.w700),
                        ),
                        const SizedBox(width: 10),
                      ],
                      if (manga.genres.isNotEmpty)
                        Expanded(
                          child: Text(
                            manga.genres.take(2).join(' · '),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.labelSmall
                                ?.copyWith(color: scheme.onSurfaceVariant),
                          ),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Rows & grid
// ---------------------------------------------------------------------------

class _MangaRowSection extends StatelessWidget {
  const _MangaRowSection({
    required this.title,
    required this.icon,
    required this.mangaList,
    this.subtitle,
    this.ranked = false,
    this.onSeeAll,
  });

  final String title;
  final String? subtitle;
  final IconData icon;
  final List<Manga> mangaList;
  final bool ranked;
  final VoidCallback? onSeeAll;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SectionHeader(
          title: title,
          subtitle: subtitle,
          icon: icon,
          onSeeAll: onSeeAll,
        ),
        SizedBox(
          height: 262,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 20),
            itemCount: mangaList.length,
            separatorBuilder: (_, __) => const SizedBox(width: 16),
            itemBuilder: (context, index) {
              final manga = mangaList[index];
              return SizedBox(
                width: 142,
                child: MangaCard(
                  manga: manga,
                  rank: ranked ? index + 1 : null,
                  heroTag: 'home-$title-${manga.url}',
                  onTap: () => AppRoutes.openManga(context, manga,
                      heroTag: 'home-$title-${manga.url}'),
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}

class _LatestGridSection extends ConsumerWidget {
  const _LatestGridSection({required this.mangaList, this.onSeeAll});

  final List<Manga> mangaList;
  final VoidCallback? onSeeAll;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final columns = _columnsFor(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SectionHeader(
          title: 'Latest Updates',
          subtitle: 'Freshly released chapters',
          icon: Icons.new_releases_rounded,
          onSeeAll: onSeeAll,
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: columns,
              mainAxisSpacing: 22,
              crossAxisSpacing: 16,
              childAspectRatio: 0.5,
            ),
            itemCount: mangaList.length,
            itemBuilder: (context, index) {
              final manga = mangaList[index];
              return FadeSlideIn(
                delay: Duration(milliseconds: 45 * (index % 9)),
                child: MangaCard(
                  manga: manga,
                  onTap: () => AppRoutes.openManga(context, manga),
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  int _columnsFor(BuildContext context) {
    final width = MediaQuery.of(context).size.width;
    if (width >= 900) return 6;
    if (width >= 600) return 4;
    return 3;
  }
}
