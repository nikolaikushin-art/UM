package com.rork.uniquedetailingopsandroid.ui.screens

import android.content.Context
import android.content.Intent
import android.net.Uri
import androidx.compose.foundation.background
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.AutoAwesome
import androidx.compose.material.icons.filled.ContentCopy
import androidx.compose.material.icons.filled.OpenInBrowser
import androidx.compose.material.icons.filled.QrCode
import androidx.compose.material.icons.filled.Redeem
import androidx.compose.material.icons.filled.Share
import androidx.compose.material.icons.filled.Verified
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalClipboardManager
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.rork.uniquedetailingopsandroid.data.AppStore
import com.rork.uniquedetailingopsandroid.data.Fmt
import com.rork.uniquedetailingopsandroid.data.Job
import com.rork.uniquedetailingopsandroid.data.JobStatus
import com.rork.uniquedetailingopsandroid.data.L10n
import com.rork.uniquedetailingopsandroid.data.LeadSource
import com.rork.uniquedetailingopsandroid.data.Permission
import com.rork.uniquedetailingopsandroid.data.PhotoStage
import com.rork.uniquedetailingopsandroid.data.PublicLinks
import com.rork.uniquedetailingopsandroid.data.StaffRole
import com.rork.uniquedetailingopsandroid.data.StudioState
import com.rork.uniquedetailingopsandroid.ui.components.BrandCard
import com.rork.uniquedetailingopsandroid.ui.components.DetailScreen
import com.rork.uniquedetailingopsandroid.ui.components.InlineErrorBanner
import com.rork.uniquedetailingopsandroid.ui.components.PairingQRCode
import com.rork.uniquedetailingopsandroid.ui.components.PrimaryButton
import com.rork.uniquedetailingopsandroid.ui.components.SecondaryButton
import com.rork.uniquedetailingopsandroid.ui.components.SectionHeader
import com.rork.uniquedetailingopsandroid.ui.components.StatBlock
import com.rork.uniquedetailingopsandroid.ui.components.pressable
import com.rork.uniquedetailingopsandroid.ui.components.SuccessBanner
import com.rork.uniquedetailingopsandroid.ui.theme.Brand
import com.rork.uniquedetailingopsandroid.ui.theme.Metrics
import kotlinx.coroutines.launch

private fun open(context: Context, url: String) {
    runCatching { context.startActivity(Intent(Intent.ACTION_VIEW, Uri.parse(url)).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)) }
}

/** The system share sheet: WhatsApp, Viber, Telegram, SMS, mail — whatever the phone has. */
private fun share(context: Context, text: String) {
    val send = Intent(Intent.ACTION_SEND).setType("text/plain").putExtra(Intent.EXTRA_TEXT, text)
    runCatching { context.startActivity(Intent.createChooser(send, null).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)) }
}

private val WhatsAppGreen = Color(0xFF25D366)

@Composable
private fun LinkActions(url: String, phone: String?, text: String, busy: Boolean, refreshLabel: String? = null, onRefresh: (() -> Unit)? = null) {
    val context = LocalContext.current
    Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
        Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            val whatsApp = phone?.let { PublicLinks.whatsApp(it, text) }
            if (whatsApp != null) {
                SecondaryButton("WhatsApp", Modifier.weight(1f), tint = WhatsAppGreen) { open(context, whatsApp) }
            }
            SecondaryButton(L10n.t("Siųsti", "Send", "Отправить"), Modifier.weight(1f), icon = Icons.Filled.Share) { share(context, text) }
            SecondaryButton(L10n.t("Atidaryti", "Open", "Открыть"), Modifier.weight(1f), icon = Icons.Filled.OpenInBrowser) { open(context, url) }
        }
        if (onRefresh != null) Text(
            if (busy) L10n.t("Atnaujinama…", "Updating…", "Обновляем…") else refreshLabel ?: L10n.t("Atnaujinti su naujausiomis nuotraukomis", "Update with the latest photos", "Обновить с последними фото"),
            fontSize = 12.sp,
            color = Brand.colors.textTertiary,
            modifier = Modifier.clip(RoundedCornerShape(6.dp)).padding(vertical = 4.dp).then(
                if (busy) Modifier else Modifier.pressable(onClick = onRefresh),
            ),
        )
    }
}


@Composable
private fun RowTitle(icon: androidx.compose.ui.graphics.vector.ImageVector, title: String, detail: String) {
    Row(horizontalArrangement = Arrangement.spacedBy(12.dp), verticalAlignment = Alignment.Top) {
        Box(Modifier.size(34.dp).clip(CircleShape).background(Brand.colors.accent.copy(alpha = 0.12f)), contentAlignment = Alignment.Center) {
            Icon(icon, contentDescription = null, tint = Brand.colors.accent, modifier = Modifier.size(18.dp))
        }
        Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
            Text(title, fontSize = 15.sp, fontWeight = FontWeight.SemiBold, color = Brand.colors.textPrimary)
            Text(detail, fontSize = 12.sp, color = Brand.colors.textSecondary)
        }
    }
}

