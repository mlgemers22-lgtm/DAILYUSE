import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'core/config/app_env.dart';
import 'core/db/powersync_db.dart';
import 'core/router/app_router.dart';
import 'core/theme/app_theme.dart';
import 'core/theme/theme_provider.dart';
import 'core/widget/home_widget_service.dart';
import 'features/tasks/data/task_repository.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Initialize Indonesian date formatting
  await initializeDateFormatting('id_ID');

  // Load optional `.env` (gracefully falls back to Offline Local Mode if absent)
  await AppEnv.load();

  // Initialize Supabase if configured
  if (AppEnv.hasSupabaseConfig) {
    await Supabase.initialize(
      url: AppEnv.supabaseUrl,
      anonKey: AppEnv.supabaseAnonKey,
    );
  }

  // Open PowerSync local SQLite database (instant offline-first reads)
  await openLocalDatabase();
  await connectPowerSyncIfReady();

  runApp(const ProviderScope(child: DailyUseApp()));
}

class DailyUseApp extends ConsumerWidget {
  const DailyUseApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final router = ref.watch(routerProvider);
    final currentWs = ref.watch(currentWorkspaceProvider);
    final themeMode = ref.watch(themeModeProvider);
    final accent = AppTheme.parseHexColor(currentWs?.color);

    // Keep Android/iOS Home Screen Widget synced whenever tasks or workspace change
    ref.listen<AsyncValue<List<TaskModel>>>(tasksProvider, (_, next) {
      final list = next.value;
      if (list != null) {
        HomeWidgetService.syncProjectSummary(
          workspace: ref.read(currentWorkspaceProvider),
          tasks: list,
        );
      }
    });

    return MaterialApp.router(
      title: 'DailyUse',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(accent: accent),
      darkTheme: AppTheme.dark(accent: accent),
      themeMode: themeMode,
      routerConfig: router,
    );
  }
}
