package com.rork.uniquedetailingopsandroid.ui.screens

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.rork.uniquedetailingopsandroid.data.AppStore
import com.rork.uniquedetailingopsandroid.data.Fmt
import com.rork.uniquedetailingopsandroid.data.L10n
import com.rork.uniquedetailingopsandroid.data.Offer
import com.rork.uniquedetailingopsandroid.data.OfferKind
import com.rork.uniquedetailingopsandroid.data.Pricing
import com.rork.uniquedetailingopsandroid.data.StudioState
import com.rork.uniquedetailingopsandroid.ui.components.BrandCard
import com.rork.uniquedetailingopsandroid.ui.components.DetailScreen
import com.rork.uniquedetailingopsandroid.ui.theme.Brand

/**
 * Studio → Offers and discounts: what is running now, so the front desk can
 * tell a client. Offers are created on web/desktop; they sync here, and the
 * order's discount sheet applies them.
 */
@Composable
internal fun OffersPage(store: AppStore, state: StudioState, onBack: () -> Unit) {
    val offers = state.offers.sortedWith(compareByDescending<Offer> { it.active }.thenBy { it.name })
    DetailScreen(
        title = L10n.t("Akcijos ir nuolaidos", "Offers and discounts", "Акции и скидки"),
        subtitle = L10n.t("Akcijų: ${offers.size}", "${offers.size} offers", "Акций: ${offers.size}"),
        onBack = onBack,
    ) {
        Text(
            L10n.t(
                "Akciją pritaikykite užsakyme: Pinigai → Nuolaida. Rankinė nuolaida — su priežastimi; administratoriui iki ${Pricing.FRONT_DESK_MANUAL_LIMIT_PERCENT} %. Akcijas kuria vadovas internete arba kompiuteryje.",
                "Apply an offer on the order: Money → Discount. Manual discounts need a reason; the front desk may give up to ${Pricing.FRONT_DESK_MANUAL_LIMIT_PERCENT}%. A manager creates offers on web or desktop.",
                "Акцию применяйте в заказе: Деньги → Скидка. Ручная скидка — с причиной; администратору до ${Pricing.FRONT_DESK_MANUAL_LIMIT_PERCENT} %. Акции создаёт руководитель в веб-версии или на компьютере.",
            ),
            fontSize = 13.sp,
            color = Brand.colors.textSecondary,
        )
        if (offers.isEmpty()) {
            BrandCard { Text(L10n.t("Akcijų dar nėra.", "No offers yet.", "Акций пока нет."), fontSize = 13.sp, color = Brand.colors.textTertiary) }
        }
        offers.forEach { offer ->
            val block = Pricing.offerBlock(offer, offer.services.firstOrNull() ?: "", state.now, Int.MAX_VALUE, offer.code)
            BrandCard {
                Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                    Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                        Text(offer.name, fontSize = 15.sp, fontWeight = FontWeight.SemiBold, color = Brand.colors.textPrimary, maxLines = 1, overflow = TextOverflow.Ellipsis)
                        Text(offerTerms(offer), fontSize = 12.sp, color = Brand.colors.textSecondary, maxLines = 2, overflow = TextOverflow.Ellipsis)
                    }
                    Column(horizontalAlignment = Alignment.End) {
                        Text(
                            if (offer.kind == OfferKind.PERCENT) "−${offer.value} %" else "−${Fmt.money(offer.value)}",
                            fontSize = 15.sp, fontWeight = FontWeight.Bold, color = if (block == null) Brand.colors.accent else Brand.colors.textTertiary,
                        )
                        Text(
                            when (block) {
                                Pricing.OfferBlock.INACTIVE -> L10n.t("Išjungta", "Off", "Выключена")
                                Pricing.OfferBlock.NOT_STARTED -> L10n.t("Dar neprasidėjo", "Not started", "Ещё не началась")
                                Pricing.OfferBlock.ENDED -> L10n.t("Pasibaigė", "Ended", "Закончилась")
                                else -> L10n.t("Galioja", "Active", "Действует")
                            },
                            fontSize = 11.sp, color = Brand.colors.textTertiary,
                        )
                    }
                }
            }
        }
    }
}

private fun offerTerms(offer: Offer): String = buildList {
    add(if (offer.services.isEmpty()) L10n.t("Visos paslaugos", "All services", "Все услуги") else offer.services.joinToString(", "))
    if (offer.startsOn != null || offer.endsOn != null) add("${offer.startsOn ?: "…"} – ${offer.endsOn ?: "…"}")
    if (offer.code.isNotBlank()) add(L10n.t("kodas ${offer.code}", "code ${offer.code}", "код ${offer.code}"))
    if (offer.minVisits > 0) add(L10n.t("po ${offer.minVisits} atliktų vizitų", "after ${offer.minVisits} completed visits", "после ${offer.minVisits} выполненных визитов"))
}.joinToString(" · ")
