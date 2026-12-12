import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/anilist/anilist_api.dart';
import '../../core/providers/settings_provider.dart';
import '../../core/reminders/reminder_provider.dart';
import '../../core/router/app_routes.dart';
import '../../core/widgets/animated_in.dart';
import '../../core/widgets/loaders.dart';
import '../../core/widgets/manga_card.dart';
import '../../core/widgets/manga_cover_image.dart';
import '../../models/manga.dart';
import '../browse/browse_screen.dart';
import '../charts/ani_actions.dart';
import '../charts/ani_widgets.dart';
import '../charts/charts_providers.dart';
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
    final country = ref.read(chartCountryProvider);
    for (final k in ChartKind.values) {
      ref.invalidate(chartProvider(ChartQuery(k, country)));
    }
    unawaited(ref.read(recommendationsProvider.notifier).refresh());
    await ref.read(homeDataProvider.notifier).refresh();
  }

  @override
  Widget build(BuildContext context) {
    final home = ref.watch(homeDataProvider);
    final sections = ref.watch(settingsProvider).homeSections;
    final country = ref.watch(chartCountryProvider);
    final aniTrending =
        ref.watch(chartProvider(ChartQuery(ChartKind.trending, country)));
    final aniHasData = (aniTrending.valueOrNull ?? const []).isNotEmpty;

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
                  tooltip: 'Search',
                  icon: const Icon(Icons.search_rounded),
                  onPressed: () =>
                      ref.read(shellIndexProvider.notifier).state = 3,
                ),
                const SizedBox(width: 8),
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
              error: (e, _) => aniHasData
                  ? SliverToBoxAdapter(child: _aniOnly(context, sections))
                  : SliverFillRemaining(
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
                children.add(_HeroSection(fallback: heroSource.take(6).toList()));
                children.add(const _QuickLinks());
                if (sections.contains('continueReading')) {
                  children.add(const _ContinueReadingSection());
                }
                children.addAll(_aniSections(sections));
                if (sections.contains('recommended')) {
                  children.add(const _RecommendedSection());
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
                    title: 'Read Right Now',
                    subtitle: 'Popular on your active source',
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
                if (heroSource.isEmpty && data.latest.isEmpty && !aniHasData) {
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
                      delay: Duration(milliseconds: 70 * (i < 8 ? i : 8)),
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

  /// Sections that come from AniList (posters + community scores).
  List<Widget> _aniSections(List<String> sections) {
    return [
      if (sections.contains('trending'))
        const _AniRowSection(
          kind: ChartKind.trending,
          title: 'Top 10 Today',
          subtitle: 'What everyone is reading right now',
          icon: Icons.local_fire_department_rounded,
          ranked: true,
          limit: 10,
        ),
      if (sections.contains('anticipated')) const _AnticipatedSection(),
      if (sections.contains('topRated'))
        const _AniRowSection(
          kind: ChartKind.topRated,
          title: 'Top Rated',
          subtitle: 'Highest community scores',
          icon: Icons.star_rounded,
          limit: 12,
        ),
    ];
  }

  Widget _aniOnly(BuildContext context, List<String> sections) {
    return Column(children: [
      const _HeroSection(fallback: []),
      const _QuickLinks(),
      ..._aniSections(sections),
    ]);
  }

  void _openBrowse(BuildContext context, SortOrder order) {
    Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => BrowseScreen(initialSort: order)),
    );
  }
}

void _openChart(WidgetRef ref, ChartKind kind) {
  ref.read(chartsTabProvider.notifier).state = kind.index;
  ref.read(shellIndexProvider.notifier).state = 1;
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
      child: SkeletonBox(width: double.infinity, height: 440, borderRadius: 32),
    );
  }
}

class _HeroItem {
  const _HeroItem({
    required this.title,
    required this.image,
    required this.onTap,
    this.score,
    this.tags = const [],
    this.blurb,
    this.onLongPress,
  });

  final String title;
  final Widget image;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;
  final double? score;
  final List<String> tags;
  final String? blurb;
}

class _HeroSection extends ConsumerWidget {
  const _HeroSection({required this.fallback});

