package com.rork.uniquedetailingopsandroid.ui.screens

import com.rork.uniquedetailingopsandroid.data.L10n
import com.rork.uniquedetailingopsandroid.data.Tr

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Delete
import androidx.compose.material.icons.filled.Notifications
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.rork.uniquedetailingopsandroid.data.AppStore
import com.rork.uniquedetailingopsandroid.data.Fmt
import com.rork.uniquedetailingopsandroid.data.StudioState
import com.rork.uniquedetailingopsandroid.ui.components.BrandSheet
import com.rork.uniquedetailingopsandroid.ui.components.EmptyState
import com.rork.uniquedetailingopsandroid.ui.components.SecondaryButton
import com.rork.uniquedetailingopsandroid.ui.theme.Brand

/**
 * Events by orders, warehouse and money. Opening the list is what marks it
 * read — a badge that survives the person looking at it is noise.
 */
@Composable
fun NotificationsSheet(store: AppStore, state: StudioState, onDismiss: () -> Unit) {
    LaunchedEffect(Unit) { store.markNotificationsRead() }

    BrandSheet(title = L10n.t("Pranešimai", "Notifications", "Уведомления"), onDismiss = onDismiss) {
        if (state.notifications.isEmpty()) {
            EmptyState(
                icon = Icons.Filled.Notifications,
                title = L10n.t("Pranešimų nėra", "No notifications", "Уведомлений нет"),
                message = L10n.t("Čia atsiras užsakymų, sandėlio ir mokėjimų įvykiai.", "Order, stock and payment events will appear here.", "Здесь появятся события по заказам, складу и оплатам."),
            )
        } else {
            state.notifications.forEach { entry ->
                Row(Modifier.fillMaxWidth()) {
                    Box(
                        Modifier
                            .padding(top = 5.dp)
                            .size(8.dp)
                            .clip(CircleShape)
                            .background(
                                if (entry.isRead) Brand.colors.textTertiary else Brand.colors.accent,
                            ),
                    )
                    Spacer(Modifier.width(10.dp))
                    Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                        Text(
                            text = entry.title,
                            fontSize = 14.sp,
                            fontWeight = FontWeight.SemiBold,
                            color = Brand.colors.textPrimary,
                        )
                        Text(
                            text = entry.message,
                            fontSize = 12.sp,
                            color = Brand.colors.textSecondary,
                        )
                        Text(
                            text = Fmt.historyDate(entry.date),
                            fontSize = 11.sp,
                            color = Brand.colors.textTertiary,
                        )
                    }
                }
            }

            SecondaryButton(
                title = L10n.t("Išvalyti viską", "Clear all", "Очистить всё"),
                icon = Icons.Filled.Delete,
                modifier = Modifier.fillMaxWidth(),
            ) { store.clearNotifications() }
        }
    }
}
