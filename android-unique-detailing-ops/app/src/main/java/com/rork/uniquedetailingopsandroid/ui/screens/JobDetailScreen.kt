package com.rork.uniquedetailingopsandroid.ui.screens

import com.rork.uniquedetailingopsandroid.data.Pricing
import com.rork.uniquedetailingopsandroid.data.Zones
import com.rork.uniquedetailingopsandroid.data.L10n
import com.rork.uniquedetailingopsandroid.ui.components.ClientMessage
import com.rork.uniquedetailingopsandroid.ui.components.ContactActions
import com.rork.uniquedetailingopsandroid.data.Tr

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.AddAPhoto
import androidx.compose.material.icons.filled.AssignmentTurnedIn
import androidx.compose.material.icons.filled.CheckCircle
import androidx.compose.material.icons.filled.CreditCard
import androidx.compose.material.icons.filled.Delete
import androidx.compose.material.icons.filled.Description
import androidx.compose.material.icons.filled.Handshake
import androidx.compose.material.icons.filled.Pause
import androidx.compose.material.icons.filled.Phone
import androidx.compose.material.icons.filled.PlayArrow
import androidx.compose.material.icons.filled.RadioButtonUnchecked
import androidx.compose.material.icons.filled.Receipt
import androidx.compose.material.icons.filled.Replay
import androidx.compose.material.icons.filled.Speed
import androidx.compose.material.icons.filled.Warning
import androidx.compose.material.icons.outlined.Inventory2
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.rork.uniquedetailingopsandroid.data.AppStore
import com.rork.uniquedetailingopsandroid.data.Fmt
import com.rork.uniquedetailingopsandroid.data.JobStatus
import com.rork.uniquedetailingopsandroid.data.Permission
import com.rork.uniquedetailingopsandroid.data.StudioState
import com.rork.uniquedetailingopsandroid.ui.components.BrandCard
import com.rork.uniquedetailingopsandroid.ui.components.BrandProgressBar
import com.rork.uniquedetailingopsandroid.ui.components.DetailScreen
import com.rork.uniquedetailingopsandroid.ui.components.EmptyState
import com.rork.uniquedetailingopsandroid.ui.components.InfoRow
import com.rork.uniquedetailingopsandroid.ui.components.PrimaryButton
import com.rork.uniquedetailingopsandroid.ui.components.SecondaryButton
import com.rork.uniquedetailingopsandroid.ui.components.SectionHeader
import com.rork.uniquedetailingopsandroid.ui.components.StatusBadge
import com.rork.uniquedetailingopsandroid.ui.components.VehicleThumb
import com.rork.uniquedetailingopsandroid.ui.components.pressable
import com.rork.uniquedetailingopsandroid.ui.theme.Brand
import com.rork.uniquedetailingopsandroid.ui.theme.Metrics

private enum class JobSheet { CHECK_IN, PAYMENT, INVOICE, MATERIAL, NOTES, DISCOUNT }

/**
 * The order card: header, lifecycle prompt, checklist with per-step timers,
 * materials, photos, money, client and the history timeline. The bottom action
 * follows the lifecycle: Check in → Finish work → Hand over.
 */