/**
 * Order → "For the client": the photo report page and the warranty
 * certificate, published by the server from the stored order, sent in one tap.
 */
@Composable
fun ClientLinksCard(store: AppStore, job: Job) {
    val links = store.publicLinks
    if (!links.available) return
    val scope = rememberCoroutineScope()
    var report by remember(job.id) { mutableStateOf<String?>(null) }
    var certificate by remember(job.id) { mutableStateOf<Pair<String, String>?>(null) }
    var product by remember(job.id) { mutableStateOf(PublicLinks.Product.guess(job.service)) }
    var years by remember(job.id) { mutableStateOf(PublicLinks.Product.guess(job.service).defaultYears) }
    var busy by remember { mutableStateOf("") }
    var error by remember { mutableStateOf<String?>(null) }
    var productMenu by remember { mutableStateOf(false) }
    var yearsMenu by remember { mutableStateOf(false) }
    val first = job.customerName.trim().split(" ").firstOrNull().orEmpty()

    LaunchedEffect(job.id) {
        val (madeReport, madeCertificate, number) = links.existing(job.id)
        report = madeReport
        certificate = madeCertificate?.let { it to number }
    }

    fun makeReport() = scope.launch {
        busy = "report"; error = null
        try { report = links.publishReport(job.id) } catch (failure: PublicLinks.Failure) { error = failure.text }
        busy = ""
    }

    fun makeCertificate() = scope.launch {
        busy = "certificate"; error = null
        try { certificate = links.publishCertificate(job.id, product, years) } catch (failure: PublicLinks.Failure) { error = failure.text }
        busy = ""
    }

    BrandCard {
        Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
            SectionHeader(L10n.t("Klientui", "For the client", "Клиенту"))
            error?.let { InlineErrorBanner(it) }
            RowTitle(
                Icons.Filled.AutoAwesome,
                L10n.t("Foto ataskaita", "Photo report", "Фотоотчёт"),
                if (job.photos.any { it.stage == PhotoStage.AFTER })
                    L10n.t("Nuotraukos prieš ir po, atlikti darbai ir atsiliepimo mygtukas.", "Before/after photos, the work done and a review button.", "Фото до/после, список работ и кнопка отзыва.")
                else L10n.t("Pridėkite nuotraukų „po“ — ataskaita atrodys geriausiai.", "Add “after” photos — the report looks best with them.", "Добавьте фото «после» — с ними отчёт лучше."),
            )
            val madeReport = report
            if (madeReport != null) {
                LinkActions(madeReport, job.customerPhone, PublicLinks.reportMessage(first, job.vehicle, madeReport), busy == "report") { makeReport() }
            } else {
                SecondaryButton(
                    if (busy == "report") L10n.t("Ruošiama…", "Preparing…", "Готовим…") else L10n.t("Sukurti ataskaitą", "Create report", "Создать отчёт"),
                    enabled = busy.isEmpty(),
                ) { makeReport() }
            }

            Box(Modifier.fillMaxWidth().height(1.dp).background(Brand.colors.divider))

            RowTitle(
                Icons.Filled.Verified,
                L10n.t("Garantijos sertifikatas", "Warranty certificate", "Гарантийный сертификат") + (certificate?.second?.takeIf { it.isNotBlank() }?.let { "  $it" } ?: ""),
                L10n.t("Su numeriu ir QR patikra, klientas atsisiunčia PDF.", "Numbered, verifiable by QR; the client downloads a PDF.", "С номером и QR-проверкой, клиент скачивает PDF."),
            )
            Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                Box(Modifier.weight(1f)) {
                    SecondaryButton(product.title) { productMenu = true }
                    DropdownMenu(expanded = productMenu, onDismissRequest = { productMenu = false }) {
                        PublicLinks.Product.entries.forEach { item ->
                            DropdownMenuItem(text = { Text(item.title) }, onClick = {
                                product = item; years = item.defaultYears; productMenu = false
                            })
                        }
                    }
                }
                Box {
                    SecondaryButton(L10n.t("$years m.", "$years yr", "$years г.")) { yearsMenu = true }
                    DropdownMenu(expanded = yearsMenu, onDismissRequest = { yearsMenu = false }) {
                        listOf(1, 2, 3, 4, 5, 7, 10).forEach { value ->
                            DropdownMenuItem(text = { Text(L10n.t("$value m.", "$value yr", "$value г.")) }, onClick = { years = value; yearsMenu = false })
                        }
                    }
                }
            }
            val madeCertificate = certificate
            if (madeCertificate != null) {
                LinkActions(
                    madeCertificate.first,
                    job.customerPhone,
                    PublicLinks.certificateMessage(first, job.vehicle, madeCertificate.first),
                    busy == "certificate",
                    refreshLabel = L10n.t("Išduoti iš naujo su pasirinktu produktu ir terminu", "Re-issue with the chosen product and term", "Выдать заново с выбранным продуктом и сроком"),
                ) { makeCertificate() }
            } else {
                SecondaryButton(
                    if (busy == "certificate") L10n.t("Ruošiama…", "Preparing…", "Готовим…") else L10n.t("Išduoti sertifikatą", "Issue certificate", "Выдать сертификат"),
                    enabled = busy.isEmpty(),
                ) { makeCertificate() }
            }
        }
    }
}

