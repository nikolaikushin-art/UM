package com.rork.uniquedetailingopsandroid.ui.components

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.view.View
import android.widget.RemoteViews
import com.rork.uniquedetailingopsandroid.MainActivity
import com.rork.uniquedetailingopsandroid.R
import com.rork.uniquedetailingopsandroid.data.Fmt
import com.rork.uniquedetailingopsandroid.data.JobStatus
import com.rork.uniquedetailingopsandroid.data.L10n
import com.rork.uniquedetailingopsandroid.data.StudioState
import org.json.JSONArray
import org.json.JSONObject
import java.util.Calendar

/**
 * Android Home Screen widget — the counterpart of the iPhone widget: today's
 * cars, how many are in work and done, revenue (only for roles that see money)
 * and the next bookings. The app writes a small snapshot with every change;
 * the widget only draws it. No client names or phone numbers: a Home Screen
 * is seen by anyone nearby.
 */
object TodayWidget {
    private const val PREFS = "umw.widget"
    private const val KEY = "today"
    private var lastWritten: String? = null

    /** The snapshot for the signed-in person, or null when signed out. */
    fun snapshot(state: StudioState, now: Long = System.currentTimeMillis()): JSONObject? {
        if (!state.isSignedIn) return null
        val dayStart = Calendar.getInstance().apply {
            timeInMillis = now; set(Calendar.HOUR_OF_DAY, 0); set(Calendar.MINUTE, 0); set(Calendar.SECOND, 0); set(Calendar.MILLISECOND, 0)
        }.timeInMillis
        val dayEnd = Calendar.getInstance().apply { timeInMillis = dayStart; add(Calendar.DAY_OF_MONTH, 1) }.timeInMillis
        val today = state.jobs.filter { it.start < dayEnd && it.end > dayStart }
        val inWork = today.count { it.status == JobStatus.IN_PROGRESS }
        val done = state.jobs.count { it.status == JobStatus.DONE && (it.completedAt ?: it.end) in dayStart until dayEnd }
        val revenue = state.jobs.filter { it.status == JobStatus.DONE && (it.completedAt ?: it.end) in dayStart until dayEnd }.sumOf { it.total }
        val items = JSONArray()
        state.jobs.filter { it.end > now && it.status != JobStatus.DONE }.sortedBy { it.start }.take(8).forEach { job ->
            val prefix = if (job.status == JobStatus.IN_PROGRESS) "● " else if (job.status == JobStatus.READY) "✓ " else ""
            items.put(JSONObject().put("end", job.end).put("text", "${Fmt.time(job.start)}  $prefix${job.vehicle} · ${job.service}"))
        }
        return JSONObject()
            .put("day", dayStart)
            .put("title", L10n.t("ŠIANDIEN", "TODAY", "СЕГОДНЯ"))
            .put("big", cars(today.size))
            .put("line", L10n.t("Darbe $inWork · atiduota $done", "In work $inWork · handed over $done", "В работе $inWork · выдано $done"))
            .put("money", if (state.role.canSeeMoney) Fmt.money(revenue) else "")
            .put("empty", L10n.t("Daugiau užsakymų šiandien nėra", "No more bookings today", "Больше записей сегодня нет"))
            .put("items", items)
    }

    private fun cars(count: Int): String = when (L10n.t("lt", "en", "ru")) {
        "en" -> if (count == 1) "1 car" else "$count cars"
        "ru" -> {
            val m10 = count % 10; val m100 = count % 100
            "$count " + if (m10 == 1 && m100 != 11) "машина" else if (m10 in 2..4 && m100 !in 12..14) "машины" else "машин"
        }
        else -> {
            val m10 = count % 10; val m100 = count % 100
            "$count " + if (m10 == 1 && m100 != 11) "automobilis" else if (m10 == 0 || m100 in 11..19) "automobilių" else "automobiliai"
        }
    }

    /** Saves the snapshot and redraws the widgets when it changed. */
    fun publish(context: Context, snapshot: JSONObject?) {
        val text = snapshot?.toString() ?: ""
        if (text == lastWritten) return
        lastWritten = text
        context.getSharedPreferences(PREFS, Context.MODE_PRIVATE).edit().putString(KEY, text).apply()
        val manager = AppWidgetManager.getInstance(context)
        val ids = manager.getAppWidgetIds(ComponentName(context, TodayWidgetProvider::class.java))
        if (ids.isNotEmpty()) TodayWidgetProvider.draw(context, manager, ids)
    }

    internal fun load(context: Context): JSONObject? =
        context.getSharedPreferences(PREFS, Context.MODE_PRIVATE).getString(KEY, null)?.takeIf { it.isNotEmpty() }?.let { runCatching { JSONObject(it) }.getOrNull() }
}

class TodayWidgetProvider : AppWidgetProvider() {
    override fun onUpdate(context: Context, appWidgetManager: AppWidgetManager, appWidgetIds: IntArray) {
        draw(context, appWidgetManager, appWidgetIds)
    }

    companion object {
        private val rows = intArrayOf(R.id.widget_row1, R.id.widget_row2, R.id.widget_row3)

        fun draw(context: Context, manager: AppWidgetManager, ids: IntArray) {
            val views = RemoteViews(context.packageName, R.layout.widget_today)
            val open = PendingIntent.getActivity(
                context, 1,
                Intent(context, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP),
                PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
            )
            views.setOnClickPendingIntent(R.id.widget_root, open)
            val snapshot = TodayWidget.load(context)
            val now = System.currentTimeMillis()
            val startOfToday = Calendar.getInstance().apply {
                set(Calendar.HOUR_OF_DAY, 0); set(Calendar.MINUTE, 0); set(Calendar.SECOND, 0); set(Calendar.MILLISECOND, 0)
            }.timeInMillis
            if (snapshot == null) {
                views.setTextViewText(R.id.widget_title, "UNIQUE MOTORWORKS")
                views.setTextViewText(R.id.widget_big, "—")
                views.setTextViewText(R.id.widget_line, "Prisijunkite programėlėje · Sign in in the app")
                views.setTextViewText(R.id.widget_money, "")
                rows.forEach { views.setViewVisibility(it, View.GONE) }
            } else {
                // A snapshot from an earlier day: the counts no longer apply until the app opens.
                val fresh = snapshot.optLong("day") == startOfToday
                views.setTextViewText(R.id.widget_title, snapshot.optString("title"))
                views.setTextViewText(R.id.widget_big, if (fresh) snapshot.optString("big") else "—")
                views.setTextViewText(R.id.widget_line, if (fresh) snapshot.optString("line") else "")
                views.setTextViewText(R.id.widget_money, if (fresh) snapshot.optString("money") else "")
                val items = snapshot.optJSONArray("items") ?: JSONArray()
                val upcoming = (0 until items.length()).map { items.getJSONObject(it) }.filter { it.optLong("end") > now }.map { it.optString("text") }
                rows.forEachIndexed { index, id ->
                    val text = upcoming.getOrNull(index) ?: if (index == 0) snapshot.optString("empty") else null
                    if (text == null) {
                        views.setViewVisibility(id, View.GONE)
                    } else {
                        views.setViewVisibility(id, View.VISIBLE)
                        views.setTextViewText(id, text)
                    }
                }
            }
            ids.forEach { manager.updateAppWidget(it, views) }
        }
    }
}
