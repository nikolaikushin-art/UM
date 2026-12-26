package com.rork.uniquedetailingopsandroid.ui.screens

import com.rork.uniquedetailingopsandroid.data.Zones
import com.rork.uniquedetailingopsandroid.ui.components.ZoneBayPicker
import com.rork.uniquedetailingopsandroid.data.requisites
import com.rork.uniquedetailingopsandroid.data.L10n
import com.rork.uniquedetailingopsandroid.data.Tr

import android.graphics.Bitmap
import android.graphics.Canvas as AndroidCanvas
import android.graphics.Paint
import android.graphics.Path as AndroidPath
import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.gestures.detectDragGestures
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.defaultMinSize
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Check
import androidx.compose.material.icons.filled.CheckBox
import androidx.compose.material.icons.filled.CheckBoxOutlineBlank
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateListOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.rork.uniquedetailingopsandroid.data.AppStore
import com.rork.uniquedetailingopsandroid.data.Fmt
import com.rork.uniquedetailingopsandroid.data.Job
import com.rork.uniquedetailingopsandroid.data.JobEvent
import com.rork.uniquedetailingopsandroid.data.JobStatus
import com.rork.uniquedetailingopsandroid.data.PaymentMethod
import com.rork.uniquedetailingopsandroid.data.Offer
import com.rork.uniquedetailingopsandroid.data.Permission
import com.rork.uniquedetailingopsandroid.data.Pricing
import com.rork.uniquedetailingopsandroid.data.StaffRole
import com.rork.uniquedetailingopsandroid.data.StudioState
import com.rork.uniquedetailingopsandroid.data.newId
import com.rork.uniquedetailingopsandroid.ui.components.BrandSheet
import com.rork.uniquedetailingopsandroid.ui.components.InlineErrorBanner
import com.rork.uniquedetailingopsandroid.ui.components.PrimaryButton
import com.rork.uniquedetailingopsandroid.ui.components.SecondaryButton
import com.rork.uniquedetailingopsandroid.ui.components.pressable
import com.rork.uniquedetailingopsandroid.ui.components.PillOption
import com.rork.uniquedetailingopsandroid.ui.components.Segmented
import com.rork.uniquedetailingopsandroid.ui.theme.Brand
import com.rork.uniquedetailingopsandroid.ui.theme.Metrics
import java.io.ByteArrayOutputStream
import kotlin.math.roundToInt

/* -------------------------------------------------------------------------- */
/* Check-in                                                                   */
/* -------------------------------------------------------------------------- */

/**
 * Check-in: mileage, damages, confirmation and the client's finger signature.
 * After it the car is automatically «in the studio».
 */
@Composable
fun CheckInSheet(store: AppStore, jobID: String, onDismiss: () -> Unit) {
    val job = store.job(jobID) ?: return
    var mileage by remember { mutableStateOf("") }
    var damages by remember { mutableStateOf("") }
    var confirmed by remember { mutableStateOf(false) }
    val strokes = remember { mutableStateListOf<List<Offset>>() }
    var canvasSize by remember { mutableStateOf(androidx.compose.ui.geometry.Size.Zero) }

    BrandSheet(title = L10n.t("Automobilio priėmimas", "Car check-in", "Приёмка авто"), onDismiss = onDismiss) {
        Text(
            text = "${job.vehicle} · ${job.plate} — ${job.service}",
            fontSize = 13.sp,
            color = Brand.colors.textSecondary,
        )

        BrandField(
            label = L10n.t("Rida, km", "Mileage, km", "Пробег, км"),
            value = mileage,
            placeholder = "45 900",
            keyboardType = KeyboardType.Number,
        ) { mileage = it.filter { char -> char.isDigit() } }

        BrandField(
            label = L10n.t("Pažeidimai priėmimo metu", "Damage at check-in", "Повреждения при приёмке"),
            value = damages,
            placeholder = L10n.t("Skilimas ant vairuotojo durelių", "Chip on the driver's door", "Скол на водительской двери"),
            hint = L10n.t("Skilimai, įbrėžimai, įlenkimai — viskas, kas buvo prieš darbus.", "Chips, scratches, dents — everything present before the work.", "Сколы, царапины, вмятины — всё, что было до работ."),
            minLines = 3,
        ) { damages = it }

        Text(
            text = L10n.t("KLIENTO PARAŠAS", "CLIENT SIGNATURE", "ПОДПИСЬ КЛИЕНТА"),
            fontSize = 12.sp,
            fontWeight = FontWeight.SemiBold,
            letterSpacing = 0.5.sp,
            color = Brand.colors.textSecondary,
        )
        SignaturePad(
            strokes = strokes,
            onSize = { canvasSize = it },
            onClear = { strokes.clear() },
        )

        Row(
            Modifier
                .fillMaxWidth()
                .clip(RoundedCornerShape(Metrics.controlRadius))
                .background(Brand.colors.canvas)
                .border(
                    BorderStroke(1.dp, Brand.colors.divider),
                    RoundedCornerShape(Metrics.controlRadius),
                )
                .pressable { confirmed = !confirmed }
                .padding(12.dp),
            horizontalArrangement = Arrangement.spacedBy(12.dp),
        ) {
            Box(
                Modifier
                    .size(20.dp)
                    .clip(RoundedCornerShape(6.dp))
                    .background(if (confirmed) Brand.colors.accent else Color.Transparent)
                    .border(
                        BorderStroke(
                            1.dp,
                            if (confirmed) Brand.colors.accent else Brand.colors.divider,
                        ),
                        RoundedCornerShape(6.dp),
                    ),
                contentAlignment = Alignment.Center,
            ) {
                if (confirmed) {
                    Icon(
                        Icons.Filled.Check,
                        contentDescription = null,
                        tint = Color.White,
                        modifier = Modifier.size(13.dp),
                    )
                }
            }
            Text(
                text = L10n.t("Klientas patvirtino darbų apimtį už ${Fmt.money(job.total)} ir ", "The client confirmed the scope of work for ${Fmt.money(job.total)} and ", "Клиент подтвердил состав работ на сумму ${Fmt.money(job.total)} и ") +
                    L10n.t("sutinka su užfiksuota automobilio būkle.", "agrees with the recorded condition of the car.", "согласен с зафиксированным состоянием автомобиля."),
                fontSize = 13.sp,
                color = Brand.colors.textSecondary,
            )
        }

        PrimaryButton(title = L10n.t("Priimti automobilį", "Check in car", "Принять автомобиль"), enabled = confirmed) {
            val signature = if (strokes.isEmpty()) null else {
                renderSignature(strokes, canvasSize.width.roundToInt(), canvasSize.height.roundToInt())
            }
            store.checkInVehicle(jobID, mileage.toIntOrNull() ?: 0, damages.trim(), signature)
            onDismiss()
        }
    }
}

