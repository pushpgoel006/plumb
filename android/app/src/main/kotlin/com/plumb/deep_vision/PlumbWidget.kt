package com.plumb.deep_vision

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.content.Context
import android.content.Intent
import android.content.SharedPreferences
import android.widget.RemoteViews
import es.antonborri.home_widget.HomeWidgetProvider

/** Home-screen card: today's protein and calories, and this week's training days. */
class PlumbWidget : HomeWidgetProvider() {
    override fun onUpdate(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray,
        widgetData: SharedPreferences,
    ) {
        val open = PendingIntent.getActivity(
            context,
            0,
            Intent(context, MainActivity::class.java),
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
        )
        for (id in appWidgetIds) {
            val views = RemoteViews(context.packageName, R.layout.plumb_widget).apply {
                setTextViewText(R.id.protein, widgetData.getString("protein", "Protein —"))
                setTextViewText(R.id.kcal, widgetData.getString("kcal", "Calories —"))
                setTextViewText(R.id.week, widgetData.getString("week", "Open Plumb to sync"))
                setOnClickPendingIntent(R.id.root, open)
            }
            appWidgetManager.updateAppWidget(id, views)
        }
    }
}
