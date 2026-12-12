import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import '../../core/reminders/reminder_provider.dart';
import '../../core/reminders/reminder_service.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/constants/app_constants.dart';
import '../../core/network/update_checker.dart';
import '../../core/providers/app_providers.dart';
import '../../core/providers/extras_provider.dart';
import '../../core/providers/settings_provider.dart';
import '../../core/sources/source_registry.dart';
import '../../core/theme/app_theme.dart';
import '../../models/reader_models.dart';
import '../downloads/download_manager.dart';
import '../stats/stats_screen.dart';

class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(settingsProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          _Header('Content source'),
          ...availableSources.map((source) {
            final selected = ref.watch(activeSourceIdProvider) == source.id;
            return RadioListTile<String>(
              value: source.id,
              groupValue: ref.watch(activeSourceIdProvider),
              onChanged: (v) {
                if (v == null) return;
                ref.read(activeSourceIdProvider.notifier).select(v);
              },
              title: Text(source.name),
              secondary: Icon(
                selected ? Icons.menu_book_rounded : Icons.public_rounded,
              ),
            );
          }),
          const Divider(height: 24),
          _Header('Appearance'),
          ListTile(
            leading: const Icon(Icons.palette_rounded),
            title: const Text('Theme'),
            subtitle: Text(settings.themeMode.label),
            onTap: () async {
              final mode = await showModalBottomSheet<AppThemeMode>(
                context: context,
                showDragHandle: true,
                builder: (ctx) => SafeArea(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: AppThemeMode.values
                        .map((m) => RadioListTile<AppThemeMode>(
                              value: m,
                              groupValue: settings.themeMode,
                              title: Text(m.label),
                              onChanged: (v) => Navigator.pop(ctx, v),
                            ))
                        .toList(),
                  ),
                ),
              );
              if (mode != null) {
                await ref.read(settingsProvider.notifier).setThemeMode(mode);
              }
            },
          ),
          ListTile(
            leading: const Icon(Icons.color_lens_outlined),
            title: const Text('Accent color'),
            subtitle: const Text('Personalize the app color'),
            onTap: () => _pickAccent(context, ref, settings),
          ),
          SwitchListTile(
            secondary: const Icon(Icons.auto_awesome_rounded),
            title: const Text('Material You (dynamic color)'),
            subtitle: const Text('Match your wallpaper colors'),
            value: settings.dynamicColor,
            onChanged: (v) => ref.read(settingsProvider.notifier).setDynamicColor(v),
          ),
          SwitchListTile(
            secondary: const Icon(Icons.visibility_off_rounded),
            title: const Text('Hide adult content'),
            value: settings.hideAdult,
            onChanged: (v) => ref.read(settingsProvider.notifier).setHideAdult(v),
          ),
          ListTile(
            leading: const Icon(Icons.colorize_rounded),
            title: const Text('Color theme'),
            subtitle: Text(settings.colorTheme.label),
            onTap: () => _pickColorTheme(context, ref, settings),
          ),
          SwitchListTile(
            secondary: const Icon(Icons.visibility_off_outlined),
            title: const Text('Incognito mode'),
            subtitle: const Text('Do not save history or reading progress'),
            value: settings.incognito,
            onChanged: (v) => ref.read(settingsProvider.notifier).setIncognito(v),
          ),
          SwitchListTile(
            secondary: const Icon(Icons.offline_pin_rounded),
            title: const Text('Downloaded only'),
            subtitle: const Text('Hide series without offline chapters'),
            value: settings.downloadedOnly,
            onChanged: (v) =>
                ref.read(settingsProvider.notifier).setDownloadedOnly(v),
          ),

          const Divider(height: 24),
          _Header('Reader'),
          ListTile(
            leading: const Icon(Icons.import_contacts_rounded),
            title: const Text('Default reading mode'),
            subtitle: Text(settings.readerMode),
            onTap: () => _pickReaderMode(context, ref),
          ),
          SwitchListTile(
            secondary: const Icon(Icons.screen_lock_portrait_rounded),
            title: const Text('Keep screen on'),
            value: settings.readerKeepScreenOn,
            onChanged: (v) =>
                ref.read(settingsProvider.notifier).setReaderKeepScreenOn(v),
          ),
          SwitchListTile(
            secondary: const Icon(Icons.download_done_rounded),
            title: const Text('Auto-download next chapter'),
            value: settings.autoDownloadNext,
            onChanged: (v) => ref.read(settingsProvider.notifier).setAutoDownloadNext(v),
          ),
          SwitchListTile(
            secondary: const Icon(Icons.swipe_vertical_rounded),
            title: const Text('Vertical chapter navigator'),
            subtitle: const Text('Show a side slider in webtoon mode'),
            value: settings.readerVerticalNav,
            onChanged: (v) =>
                ref.read(settingsProvider.notifier).setReaderVerticalNav(v),
          ),
          SwitchListTile(
            secondary: const Icon(Icons.skip_next_rounded),
            title: const Text('Skip downloading read chapters'),
            value: settings.skipDownloadRead,
            onChanged: (v) =>
                ref.read(settingsProvider.notifier).setSkipDownloadRead(v),
          ),
          SwitchListTile(
            secondary: const Icon(Icons.done_all_rounded),
            title: const Text('Mark duplicate chapters as read'),
            value: settings.markDuplicateRead,
            onChanged: (v) =>
                ref.read(settingsProvider.notifier).setMarkDuplicateRead(v),
          ),
          SwitchListTile(
            secondary: const Icon(Icons.notifications_active_outlined),
            title: const Text('Unread chapter badge'),
            value: settings.showUnreadBadge,
            onChanged: (v) =>
                ref.read(settingsProvider.notifier).setShowUnreadBadge(v),
          ),

          const Divider(height: 24),
          _Header('Home screen'),
          ListTile(
            leading: const Icon(Icons.home_rounded),
            title: const Text('Home sections'),
            subtitle: Text('${settings.homeSections.length} sections enabled'),
            onTap: () => _editHomeSections(context, ref, settings),
          ),

          const Divider(height: 24),
          _Header('Notifications'),
          SwitchListTile(
            secondary: const Icon(Icons.notifications_rounded),
            title: const Text('Notifications'),
            value: settings.notificationsEnabled,
            onChanged: (v) =>
                ref.read(settingsProvider.notifier).setNotificationsEnabled(v),
          ),
          SwitchListTile(
            secondary: const Icon(Icons.alarm_rounded),
            title: const Text('Reading reminder'),
            value: settings.readingReminderEnabled,
            onChanged: (v) => ref
                .read(settingsProvider.notifier)
                .setReadingReminder(v, settings.readingReminderTime),
          ),
          SwitchListTile(
            secondary: const Icon(Icons.local_fire_department_rounded),
            title: const Text('Streak reminder'),
            value: settings.streakReminderEnabled,
            onChanged: (v) =>
                ref.read(settingsProvider.notifier).setStreakReminder(v),
          ),

          const Divider(height: 24),
          _Header('Data & storage'),
          ListTile(
            leading: const Icon(Icons.insights_rounded),
            title: const Text('Reading statistics'),
            onTap: () {
              Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => const StatsScreen()),
              );
            },
          ),
          ListTile(
            leading: const Icon(Icons.storage_rounded),
            title: const Text('Manage downloads'),
            subtitle: const Text('View storage usage, clear downloads'),
            onTap: () => _clearDownloads(context, ref),
          ),
          ListTile(
            leading: const Icon(Icons.cleaning_services_rounded),
            title: const Text('Clear search history'),
            onTap: () async {
              await ref.read(repositoryProvider).clearSearchHistory();
              if (context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Search history cleared')),
                );
              }
            },
          ),
          ListTile(
            leading: const Icon(Icons.upload_file_rounded),
            title: const Text('Export library'),
            subtitle: const Text('Save library, collections & history to a file'),
            onTap: () => _exportLibrary(context, ref),
          ),
          ListTile(
            leading: const Icon(Icons.file_download_rounded),
            title: const Text('Import library'),
            subtitle: const Text('Restore from an exported backup file'),
            onTap: () => _importLibrary(context, ref),
          ),

          const Divider(height: 24),
          _Header('Reminders'),
          ListTile(
            leading: const Icon(Icons.notifications_active_rounded),
            title: const Text('Check for new chapters now'),
            subtitle: const Text(
                'Gladhwa also checks every few hours for series you set a reminder on'),
            onTap: () async {
              final messenger = ScaffoldMessenger.of(context);
              messenger.showSnackBar(
                const SnackBar(content: Text('Checking your reminders...')),
              );
              final sent =
                  await ref.read(remindersProvider.notifier).checkNow();
              messenger
                ..hideCurrentSnackBar()
                ..showSnackBar(SnackBar(
                  content: Text(sent == 0
                      ? 'No new chapters yet'
                      : '$sent new update${sent == 1 ? '' : 's'} found'),
                ));
            },
          ),
          ListTile(
            leading: const Icon(Icons.notifications_rounded),
            title: const Text('Allow notifications'),
            subtitle: const Text('Needed on Android 13+ to alert you'),
            onTap: () => ReminderService.requestPermission(),
          ),

          const Divider(height: 24),
          _Header('About'),
          const ListTile(
            leading: Icon(Icons.info_outline_rounded),
            title: Text('Gladhwa'),
            subtitle: Text('v2.0.0 • Your manhwa, beautifully read'),
          ),
          ListTile(
            leading: const Icon(Icons.copyright_rounded),
            title: const Text('© Gladhwa'),
            subtitle: const Text('Manga content is provided by manhwatoon.me'),
          ),
          ListTile(
            leading: const Icon(Icons.open_in_new_rounded),
            title: const Text('Visit manhwatoon.me'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => launchUrl(
              Uri.parse(AppConstants.siteBaseUrl),
              mode: LaunchMode.externalApplication,
            ),
          ),
          ListTile(
            leading: const Icon(Icons.system_update_alt_rounded),
            title: const Text('Check for updates'),
            subtitle: const Text('See if a newer version is available'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => _checkForUpdates(context),
          ),
          const SizedBox(height: 24),
        ],
      ),
    );
  }

  Future<void> _checkForUpdates(BuildContext context) async {
    final messenger = ScaffoldMessenger.of(context);
    messenger.showSnackBar(
      const SnackBar(content: Text('Checking for updates...')),
    );

    String current = '1.0.0';
    try {
      current = (await PackageInfo.fromPlatform()).version;
    } catch (_) {}

    final update = await UpdateChecker().check(currentVersion: current);

    if (!context.mounted) return;
    if (update == null) {
      messenger.showSnackBar(
        SnackBar(content: Text('You are up to date (v$current)')),
      );
      return;
    }

    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        icon: const Icon(Icons.system_update_alt_rounded),
        title: Text('Update available (v${update.version})'),
        content: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                'A newer version of Gladhwa is available. '
                'Download it from the release page.',
              ),
              if (update.notes != null && update.notes!.isNotEmpty) ...[
                const SizedBox(height: 12),
                const Text(
                  "What's new:",
                  style: TextStyle(fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 4),
                SelectableText(
                  update.notes!,
                  style: Theme.of(ctx).textTheme.bodySmall,
                ),
              ],
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Not now'),
          ),
          FilledButton(
            onPressed: () {
              Navigator.pop(ctx);
              launchUrl(
                Uri.parse(update.url),
                mode: LaunchMode.externalApplication,
              );
            },
            child: const Text('Download'),
          ),
        ],
      ),
    );
  }

  void _pickColorTheme(
      BuildContext context, WidgetRef ref, AppSettings settings) {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final theme in ColorTheme.values)
              RadioListTile<ColorTheme>(
                value: theme,
                groupValue: settings.colorTheme,
                title: Text(theme.label),
                onChanged: (v) {
                  if (v != null) {
                    ref.read(settingsProvider.notifier).setColorTheme(v);
                  }
                  Navigator.pop(ctx);
                },
              ),
          ],
        ),
      ),
    );
  }

  void _pickAccent(BuildContext context, WidgetRef ref, AppSettings settings) {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Accent color', style: Theme.of(ctx).textTheme.titleLarge),
            const SizedBox(height: 16),
            Wrap(
              spacing: 16,
              runSpacing: 16,
              children: List.generate(accentColors.length, (i) {
                final color = accentColors[i];
                final selected = settings.accentIndex == i;
                return InkWell(
                  onTap: () {
                    ref.read(settingsProvider.notifier).setAccent(i);
                    Navigator.pop(ctx);
                  },
                  child: Container(
                    width: 48,
                    height: 48,
                    decoration: BoxDecoration(
                      color: color.seed,
                      shape: BoxShape.circle,
                      border: selected
                          ? Border.all(color: Theme.of(ctx).colorScheme.onSurface, width: 3)
                          : null,
                    ),
                    child: selected
                        ? const Icon(Icons.check_rounded, color: Colors.white)
                        : null,
                  ),
                );
              }),
            ),
          ],
        ),
      ),
    );
  }

  void _pickReaderMode(BuildContext context, WidgetRef ref) {
    final settings = ref.read(settingsProvider);
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final mode in ReaderMode.values)
              RadioListTile<String>(
                value: mode.value,
                groupValue: settings.readerMode,
                title: Text(mode.label),
                onChanged: (v) {
                  ref.read(settingsProvider.notifier).setReaderMode(v!);
                  Navigator.pop(ctx);
                },
              ),
          ],
        ),
      ),
    );
  }

  void _editHomeSections(
      BuildContext context, WidgetRef ref, AppSettings settings) {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) {
          final selected = settings.homeSections;
          void toggle(String id) {
            final next = selected.contains(id)
                ? selected.where((s) => s != id).toList()
                : [...selected, id];
            ref.read(settingsProvider.notifier).setHomeSections(next);
            setSheetState(() {});
          }

          return Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Home sections', style: Theme.of(ctx).textTheme.titleLarge),
                const SizedBox(height: 12),
                for (final section in _homeSectionOptions)
                  CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(section.label),
                    value: selected.contains(section.id),
                    onChanged: (_) => toggle(section.id),
                  ),
              ],
            ),
          );
        },
      ),
    );
  }

  Future<Directory> _backupDir() async {
    final docs = await getApplicationDocumentsDirectory();
    final dir = Directory(p.join(docs.path, 'gladhwa_backups'));
    await dir.create(recursive: true);
    return dir;
  }

  Future<void> _exportLibrary(BuildContext context, WidgetRef ref) async {
    final messenger = ScaffoldMessenger.of(context);
    messenger.showSnackBar(
      const SnackBar(content: Text('Exporting library...')),
    );
    try {
      final json = await ref.read(repositoryProvider).exportLibraryJson(
            extras: ref.read(extrasProvider).toJson(),
          );
      final dir = await _backupDir();
      final now = DateTime.now();
      final stamp = '${now.year}${now.month.toString().padLeft(2, '0')}'
          '${now.day.toString().padLeft(2, '0')}_'
          '${now.hour.toString().padLeft(2, '0')}'
          '${now.minute.toString().padLeft(2, '0')}';
      final file = File(p.join(dir.path, 'gladhwa_library_$stamp.json'));
      await file.writeAsString(json, flush: true);
      if (!context.mounted) return;
      messenger.showSnackBar(
        SnackBar(content: Text('Library exported to ${file.path}')),
      );
    } catch (e) {
      if (context.mounted) {
        messenger.showSnackBar(
          SnackBar(content: Text('Export failed: $e')),
        );
      }
    }
  }

  Future<void> _importLibrary(BuildContext context, WidgetRef ref) async {
    final dir = await _backupDir();
    final files = dir
        .listSync()
        .whereType<File>()
        .where((f) => f.path.endsWith('.json'))
        .toList()
      ..sort((a, b) => b.path.compareTo(a.path));
    if (files.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('No backup files found. Export a library first.'),
        ),
      );
      return;
    }

    final selected = await showDialog<File>(
      context: context,
      builder: (ctx) => SimpleDialog(
        title: const Text('Import library backup'),
        children: [
          for (final f in files)
            SimpleDialogOption(
              onPressed: () => Navigator.pop(ctx, f),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Text(p.basename(f.path)),
              ),
            ),
        ],
      ),
    );
    if (selected == null || !context.mounted) return;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Restore library?'),
        content: const Text(
          'This merges the backup into your current library. '
          'Existing entries are updated, not duplicated. '
          'This is local-only — no data is sent anywhere.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Import'),
          ),
        ],
      ),
    );
    if (confirmed != true || !context.mounted) return;

    try {
      final json = await selected.readAsString();
      final result = await ref.read(repositoryProvider).importLibraryJson(json);
      try {
        final decoded = jsonDecode(json);
        if (decoded is Map) {
          await ref.read(extrasProvider.notifier).mergeFromJson(decoded['extras']);
        }
      } catch (_) {}
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Imported ${result.library} mangas, ${result.collections} collections, '
              '${result.collectionItems} collection items, ${result.history} history, '
              '${result.tags} tags',
            ),
          ),
        );
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Import failed: $e')),
        );
      }
    }
  }

  Future<void> _clearDownloads(BuildContext context, WidgetRef ref) async {
    final manager = ref.read(downloadManagerProvider);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Clear completed downloads'),
        content: const Text('This removes all finished chapter downloads from the device.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Clear'),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      await manager.clearCompleted();
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Completed downloads cleared')),
        );
      }
    }
  }
}

class _Header extends StatelessWidget {
  const _Header(this.title);

  final String title;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 8, 4, 4),
      child: Text(
        title,
        style: Theme.of(context)
            .textTheme
            .titleSmall
            ?.copyWith(color: Theme.of(context).colorScheme.primary, fontWeight: FontWeight.w800),
      ),
    );
  }
}

const _homeSectionOptions = [
  (id: 'continueReading', label: 'Continue Reading'),
  (id: 'recommended', label: 'Recommended for You'),
  (id: 'trending', label: 'Top 10 Today'),
  (id: 'anticipated', label: 'Most Anticipated'),
  (id: 'topRated', label: 'Top Rated'),
  (id: 'hiddenGems', label: 'Hidden Gems'),
  (id: 'popular', label: 'Most Popular'),
  (id: 'dailySuggestions', label: 'Daily Suggestions'),
  (id: 'latest', label: 'Latest Updates'),
];