/** Should the order screen show the client card? */
fun showsClientLinks(job: Job): Boolean = job.status == JobStatus.READY || job.status == JobStatus.DONE || job.photos.isNotEmpty()

/* -------------------------------------------------------------------------- */
/* Studio → Online booking                                                    */
/* -------------------------------------------------------------------------- */

@Composable
private fun LinkRow(url: String) {
    val context = LocalContext.current
    val clipboard = LocalClipboardManager.current
    var copied by remember { mutableStateOf(false) }
    Text(url, fontSize = 13.sp, fontFamily = FontFamily.Monospace, color = Brand.colors.textPrimary)
    Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
        SecondaryButton(if (copied) L10n.t("Nukopijuota", "Copied", "Скопировано") else L10n.t("Kopijuoti", "Copy", "Копировать"), Modifier.weight(1f), icon = Icons.Filled.ContentCopy) {
            clipboard.setText(AnnotatedString(url)); copied = true
        }
        SecondaryButton(L10n.t("Siųsti", "Send", "Отправить"), Modifier.weight(1f), icon = Icons.Filled.Share) { share(context, url) }
        SecondaryButton(L10n.t("Atidaryti", "Open", "Открыть"), Modifier.weight(1f), icon = Icons.Filled.OpenInBrowser) { open(context, url) }
    }
}

@Composable
internal fun OnlineBookingPage(store: AppStore, state: StudioState, onBack: () -> Unit) {
    var showsQR by remember { mutableStateOf(false) }
    val online = state.leads.filter { it.source == LeadSource.SITE }.sortedByDescending { it.createdAt }
    val monthStart = java.util.Calendar.getInstance().apply {
        set(java.util.Calendar.DAY_OF_MONTH, 1); set(java.util.Calendar.HOUR_OF_DAY, 0); set(java.util.Calendar.MINUTE, 0); set(java.util.Calendar.SECOND, 0)
    }.timeInMillis
    val thisMonth = online.filter { it.createdAt >= monthStart }
    val bookedIds = thisMonth.mapNotNull { it.convertedJobID }.toSet()
    val value = state.jobs.filter { it.id in bookedIds }.sumOf { maxOf(it.price - it.discount, 0) }

    DetailScreen(title = L10n.t("Registracija internetu", "Online booking", "Онлайн-запись"), onBack = onBack) {
        BrandCard {
            Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
                Text(L10n.t("Klientai registruojasi patys, 24/7", "Clients book themselves, 24/7", "Клиенты записываются сами, 24/7"), fontSize = 16.sp, fontWeight = FontWeight.SemiBold, color = Brand.colors.textPrimary)
                Text(
                    L10n.t(
                        "Laisvi laikai skaičiuojami pagal boksų užimtumą. Registracija iškart atsiranda kalendoriuje ir užklausose (šaltinis „Svetainė“). Ilgos paslaugos (>9 val.) tampa užklausa perskambinti.",
                        "Free times come from bay occupancy. A booking lands in the calendar and in leads (source “Website”) at once. Long services (>9 h) become a call-back request.",
                        "Свободное время считается по загрузке боксов. Запись сразу попадает в календарь и в заявки (источник «Сайт»). Длинные услуги (>9 ч) становятся заявкой на звонок.",
                    ),
                    fontSize = 13.sp,
                    color = Brand.colors.textSecondary,
                )
                LinkRow(PublicLinks.BOOKING_URL)
                SecondaryButton(
                    if (showsQR) L10n.t("Slėpti QR kodą", "Hide QR code", "Скрыть QR-код") else L10n.t("Rodyti QR kodą", "Show QR code", "Показать QR-код"),
                    icon = Icons.Filled.QrCode,
                ) { showsQR = !showsQR }
                if (showsQR) PairingQRCode(PublicLinks.BOOKING_URL)
            }
        }
        if (state.account?.role == StaffRole.MANAGER && store.publicLinks.available) BookingSettingsCard(store)
        BrandCard {
            Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
                SectionHeader(L10n.t("Studijos puslapis", "Studio web page", "Страница студии"))
                Text(
                    L10n.t("Paslaugos, kainos, darbo laikas, kontaktai ir registracijos mygtukas — viename puslapyje.", "Services, prices, hours, contacts and a booking button — on one page.", "Услуги, цены, часы работы, контакты и кнопка записи — на одной странице."),
                    fontSize = 13.sp,
                    color = Brand.colors.textSecondary,
                )
                LinkRow(PublicLinks.STUDIO_URL)
            }
        }
        BrandCard {
            Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
                SectionHeader(L10n.t("Šį mėnesį", "This month", "В этом месяце"))
                Row {
                    StatBlock(L10n.t("Užklausos", "Requests", "Заявки"), thisMonth.size.toString(), Modifier.weight(1f))
                    StatBlock(L10n.t("Registracijos", "Bookings", "Записи"), thisMonth.count { it.isConverted }.toString(), Modifier.weight(1f), tint = Brand.colors.success)
                    StatBlock(L10n.t("Vertė", "Value", "Сумма"), Fmt.money(value), Modifier.weight(1f))
                }
                online.take(10).forEach { lead ->
                    Row(horizontalArrangement = Arrangement.spacedBy(10.dp), verticalAlignment = Alignment.CenterVertically) {
                        Box(Modifier.size(8.dp).clip(CircleShape).background(if (lead.isConverted) Brand.colors.success else Brand.colors.warning))
                        Column(Modifier.weight(1f)) {
                            Text("${lead.fullName} · ${lead.serviceName}", fontSize = 14.sp, fontWeight = FontWeight.SemiBold, color = Brand.colors.textPrimary, maxLines = 1)
                            Text(lead.note, fontSize = 12.sp, color = Brand.colors.textSecondary, maxLines = 1)
                        }
                    }
                }
            }
        }
    }
}