@Composable
fun JobDetailScreen(
    store: AppStore,
    state: StudioState,
    jobID: String,
    onBack: () -> Unit,
) {
    val job = state.jobs.firstOrNull { it.id == jobID }
    var sheet by remember { mutableStateOf<JobSheet?>(null) }
    var confirmDelete by remember { mutableStateOf(false) }

    if (job == null) {
        DetailScreen(title = L10n.t("Užsakymas", "Order", "Заказ"), onBack = onBack) {
            BrandCard {
                EmptyState(
                    icon = Icons.Filled.Description,
                    title = L10n.t("Užsakymas nerastas", "Order not found", "Заказ не найден"),
                    message = L10n.t("Galbūt jis buvo pašalintas.", "It may have been deleted.", "Возможно, он был удалён."),
                )
            }
        }
        return
    }

    val showsMoney = state.role.canSeeMoney
    val paid = store.paidAmount(job)
    val due = store.dueAmount(job)

    DetailScreen(
        title = job.vehicle,
        subtitle = (if (job.plate.isNotEmpty()) "${job.plate} · " else "") + Zones.placeLabel(state.zones, state.bays, job),
        onBack = onBack,
        actionBar = {
            when {
                job.status == JobStatus.SCHEDULED && state.can(Permission.ORDERS_CHECKIN) ->
                    PrimaryButton(L10n.t("Priimti automobilį", "Check in car", "Принять авто"), icon = Icons.Filled.AssignmentTurnedIn) {
                        sheet = JobSheet.CHECK_IN
                    }

                job.status == JobStatus.CHECKED_IN ||
                    job.status == JobStatus.PENDING ||
                    job.status == JobStatus.IN_PROGRESS ->
                    PrimaryButton(
                        L10n.t("Baigti darbą", "Finish work", "Завершить работу"),
                        icon = Icons.Filled.CheckCircle,
                        tint = Brand.colors.success,
                    ) { store.completeWork(job.id) }

                job.status == JobStatus.READY && state.can(Permission.ORDERS_HANDOVER) ->
                    PrimaryButton(L10n.t("Atiduoti automobilį", "Hand over car", "Выдать авто"), icon = Icons.Filled.Handshake) {
                        store.handOver(job.id)
                    }

                job.status == JobStatus.DONE && due > 0 && state.can(Permission.PAYMENTS_CREATE) ->
                    PrimaryButton(
                        L10n.t("Priimti mokėjimą · ${Fmt.money(due)}", "Take payment · ${Fmt.money(due)}", "Принять оплату · ${Fmt.money(due)}"),
                        icon = Icons.Filled.CreditCard,
                    ) { sheet = JobSheet.PAYMENT }
            }
        },
    ) {
        // Header
        BrandCard {
            Row(horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                VehicleThumb(assetName = job.assetName, plate = job.plate)
                Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                    Row(verticalAlignment = Alignment.Top) {
                        Column(Modifier.weight(1f)) {
                            Text(
                                text = job.vehicle,
                                fontSize = 19.sp,
                                fontWeight = FontWeight.Bold,
                                color = Brand.colors.textPrimary,
                                maxLines = 1,
                                overflow = TextOverflow.Ellipsis,
                            )
                            Text(
                                text = job.service,
                                fontSize = 13.sp,
                                color = Brand.colors.textSecondary,
                                maxLines = 2,
                                overflow = TextOverflow.Ellipsis,
                            )
                        }
                        Spacer(Modifier.width(8.dp))
                        StatusBadge(job.status)
                    }
                    Text(
                        text = Fmt.timeRange(job.start, job.end),
                        fontSize = 13.sp,
                        color = Brand.colors.textSecondary,
                    )
                    Text(
                        text = L10n.t("Meistras: ${job.assignedTo}", "Technician: ${job.assignedTo}", "Мастер: ${job.assignedTo}"),
                        fontSize = 13.sp,
                        color = Brand.colors.textSecondary,
                        maxLines = 1,
                        overflow = TextOverflow.Ellipsis,
                    )
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        BrandProgressBar(
                            value = job.progress.toFloat(),
                            modifier = Modifier.weight(1f),
                            tint = if (job.status == JobStatus.DONE) Brand.colors.success else null,
                        )
                        Spacer(Modifier.width(8.dp))
                        Text(
                            text = "${(job.progress * 100).toInt()}%",
                            fontSize = 12.sp,
                            fontWeight = FontWeight.SemiBold,
                            color = Brand.colors.textSecondary,
                        )
                    }
                }
            }
        }

        // Lifecycle prompts
        if (job.status == JobStatus.SCHEDULED && state.can(Permission.ORDERS_CHECKIN)) {
            BrandCard(borderColor = Brand.colors.warning.copy(alpha = 0.35f)) {
                Row(verticalAlignment = Alignment.CenterVertically) {
                    Icon(
                        Icons.Filled.AssignmentTurnedIn,
                        contentDescription = null,
                        tint = Brand.colors.warning,
                        modifier = Modifier.size(18.dp),
                    )
                    Spacer(Modifier.width(12.dp))
                    Text(
                        text = L10n.t("Automobilis dar nepriimtas. Priėmimas fiksuoja ridą, pažeidimus ir kliento parašą.", "The car hasn't been checked in. Check-in records mileage, damage and the client's signature.", "Машина ещё не принята. Приёмка фиксирует пробег, повреждения и подпись клиента."),
                        fontSize = 13.sp,
                        color = Brand.colors.textSecondary,
                    )
                }
            }
        }

        if (job.status == JobStatus.READY && state.can(Permission.ORDERS_HANDOVER)) {
            BrandCard(borderColor = Brand.colors.success.copy(alpha = 0.35f)) {
                Row(verticalAlignment = Alignment.CenterVertically) {
                    Icon(
                        Icons.Filled.Handshake,
                        contentDescription = null,
                        tint = Brand.colors.success,
                        modifier = Modifier.size(18.dp),
                    )
                    Spacer(Modifier.width(12.dp))
                    Text(
                        text = L10n.t("Darbas baigtas. Atlikite galutinę apžiūrą ir atiduokite automobilį klientui.", "Work finished. Do the final inspection and hand the car to the client.", "Работа завершена. Проведите финальный осмотр и выдайте машину клиенту."),
                        fontSize = 13.sp,
                        color = Brand.colors.textSecondary,
                    )
                }
            }
        }

        // Checklist
        BrandCard {
            Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
                SectionHeader(L10n.t("Darbų etapai", "Work steps", "Этапы работ"), "${job.completedStepCount}/${job.steps.size}")
                job.steps.forEach { step ->
                    val seconds = step.liveSeconds(state.now)
                    Row(
                        Modifier.fillMaxWidth(),
                        verticalAlignment = Alignment.CenterVertically,
                    ) {
                        Box(
                            Modifier
                                .size(Metrics.minTouchTarget)
                                .pressable { store.toggleStep(job.id, step.id) },
                            contentAlignment = Alignment.Center,
                        ) {
                            Icon(
                                if (step.isDone) Icons.Filled.CheckCircle
                                else Icons.Filled.RadioButtonUnchecked,
                                contentDescription = if (step.isDone) L10n.t("Nuimti žymą", "Unmark", "Снять отметку") else L10n.t("Pažymėti", "Mark", "Отметить"),
                                tint = if (step.isDone) Brand.colors.accent else Brand.colors.textTertiary,
                                modifier = Modifier.size(22.dp),
                            )
                        }
                        Text(
                            text = step.title,
                            fontSize = 14.sp,
                            color = if (step.isDone) Brand.colors.textSecondary else Brand.colors.textPrimary,
                            modifier = Modifier.weight(1f),
                        )
                        if (seconds > 0 || step.isRunning) {
                            Text(
                                text = Fmt.clock(seconds),
                                fontSize = 12.sp,
                                fontWeight = FontWeight.SemiBold,
                                color = if (step.isRunning) Brand.colors.accent else Brand.colors.textSecondary,
                            )
                        }
                        if (!step.isDone) {
                            Box(
                                Modifier
                                    .size(Metrics.minTouchTarget)
                                    .pressable { store.toggleStepTimer(job.id, step.id) },
                                contentAlignment = Alignment.Center,
                            ) {
                                Box(
                                    Modifier
                                        .size(30.dp)
                                        .clip(CircleShape)
                                        .background(
                                            if (step.isRunning) Brand.colors.accent
                                            else Brand.colors.surfaceElevated,
                                        ),
                                    contentAlignment = Alignment.Center,
                                ) {
                                    Icon(
                                        if (step.isRunning) Icons.Filled.Pause else Icons.Filled.PlayArrow,
                                        contentDescription = if (step.isRunning) L10n.t("Pauzė", "Pause", "Пауза") else L10n.t("Paleisti", "Start", "Запустить"),
                                        tint = if (step.isRunning) Color.White else Brand.colors.textPrimary,
                                        modifier = Modifier.size(14.dp),
                                    )
                                }
                            }
                        }
                    }
                }
                Box(Modifier.fillMaxWidth().height(1.dp).background(Brand.colors.divider))
                Row(verticalAlignment = Alignment.CenterVertically) {
                    Text(
                        text = L10n.t("Iš viso darbe", "Total working time", "Всего в работе"),
                        fontSize = 13.sp,
                        color = Brand.colors.textSecondary,
                    )
                    Spacer(Modifier.weight(1f))
                    Text(
                        text = Fmt.duration(job.loggedSeconds(state.now)),
                        fontSize = 13.sp,
                        fontWeight = FontWeight.SemiBold,
                        color = Brand.colors.textPrimary,
                    )
                }
            }
        }

        // Money — front desk and manager only
        if (showsMoney) {
            BrandCard {
                Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
                    SectionHeader(L10n.t("Mokėjimas", "Payment", "Оплата"))
                    if (job.discount > 0) {
                        InfoRow(
                            Icons.Filled.Receipt,
                            L10n.t("Nuolaida", "Discount", "Скидка") + ((job.offerName ?: job.discountReason)?.let { " · $it" } ?: ""),
                            "−${Fmt.money(job.discount)} (${Pricing.discountPercent(job.price, job.discount)} %)",
                        )
                    }
                    InfoRow(Icons.Filled.Receipt, L10n.t("Iš viso", "Total", "Итого"), Fmt.money(job.total))
                    InfoRow(Icons.Filled.CreditCard, L10n.t("Apmokėta", "Paid", "Оплачено"), Fmt.money(paid), Brand.colors.success)
                    InfoRow(
                        Icons.Filled.Speed, L10n.t("Likutis", "Balance", "Остаток"), Fmt.money(due),
                        if (due > 0) Brand.colors.accent else Brand.colors.success,
                    )
                    // Paid more than the order now costs (price lowered after payment).
                    val overpaid = (paid - job.total).coerceAtLeast(0)
                    if (overpaid > 0) {
                        InfoRow(
                            Icons.Filled.Speed,
                            L10n.t("Permoka — grąžinkite klientui", "Overpaid — refund the client", "Переплата — верните клиенту"),
                            Fmt.money(overpaid),
                            Brand.colors.accent,
                        )
                    }

                    val payments = store.paymentsFor(job.id)
                    if (payments.isNotEmpty()) {
                        Box(Modifier.fillMaxWidth().height(1.dp).background(Brand.colors.divider))
                        payments.forEach { payment ->
                            Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
                                Text(
                                    text = "${Fmt.historyDate(payment.date)} · ${payment.note.ifEmpty { L10n.t("Mokėjimas", "Payment", "Оплата") }}",
                                    fontSize = 13.sp,
                                    color = Brand.colors.textSecondary,
                                    modifier = Modifier.weight(1f),
                                    maxLines = 1,
                                    overflow = TextOverflow.Ellipsis,
                                )
                                Text(
                                    text = Fmt.money(payment.amount),
                                    fontSize = 13.sp,
                                    fontWeight = FontWeight.SemiBold,
                                    color = if (payment.amount < 0) Brand.colors.accent
                                    else Brand.colors.textPrimary,
                                )
                            }
                        }
                    }

                    Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                        if (state.can(Permission.PAYMENTS_CREATE) && due > 0) {
                            SecondaryButton(
                                L10n.t("Priimti mokėjimą", "Take payment", "Принять оплату"),
                                icon = Icons.Filled.CreditCard,
                                modifier = Modifier.weight(1f),
                            ) { sheet = JobSheet.PAYMENT }
                        }
                        if (state.can(Permission.PAYMENTS_CREATE) && state.account?.role?.let { Pricing.canChangeDiscount(job, it) } == true) {
                            SecondaryButton(
                                L10n.t("Nuolaida", "Discount", "Скидка"),
                                icon = Icons.Filled.Receipt,
                                modifier = Modifier.weight(1f),
                            ) { sheet = JobSheet.DISCOUNT }
                        }
                        if (state.can(Permission.INVOICES_ISSUE)) {
                            SecondaryButton(
                                job.invoice?.let { L10n.t("Sąskaita Nr. ${it.number}", "Invoice No. ${it.number}", "Счёт № ${it.number}") } ?: L10n.t("Sąskaita", "Invoice", "Счёт"),
                                icon = Icons.Filled.Description,
                                modifier = Modifier.weight(1f),
                            ) { sheet = JobSheet.INVOICE }
                        }
                    }
                }
            }
        }

        // Materials
        BrandCard {
            Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
                SectionHeader(L10n.t("Medžiagos", "Materials", "Материалы"), job.materials.size.toString())
                if (job.materials.isEmpty()) {
                    Text(
                        text = L10n.t("Medžiagos nenurašytos. Nurašymas sumažina sandėlio likutį.", "No materials written off. A write-off reduces stock.", "Материалы не списывались. Списание уменьшает остаток на складе."),
                        fontSize = 13.sp,
                        color = Brand.colors.textSecondary,
                    )
                } else {
                    job.materials.forEach { material ->
                        Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
                            Text(
                                text = material.name,
                                fontSize = 14.sp,
                                color = Brand.colors.textPrimary,
                                modifier = Modifier.weight(1f),
                                maxLines = 1,
                                overflow = TextOverflow.Ellipsis,
                            )
                            Text(
                                text = Fmt.quantity(material.quantity, material.unit),
                                fontSize = 13.sp,
                                fontWeight = FontWeight.SemiBold,
                                color = Brand.colors.textSecondary,
                            )
                        }
                    }
                }
                if (state.can(Permission.INVENTORY_READ)) {
                    SecondaryButton(
                        L10n.t("Nurašyti medžiagą", "Write off material", "Списать материал"),
                        icon = Icons.Outlined.Inventory2,
                        modifier = Modifier.fillMaxWidth(),
                    ) { sheet = JobSheet.MATERIAL }
                }
            }
        }

        // Client
        // Report page and warranty certificate for the client.
        if (showsClientLinks(job)) ClientLinksCard(store, job)

        BrandCard {
            Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
                SectionHeader(L10n.t("Klientas", "Client", "Клиент"))
                InfoRow(Icons.Filled.Phone, job.customerName, job.customerPhone)
                ContactActions(
                    name = job.customerName,
                    phone = job.customerPhone,
                    studio = state.studioProfile.name,
                    vehicle = job.vehicle,
                    start = job.start,
                    suggested = if (job.status == JobStatus.READY || job.status == JobStatus.DONE)
                        listOf(ClientMessage.CAR_READY, ClientMessage.BLANK, ClientMessage.REMINDER)
                    else listOf(ClientMessage.BOOKING_CONFIRMED, ClientMessage.BLANK),
                )
                job.checkIn?.let { checkIn ->
                    InfoRow(Icons.Filled.Speed, L10n.t("Rida priėmimo metu", "Mileage at check-in", "Пробег при приёмке"), Fmt.mileage(checkIn.mileage))
                    if (checkIn.damageNotes.isNotEmpty()) {
                        InfoRow(
                            Icons.Filled.Warning, L10n.t("Pažeidimai", "Damage", "Повреждения"), checkIn.damageNotes,
                            Brand.colors.warning,
                        )
                    }
                }
            }
        }

        // Notes
        BrandCard(onClick = { sheet = JobSheet.NOTES }) {
            Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
                SectionHeader(L10n.t("Pastabos", "Notes", "Заметки"))
                Text(
                    text = job.notes.ifEmpty { L10n.t("Paspauskite, kad pridėtumėte pastabą.", "Tap to add a note.", "Нажмите, чтобы добавить заметку.") },
                    fontSize = 14.sp,
                    color = Brand.colors.textSecondary,
                )
            }
        }

        // History
        if (job.history.isNotEmpty()) {
            BrandCard {
                Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
                    SectionHeader(L10n.t("Istorija", "History", "История"))
                    job.history.forEach { entry ->
                        Row(horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                            Box(
                                Modifier
                                    .padding(top = 6.dp)
                                    .size(8.dp)
                                    .clip(CircleShape)
                                    .background(Brand.colors.accent),
                            )
                            Column {
                                Text(
                                    text = if (state.role.canSeeMoney) entry.title else Fmt.hideMoney(entry.title),
                                    fontSize = 14.sp,
                                    fontWeight = FontWeight.SemiBold,
                                    color = Brand.colors.textPrimary,
                                )
                                if (entry.detail.isNotEmpty()) {
                                    Text(
                                        text = if (state.role.canSeeMoney) entry.detail else Fmt.hideMoney(entry.detail),
                                        fontSize = 12.sp,
                                        color = Brand.colors.textSecondary,
                                    )
                                }
                                Text(
                                    text = Fmt.historyDate(entry.date) +
                                        if (entry.actor.isNotEmpty()) " · ${entry.actor}" else "",
                                    fontSize = 11.sp,
                                    color = Brand.colors.textTertiary,
                                )
                            }
                        }
                    }
                }
            }
        }

        if (job.status == JobStatus.DONE && state.can(Permission.ORDERS_REOPEN)) {
            SecondaryButton(
                L10n.t("Grąžinti į darbą", "Reopen", "Вернуть в работу"),
                icon = Icons.Filled.Replay,
                modifier = Modifier.fillMaxWidth(),
            ) { store.reopenJob(job.id) }
        }

        // Orders with money or an invoice are bookkeeping and are never deleted.
        if (state.can(Permission.ORDERS_DELETE) && com.rork.uniquedetailingopsandroid.data.Rules.deleteJobBlock(job, state.payments) == null) {
            SecondaryButton(
                if (confirmDelete) L10n.t("Patvirtinkite: pašalinti visam laikui", "Confirm: delete for good", "Подтвердите: удалить навсегда")
                else L10n.t("Pašalinti užsakymą", "Delete order", "Удалить заказ"),
                icon = Icons.Filled.Delete,
                modifier = Modifier.fillMaxWidth(),
                tint = Brand.colors.accent,
            ) {
                if (!confirmDelete) confirmDelete = true
                else if (store.deleteJob(job.id) == null) onBack()
            }
        }
    }

    when (sheet) {
        JobSheet.CHECK_IN -> CheckInSheet(store, jobID) { sheet = null }
        JobSheet.PAYMENT -> PaymentSheet(store, jobID) { sheet = null }
        JobSheet.DISCOUNT -> DiscountSheet(store, state, jobID) { sheet = null }
        JobSheet.INVOICE -> InvoiceSheet(store, state, jobID) { sheet = null }
        JobSheet.MATERIAL -> AddMaterialSheet(store, state, jobID) { sheet = null }
        JobSheet.NOTES -> NotesSheet(store, job.id, job.notes) { sheet = null }
        null -> Unit
    }
}
