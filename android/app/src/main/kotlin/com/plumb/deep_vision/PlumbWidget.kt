package com.plumb.deep_vision

import android.appwidget.AppWidgetManager
import android.content.Context
import android.content.SharedPreferences
import android.content.res.ColorStateList
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Paint
import android.graphics.RectF
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.util.SizeF
import android.view.View
import android.widget.RemoteViews
import es.antonborri.home_widget.HomeWidgetLaunchIntent
import es.antonborri.home_widget.HomeWidgetProvider
import java.text.SimpleDateFormat
import java.util.Calendar
import java.util.Locale

/**
 * Home-screen card in the style of activity rings: protein (outer),
 * calories (middle) and this week's training days (inner), the numbers
 * beside them and one insight for right now.
 *
 * The app writes the numbers (see lib/home_widget_sync.dart). The widget
 * works out the day itself, so after the 4 AM diet rollover or on a new week
 * it resets without the app being opened.
 */
class PlumbWidget : HomeWidgetProvider() {

    override fun onUpdate(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray,
        widgetData: SharedPreferences,
    ) {
        for (id in appWidgetIds) {
            appWidgetManager.updateAppWidget(id, build(context, widgetData))
        }
    }

    override fun onAppWidgetOptionsChanged(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetId: Int,
        newOptions: Bundle,
    ) {
        onUpdate(context, appWidgetManager, intArrayOf(appWidgetId))
    }

    private enum class Size { COMPACT, WIDE, TALL }

    private class Theme(dark: Boolean) {
        val bg = if (dark) 0xFF1C1C1C.toInt() else 0xFFF8F8F8.toInt()
        val text = if (dark) 0xFFF5E8D8.toInt() else 0xFF1C1C1E.toInt()
        val muted = if (dark) 0xFFB8AA99.toInt() else 0xFF7C7C80.toInt()
        val protein = if (dark) 0xFFFF6F61.toInt() else 0xFFE5603B.toInt()
        val kcal = if (dark) 0xFFDAA520.toInt() else 0xFFD4A017.toInt()
        val week = if (dark) 0xFF6CC08A.toInt() else 0xFF3FA864.toInt()
        val over = if (dark) 0xFFFF4500.toInt() else 0xFFC62F2F.toInt()
        val pill = if (dark) 0xFF2A2725.toInt() else 0xFFECECEC.toInt()
        val onAccent = if (dark) 0xFF1C1C1C.toInt() else 0xFFFFFFFF.toInt()
    }

    /** Everything the widget shows, worked out once per update. */
    private class Day(data: SharedPreferences) {
        private fun num(data: SharedPreferences, key: String) =
            (data.all[key] as? Number)?.toInt() ?: 0

        val synced = data.contains("w_diet_day")
        val hour: Int
        val sameDay: Boolean
        val todayIndex: Int
        val sameWeek: Boolean

        init {
            val ymd = SimpleDateFormat("yyyy-MM-dd", Locale.US)
            val now = Calendar.getInstance()
            hour = now.get(Calendar.HOUR_OF_DAY)
            // The diet day runs 4 AM to 4 AM, like the app.
            val dietDay = (now.clone() as Calendar).apply { add(Calendar.HOUR_OF_DAY, -4) }
            sameDay = data.getString("w_diet_day", null) == ymd.format(dietDay.time)
            // Monday = 0 ... Sunday = 6.
            todayIndex = (now.get(Calendar.DAY_OF_WEEK) + 5) % 7
            val weekStart = (now.clone() as Calendar).apply { add(Calendar.DAY_OF_MONTH, -todayIndex) }
            sameWeek = data.getString("w_week_start", null) == ymd.format(weekStart.time)
        }

        val protein = if (sameDay) num(data, "w_protein") else 0
        val proteinTarget = num(data, "w_protein_target")
        val kcal = if (sameDay) num(data, "w_kcal") else 0
        val kcalTarget = num(data, "w_kcal_target")
        private val trained = if (sameWeek) num(data, "w_trained") else 0
        val days = Integer.bitCount(trained)
        val goal = num(data, "w_goal").takeIf { it > 0 } ?: 4
        val trainedToday = trained and (1 shl todayIndex) != 0
        val streak = num(data, "w_streak")
        val suggestion = data.getString("w_suggestion", "") ?: ""
        val kcalOver = kcalTarget > 0 && kcal > kcalTarget * 1.05

        fun fraction(value: Int, target: Int) =
            if (target > 0) (value.toFloat() / target).coerceIn(0f, 1f) else 0f

        /** The one thing most worth saying right now. */
        fun insight(): String {
            val proteinLeft = proteinTarget - protein
            val sessionsLeft = goal - days
            return when {
                !synced -> "Open Plumb once to set up this widget."
                kcalOver -> "${kcal - kcalTarget} kcal over today. Keep dinner light."
                proteinTarget > 0 && proteinLeft <= 0 && trainedToday ->
                    "Protein hit and trained today. Great day."
                proteinTarget > 0 && proteinLeft <= 0 -> "Protein goal hit."
                trainedToday && days >= goal ->
                    if (streak > 0) "Week goal reached. ${streak}-week streak." else "Week goal reached."
                trainedToday -> "Trained today. ${days} of ${goal} this week."
                hour >= 17 && proteinTarget > 0 -> "${proteinLeft} g protein to go today."
                sessionsLeft > 0 && suggestion.isNotEmpty() && suggestion != "Rest day" ->
                    "$suggestion suggested. $sessionsLeft more ${if (sessionsLeft == 1) "session" else "sessions"} this week."
                proteinTarget > 0 -> "${proteinLeft} g protein to go today."
                else -> "Rest and recover."
            }
        }
    }