/* -------------------------------------------------------------------------- */
/* Studio → Gift cards                                                        */
/* -------------------------------------------------------------------------- */

@Composable
internal fun GiftCardsPage(store: AppStore, state: StudioState, onBack: () -> Unit) {
    val links = store.publicLinks
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    var gifts by remember { mutableStateOf<List<PublicLinks.Gift>?>(null) }
    var amount by remember { mutableStateOf(10_000) }
    var custom by remember { mutableStateOf("") }
    var recipient by remember { mutableStateOf("") }
    var buyer by remember { mutableStateOf("") }
    var message by remember { mutableStateOf("") }
    var months by remember { mutableStateOf(12) }
    var phone by remember { mutableStateOf("") }
    var made by remember { mutableStateOf<Triple<String, String, String>?>(null) }
    var redeemCode by remember { mutableStateOf("") }
    var redeemAmount by remember { mutableStateOf("") }
    var note by remember { mutableStateOf<String?>(null) }
    var error by remember { mutableStateOf<String?>(null) }
    var busy by remember { mutableStateOf(false) }

    val chosen = custom.replace(",", ".").trim().toDoubleOrNull()?.let { Math.round(it * 100).toInt() } ?: amount
    fun reload() = scope.launch {
        try { gifts = links.gifts() } catch (failure: PublicLinks.Failure) { error = failure.text; if (gifts == null) gifts = emptyList() }
    }
    LaunchedEffect(Unit) { if (links.available) reload() }

    DetailScreen(title = L10n.t("Kuponai ir abonementai", "Gift cards & packages", "Сертификаты и абонементы"), onBack = onBack) {
        if (!links.available) {
            BrandCard {
                Text(
                    L10n.t("Klientų puslapius kuria serveris. Susiekite šį įrenginį: Studija → Sinchronizavimas.", "Client pages are made by the server. Link this device: Studio → Sync.", "Страницы для клиентов создаёт сервер. Подключите устройство: Студия → Синхронизация."),
                    fontSize = 14.sp,
                    color = Brand.colors.textSecondary,
                )
            }
            return@DetailScreen
        }
        error?.let { InlineErrorBanner(it) }
        BrandCard {
            Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
                SectionHeader(L10n.t("Naujas kuponas", "New gift card", "Новый сертификат"))
                Row(Modifier.horizontalScroll(rememberScrollState()), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    listOf(5_000, 10_000, 15_000, 25_000, 50_000).forEach { value ->
                        val selected = custom.isBlank() && amount == value
                        Text(
                            Fmt.money(value),
                            fontSize = 14.sp,
                            fontWeight = FontWeight.SemiBold,
                            color = if (selected) Color.White else Brand.colors.textPrimary,
                            modifier = Modifier
                                .clip(RoundedCornerShape(50))
                                .background(if (selected) Brand.colors.accent else Brand.colors.surfaceElevated)
                                .pressable { amount = value; custom = "" }
                                .padding(horizontal = 14.dp, vertical = 9.dp),
                        )
                    }
                }
                BrandField(L10n.t("Kita suma, €", "Other amount, €", "Другая сумма, €"), custom, keyboardType = KeyboardType.Decimal) { custom = it }
                BrandField(L10n.t("Kam skirta", "For", "Кому"), recipient) { recipient = it.take(80) }
                BrandField(L10n.t("Pirkėjas", "Bought by", "Покупатель"), buyer) { buyer = it.take(80) }
                BrandField(L10n.t("Palinkėjimas", "Message", "Пожелание"), message) { message = it.take(300) }
                Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    listOf(6, 12, 24).forEach { value ->
                        SecondaryButton(
                            L10n.t("$value mėn.", "$value months", "$value мес."),
                            Modifier.weight(1f),
                            tint = if (months == value) Brand.colors.accent else null,
                        ) { months = value }
                    }
                }
                BrandField(L10n.t("Siųsti telefonu (neprivaloma)", "Send to phone (optional)", "Отправить на телефон (необязательно)"), phone, keyboardType = KeyboardType.Phone) { phone = it.take(40) }
                PrimaryButton(
                    title = if (busy) L10n.t("Kuriama…", "Creating…", "Создаём…") else L10n.t("Sukurti kuponą · ${Fmt.money(chosen)}", "Create gift card · ${Fmt.money(chosen)}", "Создать сертификат · ${Fmt.money(chosen)}"),
                    icon = Icons.Filled.Redeem,
                    enabled = !busy && chosen >= 500 && state.can(Permission.PAYMENTS_CREATE),
                ) {
                    scope.launch {
                        busy = true; error = null
                        try {
                            val (url, code) = links.createGift(chosen, recipient.trim(), buyer.trim(), message.trim(), months)
                            made = Triple(url, code, phone)
                            recipient = ""; buyer = ""; message = ""; custom = ""; phone = ""
                            reload()
                        } catch (failure: PublicLinks.Failure) {
                            error = failure.text
                        }
                        busy = false
                    }
                }
                Text(L10n.t("Mokėjimą už kuponą užregistruokite kaip įprastai (kasa).", "Record the payment for the card as usual (cash desk).", "Оплату за сертификат проведите как обычно (касса)."), fontSize = 12.sp, color = Brand.colors.textTertiary)
                made?.let { (url, code, to) ->
                    SuccessBanner(L10n.t("Kuponas sukurtas · $code", "Gift card created · $code", "Сертификат создан · $code"))
                    LinkActions(url, to.ifBlank { null }, PublicLinks.giftMessage(url), false)
                }
            }
        }
        BrandCard {
            Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
                SectionHeader(L10n.t("Panaudoti kuponą", "Redeem a gift card", "Погасить сертификат"))
                BrandField(L10n.t("Kodas", "Code", "Код"), redeemCode, placeholder = "ABCD-EFGH") { redeemCode = it.uppercase().take(12) }
                BrandField(L10n.t("Suma, €", "Amount, €", "Сумма, €"), redeemAmount, keyboardType = KeyboardType.Decimal) { redeemAmount = it }
                SecondaryButton(L10n.t("Nurašyti", "Charge", "Списать"), enabled = redeemCode.isNotBlank() && redeemAmount.isNotBlank() && state.can(Permission.PAYMENTS_CREATE)) {
                    val cents = redeemAmount.replace(",", ".").toDoubleOrNull()?.let { Math.round(it * 100).toInt() } ?: 0
                    if (cents <= 0) return@SecondaryButton
                    scope.launch {
                        note = null; error = null
                        try {
                            val balance = links.redeemGift(redeemCode.trim(), cents)
                            note = L10n.t("Nurašyta ${Fmt.money(cents)}. Likutis ${Fmt.money(balance)}.", "Charged ${Fmt.money(cents)}. Balance ${Fmt.money(balance)}.", "Списано ${Fmt.money(cents)}. Остаток ${Fmt.money(balance)}.")
                            redeemCode = ""; redeemAmount = ""
                            reload()
                        } catch (failure: PublicLinks.Failure) {
                            error = failure.text
                        }
                    }
                }
                note?.let { SuccessBanner(it) }
            }
        }
        BrandCard {
            Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
                val outstanding = gifts.orEmpty().filter { !it.isExpired }.sumOf { it.balance }
                SectionHeader(L10n.t("Parduoti kuponai", "Gift cards sold", "Проданные сертификаты"), L10n.t("Neišnaudota ${Fmt.money(outstanding)}", "Outstanding ${Fmt.money(outstanding)}", "Не погашено ${Fmt.money(outstanding)}"))
                when {
                    gifts == null -> Text("…", color = Brand.colors.textSecondary)
                    gifts!!.isEmpty() -> Text(L10n.t("Kuponų dar nėra.", "No gift cards yet.", "Сертификатов пока нет."), fontSize = 13.sp, color = Brand.colors.textTertiary)
                }
                gifts.orEmpty().forEach { gift ->
                    Row(
                        Modifier.fillMaxWidth().clip(RoundedCornerShape(Metrics.controlRadius)).pressable { open(context, PublicLinks.giftUrl(gift.token)) },
                        verticalAlignment = Alignment.CenterVertically,
                        horizontalArrangement = Arrangement.spacedBy(10.dp),
                    ) {
                        Column(Modifier.weight(1f)) {
                            Text("${gift.code} · ${Fmt.money(gift.amount)}", fontSize = 14.sp, fontWeight = FontWeight.SemiBold, color = Brand.colors.textPrimary)
                            if (gift.recipient.isNotBlank()) Text(gift.recipient, fontSize = 12.sp, color = Brand.colors.textSecondary)
                        }
                        Text(
                            if (gift.isExpired) L10n.t("Pasibaigęs", "Expired", "Истёк") else Fmt.money(gift.balance),
                            fontSize = 14.sp,
                            fontWeight = FontWeight.SemiBold,
                            color = if (gift.isExpired || gift.balance == 0) Brand.colors.textTertiary else Brand.colors.success,
                        )
                        if (state.account?.role == StaffRole.MANAGER) {
                            Text(
                                "✕",
                                fontSize = 16.sp,
                                color = Brand.colors.textTertiary,
                                modifier = Modifier.pressable {
                                    scope.launch {
                                        try { links.revoke(gift.token); reload() } catch (failure: PublicLinks.Failure) { error = failure.text }
                                    }
                                }.padding(8.dp),
                            )
                        }
                    }
                }
            }
        }
        PackagesCards(store, state)
    }
}