/**
 * The signature pad stays literal white paper with black ink in both themes:
 * it is a document the client signs, not a surface.
 */
@Composable
private fun SignaturePad(
    strokes: MutableList<List<Offset>>,
    onSize: (androidx.compose.ui.geometry.Size) -> Unit,
    onClear: () -> Unit,
) {
    var current by remember { mutableStateOf<List<Offset>>(emptyList()) }

    Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
        Box(
            Modifier
                .fillMaxWidth()
                .height(140.dp)
                .clip(RoundedCornerShape(Metrics.controlRadius))
                .background(Color.White)
                .border(
                    BorderStroke(1.dp, Brand.colors.divider),
                    RoundedCornerShape(Metrics.controlRadius),
                ),
        ) {
            Canvas(
                Modifier
                    .fillMaxSize()
                    .pointerInput(Unit) {
                        detectDragGestures(
                            onDragStart = { offset -> current = listOf(offset) },
                            onDragEnd = {
                                if (current.size > 1) strokes.add(current)
                                current = emptyList()
                            },
                        ) { change, _ ->
                            current = current + change.position
                        }
                    },
            ) {
                onSize(size)
                (strokes + listOf(current)).forEach { stroke ->
                    if (stroke.size > 1) {
                        val path = Path().apply {
                            moveTo(stroke.first().x, stroke.first().y)
                            stroke.drop(1).forEach { lineTo(it.x, it.y) }
                        }
                        drawPath(
                            path = path,
                            color = Color(0xFF101014),
                            style = Stroke(width = 5f, cap = StrokeCap.Round),
                        )
                    }
                }
            }
            if (strokes.isEmpty() && current.isEmpty()) {
                Text(
                    text = L10n.t("Pasirašykite pirštu", "Sign with your finger", "Распишитесь пальцем"),
                    fontSize = 13.sp,
                    color = Color.Black.copy(alpha = 0.35f),
                    modifier = Modifier.align(Alignment.Center),
                )
            }
        }
        Text(
            text = L10n.t("Išvalyti", "Clear", "Очистить"),
            fontSize = 12.sp,
            fontWeight = FontWeight.SemiBold,
            color = Brand.colors.textSecondary,
            modifier = Modifier
                .defaultMinSize(minHeight = 40.dp)
                .pressable(onClick = onClear)
                .padding(vertical = 10.dp),
        )
    }
}

/** Rasterises the drawn strokes to a PNG for the order's check-in record. */
private fun renderSignature(strokes: List<List<Offset>>, width: Int, height: Int): ByteArray? {
    if (width <= 0 || height <= 0) return null
    val bitmap = Bitmap.createBitmap(width, height, Bitmap.Config.ARGB_8888)
    val canvas = AndroidCanvas(bitmap)
    canvas.drawColor(android.graphics.Color.WHITE)
    val paint = Paint().apply {
        color = android.graphics.Color.BLACK
        strokeWidth = 5f
        style = Paint.Style.STROKE
        strokeCap = Paint.Cap.ROUND
        strokeJoin = Paint.Join.ROUND
        isAntiAlias = true
    }
    strokes.forEach { stroke ->
        if (stroke.size > 1) {
            val path = AndroidPath().apply {
                moveTo(stroke.first().x, stroke.first().y)
                stroke.drop(1).forEach { lineTo(it.x, it.y) }
            }
            canvas.drawPath(path, paint)
        }
    }
    val output = ByteArrayOutputStream()
    bitmap.compress(Bitmap.CompressFormat.PNG, 100, output)
    return output.toByteArray()
}

/* -------------------------------------------------------------------------- */
/* Payment                                                                    */
/* -------------------------------------------------------------------------- */

@Composable
fun PaymentSheet(store: AppStore, jobID: String, onDismiss: () -> Unit) {
    val job = store.job(jobID) ?: return
    val due = store.dueAmount(job)
    var amount by remember { mutableStateOf(Fmt.moneyInput(due)) }
    var method by remember { mutableStateOf(PaymentMethod.CARD) }
    var note by remember { mutableStateOf("") }
    var error by remember { mutableStateOf<String?>(null) }

    val value = Fmt.parseMoney(amount) ?: 0

    BrandSheet(title = L10n.t("Priimti mokėjimą", "Take payment", "Принять оплату"), onDismiss = onDismiss) {
        Column(
            Modifier
                .fillMaxWidth()
                .clip(RoundedCornerShape(Metrics.controlRadius))
                .background(Brand.colors.canvas)
                .border(BorderStroke(1.dp, Brand.colors.divider), RoundedCornerShape(Metrics.controlRadius))
                .padding(12.dp),
        ) {
            Text(text = L10n.t("Liko mokėti", "Balance due", "Остаток к оплате"), fontSize = 12.sp, color = Brand.colors.textSecondary)
            Text(
                text = Fmt.money(due),
                fontSize = 24.sp,
                fontWeight = FontWeight.Bold,
                color = Brand.colors.textPrimary,
            )
        }

        error?.let { InlineErrorBanner(it) }

        BrandField(label = L10n.t("Suma, €", "Amount, €", "Сумма, €"), value = amount, keyboardType = KeyboardType.Decimal) {
            amount = it.filter { char -> char.isDigit() || char == ',' || char == '.' }
        }

        Text(
            text = L10n.t("MOKĖJIMO BŪDAS", "PAYMENT METHOD", "СПОСОБ ОПЛАТЫ"),
            fontSize = 12.sp,
            fontWeight = FontWeight.SemiBold,
            letterSpacing = 0.5.sp,
            color = Brand.colors.textSecondary,
        )
        ChoiceRow(
            options = PaymentMethod.entries.map { it to it.title },
            selection = method,
        ) { method = it }

        BrandField(
            label = L10n.t("Komentaras", "Note", "Комментарий"),
            value = note,
            placeholder = L10n.t("Avansas, primoka atidavimo metu…", "Deposit, balance at handover…", "Предоплата, доплата при выдаче…"),
        ) { note = it }

        PrimaryButton(title = L10n.t("Priimti ${Fmt.money(value)}", "Take ${Fmt.money(value)}", "Принять ${Fmt.money(value)}"), enabled = value > 0) {
            when {
                value <= 0 -> error = L10n.t("Įveskite sumą, didesnę už nulį.", "Enter an amount greater than zero.", "Введите сумму больше нуля.")
                value > due -> error = L10n.t("Suma didesnė už likutį — daugiausia ${Fmt.money(due)}.", "The amount exceeds the balance — ${Fmt.money(due)} at most.", "Сумма больше остатка — максимум ${Fmt.money(due)}.")
                else -> {
                    store.addPayment(jobID, value, method, note.trim())
                    onDismiss()
                }
            }
        }
    }
}

