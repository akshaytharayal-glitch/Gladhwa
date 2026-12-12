import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:workmanager/workmanager.dart';

import '../../models/chapter.dart';
import '../anilist/anilist_api.dart';
import '../sources/source_registry.dart';

// ---------------------------------------------------------------------------
// Models
// ---------------------------------------------------------------------------

/// A series the user wants new-chapter notifications for.
@immutable
class ChapterReminder {
  const ChapterReminder({
    required this.url,
    required this.title,
    this.coverUrl,
    this.lastChapterUrl,
    this.lastChapterTitle,
    this.forecast,
    this.nextMs,
  });

  final String url;
  final String title;
  final String? coverUrl;
  final String? lastChapterUrl;
  final String? lastChapterTitle;

  /// Human text such as "Next chapter likely Fri, 19 Dec · every 7 days".
  final String? forecast;

  /// Predicted release time (ms since epoch), when known.
  final int? nextMs;

  DateTime? get next =>
      nextMs == null ? null : DateTime.fromMillisecondsSinceEpoch(nextMs!);

  ChapterReminder copyWith({
    String? lastChapterUrl,
    String? lastChapterTitle,
    String? forecast,
    int? nextMs,
    bool clearNext = false,
  }) {
    return ChapterReminder(
      url: url,
      title: title,
      coverUrl: coverUrl,
      lastChapterUrl: lastChapterUrl ?? this.lastChapterUrl,
      lastChapterTitle: lastChapterTitle ?? this.lastChapterTitle,
      forecast: forecast ?? this.forecast,
      nextMs: clearNext ? null : (nextMs ?? this.nextMs),
    );
  }

  Map<String, dynamic> toJson() => {
        'url': url,
        'title': title,
        'coverUrl': coverUrl,
        'lastChapterUrl': lastChapterUrl,
        'lastChapterTitle': lastChapterTitle,
        'forecast': forecast,
        'nextMs': nextMs,
      };

  static ChapterReminder fromJson(Map<String, dynamic> j) => ChapterReminder(
        url: j['url'] as String,
        title: (j['title'] as String?) ?? '',
        coverUrl: j['coverUrl'] as String?,
        lastChapterUrl: j['lastChapterUrl'] as String?,
        lastChapterTitle: j['lastChapterTitle'] as String?,
        forecast: j['forecast'] as String?,
        nextMs: (j['nextMs'] as num?)?.toInt(),
      );
}

/// An unreleased series the user wants a "it's out!" notification for.
@immutable
class UpcomingReminder {
  const UpcomingReminder({
    required this.aniId,
    required this.title,
    this.coverUrl,
    this.releaseLabel,
  });

  final int aniId;
  final String title;
  final String? coverUrl;
  final String? releaseLabel;

  Map<String, dynamic> toJson() => {
        'aniId': aniId,
        'title': title,
        'coverUrl': coverUrl,
        'releaseLabel': releaseLabel,
      };

  static UpcomingReminder fromJson(Map<String, dynamic> j) => UpcomingReminder(
        aniId: (j['aniId'] as num).toInt(),
        title: (j['title'] as String?) ?? '',
        coverUrl: j['coverUrl'] as String?,
        releaseLabel: j['releaseLabel'] as String?,
      );
}

class ReminderStore {
  ReminderStore._();

  static const String _chapterKey = 'gladhwa_reminders_v1';
  static const String _upcomingKey = 'gladhwa_upcoming_reminders_v1';

  static List<ChapterReminder> loadChapters(SharedPreferences prefs) {
    final raw = prefs.getString(_chapterKey);
    if (raw == null || raw.isEmpty) return const [];
    try {
      return [
        for (final e in jsonDecode(raw) as List)
          ChapterReminder.fromJson(Map<String, dynamic>.from(e as Map)),
      ];
    } catch (_) {
      return const [];
    }
  }

  static Future<void> saveChapters(
    SharedPreferences prefs,
    List<ChapterReminder> list,
  ) {
    return prefs.setString(
      _chapterKey,
      jsonEncode([for (final r in list) r.toJson()]),
    );
  }

