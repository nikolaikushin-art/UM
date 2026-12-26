package com.rork.uniquedetailingopsandroid.ui.components

import android.content.ActivityNotFoundException
import android.content.Intent
import android.net.Uri
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.Chat
import androidx.compose.material.icons.filled.EventRepeat
import androidx.compose.material.icons.filled.Sms
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.rork.uniquedetailingopsandroid.data.AppStore
import com.rork.uniquedetailingopsandroid.data.Fmt
import com.rork.uniquedetailingopsandroid.data.L10n
import com.rork.uniquedetailingopsandroid.data.Permission
import com.rork.uniquedetailingopsandroid.data.PublicLinks
import com.rork.uniquedetailingopsandroid.data.StudioState
import com.rork.uniquedetailingopsandroid.data.WinBack
import com.rork.uniquedetailingopsandroid.ui.theme.Brand

private const val COLLAPSED = 4

/**
 * Clients → "Time to come back": who to invite again, with a one-tap invitation
 * (WhatsApp or SMS) from the person's own apps. Sending records a repeat-visit
 * lead, so the client drops off the list on every device and waits in Leads for
 * a follow-up call in 3 days. Same as web WinBackCard and iOS WinBackCard.
 */
@Composable
fun WinBackCard(store: AppStore, state: StudioState) {
    val rows = remember(state.jobs, state.services, state.leads, state.customers, state.now) {
        WinBack.rows(state.jobs, state.services, state.leads, state.customers, state.now)
    }
    if (!state.can(Permission.CLIENTS_CREATE) || rows.isEmpty()) return
    val context = LocalContext.current
    var expanded by remember { mutableStateOf(false) }
    var bookUrl by remember { mutableStateOf<String?>(null) }
    var notice by remember { mutableStateOf<String?>(null) }

    LaunchedEffect(Unit) {
        if (!store.publicLinks.available) return@LaunchedEffect
        bookUrl = runCatching { store.publicLinks.bookingSettings() }.getOrNull()?.takeIf { it.enabled }?.let { PublicLinks.BOOKING_URL }
    }

    fun invite(row: WinBack.Row, whatsapp: Boolean) {
        val number = com.rork.uniquedetailingopsandroid.ui.components.PhoneNumber.international(row.phone)
        if (number == null) {
            notice = L10n.t("${row.name}: neteisingas telefono numeris.", "${row.name}: the phone number is not valid.", "${row.name}: неверный номер телефона.")
            return
        }
        val text = WinBack.text(row, state.studioProfile.name, bookUrl)
        val intent = if (whatsapp) {
            Intent(Intent.ACTION_VIEW, Uri.parse("https://wa.me/${number.filter(Char::isDigit)}?text=${Uri.encode(text)}"))
        } else {
            Intent(Intent.ACTION_SENDTO, Uri.parse("smsto:$number")).putExtra("sms_body", text)
        }.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        try {
            context.startActivity(intent)
        } catch (_: ActivityNotFoundException) {
            val app = if (whatsapp) "WhatsApp" else "SMS"
            notice = L10n.t("$app šiame įrenginyje neįdiegtas.", "$app is not installed on this device.", "$app не установлен на этом устройстве.")
            return
        }
        store.addLead(WinBack.lead(row, if (whatsapp) "WhatsApp" else "SMS"))
        val first = row.name.split(" ").first()
        notice = L10n.t(
            "$first pakviestas. Priminimas paskambinti — po 3 dienų, Užklausose.",
            "$first invited. A call-back reminder is in Leads in 3 days.",
            "$first приглашён. Напоминание перезвонить — через 3 дня, в Заявках.",
        )
    }

    BrandCard {
        Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
            SectionHeader(L10n.t("Laikas sugrįžti", "Time to come back", "Пора вернуться"), rows.size.toString())
            Text(
                L10n.t(
                    "Klientai, kuriems laikas pakartoti paslaugą arba kurie seniai lankėsi. Kvietimas — vienu paspaudimu.",
                    "Clients due for a repeat service or not seen for a while. One tap sends the invitation.",
                    "Клиенты, которым пора повторить услугу или которые давно не были. Приглашение — в одно касание.",
                ),
                fontSize = 13.sp,
                color = Brand.colors.textSecondary,
            )
            Column {
                (if (expanded) rows else rows.take(COLLAPSED)).forEachIndexed { index, row ->
                    if (index > 0) HorizontalDivider(color = Brand.colors.divider)
                    Row(Modifier.padding(vertical = 10.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                        val repeat = row.kind == WinBack.Kind.REPEAT
                        Box(
                            Modifier
                                .size(40.dp)
                                .clip(CircleShape)
                                .background(if (repeat) Brand.colors.accent.copy(alpha = 0.12f) else Brand.colors.surfaceElevated),
                            contentAlignment = Alignment.Center,
                        ) {
                            Icon(Icons.Filled.EventRepeat, contentDescription = null, tint = if (repeat) Brand.colors.accent else Brand.colors.textSecondary, modifier = Modifier.size(19.dp))
                        }
                        Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                            Text(row.name, fontSize = 15.sp, fontWeight = FontWeight.SemiBold, color = Brand.colors.textPrimary, maxLines = 1, overflow = TextOverflow.Ellipsis)
                            Text(reason(row, state.role.canSeeMoney), fontSize = 12.sp, color = Brand.colors.textSecondary, maxLines = 2, overflow = TextOverflow.Ellipsis)
                        }
                        InviteButton(Icons.AutoMirrored.Filled.Chat, Color(0xFF25D366), L10n.t("Pakviesti per WhatsApp: ${row.name}", "Invite on WhatsApp: ${row.name}", "Пригласить в WhatsApp: ${row.name}")) { invite(row, true) }
                        InviteButton(Icons.Filled.Sms, Color(0xFF34C759), L10n.t("Pakviesti SMS žinute: ${row.name}", "Invite by SMS: ${row.name}", "Пригласить по SMS: ${row.name}")) { invite(row, false) }
                    }
                }
            }
            if (rows.size > COLLAPSED) {
                Text(
                    if (expanded) L10n.t("Rodyti mažiau", "Show less", "Свернуть") else L10n.t("Rodyti visus · ${rows.size}", "Show all · ${rows.size}", "Показать всех · ${rows.size}"),
                    modifier = Modifier
                        .heightIn(min = 44.dp)
                        .clickable(role = Role.Button) { expanded = !expanded }
                        .padding(vertical = 12.dp),
                    fontSize = 14.sp,
                    fontWeight = FontWeight.SemiBold,
                    color = Brand.colors.accent,
                )
            }
            notice?.let {
                Text(
                    it,
                    Modifier
                        .fillMaxWidth()
                        .clip(RoundedCornerShape(10.dp))
                        .background(Brand.colors.success.copy(alpha = 0.1f))
                        .padding(horizontal = 12.dp, vertical = 8.dp),
                    fontSize = 13.sp,
                    color = Brand.colors.success,
                )
            }
        }
    }
}

