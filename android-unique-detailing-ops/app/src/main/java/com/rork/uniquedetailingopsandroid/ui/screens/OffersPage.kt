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
import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Switch
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateListOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.input.KeyboardType
import com.rork.uniquedetailingopsandroid.data.Permission
import com.rork.uniquedetailingopsandroid.ui.components.BrandCard
import com.rork.uniquedetailingopsandroid.ui.components.BrandSheet
import com.rork.uniquedetailingopsandroid.ui.components.InlineErrorBanner
import com.rork.uniquedetailingopsandroid.ui.components.PrimaryButton
import com.rork.uniquedetailingopsandroid.ui.components.SecondaryButton
import com.rork.uniquedetailingopsandroid.ui.components.pressable
import com.rork.uniquedetailingopsandroid.ui.components.DetailScreen
import com.rork.uniquedetailingopsandroid.ui.theme.Brand

/**
 * Studio → Offers and discounts: what is running now, so the front desk can
 * tell a client. Offers are created on web/desktop; they sync here, and the
 * order's discount sheet applies them.
 */
@Composable
internal fun OffersPage(store: AppStore, state: StudioState, onBack: () -> Unit) {
    val canEdit = state.can(Permission.OFFERS_MANAGE)
    var editing by remember { mutableStateOf<Offer?>(null) }
    val offers = state.offers.sortedWith(compareByDescending<Offer> { it.active }.thenBy { it.name })
    DetailScreen(
        title = L10n.t("Akcijos ir nuolaidos", "Offers and discounts", "Акции и скидки"),
        subtitle = L10n.t("Akcijų: ${offers.size}", "${offers.size} offers", "Акций: ${offers.size}"),
        onBack = onBack,
    ) {
        Text(
            L10n.t(
                "Akciją pritaikykite užsakyme: Pinigai → Nuolaida; rezervuojant geriausia pasiūloma automatiškai. Rankinė nuolaida — su priežastimi; administratoriui iki ${Pricing.FRONT_DESK_MANUAL_LIMIT_PERCENT} %. Akcijas kuria ir keičia vadovas.",
                "Apply an offer on the order: Money → Discount; a new booking suggests the best one. Manual discounts need a reason; the front desk may give up to ${Pricing.FRONT_DESK_MANUAL_LIMIT_PERCENT}%. A manager creates and edits offers.",
                "Акцию применяйте в заказе: Деньги → Скидка; при записи лучшая предлагается сама. Ручная скидка — с причиной; администратору до ${Pricing.FRONT_DESK_MANUAL_LIMIT_PERCENT} %. Акции создаёт и меняет руководитель.",
            ),
            fontSize = 13.sp,
            color = Brand.colors.textSecondary,
        )
        if (canEdit) {
            PrimaryButton(title = L10n.t("Nauja akcija", "New offer", "Новая акция")) {
                editing = Offer(name = "", value = 10, createdAt = java.time.Instant.now().toString())
            }
        }
        if (offers.isEmpty()) {
            BrandCard { Text(L10n.t("Akcijų dar nėra.", "No offers yet.", "Акций пока нет."), fontSize = 13.sp, color = Brand.colors.textTertiary) }
        }
        offers.forEach { offer ->
            val block = Pricing.offerBlock(offer, offer.services.firstOrNull() ?: "", state.now, Int.MAX_VALUE, offer.code)
            BrandCard(onClick = if (canEdit) ({ editing = offer }) else null) {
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
    editing?.let { OfferEditSheet(store, state, it) { editing = null } }
}

@OptIn(ExperimentalLayoutApi::class)
@Composable
private fun OfferEditSheet(store: AppStore, state: StudioState, offer: Offer, onDismiss: () -> Unit) {
    val exists = state.offers.any { it.id == offer.id }
    var name by remember { mutableStateOf(offer.name) }
    var kind by remember { mutableStateOf(offer.kind) }
    var valueText by remember { mutableStateOf(if (offer.kind == OfferKind.PERCENT) offer.value.toString() else Fmt.moneyInput(offer.value)) }
    var startsOn by remember { mutableStateOf(offer.startsOn ?: "") }
    var endsOn by remember { mutableStateOf(offer.endsOn ?: "") }
    var code by remember { mutableStateOf(offer.code) }
    var minVisits by remember { mutableStateOf(if (offer.minVisits > 0) offer.minVisits.toString() else "") }
    var active by remember { mutableStateOf(offer.active) }
    val services = remember { mutableStateListOf<String>().apply { addAll(offer.services) } }
    var error by remember { mutableStateOf<String?>(null) }
    var confirmDelete by remember { mutableStateOf(false) }
    val dateOk = { text: String -> text.isEmpty() || runCatching { java.time.LocalDate.parse(text) }.isSuccess }

    BrandSheet(title = if (exists) L10n.t("Akcija", "Offer", "Акция") else L10n.t("Nauja akcija", "New offer", "Новая акция"), onDismiss = onDismiss) {
        BrandField(L10n.t("Pavadinimas", "Name", "Название"), name, placeholder = L10n.t("pvz. Žiemos poliravimas", "e.g. Winter polish", "напр. Зимняя полировка")) { name = it.take(60) }
        ChoiceRow(
            options = listOf(OfferKind.PERCENT to L10n.t("Procentai", "Percent", "Проценты"), OfferKind.AMOUNT to L10n.t("Suma, €", "Amount, €", "Сумма, €")),
            selection = kind,
        ) { kind = it; valueText = if (it == OfferKind.PERCENT) "10" else "20,00" }
        BrandField(if (kind == OfferKind.PERCENT) "%" else "€", valueText, keyboardType = KeyboardType.Decimal) {
            valueText = it.filter { c -> c.isDigit() || c == ',' || c == '.' }
        }
        BrandField(L10n.t("Nuo (MMMM-MM-DD)", "From (YYYY-MM-DD)", "С (ГГГГ-ММ-ДД)"), startsOn, placeholder = "2026-12-01") { startsOn = it.trim().take(10) }
        BrandField(L10n.t("Iki imtinai (MMMM-MM-DD)", "Until, inclusive (YYYY-MM-DD)", "По, включительно (ГГГГ-ММ-ДД)"), endsOn, placeholder = "2026-12-31") { endsOn = it.trim().take(10) }
        BrandField(L10n.t("Kodas (nebūtina)", "Code (optional)", "Код (необязательно)"), code, placeholder = "ZIEMA") { code = it.uppercase().filter { c -> !c.isWhitespace() }.take(20) }
        BrandField(L10n.t("Atliktų vizitų (nuolatiniams)", "Completed visits (loyalty)", "Выполненных визитов (постоянным)"), minVisits, placeholder = "0", keyboardType = KeyboardType.Number) {
            minVisits = it.filter { c -> c.isDigit() }.take(3)
        }
        Text(
            L10n.t("PASLAUGOS (NEPAŽYMĖJUS — VISOS)", "SERVICES (NONE = ALL)", "УСЛУГИ (НИЧЕГО НЕ ВЫБРАНО — ВСЕ)"),
            fontSize = 12.sp, fontWeight = FontWeight.SemiBold, color = Brand.colors.textSecondary,
        )
        FlowRow(horizontalArrangement = Arrangement.spacedBy(6.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
            state.services.forEach { service ->
                val on = service.name in services
                Text(
                    service.name,
                    fontSize = 13.sp,
                    color = if (on) Color.White else Brand.colors.textPrimary,
                    modifier = Modifier
                        .clip(RoundedCornerShape(16.dp))
                        .background(if (on) Brand.colors.accent else Brand.colors.canvas)
                        .border(BorderStroke(1.dp, Brand.colors.divider), RoundedCornerShape(16.dp))
                        .pressable { if (on) services.remove(service.name) else services.add(service.name) }
                        .padding(horizontal = 12.dp, vertical = 7.dp),
                )
            }
        }
        Row(Modifier.fillMaxWidth().pressable { active = !active }, verticalAlignment = Alignment.CenterVertically) {
            Text(L10n.t("Akcija aktyvi", "Offer active", "Акция активна"), fontSize = 14.sp, color = Brand.colors.textPrimary, modifier = Modifier.weight(1f))
            Switch(checked = active, onCheckedChange = { active = it })
        }
        error?.let { InlineErrorBanner(it) }
        PrimaryButton(title = L10n.t("Išsaugoti", "Save", "Сохранить")) {
            if (!dateOk(startsOn) || !dateOk(endsOn)) {
                error = L10n.t("Data formatu MMMM-MM-DD.", "Dates as YYYY-MM-DD.", "Даты в формате ГГГГ-ММ-ДД.")
                return@PrimaryButton
            }
            val value = if (kind == OfferKind.PERCENT) valueText.substringBefore(',').substringBefore('.').toIntOrNull() ?: 0 else Fmt.parseMoney(valueText) ?: 0
            val result = store.saveOffer(
                offer.copy(
                    name = name, kind = kind, value = value, services = services.toList(),
                    startsOn = startsOn.ifEmpty { null }, endsOn = endsOn.ifEmpty { null },
                    code = code, minVisits = minVisits.toIntOrNull() ?: 0, active = active,
                ),
            )
            if (result != null) error = result else onDismiss()
        }
        if (exists) {
            SecondaryButton(if (confirmDelete) L10n.t("Patvirtinti pašalinimą", "Confirm delete", "Подтвердить удаление") else L10n.t("Pašalinti", "Delete", "Удалить")) {
                if (!confirmDelete) confirmDelete = true else { store.deleteOffer(offer.id); onDismiss() }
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
