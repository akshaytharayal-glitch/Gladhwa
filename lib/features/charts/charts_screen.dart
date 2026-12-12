import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/anilist/anilist_api.dart';
import '../../core/reminders/reminder_provider.dart';
import '../../core/widgets/animated_in.dart';
import '../../core/widgets/loaders.dart';
import 'ani_actions.dart';
import 'ani_widgets.dart';
import 'charts_providers.dart';

const _chartTabs = <({ChartKind kind, String label, IconData icon})>[
  (kind: ChartKind.trending, label: 'Trending', icon: Icons.local_fire_department_rounded),
  (kind: ChartKind.popular, label: 'Popular', icon: Icons.trending_up_rounded),
  (kind: ChartKind.topRated, label: 'Top rated', icon: Icons.star_rounded),
  (kind: ChartKind.upcoming, label: 'Upcoming', icon: Icons.rocket_launch_rounded),
];

const _countries = <({String code, String label})>[
  (code: 'KR', label: 'Manhwa'),
  (code: 'CN', label: 'Manhua'),
  (code: 'JP', label: 'Manga'),
];

class ChartsScreen extends ConsumerStatefulWidget {
  const ChartsScreen({super.key});

  @override
  ConsumerState<ChartsScreen> createState() => _ChartsScreenState();
}

