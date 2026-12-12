import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/anilist/anilist_api.dart';
import '../../core/providers/app_providers.dart';
import '../../core/reminders/reminder_provider.dart';
import '../../core/router/app_routes.dart';
import '../../core/sources/manga_source.dart';
import '../../core/sources/source_registry.dart';
import '../../models/manga.dart';
import 'ani_widgets.dart';

/// Looks the AniList series up on the reading sources (active one first) and
/// opens it. Tells the user if none of the sources carry it.
Future<void> findAndOpen(
  BuildContext context,
  WidgetRef ref,
  AniMedia media,
) async {
  final messenger = ScaffoldMessenger.of(context);
  messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(
      content: Text('Looking for "${media.title}" on your sources...'),
      duration: const Duration(seconds: 20),
    ));

  final active = ref.read(activeSourceProvider);
  final hideAdult = !active.adultCatalog;
  final order = <MangaSource>[
    active,
    ...availableSources.where(
      (s) => s.id != active.id && !(hideAdult && s.adultCatalog),
    ),
  ].take(5).toList();

  final queries = <String>{media.title, if (media.romaji != null) media.romaji!};
  Manga? found;
  for (final source in order) {
    for (final q in queries) {
      try {
        final results = await source.search(q).timeout(const Duration(seconds: 15));
        var best = 0.0;
        Manga? pick;
        for (final m in results) {
          final s = AniListApi.titleMatch(m.title, media.allTitles);
          if (s > best) {
            best = s;
            pick = m;
          }
        }
        if (pick != null && best >= 0.82) {
          found = pick;
          break;
        }
      } catch (_) {
        // try the next query / source
      }
    }
    if (found != null) break;
  }

  messenger.hideCurrentSnackBar();
  if (!context.mounted) return;
  if (found == null) {
    messenger.showSnackBar(SnackBar(
      content: Text(
        '"${media.title}" is not on your sources yet. Try the Search tab or switch source.',
      ),
    ));
    return;
  }
  final target = found.coverUrl == null
      ? found.copyWith(coverUrl: media.cover)
      : found;
  await AppRoutes.openManga(context, target);
}

/// Long-press menu for an AniList series.
Future<void> showAniQuickActions(
  BuildContext context,
  WidgetRef ref,
  AniMedia media,
) async {
  HapticFeedback.mediumImpact();
  await showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    builder: (sheetContext) {
      return Consumer(
        builder: (context, ref, _) {
          final reminded = ref.watch(remindersProvider).hasUpcoming(media.id);
          return SafeArea(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                ListTile(
                  leading: SizedBox(
                    width: 40,
                    height: 56,
                    child: AniPoster(media: media, borderRadius: 8),
                  ),
                  title: Text(media.title,
                      maxLines: 2, overflow: TextOverflow.ellipsis),
                  subtitle: Text(media.statusLabel),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.auto_stories_rounded),
                  title: const Text('Find & read'),
                  onTap: () {
                    Navigator.of(sheetContext).pop();
                    findAndOpen(context, ref, media);
                  },
                ),
                if (media.isUpcoming)
                  ListTile(
                    leading: Icon(reminded
                        ? Icons.notifications_active_rounded
                        : Icons.notifications_none_rounded),
                    title: Text(reminded
                        ? 'Remove release reminder'
                        : 'Remind me when it releases'),
                    onTap: () async {
                      Navigator.of(sheetContext).pop();
                      final on = await ref
                          .read(remindersProvider.notifier)
                          .toggleUpcoming(media);
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                          content: Text(on
                              ? 'We will notify you when "${media.title}" releases'
                              : 'Reminder removed'),
                        ));
                      }
                    },
                  ),
                if (media.siteUrl != null)
                  ListTile(
                    leading: const Icon(Icons.open_in_new_rounded),
                    title: const Text('View on AniList'),
                    onTap: () {
                      Navigator.of(sheetContext).pop();
                      launchUrl(Uri.parse(media.siteUrl!),
                          mode: LaunchMode.externalApplication);
                    },
                  ),
                ListTile(
                  leading: const Icon(Icons.copy_rounded),
                  title: const Text('Copy title'),
                  onTap: () {
                    Clipboard.setData(ClipboardData(text: media.title));
                    Navigator.of(sheetContext).pop();
                  },
                ),
              ],
            ),
          );
        },
      );
    },
  );
}

/// Full-screen style detail sheet for an AniList series.
Future<void> showAniDetail(
  BuildContext context,
  AniMedia media,
) {
  HapticFeedback.selectionClick();
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    backgroundColor: Theme.of(context).colorScheme.surface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(32)),
    ),
    builder: (_) => DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.86,
      minChildSize: 0.5,
      maxChildSize: 0.96,
      builder: (context, controller) =>
          _AniDetailBody(media: media, controller: controller),
    ),
  );
}

class _AniDetailBody extends ConsumerStatefulWidget {
  const _AniDetailBody({required this.media, required this.controller});

  final AniMedia media;
  final ScrollController controller;

  @override
  ConsumerState<_AniDetailBody> createState() => _AniDetailBodyState();
}