@Composable
private fun InviteButton(icon: androidx.compose.ui.graphics.vector.ImageVector, tint: Color, label: String, onClick: () -> Unit) {
    Box(
        Modifier
            .size(44.dp)
            .clip(CircleShape)
            .background(Brand.colors.surfaceElevated)
            .clickable(role = Role.Button, onClick = onClick)
            .semantics { contentDescription = label },
        contentAlignment = Alignment.Center,
    ) {
        Icon(icon, contentDescription = null, tint = tint, modifier = Modifier.size(19.dp))
    }
}

private fun reason(row: WinBack.Row, money: Boolean): String = buildList {
    if (row.vehicle.isNotBlank()) add(row.vehicle)
    val due = row.due
    if (row.kind == WinBack.Kind.REPEAT && due != null) {
        add(row.service)
        add(
            if (due < System.currentTimeMillis()) L10n.t("terminas buvo ${Fmt.longDate(due)}", "was due ${Fmt.longDate(due)}", "срок был ${Fmt.longDate(due)}")
            else L10n.t("terminas ${Fmt.longDate(due)}", "due ${Fmt.longDate(due)}", "срок ${Fmt.longDate(due)}"),
        )
    } else {
        add(L10n.t("nesilankė ${row.months} mėn.", "no visit for ${row.months} months", "не был ${row.months} мес."))
    }
    add(L10n.t("${row.visits} viz.", "${row.visits} visits", "${row.visits} виз."))
    if (money && row.spent > 0) add(Fmt.money(row.spent))
}.joinToString(" · ")