/** Prepaid visit packages inside "Gift cards & packages". */
@Composable
private fun PackagesCards(store: AppStore, state: StudioState) {
    val links = store.publicLinks
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    val presets = listOf(
        Triple(L10n.t("4 plovimai", "4 washes", "4 мойки"), 4, 6),
        Triple(L10n.t("Keraminės dangos priežiūra (metai)", "Ceramic coating care (a year)", "Уход за керамикой (год)"), 4, 12),
        Triple(L10n.t("10 plovimų", "10 washes", "10 моек"), 10, 12),
    )
    var packages by remember { mutableStateOf<List<PublicLinks.Package>?>(null) }
    var title by remember { mutableStateOf(presets[0].first) }
    var visits by remember { mutableStateOf("4") }
    var months by remember { mutableStateOf("6") }
    var price by remember { mutableStateOf("") }
    var client by remember { mutableStateOf("") }
    var phone by remember { mutableStateOf("") }
    var made by remember { mutableStateOf<Triple<String, String, String>?>(null) }
    var code by remember { mutableStateOf("") }
    var note by remember { mutableStateOf<String?>(null) }
    var error by remember { mutableStateOf<String?>(null) }
    var busy by remember { mutableStateOf(false) }

    fun reload() = scope.launch {
        try { packages = links.packages() } catch (failure: PublicLinks.Failure) { error = failure.text; if (packages == null) packages = emptyList() }
    }
    LaunchedEffect(Unit) { reload() }

    error?.let { InlineErrorBanner(it) }
    BrandCard {
        Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
            SectionHeader(L10n.t("Naujas abonementas", "New package", "Новый абонемент"))
            Row(Modifier.horizontalScroll(rememberScrollState()), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                presets.forEach { (name, count, valid) ->
                    val selected = title == name
                    Text(
                        name,
                        fontSize = 13.sp,
                        fontWeight = FontWeight.SemiBold,
                        color = if (selected) Color.White else Brand.colors.textPrimary,
                        modifier = Modifier
                            .clip(RoundedCornerShape(50))
                            .background(if (selected) Brand.colors.accent else Brand.colors.surfaceElevated)
                            .pressable { title = name; visits = count.toString(); months = valid.toString() }
                            .padding(horizontal = 12.dp, vertical = 8.dp),
                    )
                }
            }
            BrandField(L10n.t("Pavadinimas", "Name", "Название"), title) { title = it.take(120) }
            Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                Box(Modifier.weight(1f)) { BrandField(L10n.t("Vizitai", "Visits", "Визиты"), visits, keyboardType = KeyboardType.Number) { visits = it.filter { c -> c.isDigit() }.take(3) } }
                Box(Modifier.weight(1f)) { BrandField(L10n.t("Kaina, €", "Price, €", "Цена, €"), price, keyboardType = KeyboardType.Decimal) { price = it } }
                Box(Modifier.weight(1f)) { BrandField(L10n.t("Mėn.", "Months", "Мес."), months, keyboardType = KeyboardType.Number) { months = it.filter { c -> c.isDigit() }.take(2) } }
            }
            BrandField(L10n.t("Klientas", "Client", "Клиент"), client) { client = it.take(80) }
            BrandField(L10n.t("Siųsti telefonu (neprivaloma)", "Send to phone (optional)", "Отправить на телефон (необязательно)"), phone, keyboardType = KeyboardType.Phone) { phone = it.take(40) }
            val count = visits.toIntOrNull()?.coerceIn(1, 100) ?: 0
            PrimaryButton(
                title = if (busy) L10n.t("Kuriama…", "Creating…", "Создаём…") else L10n.t("Sukurti abonementą", "Create package", "Создать абонемент"),
                icon = Icons.Filled.Redeem,
                enabled = !busy && count > 0 && title.trim().length >= 2 && state.can(Permission.PAYMENTS_CREATE),
            ) {
                scope.launch {
                    busy = true; error = null
                    try {
                        val cents = price.replace(",", ".").toDoubleOrNull()?.let { Math.round(it * 100).toInt() } ?: 0
                        val (url, madeCode) = links.createPackage(title.trim(), count, cents, client.trim(), months.toIntOrNull()?.coerceIn(1, 36) ?: 12)
                        made = Triple(url, madeCode, phone)
                        client = ""; phone = ""; price = ""
                        reload()
                    } catch (failure: PublicLinks.Failure) {
                        error = failure.text
                    }
                    busy = false
                }
            }
            made?.let { (url, madeCode, to) ->
                SuccessBanner(L10n.t("Abonementas sukurtas · $madeCode", "Package created · $madeCode", "Абонемент создан · $madeCode"))
                LinkActions(url, to.ifBlank { null }, PublicLinks.packageMessage(url), false)
            }
        }
    }
    BrandCard {
        Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
            SectionHeader(L10n.t("Pažymėti vizitą", "Mark a visit", "Отметить визит"))
            BrandField(L10n.t("Kodas", "Code", "Код"), code, placeholder = "ABCD-EFGH") { code = it.uppercase().take(12) }
            SecondaryButton(L10n.t("Nurašyti vieną vizitą", "Use one visit", "Списать один визит"), enabled = code.isNotBlank()) {
                scope.launch {
                    note = null; error = null
                    try {
                        val (name, remaining, total) = links.markVisit(code.trim())
                        note = L10n.t("Vizitas pažymėtas: $name. Liko $remaining iš $total.", "Visit marked: $name. $remaining of $total left.", "Визит отмечен: $name. Осталось $remaining из $total.")
                        code = ""
                        reload()
                    } catch (failure: PublicLinks.Failure) {
                        error = failure.text
                    }
                }
            }
            note?.let { SuccessBanner(it) }
        }
    }
    BrandCard {
        Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
            SectionHeader(L10n.t("Parduoti abonementai", "Packages sold", "Проданные абонементы"))
            when {
                packages == null -> Text("…", color = Brand.colors.textSecondary)
                packages!!.isEmpty() -> Text(L10n.t("Abonementų dar nėra.", "No packages yet.", "Абонементов пока нет."), fontSize = 13.sp, color = Brand.colors.textTertiary)
            }
            packages.orEmpty().forEach { item ->
                Row(
                    Modifier.fillMaxWidth().clip(RoundedCornerShape(Metrics.controlRadius)).pressable { open(context, PublicLinks.packageUrl(item.token)) },
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(10.dp),
                ) {
                    Column(Modifier.weight(1f)) {
                        Text("${item.code} · ${item.title}", fontSize = 14.sp, fontWeight = FontWeight.SemiBold, color = Brand.colors.textPrimary, maxLines = 1)
                        if (item.client.isNotBlank()) Text(item.client, fontSize = 12.sp, color = Brand.colors.textSecondary)
                    }
                    Text(
                        if (item.isExpired) L10n.t("Pasibaigęs", "Expired", "Истёк") else "${item.remaining}/${item.visits}",
                        fontSize = 14.sp,
                        fontWeight = FontWeight.SemiBold,
                        color = if (item.isExpired || item.remaining == 0) Brand.colors.textTertiary else Brand.colors.success,
                    )
                    if (state.account?.role == StaffRole.MANAGER) {
                        Text(
                            "✕",
                            fontSize = 16.sp,
                            color = Brand.colors.textTertiary,
                            modifier = Modifier.pressable {
                                scope.launch {
                                    try { links.revoke(item.token); reload() } catch (failure: PublicLinks.Failure) { error = failure.text }
                                }
                            }.padding(8.dp),
                        )
                    }
                }
            }
        }
    }
}