class _AniDetailBodyState extends ConsumerState<_AniDetailBody> {
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    final m = widget.media;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final reminded = ref.watch(remindersProvider).hasUpcoming(m.id);
    return ListView(
      controller: widget.controller,
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 32),
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(24),
                boxShadow: [
                  BoxShadow(
                    color: (parseHexColor(m.coverColor) ?? Colors.black)
                        .withValues(alpha: 0.4),
                    blurRadius: 24,
                    offset: const Offset(0, 10),
                  ),
                ],
              ),
              child: AniPoster(
                media: m,
                borderRadius: 24,
                width: 140,
                height: 204,
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    m.title,
                    style: theme.textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.w900,
                      height: 1.15,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      ScoreRing(score: m.score10, size: 54),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          m.score10 == null
                              ? 'Not enough votes for a score yet'
                              : 'AniList community score',
                          style: theme.textTheme.bodySmall
                              ?.copyWith(color: scheme.onSurfaceVariant),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      _Chip(icon: Icons.circle, label: m.statusLabel),
                      if (m.releaseLabel != null)
                        _Chip(
                          icon: Icons.event_rounded,
                          label: m.releaseLabel!,
                        ),
                      if (m.chapters != null)
                        _Chip(
                          icon: Icons.menu_book_rounded,
                          label: '${m.chapters} ch',
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 20),
        Row(
          children: [
            _Stat(
              icon: Icons.groups_rounded,
              value: formatCount(m.popularity),
              label: m.isUpcoming ? 'waiting' : 'readers',
            ),
            _Stat(
              icon: Icons.favorite_rounded,
              value: formatCount(m.favourites),
              label: 'favourites',
            ),
            if (m.trending > 0)
              _Stat(
                icon: Icons.local_fire_department_rounded,
                value: formatCount(m.trending),
                label: 'buzz',
              ),
          ],
        ),
        if (m.genres.isNotEmpty) ...[
          const SizedBox(height: 18),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final g in m.genres)
                Chip(
                  label: Text(g),
                  visualDensity: VisualDensity.compact,
                  side: BorderSide.none,
                  backgroundColor: scheme.secondaryContainer,
                ),
            ],
          ),
        ],
        if (m.description != null) ...[
          const SizedBox(height: 18),
          AnimatedSize(
            duration: const Duration(milliseconds: 250),
            curve: Curves.easeOut,
            alignment: Alignment.topCenter,
            child: Text(
              m.description!,
              maxLines: _expanded ? null : 6,
              overflow: _expanded ? null : TextOverflow.ellipsis,
              style: theme.textTheme.bodyMedium?.copyWith(height: 1.5),
            ),
          ),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton(
              onPressed: () => setState(() => _expanded = !_expanded),
              child: Text(_expanded ? 'Show less' : 'Read more'),
            ),
          ),
        ],
        const SizedBox(height: 12),
        FilledButton.icon(
          onPressed: () {
            Navigator.of(context).pop();
            findAndOpen(context, ref, m);
          },
          icon: const Icon(Icons.auto_stories_rounded),
          label: Text(m.isUpcoming ? 'Check if it is available' : 'Find & read'),
        ),
        if (m.isUpcoming) ...[
          const SizedBox(height: 10),
          OutlinedButton.icon(
            onPressed: () async {
              final on =
                  await ref.read(remindersProvider.notifier).toggleUpcoming(m);
              if (context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                  content: Text(on
                      ? 'We will notify you when it releases'
                      : 'Reminder removed'),
                ));
              }
            },
            icon: Icon(reminded
                ? Icons.notifications_active_rounded
                : Icons.notifications_none_rounded),
            label: Text(reminded ? 'Reminder on' : 'Remind me when it releases'),
            style: OutlinedButton.styleFrom(
              minimumSize: const Size.fromHeight(48),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
              ),
            ),
          ),
        ],
      ],
    );
  }
}

class _Chip extends StatelessWidget {
  const _Chip({required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: scheme.primaryContainer,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 12, color: scheme.onPrimaryContainer),
          const SizedBox(width: 5),
          Text(
            label,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: scheme.onPrimaryContainer,
            ),
          ),
        ],
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat({required this.icon, required this.value, required this.label});

  final IconData icon;
  final String value;
  final String label;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Expanded(
      child: Container(
        margin: const EdgeInsets.only(right: 10),
        padding: const EdgeInsets.symmetric(vertical: 12),
        decoration: BoxDecoration(
          color: scheme.surfaceContainerLow,
          borderRadius: BorderRadius.circular(18),
        ),
        child: Column(
          children: [
            Icon(icon, size: 18, color: scheme.primary),
            const SizedBox(height: 4),
            Text(
              value,
              style: theme.textTheme.titleMedium
                  ?.copyWith(fontWeight: FontWeight.w800),
            ),
            Text(
              label,
              style: theme.textTheme.labelSmall
                  ?.copyWith(color: scheme.onSurfaceVariant),
            ),
          ],
        ),
      ),
    );
  }
}
