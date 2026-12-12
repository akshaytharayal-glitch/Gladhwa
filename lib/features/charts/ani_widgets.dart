import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import '../../core/anilist/anilist_api.dart';
import '../../core/widgets/animated_in.dart';

String formatCount(int n) {
  if (n >= 1000000) return '${(n / 1000000).toStringAsFixed(1)}M';
  if (n >= 1000) return '${(n / 1000).toStringAsFixed(n >= 10000 ? 0 : 1)}K';
  return '$n';
}

Color? parseHexColor(String? hex) {
  if (hex == null) return null;
  var h = hex.replaceAll('#', '');
  if (h.length == 6) h = 'FF$h';
  final v = int.tryParse(h, radix: 16);
  return v == null ? null : Color(v);
}

/// Circular community score (0-10) with the number in the middle.
class ScoreRing extends StatelessWidget {
  const ScoreRing({super.key, required this.score, this.size = 46});

  final double? score;
  final double size;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final s = score;
    final color = s == null
        ? theme.colorScheme.outline
        : s >= 8
            ? const Color(0xFF3DDC84)
            : s >= 7
                ? const Color(0xFFFFC107)
                : const Color(0xFFFF8A65);
    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        alignment: Alignment.center,
        children: [
          SizedBox(
            width: size,
            height: size,
            child: CircularProgressIndicator(
              value: s == null ? 0 : (s / 10).clamp(0.0, 1.0),
              strokeWidth: size * 0.09,
              strokeCap: StrokeCap.round,
              backgroundColor: color.withValues(alpha: 0.2),
              valueColor: AlwaysStoppedAnimation(color),
            ),
          ),
          Text(
            s == null ? 'NR' : s.toStringAsFixed(1),
            style: TextStyle(
              fontSize: size * 0.3,
              fontWeight: FontWeight.w800,
              color: theme.colorScheme.onSurface,
            ),
          ),
        ],
      ),
    );
  }
}

/// High-resolution AniList poster with a colour-matched placeholder.
class AniPoster extends StatelessWidget {
  const AniPoster({
    super.key,
    required this.media,
    this.borderRadius = 20,
    this.width,
    this.height,
  });

  final AniMedia media;
  final double borderRadius;
  final double? width;
  final double? height;

  @override
  Widget build(BuildContext context) {
    final bg = parseHexColor(media.coverColor) ??
        Theme.of(context).colorScheme.surfaceContainerHighest;
    final placeholder = Container(
      color: bg,
      child: const Center(child: Icon(Icons.menu_book_rounded, size: 28)),
    );
    final url = media.cover;
    return ClipRRect(
      borderRadius: BorderRadius.circular(borderRadius),
      child: SizedBox(
        width: width,
        height: height,
        child: url == null
            ? placeholder
            : CachedNetworkImage(
                imageUrl: url,
                fit: BoxFit.cover,
                placeholder: (_, __) => Container(color: bg),
                errorWidget: (_, __, ___) => placeholder,
              ),
      ),
    );
  }
}

class GlassPill extends StatelessWidget {
  const GlassPill({super.key, required this.icon, required this.label, this.tint});

  final IconData icon;
  final String label;
  final Color? tint;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.55),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: tint ?? Colors.white),
          const SizedBox(width: 3),
          Text(
            label,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 11,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}

/// Poster tile for horizontal rows: big poster, score badge, optional rank.
class AniPosterTile extends StatelessWidget {
  const AniPosterTile({
    super.key,
    required this.media,
    required this.onTap,
    this.onLongPress,
    this.rank,
    this.width = 150,
    this.subtitle,
  });

  final AniMedia media;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;
  final int? rank;
  final double width;
  final String? subtitle;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return SizedBox(
      width: width,
      child: PressScale(
        onTap: onTap,
        onLongPress: onLongPress,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(22),
                  boxShadow: [
                    BoxShadow(
                      color: (parseHexColor(media.coverColor) ?? Colors.black)
                          .withValues(alpha: 0.35),
                      blurRadius: 18,
                      offset: const Offset(0, 8),
                    ),
                  ],
                ),
                child: Stack(
                  children: [
                    Positioned.fill(
                      child: AniPoster(media: media, borderRadius: 22),
                    ),
                    Positioned.fill(
                      child: IgnorePointer(
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(22),
                            gradient: LinearGradient(
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                              stops: const [0.55, 1],
                              colors: [
                                Colors.transparent,
                                Colors.black.withValues(alpha: 0.7),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                    if (media.score10 != null)
                      Positioned(
                        top: 8,
                        right: 8,
                        child: GlassPill(
                          icon: Icons.star_rounded,
                          label: media.score10!.toStringAsFixed(1),
                          tint: Colors.amber,
                        ),
                      ),
                    if (rank != null)
                      Positioned(
                        bottom: 4,
                        left: 12,
                        child: Text(
                          '$rank',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 54,
                            fontWeight: FontWeight.w900,
                            height: 1,
                            shadows: [Shadow(blurRadius: 14, color: Colors.black)],
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),
            Text(
              media.title,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodyMedium?.copyWith(
                fontWeight: FontWeight.w800,
                height: 1.2,
              ),
            ),
            if (subtitle != null || media.genres.isNotEmpty) ...[
              const SizedBox(height: 3),
              Text(
                subtitle ?? media.genres.take(2).join(' · '),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodySmall
                    ?.copyWith(color: scheme.onSurfaceVariant),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