private val WEEK_ORDER = listOf(1, 2, 3, 4, 5, 6, 0)
private val HALF_HOURS = (0..36).map { i -> val m = 5 * 60 + i * 30; "%02d:%02d".format(m / 60, m % 60) }

private fun dayName(day: Int) = listOf(
    L10n.t("Sekmadienis", "Sunday", "Воскресенье"), L10n.t("Pirmadienis", "Monday", "Понедельник"),
    L10n.t("Antradienis", "Tuesday", "Вторник"), L10n.t("Trečiadienis", "Wednesday", "Среда"),
    L10n.t("Ketvirtadienis", "Thursday", "Четверг"), L10n.t("Penktadienis", "Friday", "Пятница"),
    L10n.t("Šeštadienis", "Saturday", "Суббота"),
)[day]

@Composable
private fun TimeMenu(value: String, onChange: (String) -> Unit) {
    var open by remember { mutableStateOf(false) }
    Box {
        SecondaryButton(value) { open = true }
        DropdownMenu(expanded = open, onDismissRequest = { open = false }) {
            HALF_HOURS.forEach { time ->
                DropdownMenuItem(text = { Text(time) }, onClick = { onChange(time); open = false })
            }
        }
    }
}

/** Online booking → settings (manager): on/off, opening hours, Google review link, note. */
@Composable
private fun BookingSettingsCard(store: AppStore) {
    val links = store.publicLinks
    val scope = rememberCoroutineScope()
    var settings by remember { mutableStateOf<PublicLinks.BookingSettings?>(null) }
    var saved by remember { mutableStateOf<PublicLinks.BookingSettings?>(null) }
    var error by remember { mutableStateOf<String?>(null) }
    var busy by remember { mutableStateOf(false) }
    LaunchedEffect(Unit) {
        try { val loaded = links.bookingSettings(); settings = loaded; saved = loaded } catch (failure: PublicLinks.Failure) { error = failure.text }
    }
    BrandCard {
        Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
            SectionHeader(L10n.t("Nustatymai", "Settings", "Настройки"))
            error?.let { InlineErrorBanner(it) }
            val current = settings ?: run {
                Text("…", color = Brand.colors.textSecondary)
                return@Column
            }
            Row(verticalAlignment = Alignment.CenterVertically) {
                Text(L10n.t("Registracija internetu įjungta", "Online booking is on", "Онлайн-запись включена"), Modifier.weight(1f), fontSize = 15.sp, fontWeight = FontWeight.SemiBold, color = Brand.colors.textPrimary)
                androidx.compose.material3.Switch(checked = current.enabled, onCheckedChange = { settings = current.copy(enabled = it) })
            }
            WEEK_ORDER.forEach { day ->
                val hours = current.hours[day]
                Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    Text(dayName(day), Modifier.weight(1f), fontSize = 14.sp, color = Brand.colors.textPrimary)
                    if (hours != null) {
                        TimeMenu(hours.first) { settings = current.copy(hours = current.hours + (day to (it to hours.second))) }
                        Text("–", color = Brand.colors.textTertiary)
                        TimeMenu(hours.second) { settings = current.copy(hours = current.hours + (day to (hours.first to it))) }
                    }
                    androidx.compose.material3.Switch(
                        checked = hours != null,
                        onCheckedChange = { open ->
                            settings = current.copy(hours = if (open) current.hours + (day to ("09:00" to "18:00")) else current.hours - day)
                        },
                    )
                }
            }
            Text(L10n.t("Valstybinėmis šventėmis registracija uždaryta automatiškai.", "Public holidays are closed automatically.", "В государственные праздники запись закрыта автоматически."), fontSize = 12.sp, color = Brand.colors.textTertiary)
            BrandField(L10n.t("Google atsiliepimo nuoroda", "Google review link", "Ссылка на отзыв в Google"), current.reviewUrl, placeholder = "https://g.page/r/…/review", keyboardType = KeyboardType.Uri) {
                settings = current.copy(reviewUrl = it.take(400))
            }
            Text(L10n.t("Google verslo profilis → „Gauti daugiau atsiliepimų“ → nukopijuokite nuorodą.", "Google Business Profile → “Get more reviews” → copy the link.", "Профиль компании Google → «Получить больше отзывов» → скопируйте ссылку."), fontSize = 11.sp, color = Brand.colors.textTertiary)
            BrandField(L10n.t("Pastaba klientams", "Note for clients", "Заметка для клиентов"), current.bookingNote) { settings = current.copy(bookingNote = it.take(400)) }
            PrimaryButton(
                title = when {
                    busy -> L10n.t("Saugoma…", "Saving…", "Сохраняем…")
                    current == saved -> L10n.t("Išsaugota", "Saved", "Сохранено")
                    else -> L10n.t("Išsaugoti", "Save", "Сохранить")
                },
                enabled = !busy && current != saved,
            ) {
                val wrong = WEEK_ORDER.firstOrNull { d -> current.hours[d]?.let { it.first >= it.second } == true }
                when {
                    wrong != null -> error = L10n.t("${dayName(wrong)}: pabaiga turi būti vėliau nei pradžia.", "${dayName(wrong)}: closing must be after opening.", "${dayName(wrong)}: закрытие должно быть позже открытия.")
                    current.reviewUrl.isNotBlank() && !current.reviewUrl.trim().startsWith("https://") ->
                        error = L10n.t("Atsiliepimo nuoroda turi prasidėti https://", "The review link must start with https://", "Ссылка на отзыв должна начинаться с https://")
                    else -> scope.launch {
                        busy = true; error = null
                        try { links.saveBookingSettings(current); saved = current } catch (failure: PublicLinks.Failure) { error = failure.text }
                        busy = false
                    }
                }
            }
        }
    }
}