  static List<UpcomingReminder> loadUpcoming(SharedPreferences prefs) {
    final raw = prefs.getString(_upcomingKey);
    if (raw == null || raw.isEmpty) return const [];
    try {
      return [
        for (final e in jsonDecode(raw) as List)
          UpcomingReminder.fromJson(Map<String, dynamic>.from(e as Map)),
      ];
    } catch (_) {
      return const [];
    }
  }

  static Future<void> saveUpcoming(
    SharedPreferences prefs,
    List<UpcomingReminder> list,
  ) {
    return prefs.setString(
      _upcomingKey,
      jsonEncode([for (final r in list) r.toJson()]),
    );
  }
}

// ---------------------------------------------------------------------------
// Next-chapter forecast
// ---------------------------------------------------------------------------

class ReleaseForecast {
  const ReleaseForecast({this.next, this.intervalDays, required this.message});

  final DateTime? next;
  final int? intervalDays;
  final String message;
}

/// Estimates when the next chapter lands from the series' own release
/// history: the typical gap (median) between its recent release days.
ReleaseForecast forecastNextChapter(List<Chapter> chapters, {DateTime? now}) {
  final today0 = now ?? DateTime.now();
  final today = DateTime(today0.year, today0.month, today0.day);

  final days = <DateTime>{};
  for (final c in chapters) {
    final d = c.date;
    if (d == null) continue;
    final day = DateTime(d.year, d.month, d.day);
    if (day.isAfter(today)) continue;
    days.add(day);
  }
  final sorted = days.toList()..sort((a, b) => b.compareTo(a));
  if (sorted.length < 4) {
    return const ReleaseForecast(
      message: 'Not enough release history yet to predict the next chapter.',
    );
  }
  final recent = sorted.take(10).toList();
  final gaps = <int>[];
  for (var i = 0; i < recent.length - 1; i++) {
    final gap = recent[i].difference(recent[i + 1]).inDays;
    if (gap > 0) gaps.add(gap);
  }
  if (gaps.isEmpty) {
    return const ReleaseForecast(
      message: 'Not enough release history yet to predict the next chapter.',
    );
  }
  gaps.sort();
  final mid = gaps.length ~/ 2;
  final median = gaps.length.isOdd
      ? gaps[mid].toDouble()
      : (gaps[mid - 1] + gaps[mid]) / 2;
  final interval = median.round().clamp(1, 60);

  final last = recent.first;
  final next = DateTime(last.year, last.month, last.day + interval);
  final every = interval == 1 ? 'daily' : 'every $interval days';

  if (!next.isBefore(today)) {
    final when = next == today
        ? 'today'
        : DateFormat('EEE, d MMM').format(next);
    return ReleaseForecast(
      next: next,
      intervalDays: interval,
      message: 'Next chapter likely $when · $every',
    );
  }
  final late = today.difference(next).inDays;
  if (late <= (interval < 3 ? 3 : interval)) {
    return ReleaseForecast(
      next: next,
      intervalDays: interval,
      message: 'Due any day now · usually $every',
    );
  }
  final since = today.difference(last).inDays;
  return ReleaseForecast(
    intervalDays: interval,
    message: 'No new chapter for $since days · usually $every',
  );
}

// ---------------------------------------------------------------------------
// Notifications + background checks
// ---------------------------------------------------------------------------

class ReminderService {
  ReminderService._();

  static final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();
  static bool _ready = false;

  static const String _taskName = 'gladhwaChapterCheck';
  static const String _taskId = 'gladhwa-chapter-check';

  static Future<void> initNotifications() async {
    if (_ready) return;
    await _plugin.initialize(
      settings: const InitializationSettings(
        android: AndroidInitializationSettings('ic_stat_gladhwa'),
      ),
    );
    _ready = true;
  }

  /// Asks for the Android 13+ notification permission. True if allowed.
  static Future<bool> requestPermission() async {
    try {
      await initNotifications();
      final impl = _plugin.resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>();
      final granted = await impl?.requestNotificationsPermission();
      return granted ?? true;
    } catch (e) {
      debugPrint('Notification permission failed: $e');
      return false;
    }
  }

  static Future<void> notify({
    required int id,
    required String title,
    required String body,
  }) async {
    await initNotifications();
    await _plugin.show(
      id: id,
      title: title,
      body: body,
      notificationDetails: const NotificationDetails(
        android: AndroidNotificationDetails(
          'gladhwa_chapters',
          'New chapters',
          channelDescription:
              'Alerts when a series you follow has a new chapter or is released',
          importance: Importance.high,
          priority: Priority.high,
          icon: 'ic_stat_gladhwa',
        ),
      ),
    );
  }

