import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../models/manga.dart';
import '../providers/app_providers.dart';
import '../reminders/reminder_provider.dart';
import '../router/app_routes.dart';
import '../sources/source_registry.dart';
import 'manga_cover_image.dart';

/// Long-press menu for any series card: open, save, bookmark, get reminded.
Future<void> showMangaQuickActions(BuildContext context, Manga manga) {
  HapticFeedback.mediumImpact();
  final container = ProviderScope.containerOf(context);
  final messenger = ScaffoldMessenger.of(context);
  return showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    builder: (sheetContext) {
      final reminded = container.read(remindersProvider).hasChapter(manga.url);
      void tell(String text) {
        messenger
          ..hideCurrentSnackBar()
          ..showSnackBar(SnackBar(content: Text(text)));
      }

      return SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: SizedBox(
                width: 40,
                height: 56,
                child: MangaCoverImage(manga: manga, borderRadius: 8),
              ),
              title: Text(manga.title,
                  maxLines: 2, overflow: TextOverflow.ellipsis),
              subtitle: manga.latestChapterTitle == null
                  ? null
                  : Text(manga.latestChapterTitle!),
            ),
            const Divider(height: 1),
            ListTile(
              leading: const Icon(Icons.auto_stories_rounded),
              title: const Text('Open'),
              onTap: () {
                Navigator.of(sheetContext).pop();
                AppRoutes.openManga(context, manga);
              },
            ),
            ListTile(
              leading: const Icon(Icons.favorite_border_rounded),
              title: const Text('Add to library'),
              onTap: () async {
                Navigator.of(sheetContext).pop();
                await container.read(repositoryProvider).upsertLibraryItem(manga);
                tell('Added to library');
              },
            ),
            ListTile(
              leading: const Icon(Icons.bookmark_add_outlined),
              title: const Text('Bookmark'),
              onTap: () async {
                Navigator.of(sheetContext).pop();
                final repo = container.read(repositoryProvider);
                await repo.upsertLibraryItem(manga);
                await repo.setLibraryFlag(manga.url, bookmark: true);
                tell('Bookmarked');
              },
            ),
            ListTile(
              leading: Icon(reminded
                  ? Icons.notifications_active_rounded
                  : Icons.notifications_none_rounded),
              title: Text(reminded
                  ? 'Turn off chapter reminders'
                  : 'Remind me of new chapters'),
              onTap: () async {
                Navigator.of(sheetContext).pop();
                try {
                  final detail =
                      await sourceForUrl(manga.url).fetchMangaDetail(manga.url);
                  final on = await container
                      .read(remindersProvider.notifier)
                      .toggleChapter(manga, detail.chapters);
                  tell(on
                      ? 'Reminder on for ${manga.title}'
                      : 'Reminder removed');
                } catch (_) {
                  tell('Could not reach the source. Try again.');
                }
              },
            ),
          ],
        ),
      );
    },
  );
}
