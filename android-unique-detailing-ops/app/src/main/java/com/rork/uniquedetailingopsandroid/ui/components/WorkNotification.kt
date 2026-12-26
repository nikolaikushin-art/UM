package com.rork.uniquedetailingopsandroid.ui.components

import android.Manifest
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build
import androidx.core.app.NotificationCompat
import androidx.core.app.NotificationManagerCompat
import androidx.core.content.ContextCompat
import com.rork.uniquedetailingopsandroid.MainActivity
import com.rork.uniquedetailingopsandroid.R
import com.rork.uniquedetailingopsandroid.data.Job
import com.rork.uniquedetailingopsandroid.data.JobStatus
import com.rork.uniquedetailingopsandroid.data.L10n
import com.rork.uniquedetailingopsandroid.data.StaffMember

/**
 * The car in the bay, on the lock screen and in the notification shade: steps
 * done, the next step and a countdown to the planned finish — Android's
 * counterpart of the iPhone Live Activity. Posted and updated by the app, no
 * server; shows "Ready" for 15 minutes at the end. No client names or phones.
 */
object WorkNotification {
    private const val CHANNEL = "work"
    private const val ID = 4201
    private var last: Target? = null
    private var lastJobId: String? = null

    data class Target(val jobId: String, val vehicle: String, val service: String, val bay: Int, val done: Int, val total: Int, val step: String, val end: Long)

    private fun key(name: String) = name.trim().lowercase().split(Regex("\\s+")).filter { it.isNotEmpty() }.joinToString(" ")

    /** The order in the bay assigned to this person (the earliest started), if any. */
    fun target(jobs: List<Job>, me: StaffMember?): Target? {
        me ?: return null
        val mine = key(me.fullName)
        val job = jobs.filter { it.status == JobStatus.IN_PROGRESS && key(it.assignedTo) == mine }.minByOrNull { it.start } ?: return null
        return Target(job.id, job.vehicle, job.service, job.bay, job.steps.count { it.isDone }, job.steps.size, job.steps.firstOrNull { !it.isDone }?.title ?: "", job.end)
    }

    fun canPost(context: Context): Boolean =
        Build.VERSION.SDK_INT < 33 || ContextCompat.checkSelfPermission(context, Manifest.permission.POST_NOTIFICATIONS) == PackageManager.PERMISSION_GRANTED

    fun apply(context: Context, target: Target?, jobs: List<Job>) {
        if (target == last) return
        val previous = lastJobId
        last = target
        lastJobId = target?.jobId ?: lastJobId
        if (!canPost(context)) return
        val manager = NotificationManagerCompat.from(context)
        if (Build.VERSION.SDK_INT >= 26) {
            val channel = NotificationChannel(CHANNEL, L10n.t("Darbas su automobiliu", "Car in the bay", "Работа с машиной"), NotificationManager.IMPORTANCE_LOW)
            channel.setShowBadge(false)
            (context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager).createNotificationChannel(channel)
        }
        val open = PendingIntent.getActivity(
            context, 0,
            Intent(context, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP),
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
        )
        val base = NotificationCompat.Builder(context, CHANNEL)
            .setSmallIcon(R.drawable.ic_notification)
            .setColor(0xFFE8123F.toInt())
            .setContentIntent(open)
            .setOnlyAlertOnce(true)
            .setVisibility(NotificationCompat.VISIBILITY_PUBLIC)
            .setCategory(NotificationCompat.CATEGORY_PROGRESS)

        try {
            if (target == null) {
                val finished = previous?.let { id -> jobs.firstOrNull { it.id == id } }?.takeIf { it.status == JobStatus.READY || it.status == JobStatus.DONE }
                if (finished == null) {
                    manager.cancel(ID)
                } else {
                    manager.notify(
                        ID,
                        base.setContentTitle("${finished.vehicle} · ${L10n.t("paruošta", "ready", "готово")}")
                            .setContentText(L10n.t("Visi darbai atlikti", "All steps done", "Все этапы выполнены"))
                            .setProgress(1, 1, false)
                            .setOngoing(false)
                            .setAutoCancel(true)
                            .setTimeoutAfter(15 * 60_000L)
                            .build(),
                    )
                }
                return
            }
            val next = if (target.step.isEmpty()) L10n.t("Liko patikra", "Final check left", "Осталась проверка") else L10n.t("Toliau: ${target.step}", "Next: ${target.step}", "Далее: ${target.step}")
            val overdue = target.end <= System.currentTimeMillis()
            manager.notify(
                ID,
                base.setContentTitle("${target.vehicle} · ${target.done}/${target.total}")
                    .setContentText(next)
                    .setSubText(if (overdue) L10n.t("vėluoja", "overdue", "опаздывает") else "${target.service} · ${L10n.t("vieta", "bay", "пост")} ${target.bay}")
                    .setProgress(maxOf(target.total, 1), target.done, false)
                    .setOngoing(true)
                    .setShowWhen(!overdue)
                    .setWhen(target.end)
                    .setUsesChronometer(!overdue)
                    .setChronometerCountDown(!overdue)
                    .build(),
            )
        } catch (_: SecurityException) {
            // Permission withdrawn in system settings: nothing to show.
        }
    }
}