/* -------------------------------------------------------------------------- */
/* Invoice                                                                    */
/* -------------------------------------------------------------------------- */

/**
 * The invoice is built from the order — number, date, client, car, service,
 * total, paid, outstanding. After full payment the same document is a receipt.
 */
@Composable
fun InvoiceSheet(store: AppStore, state: StudioState, jobID: String, onDismiss: () -> Unit) {
    val job = store.job(jobID) ?: return
    val paid = store.paidAmount(job)
    val due = store.dueAmount(job)
    val number = job.invoice?.number ?: (state.invoiceCounter + 1)
    var sentTo by remember { mutableStateOf("") }

    BrandSheet(title = if (due > 0) L10n.t("Sąskaita", "Invoice", "Счёт") else L10n.t("Kvitas", "Receipt", "Чек"), onDismiss = onDismiss) {
        Column(
            Modifier
                .fillMaxWidth()
                .clip(RoundedCornerShape(Metrics.controlRadius))
                .background(Brand.colors.canvas)
                .border(BorderStroke(1.dp, Brand.colors.divider), RoundedCornerShape(Metrics.controlRadius))
                .padding(14.dp),
            verticalArrangement = Arrangement.spacedBy(10.dp),
        ) {
            Row {
                Column(Modifier.weight(1f)) {
                    Text(
                        text = (if (due > 0) L10n.t("Sąskaita", "Invoice", "Счёт") else L10n.t("Kvitas", "Receipt", "Чек")) + " " + L10n.t("Nr.", "No.", "№") + " $number",
                        fontSize = 15.sp,
                        fontWeight = FontWeight.Bold,
                        color = Brand.colors.textPrimary,
                    )
                    Text(
                        text = Fmt.invoiceDate(job.invoice?.issuedAt ?: state.now),
                        fontSize = 12.sp,
                        color = Brand.colors.textSecondary,
                    )
                }
                Column(horizontalAlignment = Alignment.End) {
                    Text(
                        text = state.studioProfile.name,
                        fontSize = 13.sp,
                        fontWeight = FontWeight.SemiBold,
                        color = Brand.colors.textPrimary,
                    )
                    Text(
                        text = state.studioProfile.address,
                        fontSize = 11.sp,
                        color = Brand.colors.textTertiary,
                    )
                    val requisites = state.studioProfile.requisites()
                    if (requisites.isNotEmpty()) {
                        Text(
                            text = requisites,
                            fontSize = 11.sp,
                            color = Brand.colors.textTertiary,
                            textAlign = androidx.compose.ui.text.style.TextAlign.End,
                        )
                    }
                }
            }

            InvoiceLine(L10n.t("Klientas", "Client", "Клиент"), job.customerName)
            InvoiceLine(L10n.t("Telefonas", "Phone", "Телефон"), job.customerPhone)
            InvoiceLine(L10n.t("Automobilis", "Car", "Автомобиль"), "${job.vehicle} · ${job.plate}")
            Box(Modifier.fillMaxWidth().height(1.dp).background(Brand.colors.divider))
            InvoiceLine(job.service, Fmt.money(job.price))
            if (job.discount > 0) InvoiceLine(L10n.t("Nuolaida", "Discount", "Скидка") + (job.offerName?.let { " ($it)" } ?: ""), "− ${Fmt.money(job.discount)}")
            if (job.materials.isNotEmpty()) {
                InvoiceLine(L10n.t("Medžiagos", "Materials", "Материалы"), L10n.t("${job.materials.size} poz.", "${job.materials.size} items", "${job.materials.size} поз."))
            }
            Box(Modifier.fillMaxWidth().height(1.dp).background(Brand.colors.divider))
            InvoiceLine(L10n.t("Iš viso", "Total", "Итого"), Fmt.money(job.total), strong = true)
            if (state.studioProfile.vatCode.isNotBlank()) {
                InvoiceLine(
                    L10n.t("Iš jų PVM ${Fmt.VAT_RATE_PERCENT} %", "Incl. VAT ${Fmt.VAT_RATE_PERCENT}%", "В т. ч. НДС ${Fmt.VAT_RATE_PERCENT} %"),
                    Fmt.money(Fmt.vatIncluded(job.total)),
                )
            }
            InvoiceLine(L10n.t("Apmokėta", "Paid", "Оплачено"), Fmt.money(paid))
            InvoiceLine(L10n.t("Likutis", "Balance", "Остаток"), Fmt.money(due), strong = due > 0)
        }

        BrandField(
            label = L10n.t("Siųsti el. paštu", "Send by e-mail", "Отправить на почту"),
            value = sentTo,
            placeholder = "klientas@gmail.com",
            hint = L10n.t("Dokumentas formuojamas iš užsakymo. Programėlė pati nieko nesiunčia — ", "The document is built from the order. The app sends nothing by itself — ", "Документ формируется из заказа. Приложение ничего не отправляет само — ") +
                L10n.t("jūs perduodate jį klientui.", "you hand it to the client.", "вы передаёте его клиенту."),
            keyboardType = KeyboardType.Email,
        ) { sentTo = it }

        PrimaryButton(title = if (job.invoice != null) L10n.t("Išrašyti iš naujo", "Reissue", "Перевыставить") else L10n.t("Išrašyti sąskaitą", "Issue invoice", "Выставить счёт")) {
            store.issueInvoice(jobID, sentTo.trim())
            onDismiss()
        }
    }
}

