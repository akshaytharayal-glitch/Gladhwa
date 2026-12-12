import 'package:flutter/material.dart';

import '../../models/manga.dart';
import 'animated_in.dart';
import 'manga_cover_image.dart';
import 'quick_actions.dart';

/// Grid / list card for a manga used across the app.
class MangaCard extends StatelessWidget {
  const MangaCard({
    super.key,
    required this.manga,
    this.onTap,
    this.onLongPress,
    this.heroTag,
    this.showRating = true,
    this.unreadCount,
    this.downloaded = false,
    this.bookmarked = false,
    this.rank,
  });

  final Manga manga;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final String? heroTag;
  final bool showRating;
  final int? unreadCount;
  final bool downloaded;
  final bool bookmarked;

  /// When set, a large rank number is drawn over the cover (Top 10 style).
  final int? rank;

  static const double coverAspect = 0.68; // width/height

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final cover = heroTag != null
        ? Hero(tag: heroTag!, child: MangaCoverImage(manga: manga, borderRadius: 20))
        : MangaCoverImage(manga: manga, borderRadius: 20);
    return PressScale(
      onTap: onTap,
      onLongPress: onLongPress ?? () => showMangaQuickActions(context, manga),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(20),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.16),
                    blurRadius: 14,
                    offset: const Offset(0, 6),
                  ),
                ],
              ),
              child: Stack(
                children: [
                  Positioned.fill(child: cover),
                  // Soft bottom gradient so badges stay readable on any cover.
                  Positioned.fill(
                    child: IgnorePointer(
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(20),
                          gradient: LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            stops: const [0.6, 1],
                            colors: [
                              Colors.transparent,
                              Colors.black.withValues(alpha: 0.55),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                  if (manga.isAdult)
                    Positioned(
                      top: 8,
                      left: 8,
                      child: _Pill(
                        color: scheme.error,
                        child: Text(
                          '18+',
                          style: TextStyle(
                            color: scheme.onError,
                            fontSize: 10,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    ),
                  if ((unreadCount ?? 0) > 0)
                    Positioned(
                      top: 8,
                      right: 8,
                      child: _Pill(
                        color: scheme.primary,
                        child: Text(
                          unreadCount! > 99 ? '99+' : '$unreadCount',
                          style: TextStyle(
                            color: scheme.onPrimary,
                            fontSize: 10,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    ),
                  if (downloaded || bookmarked)
                    Positioned(
                      bottom: 8,
                      left: 8,
                      child: Row(
                        children: [
                          if (downloaded)
                            const Icon(Icons.download_done_rounded,
                                size: 16, color: Colors.white),
                          if (downloaded && bookmarked) const SizedBox(width: 4),
                          if (bookmarked)
                            const Icon(Icons.bookmark_rounded,
                                size: 16, color: Colors.amber),
                        ],
                      ),
                    ),
                  if (rank != null)
                    Positioned(
                      bottom: 2,
                      left: 10,
                      child: Text(
                        '$rank',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 44,
                          fontWeight: FontWeight.w900,
                          height: 1,
                          shadows: [Shadow(blurRadius: 12, color: Colors.black87)],
                        ),
                      ),
                    ),
                  if (showRating && (manga.rating ?? 0) > 0)
                    Positioned(
                      bottom: 8,
                      right: 8,
                      child: _Pill(
                        color: Colors.black.withValues(alpha: 0.55),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(Icons.star_rounded,
                                size: 12, color: Colors.amber),
                            const SizedBox(width: 2),
                            Text(
                              manga.rating!.toStringAsFixed(1),
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 10),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  manga.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                    height: 1.25,
                  ),
                ),
                if (manga.latestChapterTitle != null) ...[
                  const SizedBox(height: 3),
                  Text(
                    manga.latestChapterTitle!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: scheme.primary,
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Pill extends StatelessWidget {
  const _Pill({required this.color, required this.child});

  final Color color;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(10),
      ),
      child: child,
    );
  }
}

/// Horizontal "row" variant used by search results and detail suggestions.
class MangaListTile extends StatelessWidget {
  const MangaListTile({
    super.key,
    required this.manga,
    this.onTap,
    this.onLongPress,
    this.subtitle,
    this.trailing,
  });

  final Manga manga;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final String? subtitle;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return ListTile(
      onTap: onTap,
      onLongPress: onLongPress,
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      leading: ClipRRect(
        borderRadius: BorderRadius.circular(10),
        child: SizedBox(
          width: 52,
          height: 72,
          child: MangaCoverImage(manga: manga),
        ),
      ),
      title: Text(
        manga.title,
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
        style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w600),
      ),
      subtitle: Text(
        subtitle ??
            [
              manga.status ?? '',
              manga.type ?? '',
              manga.genres.take(3).join(' · '),
            ].where((s) => s.isNotEmpty).join(' • '),
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
        style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
      ),
      trailing: trailing,
    );
  }
}