  final List<Manga> fallback;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final country = ref.watch(chartCountryProvider);
    final ani = ref
        .watch(chartProvider(ChartQuery(ChartKind.trending, country)))
        .valueOrNull;
    final List<_HeroItem> items;
    if (ani != null && ani.length >= 3) {
      items = [
        for (final m in ani.take(6))
          _HeroItem(
            title: m.title,
            image: AniPoster(media: m, borderRadius: 0),
            score: m.score10,
            tags: m.genres.take(3).toList(),
            blurb: m.description,
            onTap: () => showAniDetail(context, m),
            onLongPress: () => showAniQuickActions(context, ref, m),
          ),
      ];
    } else {
      items = [
        for (final m in fallback)
          _HeroItem(
            title: m.title,
            image: MangaCoverImage(manga: m, borderRadius: 0),
            score: (m.rating ?? 0) > 0 ? m.rating : null,
            tags: m.genres.take(3).toList(),
            blurb: m.summary,
            onTap: () => AppRoutes.openManga(context, m),
          ),
      ];
    }
    if (items.isEmpty) return const SizedBox.shrink();
    return _HeroCarousel(items: items);
  }
}

class _HeroCarousel extends StatefulWidget {
  const _HeroCarousel({required this.items});

  final List<_HeroItem> items;

  @override
  State<_HeroCarousel> createState() => _HeroCarouselState();
}

class _HeroCarouselState extends State<_HeroCarousel> {
  late final PageController _controller;
  Timer? _timer;
  double _page = 0;
  int _index = 0;
  bool _touching = false;