@Composable
private fun InvoiceLine(label: String, value: String, strong: Boolean = false) {
    Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
        Text(
            text = label,
            fontSize = 13.sp,
            color = Brand.colors.textSecondary,
            modifier = Modifier.weight(1f),
            maxLines = 1,
            overflow = TextOverflow.Ellipsis,
        )
        Text(
            text = value,
            fontSize = 13.sp,
            fontWeight = if (strong) FontWeight.Bold else FontWeight.Normal,
            color = Brand.colors.textPrimary,
        )
    }
}

/* -------------------------------------------------------------------------- */
/* Materials & notes                                                          */
/* -------------------------------------------------------------------------- */

@Composable
fun AddMaterialSheet(store: AppStore, state: StudioState, jobID: String, onDismiss: () -> Unit) {
    var selectedID by remember { mutableStateOf(state.inventory.firstOrNull()?.id ?: "") }
    var quantity by remember { mutableStateOf("1") }
    val item = state.inventory.firstOrNull { it.id == selectedID }
    val value = quantity.replace(",", ".").toDoubleOrNull() ?: 0.0

    BrandSheet(title = L10n.t("Nurašyti medžiagą", "Write off material", "Списать материал"), onDismiss = onDismiss) {
        if (state.inventory.isEmpty()) {
            Text(
                text = L10n.t("Sandėlyje nėra pozicijų. Pridėkite jas skiltyje Studija → Sandėlis.", "No stock items. Add them under Studio → Inventory.", "На складе нет позиций. Добавьте их в разделе Студия → Склад."),
                fontSize = 13.sp,
                color = Brand.colors.textSecondary,
            )
            return@BrandSheet
        }

        Text(
            text = L10n.t("POZICIJA", "ITEM", "ПОЗИЦИЯ"),
            fontSize = 12.sp,
            fontWeight = FontWeight.SemiBold,
            letterSpacing = 0.5.sp,
            color = Brand.colors.textSecondary,
        )
        state.inventory.forEach { entry ->
            val isActive = entry.id == selectedID
            Row(
                Modifier
                    .fillMaxWidth()
                    .defaultMinSize(minHeight = Metrics.minTouchTarget)
                    .clip(RoundedCornerShape(Metrics.controlRadius))
                    .background(if (isActive) Brand.colors.accent.copy(alpha = 0.12f) else Color.Transparent)
                    .pressable { selectedID = entry.id }
                    .padding(horizontal = 12.dp, vertical = 10.dp),
                verticalAlignment = Alignment.CenterVertically,
            ) {
                Text(
                    text = entry.name,
                    fontSize = 14.sp,
                    fontWeight = if (isActive) FontWeight.SemiBold else FontWeight.Normal,
                    color = if (isActive) Brand.colors.accent else Brand.colors.textPrimary,
                    modifier = Modifier.weight(1f),
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                )
                Text(
                    text = entry.quantityText,
                    fontSize = 13.sp,
                    color = Brand.colors.textSecondary,
                )
            }
        }

        BrandField(
            label = L10n.t("Kiekis", "Quantity", "Количество") + (item?.let { ", ${it.unit}" } ?: ""),
            value = quantity,
            hint = item?.let { L10n.t("Likutis sandėlyje: ${it.quantityText}", "In stock: ${it.quantityText}", "Остаток на складе: ${it.quantityText}") },
            keyboardType = KeyboardType.Decimal,
        ) { quantity = it }

        if (item != null && item.quantity < value) {
            InlineErrorBanner(L10n.t("Sandėlyje nepakanka medžiagos.", "Not enough material in stock.", "На складе недостаточно материала."))
        }

        PrimaryButton(
            title = L10n.t("Nurašyti", "Write off", "Списать"),
            enabled = item != null && value > 0 && item.quantity >= value,
        ) {
            item?.let {
                store.addMaterial(jobID, it, value)
                onDismiss()
            }
        }
    }
}

@Composable
fun NotesSheet(store: AppStore, jobID: String, initial: String, onDismiss: () -> Unit) {
    var notes by remember { mutableStateOf(initial) }

    BrandSheet(title = L10n.t("Pastabos", "Notes", "Заметки"), onDismiss = onDismiss) {
        BrandField(
            label = L10n.t("Užsakymo pastaba", "Order note", "Заметка по заказу"),
            value = notes,
            placeholder = L10n.t("Kliento pageidavimai, automobilio ypatumai…", "Client wishes, car specifics…", "Пожелания клиента, особенности машины…"),
            minLines = 4,
        ) { notes = it }

        PrimaryButton(title = L10n.t("Išsaugoti", "Save", "Сохранить")) {
            store.updateNotes(jobID, notes)
            onDismiss()
        }
    }
}

/* -------------------------------------------------------------------------- */
/* New order                                                                  */
/* -------------------------------------------------------------------------- */

