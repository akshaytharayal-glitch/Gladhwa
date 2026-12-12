import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app_shell.dart';
import 'core/providers/settings_provider.dart';
import 'core/reminders/reminder_service.dart';
import 'core/theme/app_theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  SharedPreferences? prefs;
  try {
    prefs = await SharedPreferences.getInstance()
        .timeout(const Duration(seconds: 4));
  } catch (e, st) {
    debugPrint('SharedPreferences init failed: $e\n$st');
  }
  unawaited(ReminderService.bootstrap());
  runApp(
    ProviderScope(
      overrides: [
        if (prefs != null) sharedPreferencesProvider.overrideWithValue(prefs),
      ],
      child: const GladhwaApp(),
    ),
  );
}

class GladhwaApp extends ConsumerWidget {
  const GladhwaApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(settingsProvider);
    final seed = settings.colorTheme == ColorTheme.defaultTheme
        ? settings.accentColor
        : settings.colorTheme.seed;
    final dynamicColor =
        settings.dynamicColor && settings.colorTheme == ColorTheme.defaultTheme;

    final ThemeData light = AppTheme.light(seed, dynamicColor: dynamicColor);
    final ThemeData dark = AppTheme.dark(seed, dynamicColor: dynamicColor);
    final ThemeData amoled = AppTheme.amoled(seed, dynamicColor: dynamicColor);

    return MaterialApp(
      title: 'ManhwaToon',
      debugShowCheckedModeBanner: false,
      theme: light,
      darkTheme: switch (settings.themeMode) {
        AppThemeMode.amoled => amoled,
        _ => dark,
      },
      themeMode: switch (settings.themeMode) {
        AppThemeMode.system => ThemeMode.system,
        AppThemeMode.light => ThemeMode.light,
        AppThemeMode.dark || AppThemeMode.amoled => ThemeMode.dark,
      },
      home: const AppShell(),
    );
  }
}
