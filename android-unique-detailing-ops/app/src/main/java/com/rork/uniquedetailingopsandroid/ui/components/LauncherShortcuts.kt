package com.rork.uniquedetailingopsandroid.ui.components

import android.content.Context
import android.content.Intent
import androidx.core.content.pm.ShortcutInfoCompat
import androidx.core.content.pm.ShortcutManagerCompat
import androidx.core.graphics.drawable.IconCompat
import com.rork.uniquedetailingopsandroid.MainActivity
import com.rork.uniquedetailingopsandroid.QuickLaunch
import com.rork.uniquedetailingopsandroid.R
import com.rork.uniquedetailingopsandroid.data.L10n
import com.rork.uniquedetailingopsandroid.data.StaffRole

/** Shortcuts on the app icon, by role and in the app's language (same set as iOS quick actions). */
fun installLauncherShortcuts(context: Context, role: StaffRole?) {
    runCatching {
        if (role == null) {
            ShortcutManagerCompat.removeAllDynamicShortcuts(context)
            return
        }
        fun shortcut(id: String, label: String) = ShortcutInfoCompat.Builder(context, id)
            .setShortLabel(label)
            .setIcon(IconCompat.createWithResource(context, R.mipmap.ic_launcher))
            .setIntent(Intent(context, MainActivity::class.java).setAction(Intent.ACTION_VIEW).putExtra(QuickLaunch.EXTRA, id))
            .build()
        val frontDesk = role != StaffRole.MASTER
        val list = buildList {
            if (frontDesk) add(shortcut("new", L10n.t("Naujas užsakymas", "New order", "Новый заказ")))
            add(shortcut("today", L10n.t("Šiandien", "Today", "Сегодня")))
            add(shortcut("orders", L10n.t("Užsakymai", "Orders", "Заказы")))
            if (frontDesk) add(shortcut("share", L10n.t("Registracijos nuoroda", "Booking link", "Ссылка на запись")))
        }
        ShortcutManagerCompat.setDynamicShortcuts(context, list.take(ShortcutManagerCompat.getMaxShortcutCountPerActivity(context).coerceAtLeast(1)))
    }
}