/** New order: client + car + service from the price list. */
@Composable
fun NewOrderSheet(
    store: AppStore,
    state: StudioState,
    leadID: String? = null,
    /** A free bay tapped on Apžvalga: book it, at the next start slot. */
    initialBay: String? = null,
    onCreated: (String) -> Unit,
    onDismiss: () -> Unit,
) {
    val lead = leadID?.let { id -> state.leads.firstOrNull { it.id == id } }

    var name by remember { mutableStateOf(lead?.fullName ?: "") }
    var phone by remember { mutableStateOf(lead?.phone ?: "") }
    var vehicle by remember { mutableStateOf(lead?.vehicleModel ?: "") }
    var plate by remember { mutableStateOf("") }
    var serviceID by remember {
        mutableStateOf(
            state.services.firstOrNull { it.name == lead?.serviceName }?.id
                ?: state.services.firstOrNull()?.id ?: "",
        )
    }
    // Only bookable bays (active bay of an active zone) from Studio → Zones and bays.
    val bayOptions = Zones.calendarBays(state.zones, state.bays).filter { it.bookable }
    var bay by remember { mutableStateOf(initialBay?.takeIf { id -> bayOptions.any { it.id == id } } ?: bayOptions.firstOrNull()?.id ?: "") }
    if (bayOptions.isNotEmpty() && bayOptions.none { it.id == bay }) bay = bayOptions.first().id
    val bayOption = bayOptions.firstOrNull { it.id == bay }
    // The booking goes zone → service → bay: the zone is the chosen bay's zone.
    val bookingZones = bayOptions.map { it.zoneId to it.zoneName }.distinct()
    val bookingZoneID = bayOption?.zoneId ?: bookingZones.firstOrNull()?.first ?: ""
    val zoneServices = Zones.servicesInZone(state.services, bookingZoneID, state.zones)
    if (zoneServices.isNotEmpty() && zoneServices.none { it.id == serviceID }) serviceID = zoneServices.first().id
    var master by remember {
        mutableStateOf(
            state.staff.firstOrNull { it.isActive && it.role.name == "MASTER" }?.fullName
                ?: state.staff.firstOrNull { it.isActive }?.fullName ?: "",
        )
    }
    // From Apžvalga the car is usually coming in now: the next free start slot today (else tomorrow 9:00).
    val nowHour = remember { java.util.Calendar.getInstance().get(java.util.Calendar.HOUR_OF_DAY) }
    val nextSlot = listOf(9, 11, 13, 15, 17, 19).firstOrNull { it > nowHour }
    var startHour by remember { mutableStateOf(if (initialBay != null) nextSlot ?: 9 else 10) }
    // Bookings are made for a day, not only today (0 = today … 13 = in two weeks).
    var dayOffset by remember { mutableStateOf(if (initialBay != null && nextSlot == null) 1 else 0) }

    val service = state.services.firstOrNull { it.id == serviceID }
    val slotStart = Fmt.at(startHour, 0, dayOffset)
    val slotEnd = slotStart + ((service?.hours ?: 1.0) * 3_600_000).toLong()
    val bayClash = if (bay.isEmpty()) emptyList() else Zones.bayConflicts(state.jobs, bay, slotStart, slotEnd)
    val masterClash = state.jobs.filter { master.isNotEmpty() && it.assignedTo == master && it.status != JobStatus.DONE && it.start < slotEnd && slotStart < it.end }
    // The order's price starts from the catalogue and can be agreed per car.
    var priceText by remember(serviceID) { mutableStateOf(Fmt.moneyInput(service?.price ?: 0)) }
    val canSubmit = name.isNotBlank() && phone.isNotBlank() &&
        vehicle.isNotBlank() && service != null && bayOption != null && bayClash.isEmpty()
    // Best offer for this client, service and day: suggested, never forced.
    var promoCode by remember { mutableStateOf("") }
    var notes by remember { mutableStateOf("") }
    var skipOffer by remember { mutableStateOf(false) }
    val bookingPrice = (Fmt.parseMoney(priceText) ?: service?.price ?: 0).coerceAtLeast(0)
    val visits = if (phone.isBlank()) 0 else Pricing.clientVisits(state.jobs, null, phone)
    val suggested = service?.let { Pricing.applicableOffers(state.offers, it.name, slotStart, visits, bookingPrice, promoCode).firstOrNull() }
    // Manual discount in percent with a reason (same rules as the order card); it replaces the offer.
    var percentText by remember { mutableStateOf("") }
    var discountReason by remember { mutableStateOf("") }
    val percent = (percentText.toIntOrNull() ?: 0).coerceIn(0, 100)
    val manualAmount = Math.round(bookingPrice * percent / 100.0).toInt()
    val manualBlock = if (percent > 0) Pricing.manualDiscountBlock(
        Job(vehicle = "", plate = "", customerName = "", customerPhone = "", service = "", bay = 0, start = 0, end = 0,
            price = bookingPrice, status = JobStatus.SCHEDULED, assignedTo = ""),
        manualAmount, discountReason, state.role,
    ) else null
    val offer = if (skipOffer || percent > 0) null else suggested

    BrandSheet(
        title = if (lead != null) L10n.t("Registruoti klientą", "Book client", "Записать клиента") else L10n.t("Nauja rezervacija", "New booking", "Новая запись"),
        onDismiss = onDismiss,
    ) {
        BrandField(L10n.t("Klientas", "Client", "Клиент"), name, placeholder = L10n.t("Jonas Petraitis", "Jonas Petraitis", "Иван Петров")) { name = it }
        BrandField(L10n.t("Telefonas", "Phone", "Телефон"), phone, placeholder = "+370 600 00000", keyboardType = KeyboardType.Phone) {
            phone = it
        }
        BrandField(L10n.t("Automobilis", "Car", "Автомобиль"), vehicle, placeholder = "BMW X5") { vehicle = it }
        BrandField(L10n.t("Valst. numeris", "Plate", "Госномер"), plate, placeholder = L10n.t("ABC 123", "ABC 123", "А123ВС78")) { plate = it }

        // 1. Zone, 2. a service of that zone, 3. the bay (below).
        if (bookingZones.size > 1) {
            Text(
                text = L10n.t("ZONA", "ZONE", "ЗОНА"),
                fontSize = 12.sp,
                fontWeight = FontWeight.SemiBold,
                letterSpacing = 0.5.sp,
                color = Brand.colors.textSecondary,
            )
            Segmented(
                options = bookingZones.map { (id, name) -> PillOption(id, name) },
                selection = bookingZoneID,
            ) { picked -> bayOptions.firstOrNull { it.zoneId == picked }?.let { bay = it.id } }
        }
        Text(
            text = L10n.t("PASLAUGA", "SERVICE", "УСЛУГА"),
            fontSize = 12.sp,
            fontWeight = FontWeight.SemiBold,
            letterSpacing = 0.5.sp,
            color = Brand.colors.textSecondary,
        )
        zoneServices.forEach { entry ->
            val isActive = entry.id == serviceID
            Row(
                Modifier
                    .fillMaxWidth()
                    .defaultMinSize(minHeight = Metrics.minTouchTarget)
                    .clip(RoundedCornerShape(Metrics.controlRadius))
                    .background(if (isActive) Brand.colors.accent.copy(alpha = 0.12f) else Color.Transparent)
                    .pressable { serviceID = entry.id }
                    .padding(horizontal = 12.dp, vertical = 10.dp),
                verticalAlignment = Alignment.CenterVertically,
            ) {
                // A tick marks the chosen service, so the tinted row never reads as an error.
                if (isActive) {
                    Icon(Icons.Filled.Check, contentDescription = null, tint = Brand.colors.accent, modifier = Modifier.padding(end = 8.dp).size(18.dp))
                }
                Text(
                    text = entry.name,
                    fontSize = 14.sp,
                    fontWeight = if (isActive) FontWeight.SemiBold else FontWeight.Normal,
                    color = if (isActive) Brand.colors.accent else Brand.colors.textPrimary,
                    modifier = Modifier.weight(1f),
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                )
                Text(
                    text = Fmt.servicePrice(entry.price),
                    fontSize = 13.sp,
                    fontWeight = FontWeight.SemiBold,
                    color = Brand.colors.textSecondary,
                )
            }
        }

        if (bayOptions.isEmpty()) {
            Text(
                L10n.t("Nėra aktyvių boksų — juos pridėkite: Studija → Zonos ir boksai.", "No active bays — add them in Studio → Zones and bays.", "Нет активных боксов — добавьте их: Студия → Зоны и боксы."),
                fontSize = 13.sp,
                color = Brand.colors.accent,
            )
        } else {
            ZoneBayPicker(options = bayOptions, selection = bay, showZone = bookingZones.size <= 1) { bay = it }
        }

        Text(
            text = L10n.t("DIENA", "DAY", "ДЕНЬ"),
            fontSize = 12.sp,
            fontWeight = FontWeight.SemiBold,
            letterSpacing = 0.5.sp,
            color = Brand.colors.textSecondary,
        )
        ChoiceRow(
            options = (0..13).map { offset ->
                offset to when (offset) {
                    0 -> L10n.t("Šiandien", "Today", "Сегодня")
                    1 -> L10n.t("Rytoj", "Tomorrow", "Завтра")
                    else -> Fmt.longDate(Fmt.at(12, 0, offset))
                }
            },
            selection = dayOffset,
        ) { dayOffset = it }

        Text(
            text = L10n.t("PRADŽIA", "START", "НАЧАЛО"),
            fontSize = 12.sp,
            fontWeight = FontWeight.SemiBold,
            letterSpacing = 0.5.sp,
            color = Brand.colors.textSecondary,
        )
        ChoiceRow(
            options = listOf(9, 11, 13, 15, 17, 19).map { it to "$it:00" },
            selection = startHour,
        ) { startHour = it }

        if (bayClash.isNotEmpty()) {
            Text(
                text = L10n.t(
                    "${bayOption?.label ?: ""} tuo metu užimtas: ${bayClash.joinToString { "${it.vehicle} ${Fmt.timeRange(it.start, it.end)}" }}. Pasirinkite kitą laiką ar boksą.",
                    "${bayOption?.label ?: ""} is taken then: ${bayClash.joinToString { "${it.vehicle} ${Fmt.timeRange(it.start, it.end)}" }}. Pick another time or bay.",
                    "${bayOption?.label ?: ""} в это время занят: ${bayClash.joinToString { "${it.vehicle} ${Fmt.timeRange(it.start, it.end)}" }}. Выберите другое время или бокс.",
                ),
                fontSize = 13.sp,
                color = Brand.colors.accent,
            )
        }

        Text(
            text = L10n.t("MEISTRAS", "TECHNICIAN", "МАСТЕР"),
            fontSize = 12.sp,
            fontWeight = FontWeight.SemiBold,
            letterSpacing = 0.5.sp,
            color = Brand.colors.textSecondary,
        )
        ChoiceRow(
            options = state.staff.filter { it.isActive }.map { it.fullName to it.fullName },
            selection = master,
        ) { master = it }
        if (masterClash.isNotEmpty()) {
            Text(
                text = L10n.t("$master tuo metu dirba su ${masterClash.first().vehicle}.", "$master is busy with ${masterClash.first().vehicle} then.", "$master в это время занят ${masterClash.first().vehicle}."),
                fontSize = 12.sp,
                color = Brand.colors.warning,
            )
        }

        service?.let {
            Row(
                Modifier
                    .fillMaxWidth()
                    .clip(RoundedCornerShape(Metrics.controlRadius))
                    .background(Brand.colors.canvas)
                    .border(BorderStroke(1.dp, Brand.colors.divider), RoundedCornerShape(Metrics.controlRadius))
                    .padding(12.dp),
                verticalAlignment = Alignment.CenterVertically,
            ) {
                Text(
                    text = L10n.t("Etapų: ${it.steps.size} · ${Fmt.duration((it.hours * 3600).toInt())}", "${it.steps.size} steps · ${Fmt.duration((it.hours * 3600).toInt())}", "${it.steps.size} этапов · ${Fmt.duration((it.hours * 3600).toInt())}"),
                    fontSize = 13.sp,
                    color = Brand.colors.textSecondary,
                    modifier = Modifier.weight(1f),
                )
                Text(
                    text = Fmt.servicePrice(it.price),
                    fontSize = 14.sp,
                    fontWeight = FontWeight.Bold,
                    color = Brand.colors.textPrimary,
                )
            }
        }

        if (state.role.canSeeMoney) {
            BrandField(
                label = L10n.t("Kaina, €", "Price, €", "Цена, €"),
                value = priceText,
                placeholder = L10n.t("Kaina derinama", "Price on request", "Цена по договорённости"),
                keyboardType = KeyboardType.Decimal,
            ) { priceText = it.filter { char -> char.isDigit() || char == ',' || char == '.' } }
        }

        if (state.role.canSeeMoney && state.offers.any { it.active }) {
            Column(
                Modifier
                    .fillMaxWidth()
                    .clip(RoundedCornerShape(Metrics.controlRadius))
                    .border(BorderStroke(1.dp, Brand.colors.divider), RoundedCornerShape(Metrics.controlRadius))
                    .padding(12.dp),
                verticalArrangement = Arrangement.spacedBy(8.dp),
            ) {
                if (suggested != null) {
                    Row(
                        Modifier.fillMaxWidth().pressable { skipOffer = !skipOffer },
                        verticalAlignment = Alignment.CenterVertically,
                    ) {
                        Icon(
                            if (skipOffer) Icons.Filled.CheckBoxOutlineBlank else Icons.Filled.CheckBox,
                            contentDescription = null,
                            tint = if (skipOffer) Brand.colors.textTertiary else Brand.colors.accent,
                        )
                        Text(
                            L10n.t("Akcija", "Offer", "Акция") + ": " + suggested.offer.name,
                            fontSize = 14.sp, color = Brand.colors.textPrimary,
                            modifier = Modifier.weight(1f).padding(start = 8.dp), maxLines = 1, overflow = TextOverflow.Ellipsis,
                        )
                        Text("−${Fmt.money(suggested.discount)}", fontSize = 14.sp, fontWeight = FontWeight.Bold, color = Brand.colors.accent)
                    }
                } else {
                    Text(L10n.t("Akcijų šiam užsakymui nėra.", "No offers for this booking.", "Для этой записи акций нет."), fontSize = 13.sp, color = Brand.colors.textTertiary)
                }
                BrandField(L10n.t("Akcijos kodas (jei yra)", "Offer code (if any)", "Код акции (если есть)"), promoCode, placeholder = "ZIEMA") {
                    promoCode = it.uppercase().filter { c -> !c.isWhitespace() }
                }
                if (visits > 0) {
                    Text(L10n.t("Nuolatinis klientas: $visits vizitai", "Returning client: $visits visits", "Постоянный клиент: визитов $visits"), fontSize = 12.sp, color = Brand.colors.textSecondary)
                }
            }
        }

        if (state.role.canSeeMoney && state.offers.none { it.active }) {
            // Visible even before the studio has offers, so staff know where discounts live.
            Text(
                L10n.t(
                    "Aktyvių akcijų nėra. Jas sukuria vadovas: Studija → Akcijos ir nuolaidos. Rankinę nuolaidą galima pritaikyti užsakymo kortelėje.",
                    "No active offers. A manager creates them in Studio → Offers and discounts. A manual discount can be applied on the order card.",
                    "Активных акций нет. Их создаёт руководитель: Студия → Акции и скидки. Ручную скидку можно дать в карточке заказа.",
                ),
                fontSize = 13.sp,
                color = Brand.colors.textSecondary,
            )
        }

        if (state.role.canSeeMoney && state.can(Permission.PAYMENTS_CREATE)) {
            BrandField(
                label = L10n.t("Nuolaida, %", "Discount, %", "Скидка, %"),
                value = percentText,
                placeholder = "0",
                keyboardType = KeyboardType.Number,
            ) { percentText = it.filter { c -> c.isDigit() }.take(3) }
            if (percent > 0) {
                BrandField(
                    label = L10n.t("Nuolaidos priežastis", "Reason for the discount", "Причина скидки"),
                    value = discountReason,
                    placeholder = L10n.t("pvz. kompensacija už vėlavimą", "e.g. compensation for a delay", "напр. компенсация за задержку"),
                ) { discountReason = it.take(200) }
                Text(
                    manualBlock?.message ?: L10n.t(
                        "−${Fmt.money(manualAmount)} · rankinė nuolaida pakeičia akciją.",
                        "−${Fmt.money(manualAmount)} · a manual discount replaces the offer.",
                        "−${Fmt.money(manualAmount)} · ручная скидка заменяет акцию.",
                    ),
                    fontSize = 12.sp,
                    color = if (manualBlock != null) Brand.colors.accent else Brand.colors.textSecondary,
                )
            }
        }

        BrandField(
            label = L10n.t("Pastabos", "Notes", "Заметки"),
            value = notes,
            placeholder = L10n.t("Pvz. klientas atveš 9:00, svarbūs ratlankiai", "E.g. client drops off at 9:00, wheels matter", "Напр. клиент привезёт в 9:00, важны диски"),
            minLines = 2,
        ) { notes = it.take(2000) }

        PrimaryButton(
            title = if (lead != null) L10n.t("Registruoti", "Book", "Записать") else L10n.t("Sukurti rezervaciją", "Create booking", "Создать запись"),
            enabled = canSubmit && manualBlock == null,
        ) {
            val chosen = service ?: return@PrimaryButton
            val customer = store.findOrCreateCustomer(name.trim(), phone.trim())
            val start = slotStart
            val job = Job(
                vehicle = vehicle.trim(),
                plate = plate.trim().uppercase(),
                customerName = customer.fullName,
                customerPhone = customer.phone,
                service = chosen.name,
                bay = bayOption?.number ?: 1,
                bayId = bayOption?.id,
                start = start,
                end = start + (chosen.hours * 3_600_000).toLong(),
                price = bookingPrice,
                discount = if (percent > 0) manualAmount else offer?.discount ?: 0,
                offerId = offer?.offer?.id,
                offerName = offer?.offer?.name,
                discountReason = if (percent > 0) discountReason.trim() else null,
                status = JobStatus.SCHEDULED,
                assetName = com.rork.uniquedetailingopsandroid.data.vehicleAsset(vehicle),
                assignedTo = master,
                notes = notes.trim(),
                steps = chosen.steps.map {
                    com.rork.uniquedetailingopsandroid.data.ChecklistStep(id = newId(), title = it)
                },
                clientID = customer.id,
                history = listOf(
                    JobEvent(
                        title = L10n.t("Užsakymas sukurtas", "Order created", "Заказ создан"),
                        detail = "${chosen.name}, ${bayOption?.label ?: ""}" + (offer?.let { " · ${it.offer.name} −${Fmt.money(it.discount)}" } ?: ""),
                        actor = state.account?.fullName ?: "",
                    ),
                ),
            )
            if (lead != null) store.convertLead(lead.id, job) else store.addJob(job)
            onCreated(job.id)
            onDismiss()
        }
    }
}