  @override
  void initState() {
    super.initState();
    _controller = PageController(viewportFraction: 0.84);
    _controller.addListener(() {
      final p = _controller.page ?? 0;
      if (p != _page && mounted) setState(() => _page = p);
    });
    _timer = Timer.periodic(const Duration(seconds: 6), (_) {
      if (!mounted || _touching || !_controller.hasClients) return;
      if (widget.items.length < 2) return;
      final next = (_index + 1) % widget.items.length;
      _controller.animateToPage(
        next,
        duration: const Duration(milliseconds: 700),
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
          height: 468,
          child: Listener(
            onPointerDown: (_) => _touching = true,
            onPointerUp: (_) => _touching = false,
            onPointerCancel: (_) => _touching = false,
            child: PageView.builder(
              controller: _controller,
              itemCount: widget.items.length,
              onPageChanged: (i) => _index = i,
              itemBuilder: (context, i) {
                final signed = _page - i;
                final delta = signed.abs().clamp(0.0, 1.0);
                return Transform.scale(
                  scale: 1 - 0.08 * delta,
                  child: Opacity(
                    opacity: 1 - 0.4 * delta,
                    child: _HeroSlide(
                      item: widget.items[i],
                      parallax: signed,
                      position: '${i + 1}/${widget.items.length}',
                    ),
                  ),
                );
              },
            ),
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
                width: (_page.round() == i) ? 24 : 6,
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
  const _HeroSlide({
    required this.item,
    required this.parallax,
    required this.position,
  });

  final _HeroItem item;
  final double parallax;
  final String position;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
      child: PressScale(
        onTap: item.onTap,
        onLongPress: item.onLongPress,
        child: DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(32),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.3),
                blurRadius: 26,
                offset: const Offset(0, 12),
              ),
            ],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(32),
            child: Stack(
              fit: StackFit.expand,
              children: [
                // Poster slides slightly against the swipe (parallax).
                Transform.translate(
                  offset: Offset(parallax * -36, 0),
                  child: Transform.scale(scale: 1.18, child: item.image),
                ),
                const DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      stops: [0.3, 1],
                      colors: [Colors.transparent, Color(0xF2000000)],
                    ),
                  ),
                ),
                Positioned(
                  top: 16,
                  left: 16,
                  right: 16,
                  child: Row(
                    children: [
                      const _GlassChip(
                        icon: Icons.local_fire_department_rounded,
                        label: 'Trending',
                      ),
                      const Spacer(),
                      _GlassChip(icon: Icons.layers_rounded, label: position),
                    ],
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
                          if (item.score != null) ...[
                            _GlassChip(
                              icon: Icons.star_rounded,
                              label: item.score!.toStringAsFixed(1),
                            ),
                            const SizedBox(width: 8),
                          ],
                          for (final t in item.tags.take(2)) ...[
                            _GlassChip(icon: Icons.sell_rounded, label: t),
                            const SizedBox(width: 8),
                          ],
                        ],
                      ),
                      const SizedBox(height: 12),
                      Text(
                        item.title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.headlineSmall?.copyWith(
                          color: Colors.white,
                          fontWeight: FontWeight.w900,
                          height: 1.1,
                          letterSpacing: -0.4,
                        ),
                      ),
                      if (item.blurb != null && item.blurb!.isNotEmpty) ...[
                        const SizedBox(height: 8),
                        Text(
                          item.blurb!,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: Colors.white70,
                            height: 1.35,
                          ),
                        ),
                      ],
                      const SizedBox(height: 16),
                      FilledButton.icon(
                        onPressed: item.onTap,
                        icon: const Icon(Icons.auto_stories_rounded, size: 18),
                        label: const Text('Explore'),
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
// Quick links
// ---------------------------------------------------------------------------

class _QuickLinks extends ConsumerWidget {
  const _QuickLinks();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    final tiles = <({IconData icon, String label, VoidCallback onTap, Color color})>[
      (
        icon: Icons.local_fire_department_rounded,
        label: 'Trending',
        color: const Color(0xFFFF7043),
        onTap: () => _openChart(ref, ChartKind.trending),
      ),
      (
        icon: Icons.trending_up_rounded,
        label: 'Popular',
        color: const Color(0xFF8E44E0),
        onTap: () => _openChart(ref, ChartKind.popular),
      ),
      (
        icon: Icons.star_rounded,
        label: 'Top rated',
        color: const Color(0xFFFFB300),
        onTap: () => _openChart(ref, ChartKind.topRated),
      ),
      (
        icon: Icons.rocket_launch_rounded,
        label: 'Upcoming',
        color: const Color(0xFF26A69A),
        onTap: () => _openChart(ref, ChartKind.upcoming),
      ),
      (
        icon: Icons.category_rounded,
        label: 'Genres',
        color: const Color(0xFF42A5F5),
        onTap: () => ref.read(shellIndexProvider.notifier).state = 2,
      ),
    ];
    return Padding(
      padding: const EdgeInsets.only(top: 18),
      child: SizedBox(
        height: 96,
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 20),
          itemCount: tiles.length,
          separatorBuilder: (_, __) => const SizedBox(width: 14),
          itemBuilder: (context, i) {
            final t = tiles[i];
            return PressScale(
              onTap: t.onTap,
              child: Container(
                width: 88,
                decoration: BoxDecoration(
                  color: scheme.surfaceContainerLow,
                  borderRadius: BorderRadius.circular(24),
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: [t.color, t.color.withValues(alpha: 0.65)],
                        ),
                      ),
                      child: Icon(t.icon, color: Colors.white, size: 24),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      t.label,
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// AniList rows (big posters + community scores)
// ---------------------------------------------------------------------------

class _AniRowSection extends ConsumerWidget {
  const _AniRowSection({
    required this.kind,
    required this.title,
    required this.icon,
    this.subtitle,
    this.ranked = false,
    this.limit = 12,
  });

  final ChartKind kind;
  final String title;
  final String? subtitle;
  final IconData icon;
  final bool ranked;
  final int limit;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final country = ref.watch(chartCountryProvider);
    final data = ref.watch(chartProvider(ChartQuery(kind, country)));
    return data.when(
      loading: () => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SectionHeader(title: title, subtitle: subtitle, icon: icon),
          const MangaRowSkeleton(itemCount: 4),
        ],
      ),
      error: (_, __) => const SizedBox.shrink(),
      data: (list) {
        if (list.isEmpty) return const SizedBox.shrink();
        final shown = list.take(limit).toList();
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SectionHeader(
              title: title,
              subtitle: subtitle,
              icon: icon,
              onSeeAll: () => _openChart(ref, kind),
            ),
            SizedBox(
              height: ranked ? 318 : 292,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 20),
                itemCount: shown.length,
                separatorBuilder: (_, __) => const SizedBox(width: 18),
                itemBuilder: (context, i) => AniPosterTile(
                  media: shown[i],
                  rank: ranked ? i + 1 : null,
                  width: ranked ? 176 : 152,
                  onTap: () => showAniDetail(context, shown[i]),
                  onLongPress: () => showAniQuickActions(context, ref, shown[i]),
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

class _AnticipatedSection extends ConsumerWidget {
  const _AnticipatedSection();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final country = ref.watch(chartCountryProvider);
    final data =
        ref.watch(chartProvider(ChartQuery(ChartKind.upcoming, country)));
    return data.when(
      loading: () => const SizedBox.shrink(),
      error: (_, __) => const SizedBox.shrink(),
      data: (list) {
        if (list.isEmpty) return const SizedBox.shrink();
        final shown = list.take(10).toList();
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SectionHeader(
              title: 'Most Anticipated',
              subtitle: 'Upcoming series most likely to hit',
              icon: Icons.rocket_launch_rounded,
              onSeeAll: () => _openChart(ref, ChartKind.upcoming),
            ),
            SizedBox(
              height: 196,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 20),
                itemCount: shown.length,
                separatorBuilder: (_, __) => const SizedBox(width: 16),
                itemBuilder: (context, i) => _UpcomingCard(media: shown[i]),
              ),
            ),
          ],
        );
      },
    );
  }
}

class _UpcomingCard extends ConsumerWidget {
  const _UpcomingCard({required this.media});

  final AniMedia media;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final tint = parseHexColor(media.coverColor) ?? scheme.primary;
    final reminded = ref.watch(remindersProvider).hasUpcoming(media.id);
    return SizedBox(
      width: 326,
      child: PressScale(
        onTap: () => showAniDetail(context, media),
        onLongPress: () => showAniQuickActions(context, ref, media),
        child: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(28),
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                Color.alphaBlend(
                    tint.withValues(alpha: 0.3), scheme.surfaceContainerLow),
                scheme.surfaceContainerLow,
              ],
            ),
            border: Border.all(color: tint.withValues(alpha: 0.3)),
          ),
          child: Row(
            children: [
              AniPoster(media: media, borderRadius: 20, width: 108, height: double.infinity),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      media.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w900,
                        height: 1.15,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        Icon(Icons.event_rounded, size: 14, color: scheme.primary),
                        const SizedBox(width: 4),
                        Expanded(
                          child: Text(
                            media.releaseLabel ?? 'Date TBA',
                            style: theme.textTheme.labelMedium
                                ?.copyWith(fontWeight: FontWeight.w700),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Row(
                      children: [
                        const Icon(Icons.local_fire_department_rounded,
                            size: 14, color: Color(0xFFFF7043)),
                        const SizedBox(width: 4),
                        Text(
                          '${formatCount(media.popularity)} waiting',
                          style: theme.textTheme.labelMedium
                              ?.copyWith(fontWeight: FontWeight.w700),
                        ),
                      ],
                    ),
                    const Spacer(),
                    FilledButton.tonalIcon(
                      onPressed: () async {
                        final on = await ref
                            .read(remindersProvider.notifier)
                            .toggleUpcoming(media);
                        if (context.mounted) {
                          ScaffoldMessenger.of(context)
                            ..hideCurrentSnackBar()
                            ..showSnackBar(SnackBar(
                              content: Text(on
                                  ? 'We will notify you when "${media.title}" releases'
                                  : 'Reminder removed'),
                            ));
                        }
                      },
                      icon: Icon(
                        reminded
                            ? Icons.notifications_active_rounded
                            : Icons.notifications_none_rounded,
                        size: 18,
                      ),
                      label: Text(reminded ? 'Reminder on' : 'Remind me'),
                      style: FilledButton.styleFrom(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 12, vertical: 8),
                        minimumSize: const Size(0, 38),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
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
