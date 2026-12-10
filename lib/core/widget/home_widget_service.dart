import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:home_widget/home_widget.dart';

import '../../features/tasks/data/task_repository.dart';
import '../utils/formatters.dart';

/// Syncs active Workspace / Project progress & top 3 tasks to the native
/// Android AppWidget (`ProjectWidgetProvider`) and iOS WidgetKit (`DailyUseWidget`).
/// Safely no-ops on desktop/web platforms.
class HomeWidgetService {
  HomeWidgetService._();

  static const String _androidProviderName = 'ProjectWidgetProvider';
  static const String _iosWidgetName = 'DailyUseWidget';

  static bool get isSupported =>
      !kIsWeb && (Platform.isAndroid || Platform.isIOS);

  static Future<void> syncProjectSummary({
    required WorkspaceModel? workspace,
    required List<TaskModel> tasks,
  }) async {
    if (!isSupported || workspace == null) return;

    try {
      final total = tasks.length;
      final done = tasks.where((t) => t.isDone).length;
      final pct = total == 0 ? 0 : ((done / total) * 100).round();
      final activeTasks = tasks.where((t) => !t.isDone).take(3).toList();

      await Future.wait([
        HomeWidget.saveWidgetData<String>('ws_name', workspace.name),
        HomeWidget.saveWidgetData<String>(
          'ws_progress',
          total == 0 ? 'Belum ada tugas' : '$done/$total tugas selesai ($pct%)',
        ),
        HomeWidget.saveWidgetData<int>('ws_progress_pct', pct),
        HomeWidget.saveWidgetData<String>(
          'task_1',
          activeTasks.isNotEmpty
              ? '☐ ${activeTasks[0].title}'
              : '✓ Semua tugas selesai!',
        ),
        HomeWidget.saveWidgetData<String>(
          'task_2',
          activeTasks.length > 1 ? '☐ ${activeTasks[1].title}' : '',
        ),
        HomeWidget.saveWidgetData<String>(
          'task_3',
          activeTasks.length > 2 ? '☐ ${activeTasks[2].title}' : '',
        ),
        HomeWidget.saveWidgetData<String>(
          'updated_at',
          'Diperbarui ${formatTime(DateTime.now())}',
        ),
      ]);

      await HomeWidget.updateWidget(
        androidName: _androidProviderName,
        iOSName: _iosWidgetName,
      );
    } catch (e) {
      debugPrint('[HomeWidgetService] Gagal update widget: $e');
    }
  }
}
