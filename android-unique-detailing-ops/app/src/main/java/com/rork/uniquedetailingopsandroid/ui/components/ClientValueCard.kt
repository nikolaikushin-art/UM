package com.rork.uniquedetailingopsandroid.ui.components

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.VerifiedUser
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.rork.uniquedetailingopsandroid.data.ClientInsights
import com.rork.uniquedetailingopsandroid.data.Fmt
import com.rork.uniquedetailingopsandroid.data.Job
import com.rork.uniquedetailingopsandroid.data.L10n
import com.rork.uniquedetailingopsandroid.data.StudioState
import com.rork.uniquedetailingopsandroid.ui.theme.Brand

/**
 * Client page → what this client is worth and which protection or care
 * services come due on their cars. Same as web and iOS ClientValueCard.
 */
@Composable
fun ClientValueCard(state: StudioState, jobs: List<Job>) {
    val insights = remember(jobs, state.services, state.now) { ClientInsights.of(jobs, state.services, state.now) }
    if (insights.visits == 0) return
    val money = state.role.canSeeMoney
    BrandCard {
        Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
            SectionHeader(
                L10n.t("Kliento vertė", "Client value", "Ценность клиента"),
                insights.firstVisit?.let { val d = Fmt.longDate(it); L10n.t("nuo $d", "since $d", "с $d") },
            )
            Row(horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                if (money) StatBlock(L10n.t("Išleido", "Spent", "Потратил"), Fmt.money(insights.spent), Modifier.weight(1f))
                StatBlock(L10n.t("Vizitai", "Visits", "Визиты"), insights.visits.toString(), Modifier.weight(1f))
            }
            Row(horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                if (money) StatBlock(L10n.t("Vidutinis čekis", "Average check", "Средний чек"), Fmt.money(insights.average), Modifier.weight(1f))
                StatBlock(L10n.t("Paskutinis vizitas", "Last visit", "Последний визит"), insights.lastVisit?.let { Fmt.longDate(it) } ?: "—", Modifier.weight(1f))
            }
            if (money && insights.upcoming > 0) {
                Text(
                    L10n.t("Užregistruota dar už ${Fmt.money(insights.upcoming)}.", "Booked for another ${Fmt.money(insights.upcoming)}.", "Записано ещё на ${Fmt.money(insights.upcoming)}."),
                    fontSize = 13.sp,
                    color = Brand.colors.textSecondary,
                )
            }
            if (insights.plan.isNotEmpty()) {
                HorizontalDivider(color = Brand.colors.divider)
                Text(L10n.t("Priežiūros planas", "Care plan", "План ухода").uppercase(), fontSize = 12.sp, fontWeight = FontWeight.SemiBold, color = Brand.colors.textTertiary)
                insights.plan.forEach { item ->
                    Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                        Icon(Icons.Filled.VerifiedUser, contentDescription = null, tint = Brand.colors.textTertiary, modifier = Modifier.size(17.dp))
                        Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                            Text(item.service, fontSize = 14.sp, fontWeight = FontWeight.SemiBold, color = Brand.colors.textPrimary, maxLines = 2, overflow = TextOverflow.Ellipsis)
                            Text(
                                "${item.vehicle} · ${L10n.t("kartoti", "repeat by", "повторить")} ${Fmt.longDate(item.due)}",
                                fontSize = 12.sp, color = Brand.colors.textSecondary, maxLines = 1, overflow = TextOverflow.Ellipsis,
                            )
                        }
                        val (title, tint) = when (item.state) {
                            ClientInsights.PlanState.OK -> L10n.t("Galioja", "Valid", "Действует") to Brand.colors.success
                            ClientInsights.PlanState.SOON -> L10n.t("Netrukus", "Due soon", "Скоро") to Brand.colors.warning
                            ClientInsights.PlanState.OVERDUE -> L10n.t("Laikas kartoti", "Due now", "Пора повторить") to Brand.colors.accent
                        }
                        Text(
                            title,
                            Modifier.clip(RoundedCornerShape(50)).background(tint.copy(alpha = 0.12f)).padding(horizontal = 8.dp, vertical = 4.dp),
                            fontSize = 11.sp, fontWeight = FontWeight.SemiBold, color = tint, maxLines = 1,
                        )
                    }
                }
            }
        }
    }
}