/* -------------------------------------------------------------------------- */
/* Discount: an offer from Studio → Offers, a manual discount, or none         */
/* -------------------------------------------------------------------------- */

private enum class DiscountMode { OFFER, MANUAL }
private enum class ManualKind { PERCENT, AMOUNT }

@Composable
fun DiscountSheet(store: AppStore, state: StudioState, jobID: String, onDismiss: () -> Unit) {
    val job = store.job(jobID) ?: return
    var mode by remember { mutableStateOf(DiscountMode.OFFER) }
    var code by remember { mutableStateOf("") }
    var kind by remember { mutableStateOf(ManualKind.PERCENT) }
    var valueText by remember { mutableStateOf("") }
    var reason by remember { mutableStateOf(job.discountReason ?: "") }
    var error by remember { mutableStateOf<String?>(null) }
    val role = state.account?.role ?: StaffRole.MASTER

    val visits = Pricing.clientVisits(state.jobs, job.clientID, job.customerPhone, job.id)
    val offers = Pricing.applicableOffers(state.offers, job.service, job.start, visits, job.price, code)
    val manualAmount = when (kind) {
        ManualKind.PERCENT -> {
            val pct = valueText.replace(',', '.').toDoubleOrNull()?.coerceIn(0.0, 100.0) ?: 0.0
            Math.round(job.price * pct / 100.0).toInt()
        }
        ManualKind.AMOUNT -> Fmt.parseMoney(valueText) ?: 0
    }
    fun apply(amount: Int, why: String, offer: Offer? = null) {
        val block = store.setDiscount(jobID, amount, why, offer)
        if (block != null) error = block.message else onDismiss()
    }

    BrandSheet(title = L10n.t("Nuolaida", "Discount", "Скидка"), onDismiss = onDismiss) {
        Text(
            text = buildString {
                append("${job.service} · ${Fmt.money(job.price)}")
                if (job.discount > 0) append(" · ${L10n.t("dabar", "now", "сейчас")} −${Fmt.money(job.discount)}" + (job.offerName?.let { " ($it)" } ?: ""))
                if (visits > 0) append(" · " + L10n.t("atliktų vizitų: $visits", "completed visits: $visits", "выполненных визитов: $visits"))
            },
            fontSize = 13.sp,
            color = Brand.colors.textSecondary,
        )
        ChoiceRow(
            options = listOf(DiscountMode.OFFER to L10n.t("Akcija", "Offer", "Акция"), DiscountMode.MANUAL to L10n.t("Rankinė", "Manual", "Ручная")),
            selection = mode,
        ) { mode = it; error = null }

        if (mode == DiscountMode.OFFER) {
            BrandField(label = L10n.t("Akcijos kodas (jei klientas nurodė)", "Offer code (if the client named one)", "Код акции (если клиент назвал)"), value = code) {
                code = it.uppercase().filter { c -> !c.isWhitespace() }
            }
            if (offers.isEmpty()) {
                Text(L10n.t("Šiam užsakymui akcijų nėra.", "No offers apply to this order.", "Для этого заказа акций нет."), fontSize = 13.sp, color = Brand.colors.textTertiary)
            }
            offers.forEachIndexed { index, match ->
                Row(
                    Modifier
                        .fillMaxWidth()
                        .clip(RoundedCornerShape(Metrics.controlRadius))
                        .border(BorderStroke(1.dp, Brand.colors.divider), RoundedCornerShape(Metrics.controlRadius))
                        .pressable { apply(0, "", match.offer) }
                        .padding(12.dp),
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    Column(Modifier.weight(1f)) {
                        Text(
                            text = match.offer.name + if (index == 0) "  · " + L10n.t("Geriausia", "Best", "Лучшая") else "",
                            fontSize = 14.sp, fontWeight = FontWeight.SemiBold, color = Brand.colors.textPrimary,
                            maxLines = 1, overflow = TextOverflow.Ellipsis,
                        )
                        Text(
                            text = if (match.offer.kind == com.rork.uniquedetailingopsandroid.data.OfferKind.PERCENT) "${match.offer.value} %" else Fmt.money(match.offer.value),
                            fontSize = 12.sp, color = Brand.colors.textSecondary,
                        )
                    }
                    Text("−${Fmt.money(match.discount)}", fontSize = 15.sp, fontWeight = FontWeight.Bold, color = Brand.colors.accent)
                }
            }
        } else {
            ChoiceRow(
                options = listOf(ManualKind.PERCENT to "%", ManualKind.AMOUNT to "€"),
                selection = kind,
            ) { kind = it }
            BrandField(
                label = (if (kind == ManualKind.PERCENT) "%" else "€") + if (manualAmount > 0) "  (−${Fmt.money(manualAmount)})" else "",
                value = valueText,
                keyboardType = KeyboardType.Decimal,
            ) { valueText = it.filter { c -> c.isDigit() || c == ',' || c == '.' } }
            BrandField(
                label = L10n.t("Priežastis", "Reason", "Причина") +
                    if (role != StaffRole.MANAGER) " · " + L10n.t("administratorius — iki ${Pricing.FRONT_DESK_MANUAL_LIMIT_PERCENT} %", "front desk — up to ${Pricing.FRONT_DESK_MANUAL_LIMIT_PERCENT}%", "администратор — до ${Pricing.FRONT_DESK_MANUAL_LIMIT_PERCENT} %") else "",
                value = reason,
                placeholder = L10n.t("pvz. kompensacija už vėlavimą", "e.g. compensation for a delay", "напр. компенсация за задержку"),
            ) { reason = it }
            PrimaryButton(title = L10n.t("Taikyti nuolaidą", "Apply discount", "Применить скидку"), enabled = manualAmount > 0) {
                apply(manualAmount, reason)
            }
        }
        if (job.discount > 0) {
            SecondaryButton(L10n.t("Panaikinti nuolaidą", "Remove discount", "Снять скидку")) { apply(0, "") }
        }
        error?.let { InlineErrorBanner(it) }
    }
}