  /// Registers the background worker with Android. Call once at startup.
  static Future<void> bootstrap() async {
    try {
      await initNotifications();
      await Workmanager().initialize(reminderCallbackDispatcher);
      final prefs = await SharedPreferences.getInstance();
      final any = ReminderStore.loadChapters(prefs).isNotEmpty ||
          ReminderStore.loadUpcoming(prefs).isNotEmpty;
      if (any) await schedule();
    } catch (e) {
      debugPrint('Reminder bootstrap failed: $e');
    }
  }

  /// Starts the periodic check (every 3 hours while on a network).
  static Future<void> schedule() async {
    try {
      await Workmanager().registerPeriodicTask(
        _taskId,
        _taskName,
        frequency: const Duration(hours: 3),
        constraints: Constraints(networkType: NetworkType.connected),
      );
    } catch (e) {
      debugPrint('Reminder schedule failed: $e');
    }
  }

  static Future<void> cancelIfUnused() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final any = ReminderStore.loadChapters(prefs).isNotEmpty ||
          ReminderStore.loadUpcoming(prefs).isNotEmpty;
      if (!any) await Workmanager().cancelByUniqueName(_taskId);
    } catch (_) {}
  }

  /// Checks every reminder once. Returns how many notifications were sent.
  /// Runs in the app (Check now) and in the background worker.
  static Future<int> runCheck() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.reload();
    var sent = 0;

    final chapters = ReminderStore.loadChapters(prefs);
    final updated = <ChapterReminder>[];
    for (final r in chapters) {
      try {
        final detail = await sourceForUrl(r.url)
            .fetchMangaDetail(r.url)
            .timeout(const Duration(seconds: 30));
        final list = detail.chapters;
        if (list.isEmpty) {
          updated.add(r);
          continue;
        }
        final latest = list.first;
        if (r.lastChapterUrl != null && r.lastChapterUrl != latest.url) {
          final idx = list.indexWhere((c) => c.url == r.lastChapterUrl);
          final fresh = idx < 0 ? 1 : idx;
          if (fresh > 0) {
            final more = fresh > 1 ? ' (+${fresh - 1} more)' : '';
            await notify(
              id: r.url.hashCode & 0x7fffffff,
              title: '${r.title}: new chapter',
              body: '${latest.title}$more is out now. Tap to start reading.',
            );
            sent++;
          }
        }
        final f = forecastNextChapter(list);
        updated.add(ChapterReminder(
          url: r.url,
          title: r.title,
          coverUrl: r.coverUrl,
          lastChapterUrl: latest.url,
          lastChapterTitle: latest.title,
          forecast: f.message,
          nextMs: f.next?.millisecondsSinceEpoch,
        ));
      } catch (_) {
        updated.add(r);
      }
    }
    if (chapters.isNotEmpty) await ReminderStore.saveChapters(prefs, updated);

    final upcoming = ReminderStore.loadUpcoming(prefs);
    final remaining = <UpcomingReminder>[];
    if (upcoming.isNotEmpty) {
      final api = AniListApi();
      for (final u in upcoming) {
        try {
          final media = await api.byId(u.aniId);
          if (media != null && !media.isUpcoming) {
            await notify(
              id: (u.aniId + 7000000) & 0x7fffffff,
              title: '${u.title} has started!',
              body: 'It is now ${media.statusLabel.toLowerCase()}. '
                  'Search for it in Gladhwa to start reading.',
            );
            sent++;
          } else {
            remaining.add(u);
          }
        } catch (_) {
          remaining.add(u);
        }
      }
      await ReminderStore.saveUpcoming(prefs, remaining);
    }
    return sent;
  }
}

/// Entry point Android's WorkManager launches in the background.
@pragma('vm:entry-point')
void reminderCallbackDispatcher() {
  Workmanager().executeTask((task, inputData) async {
    try {
      WidgetsFlutterBinding.ensureInitialized();
      await ReminderService.runCheck();
      return true;
    } catch (_) {
      return false;
    }
  });
}