    private fun build(context: Context, data: SharedPreferences): RemoteViews {
        val day = Day(data)
        val theme = Theme(data.getBoolean("w_dark", false))
        val rings = rings(context, day, theme)
        if (Build.VERSION.SDK_INT >= 31) {
            return RemoteViews(
                mapOf(
                    SizeF(110f, 110f) to views(context, day, theme, rings, Size.COMPACT),
                    SizeF(220f, 110f) to views(context, day, theme, rings, Size.WIDE),
                    SizeF(220f, 220f) to views(context, day, theme, rings, Size.TALL),
                )
            )
        }
        return views(context, day, theme, rings, Size.WIDE)
    }

    /** Three nested rings, each with a faint full track under its progress. */
    private fun rings(context: Context, day: Day, t: Theme): Bitmap {
        val px = (104 * context.resources.displayMetrics.density).toInt().coerceAtMost(400)
        val bmp = Bitmap.createBitmap(px, px, Bitmap.Config.ARGB_8888)
        val canvas = Canvas(bmp)
        val stroke = px * 0.105f
        val gap = px * 0.025f
        val paint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            style = Paint.Style.STROKE
            strokeWidth = stroke
            strokeCap = Paint.Cap.ROUND
        }
        val rings = listOf(
            t.protein to day.fraction(day.protein, day.proteinTarget),
            (if (day.kcalOver) t.over else t.kcal) to day.fraction(day.kcal, day.kcalTarget),
            t.week to day.fraction(day.days, day.goal),
        )
        for ((i, ring) in rings.withIndex()) {
            val (color, fraction) = ring
            val inset = stroke / 2 + i * (stroke + gap)
            val box = RectF(inset, inset, px - inset, px - inset)
            paint.color = Color.argb(60, Color.red(color), Color.green(color), Color.blue(color))
            canvas.drawArc(box, 0f, 360f, false, paint)
            if (fraction > 0f) {
                paint.color = color
                canvas.drawArc(box, -90f, (360f * fraction).coerceAtLeast(1f), false, paint)
            }
        }
        return bmp
    }

    private fun views(context: Context, day: Day, t: Theme, rings: Bitmap, size: Size): RemoteViews {
        val v = RemoteViews(context.packageName, R.layout.plumb_widget)
        val modern = Build.VERSION.SDK_INT >= 31

        if (modern) {
            v.setColorStateList(android.R.id.background, "setBackgroundTintList", ColorStateList.valueOf(t.bg))
        }
        v.setImageViewBitmap(R.id.rings, rings)

        fun stat(label: Int, value: Int, text: String, color: Int) {
            v.setTextColor(label, t.muted)
            v.setTextViewText(value, text)
            v.setTextColor(value, color)
        }
        stat(R.id.protein_label, R.id.protein_value,
            if (day.proteinTarget > 0) "${day.protein}/${day.proteinTarget} g" else "${day.protein} g", t.protein)
        stat(R.id.kcal_label, R.id.kcal_value,
            if (day.kcalTarget > 0) "${day.kcal}/${day.kcalTarget}" else "${day.kcal}",
            if (day.kcalOver) t.over else t.kcal)
        stat(R.id.week_label, R.id.week_value, "${day.days}/${day.goal} days", t.week)

        v.setTextViewText(R.id.insight, day.insight())
        v.setTextColor(R.id.insight, t.text)

        // Quick actions, on the tall size only.
        val actions = listOf(
            Triple(R.id.act_food, R.id.act_food_icon, R.id.act_food_label) to "food",
            Triple(R.id.act_workout, R.id.act_workout_icon, R.id.act_workout_label) to "workout",
            Triple(R.id.act_camera, R.id.act_camera_icon, R.id.act_camera_label) to "camera",
            Triple(R.id.act_coach, R.id.act_coach_icon, R.id.act_coach_label) to "coach",
        )
        for ((i, entry) in actions.withIndex()) {
            val (ids, target) = entry
            val primary = i == 0
            v.setOnClickPendingIntent(ids.first, open(context, target))
            if (modern) {
                v.setColorStateList(ids.first, "setBackgroundTintList",
                    ColorStateList.valueOf(if (primary) t.protein else t.pill))
            }
            val fg = if (primary) t.onAccent else t.text
            v.setInt(ids.second, "setColorFilter", fg)
            v.setTextColor(ids.third, fg)
        }
        v.setOnClickPendingIntent(android.R.id.background, open(context, "today"))
        v.setOnClickPendingIntent(R.id.rings, open(context, "diet"))
        v.setOnClickPendingIntent(R.id.protein_row, open(context, "diet"))
        v.setOnClickPendingIntent(R.id.kcal_row, open(context, "diet"))
        v.setOnClickPendingIntent(R.id.week_row, open(context, "workout"))

        // The small size is just the rings and the insight.
        v.setViewVisibility(R.id.stats, if (size == Size.COMPACT) View.GONE else View.VISIBLE)
        v.setViewVisibility(R.id.actions, if (size == Size.TALL) View.VISIBLE else View.GONE)
        v.setInt(R.id.insight, "setMaxLines", if (size == Size.COMPACT) 1 else 2)
        return v
    }

    private fun open(context: Context, target: String) =
        HomeWidgetLaunchIntent.getActivity(context, MainActivity::class.java, Uri.parse("plumb://$target"))
}
