import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../models/chapter.dart';
import '../../models/manga.dart';
import '../anilist/anilist_api.dart';
import '../providers/settings_provider.dart';
import 'reminder_service.dart';

class ReminderState {
  const ReminderState({this.chapters = const [], this.upcoming = const []});

  final List<ChapterReminder> chapters;
  final List<UpcomingReminder> upcoming;

  bool hasChapter(String url) => chapters.any((r) => r.url == url);
  bool hasUpcoming(int aniId) => upcoming.any((r) => r.aniId == aniId);
  ChapterReminder? chapterFor(String url) {
    for (final r in chapters) {
      if (r.url == url) return r;
    }
    return null;
  }
}

final remindersProvider =
    NotifierProvider<RemindersNotifier, ReminderState>(RemindersNotifier.new);

class RemindersNotifier extends Notifier<ReminderState> {
  Future<SharedPreferences> _prefs() async =>
      ref.read(sharedPreferencesProvider) ?? await SharedPreferences.getInstance();

  @override
  ReminderState build() {
    final prefs = ref.read(sharedPreferencesProvider);
    if (prefs == null) {
      _loadAsync();
      return const ReminderState();
    }
    return ReminderState(
      chapters: ReminderStore.loadChapters(prefs),
      upcoming: ReminderStore.loadUpcoming(prefs),
    );
  }

  Future<void> _loadAsync() async {
    final prefs = await SharedPreferences.getInstance();
    state = ReminderState(
      chapters: ReminderStore.loadChapters(prefs),
      upcoming: ReminderStore.loadUpcoming(prefs),
    );
  }

  /// Re-reads storage (after a background check changed it).
  Future<void> reload() async {
    final prefs = await _prefs();
    await prefs.reload();
    state = ReminderState(
      chapters: ReminderStore.loadChapters(prefs),
      upcoming: ReminderStore.loadUpcoming(prefs),
    );
  }

  /// Turns new-chapter reminders on/off for a series. Returns the new state
  /// (true = enabled).
  Future<bool> toggleChapter(Manga manga, List<Chapter> chapters) async {
    final prefs = await _prefs();
    final list = [...state.chapters];
    final i = list.indexWhere((r) => r.url == manga.url);
    if (i >= 0) {
      list.removeAt(i);
      await ReminderStore.saveChapters(prefs, list);
      state = ReminderState(chapters: list, upcoming: state.upcoming);
      await ReminderService.cancelIfUnused();
      return false;
    }
    await ReminderService.requestPermission();
    final latest = chapters.isNotEmpty ? chapters.first : null;
    final f = forecastNextChapter(chapters);
    list.add(ChapterReminder(
      url: manga.url,
      title: manga.title,
      coverUrl: manga.coverUrl,
      lastChapterUrl: latest?.url,
      lastChapterTitle: latest?.title,
      forecast: f.message,
      nextMs: f.next?.millisecondsSinceEpoch,
    ));
    await ReminderStore.saveChapters(prefs, list);
    state = ReminderState(chapters: list, upcoming: state.upcoming);
    await ReminderService.schedule();
    return true;
  }

  /// Keeps the stored baseline + forecast fresh when the user opens a series.
  Future<void> syncSeries(String url, List<Chapter> chapters) async {
    final r = state.chapterFor(url);
    if (r == null || chapters.isEmpty) return;
    final f = forecastNextChapter(chapters);
    final updated = ChapterReminder(
      url: r.url,
      title: r.title,
      coverUrl: r.coverUrl,
      lastChapterUrl: chapters.first.url,
      lastChapterTitle: chapters.first.title,
      forecast: f.message,
      nextMs: f.next?.millisecondsSinceEpoch,
    );
    final list = [for (final x in state.chapters) x.url == url ? updated : x];
    final prefs = await _prefs();
    await ReminderStore.saveChapters(prefs, list);
    state = ReminderState(chapters: list, upcoming: state.upcoming);
  }

  Future<bool> toggleUpcoming(AniMedia media) async {
    final prefs = await _prefs();
    final list = [...state.upcoming];
    final i = list.indexWhere((r) => r.aniId == media.id);
    if (i >= 0) {
      list.removeAt(i);
      await ReminderStore.saveUpcoming(prefs, list);
      state = ReminderState(chapters: state.chapters, upcoming: list);
      await ReminderService.cancelIfUnused();
      return false;
    }
    await ReminderService.requestPermission();
    list.add(UpcomingReminder(
      aniId: media.id,
      title: media.title,
      coverUrl: media.cover,
      releaseLabel: media.releaseLabel,
    ));
    await ReminderStore.saveUpcoming(prefs, list);
    state = ReminderState(chapters: state.chapters, upcoming: list);
    await ReminderService.schedule();
    return true;
  }

  Future<void> removeUpcoming(int aniId) async {
    final prefs = await _prefs();
    final list = [for (final r in state.upcoming) if (r.aniId != aniId) r];
    await ReminderStore.saveUpcoming(prefs, list);
    state = ReminderState(chapters: state.chapters, upcoming: list);
  }

  Future<void> removeChapter(String url) async {
    final prefs = await _prefs();
    final list = [for (final r in state.chapters) if (r.url != url) r];
    await ReminderStore.saveChapters(prefs, list);
    state = ReminderState(chapters: list, upcoming: state.upcoming);
    await ReminderService.cancelIfUnused();
  }

  /// Runs a check immediately. Returns how many notifications were sent.
  Future<int> checkNow() async {
    await ReminderService.requestPermission();
    final sent = await ReminderService.runCheck();
    await reload();
    return sent;
  }
}