class _ChartsScreenState extends ConsumerState<ChartsScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabs;
  final TextEditingController _search = TextEditingController();
  bool _searching = false;
  String _query = '';

  @override
  void initState() {
    super.initState();
    _tabs = TabController(
      length: _chartTabs.length,
      vsync: this,
      initialIndex: ref.read(chartsTabProvider).clamp(0, _chartTabs.length - 1),
    );
    _tabs.addListener(() {
      if (!_tabs.indexIsChanging) {
        ref.read(chartsTabProvider.notifier).state = _tabs.index;
      }
    });
  }

  @override
  void dispose() {
    _tabs.dispose();
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final country = ref.watch(chartCountryProvider);

    ref.listen<int>(chartsTabProvider, (prev, next) {
      if (next != _tabs.index && next >= 0 && next < _chartTabs.length) {
        _tabs.animateTo(next);
      }
    });

    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 12, 0),
              child: Row(
                children: [
                  Expanded(
                    child: AnimatedSwitcher(
                      duration: const Duration(milliseconds: 220),
                      child: _searching
                          ? TextField(
                              key: const ValueKey('search'),
                              controller: _search,
                              autofocus: true,
                              textInputAction: TextInputAction.search,
                              onSubmitted: (v) =>
                                  setState(() => _query = v.trim()),
                              decoration: InputDecoration(
                                hintText: 'Search manhwa, manhua, manga...',
                                filled: true,
                                fillColor: scheme.surfaceContainerHigh,
                                border: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(20),
                                  borderSide: BorderSide.none,
                                ),
                                contentPadding: const EdgeInsets.symmetric(
                                    horizontal: 16, vertical: 12),
                              ),
                            )
                          : Column(
                              key: const ValueKey('title'),
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Charts',
                                  style: theme.textTheme.headlineMedium
                                      ?.copyWith(
                                    fontWeight: FontWeight.w900,
                                    letterSpacing: -0.5,
                                  ),
                                ),
                                Text(
                                  'Ratings and rankings from the AniList community',
                                  style: theme.textTheme.bodySmall?.copyWith(
                                      color: scheme.onSurfaceVariant),
                                ),
                              ],
                            ),
                    ),
                  ),
                  IconButton.filledTonal(
                    tooltip: _searching ? 'Close search' : 'Search',
                    icon: Icon(
                        _searching ? Icons.close_rounded : Icons.search_rounded),
                    onPressed: () => setState(() {
                      _searching = !_searching;
                      if (!_searching) {
                        _query = '';
                        _search.clear();
                      }
                    }),
                  ),
                ],
              ),
            ),
            if (_searching)
              Expanded(child: _SearchResults(query: _query))
            else ...[
              const SizedBox(height: 14),
              SizedBox(
                height: 40,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  children: [
                    for (final c in _countries)
                      Padding(
                        padding: const EdgeInsets.only(right: 10),
                        child: ChoiceChip(
                          label: Text(c.label),
                          selected: country == c.code,
                          onSelected: (_) => ref
                              .read(chartCountryProvider.notifier)
                              .state = c.code,
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 6),
              TabBar(
                controller: _tabs,
                isScrollable: true,
                tabAlignment: TabAlignment.start,
                dividerColor: Colors.transparent,
                indicatorSize: TabBarIndicatorSize.label,
                labelStyle: const TextStyle(fontWeight: FontWeight.w800),
                tabs: [
                  for (final t in _chartTabs)
                    Tab(
                      height: 46,
                      child: Row(
                        children: [
                          Icon(t.icon, size: 18),
                          const SizedBox(width: 6),
                          Text(t.label),
                        ],
                      ),
                    ),
                ],
              ),
              Expanded(
                child: TabBarView(
                  controller: _tabs,
                  children: [
                    for (final t in _chartTabs)
                      _ChartList(kind: t.kind, country: country),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _ChartList extends ConsumerWidget {
  const _ChartList({required this.kind, required this.country});

  final ChartKind kind;
  final String country;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final q = ChartQuery(kind, country);
    final data = ref.watch(chartProvider(q));
    return RefreshIndicator(
      onRefresh: () async {
        ref.invalidate(chartProvider(q));
        await ref.read(chartProvider(q).future).catchError((_) => <AniMedia>[]);
      },
      child: data.when(
        loading: () => ListView(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
          children: [
            for (var i = 0; i < 4; i++)
              const Padding(
                padding: EdgeInsets.only(bottom: 16),
                child: SkeletonBox(
                    width: double.infinity, height: 210, borderRadius: 28),
              ),
          ],
        ),
        error: (e, _) => ListView(
          children: [
            SizedBox(
              height: 420,
              child: EmptyState(
                icon: Icons.cloud_off_rounded,
                title: 'Could not load the chart',
                message: 'Check your connection and pull down to retry.',
                actionLabel: 'Retry',
                onAction: () => ref.invalidate(chartProvider(q)),
              ),
            ),
          ],
        ),
        data: (list) {
          if (list.isEmpty) {
            return ListView(children: const [
              SizedBox(
                height: 420,
                child: EmptyState(
                  icon: Icons.inbox_rounded,
                  title: 'Nothing here yet',
                  message: 'No series match this chart right now.',
                ),
              ),
            ]);
          }
          return ListView.builder(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
            itemCount: list.length,
            itemBuilder: (context, i) => FadeSlideIn(
              key: ValueKey('${kind.name}-$country-${list[i].id}'),
              delay: Duration(milliseconds: 45 * (i < 8 ? i : 8)),
              child: ChartCard(media: list[i], rank: i + 1, kind: kind),
            ),
          );
        },
      ),
    );
  }
}

class _SearchResults extends ConsumerWidget {
  const _SearchResults({required this.query});

  final String query;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (query.length < 2) {
      return const EmptyState(
        icon: Icons.manage_search_rounded,
        title: 'Search every series',
        message: 'Find any manhwa, manhua or manga with its poster, score and release status.',
      );
    }
    final data = ref.watch(aniSearchProvider(query));
    return data.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, _) => EmptyState(
        icon: Icons.cloud_off_rounded,
        title: 'Search failed',
        message: 'Check your connection and try again.',
        actionLabel: 'Retry',
        onAction: () => ref.invalidate(aniSearchProvider(query)),
      ),
      data: (list) {
        if (list.isEmpty) {
          return const EmptyState(
            icon: Icons.search_off_rounded,
            title: 'No results',
            message: 'Try another spelling or title.',
          );
        }
        return ListView.builder(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
          itemCount: list.length,
          itemBuilder: (context, i) => FadeSlideIn(
            delay: Duration(milliseconds: 40 * (i < 8 ? i : 8)),
            child: ChartCard(media: list[i], kind: ChartKind.popular),
          ),
        );
      },
    );
  }
}

/// Big, tappable poster card used in every chart.
class ChartCard extends ConsumerWidget {
  const ChartCard({super.key, required this.media, this.rank, required this.kind});

  final AniMedia media;
  final int? rank;
  final ChartKind kind;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final tint = parseHexColor(media.coverColor) ?? scheme.primary;
    final reminded = ref.watch(remindersProvider).hasUpcoming(media.id);
    final upcoming = media.isUpcoming;

    return Padding(
      padding: const EdgeInsets.only(bottom: 18),
      child: PressScale(
        onTap: () => showAniDetail(context, media),
        onLongPress: () => showAniQuickActions(context, ref, media),
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(30),
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                Color.alphaBlend(tint.withValues(alpha: 0.22), scheme.surfaceContainerLow),
                scheme.surfaceContainerLow,
              ],
            ),
            border: Border.all(color: tint.withValues(alpha: 0.25)),
          ),
          padding: const EdgeInsets.all(14),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: 126,
                height: 186,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(22),
                    boxShadow: [
                      BoxShadow(
                        color: tint.withValues(alpha: 0.45),
                        blurRadius: 20,
                        offset: const Offset(0, 10),
                      ),
                    ],
                  ),
                  child: Stack(
                    children: [
                      Positioned.fill(
                        child: AniPoster(media: media, borderRadius: 22),
                      ),
                      if (rank != null)
                        Positioned(
                          top: 8,
                          left: 8,
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 9, vertical: 4),
                            decoration: BoxDecoration(
                              color: rank! <= 3
                                  ? const Color(0xFFFFB300)
                                  : Colors.black.withValues(alpha: 0.6),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Text(
                              '#$rank',
                              style: TextStyle(
                                color: rank! <= 3 ? Colors.black : Colors.white,
                                fontWeight: FontWeight.w900,
                                fontSize: 13,
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: SizedBox(
                  height: 186,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        media.title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w900,
                          height: 1.15,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          ScoreRing(score: media.score10, size: 40),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  upcoming
                                      ? '${formatCount(media.popularity)} waiting'
                                      : '${formatCount(media.popularity)} readers',
                                  style: theme.textTheme.labelLarge
                                      ?.copyWith(fontWeight: FontWeight.w800),
                                ),
                                Text(
                                  upcoming
                                      ? (media.releaseLabel != null
                                          ? 'Expected ${media.releaseLabel}'
                                          : 'Release date TBA')
                                      : media.statusLabel,
                                  style: theme.textTheme.labelSmall?.copyWith(
                                      color: scheme.onSurfaceVariant),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Expanded(
                        child: Text(
                          media.description ?? 'No synopsis yet.',
                          maxLines: 4,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: scheme.onSurfaceVariant,
                            height: 1.35,
                          ),
                        ),
                      ),
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              media.genres.take(3).join(' · '),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: tint == scheme.primary
                                    ? scheme.primary
                                    : Color.lerp(tint, scheme.onSurface, 0.35),
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                          if (upcoming)
                            IconButton.filledTonal(
                              tooltip: reminded
                                  ? 'Remove reminder'
                                  : 'Remind me when it releases',
                              visualDensity: VisualDensity.compact,
                              icon: Icon(reminded
                                  ? Icons.notifications_active_rounded
                                  : Icons.notifications_none_rounded),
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
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
