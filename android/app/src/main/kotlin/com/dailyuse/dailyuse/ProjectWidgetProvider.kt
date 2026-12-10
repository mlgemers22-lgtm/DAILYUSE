package com.dailyuse.dailyuse

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.Context
import android.content.Intent
import android.view.View
import android.widget.RemoteViews
import es.antonborri.home_widget.HomeWidgetPlugin

class ProjectWidgetProvider : AppWidgetProvider() {
    override fun onUpdate(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray
    ) {
        val widgetData = HomeWidgetPlugin.getData(context)

        for (appWidgetId in appWidgetIds) {
            val views = RemoteViews(context.packageName, R.layout.project_widget)

            val wsName = widgetData.getString("ws_name", "DailyUse")
            val progressText = widgetData.getString("ws_progress", "Buka DailyUse untuk memuat proyek")
            val progressPct = widgetData.getInt("ws_progress_pct", 0)
            val task1 = widgetData.getString("task_1", "☐ Belum ada tugas aktif") ?: ""
            val task2 = widgetData.getString("task_2", "") ?: ""
            val task3 = widgetData.getString("task_3", "") ?: ""
            val updatedAt = widgetData.getString("updated_at", "") ?: ""

            views.setTextViewText(R.id.widget_ws_name, wsName)
            views.setTextViewText(R.id.widget_progress_text, progressText)
            views.setProgressBar(R.id.widget_progress_bar, 100, progressPct, false)
            views.setTextViewText(R.id.widget_updated_at, updatedAt)

            views.setTextViewText(R.id.widget_task_1, task1)
            views.setViewVisibility(R.id.widget_task_2, if (task2.isEmpty()) View.GONE else View.VISIBLE)
            views.setTextViewText(R.id.widget_task_2, task2)
            views.setViewVisibility(R.id.widget_task_3, if (task3.isEmpty()) View.GONE else View.VISIBLE)
            views.setTextViewText(R.id.widget_task_3, task3)

            // Tap widget to open DailyUse
            val launchIntent = Intent(context, MainActivity::class.java)
            val pendingIntent = PendingIntent.getActivity(
                context,
                0,
                launchIntent,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
            )
            views.setOnClickPendingIntent(R.id.widget_root, pendingIntent)

            appWidgetManager.updateAppWidget(appWidgetId, views)
        }
    }
}
