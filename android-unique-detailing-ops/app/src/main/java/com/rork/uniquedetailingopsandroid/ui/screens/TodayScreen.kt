package com.rork.uniquedetailingopsandroid.ui.screens

import androidx.compose.runtime.LaunchedEffect
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.layout.heightIn
import com.rork.uniquedetailingopsandroid.data.Zones
import com.rork.uniquedetailingopsandroid.data.L10n
import com.rork.uniquedetailingopsandroid.data.Tr

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.defaultMinSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Add
import androidx.compose.material.icons.filled.DirectionsCar
import androidx.compose.material.icons.filled.Inventory2
import androidx.compose.material.icons.filled.Notifications
import androidx.compose.material.icons.filled.Person
import androidx.compose.material.icons.filled.PlayArrow
import androidx.compose.material.icons.filled.Search
import androidx.compose.material.icons.filled.Stop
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
import com.rork.uniquedetailingopsandroid.data.Job
import com.rork.uniquedetailingopsandroid.data.JobStatus
import com.rork.uniquedetailingopsandroid.data.Permission
import com.rork.uniquedetailingopsandroid.data.StaffRole
import com.rork.uniquedetailingopsandroid.data.StudioState
import com.rork.uniquedetailingopsandroid.ui.components.BrandCard
import com.rork.uniquedetailingopsandroid.ui.components.BrandIconButton
import com.rork.uniquedetailingopsandroid.ui.components.BrandProgressBar
import com.rork.uniquedetailingopsandroid.ui.components.EmptyState
import com.rork.uniquedetailingopsandroid.ui.components.PrimaryButton
import com.rork.uniquedetailingopsandroid.ui.components.Screen
import com.rork.uniquedetailingopsandroid.ui.components.SectionHeader
import com.rork.uniquedetailingopsandroid.ui.components.Segmented
import com.rork.uniquedetailingopsandroid.ui.components.PillOption
import com.rork.uniquedetailingopsandroid.data.BoardBay
import com.rork.uniquedetailingopsandroid.data.BoardZone
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.platform.LocalView
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.runtime.DisposableEffect
import com.rork.uniquedetailingopsandroid.ui.components.StatBlock
import com.rork.uniquedetailingopsandroid.ui.components.StatusBadge
import com.rork.uniquedetailingopsandroid.ui.components.VehicleThumb
import com.rork.uniquedetailingopsandroid.ui.components.WideLayoutBreakpoint
import com.rork.uniquedetailingopsandroid.ui.components.pressable
import com.rork.uniquedetailingopsandroid.ui.theme.Brand
import com.rork.uniquedetailingopsandroid.ui.theme.Metrics

/**
 * Today — what is happening right now, answered differently for each role.
 * Master: shift clock, low stock, their cars. Reception: search, counters,
 * bookings. Manager: revenue, debts, who is on shift.
 */
@Composable
fun TodayScreen(
    store: AppStore,
    state: StudioState,
    onOpenJob: (String) -> Unit,
    onNewOrder: () -> Unit,
    onOpenNotifications: () -> Unit,
    onBookBay: (String) -> Unit = {},
    zoneFocus: String? = null,
) {
    val showsMoney = state.role.canSeeMoney
    val todayJobs = store.todayJobs()
    val myJobs = if (state.role == StaffRole.MASTER) {
        todayJobs.filter { it.assignedTo == state.account?.fullName }
    } else {
        todayJobs
    }

    // Apžvalga (the workshop floor) always opens first; the day dashboard is one tap away.
    var overview by remember { mutableStateOf(true) }
    // A zone switch at the bottom always shows that zone's floor (Apžvalga).
    LaunchedEffect(zoneFocus) { if (zoneFocus != null) overview = true }

    Screen(
        title = L10n.t("Šiandien", "Today", "Сегодня"),
        subtitle = "${Fmt.weekdayName(state.now)}, ${Fmt.longDate(state.now)}",
        wide = true,
        lead = {
            Segmented(
                options = listOf(
                    PillOption(true, L10n.t("Apžvalga", "Overview", "Обзор")),
                    PillOption(false, if (showsMoney) L10n.t("Pajamos", "Revenue", "Выручка") else L10n.t("Šiandien", "Today", "Сегодня")),
                ),
                selection = overview,
                modifier = Modifier.widthIn(max = 240.dp).testTag("home.view"),
                onSelect = { overview = it },
            )
        },
        toolbar = {
            Row(verticalAlignment = Alignment.CenterVertically) {
                BrandIconButton(
                    icon = Icons.Filled.Notifications,
                    contentDescription = L10n.t("Pranešimai", "Notifications", "Уведомления"),
                    badge = store.unreadNotificationCount(),
                    onClick = onOpenNotifications,
                )
                if (state.can(Permission.ORDERS_CREATE)) {
                    BrandIconButton(
                        icon = Icons.Filled.Add,
                        contentDescription = L10n.t("Nauja rezervacija", "New booking", "Новая запись"),
                        onClick = onNewOrder,
                    )
                }
            }
        },
    ) {
        // On a tablet the day splits into two whole columns: everything the
        // person ACTS on down the left, the day's work down the right. A
        // full-width block above a split leaves the summary column running out
        // of content halfway down while the order list keeps scrolling — the
        // tall empty band this layout exists to remove.
        val focused = zoneFocus?.takeIf { id -> Zones.activeZones(state.zones).any { it.id == id } }
        if (overview && focused != null) {
            ZoneDashboard(state, focused, onOpenJob, if (state.can(Permission.ORDERS_CREATE)) onBookBay else null)
            return@Screen
        }
        if (overview) {
            WorkshopBoard(state, onOpenJob, if (state.can(Permission.ORDERS_CREATE)) onBookBay else null)
            return@Screen
        }
        BoxWithConstraints(Modifier.fillMaxWidth()) {
            val isWide = maxWidth >= WideLayoutBreakpoint

            if (isWide) {
                Row(horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                    Column(
                        Modifier.weight(0.42f),
                        verticalArrangement = Arrangement.spacedBy(12.dp),
                    ) {
                        TodaySummary(store, state, todayJobs, showsMoney, onOpenJob)
                    }
                    Column(
                        Modifier.weight(0.58f),
                        verticalArrangement = Arrangement.spacedBy(12.dp),
                    ) {
                        TodayWork(store, state, myJobs, showsMoney, onOpenJob)
                    }
                }
            } else {
                Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
                    TodaySummary(store, state, todayJobs, showsMoney, onOpenJob)
                    TodayWork(store, state, myJobs, showsMoney, onOpenJob)
                }
            }
        }
    }
}

/** Everything the person acts on: shift, money, counters, search, warnings. */
@Composable
private fun TodaySummary(
    store: AppStore,
    state: StudioState,
    todayJobs: List<Job>,
    showsMoney: Boolean,
    onOpenJob: (String) -> Unit,
) {
    ShiftCard(store, state)

    if (showsMoney) MoneyCard(store, state)

    if (state.can(Permission.ORDERS_READ)) CountersCard(store, todayJobs)

    if (state.can(Permission.CLIENTS_READ)) SearchCard(store, onOpenJob)

    if (state.can(Permission.CLIENTS_READ) && store.leadsAwaitingCallback().isNotEmpty()) {
        CallbacksCard(store)
    }

    // The low-stock warning appears only when the studio actually has a
    // problem — a section with nothing to report is absent, not empty.
    if (store.lowStockItems().isNotEmpty()) LowStockCard(store, state)
}

/** The day's work itself. */
@Composable
private fun TodayWork(
    store: AppStore,
    state: StudioState,
    myJobs: List<Job>,
    showsMoney: Boolean,
    onOpenJob: (String) -> Unit,
) {
    SectionHeader(
        title = if (state.role == StaffRole.MASTER) L10n.t("Mano automobiliai", "My cars", "Мои машины") else L10n.t("Dienos užsakymai", "Today's orders", "Заказы дня"),
        trailing = myJobs.size.toString(),
    )

    if (myJobs.isEmpty()) {
        BrandCard {
            EmptyState(
                icon = Icons.Filled.DirectionsCar,
                title = L10n.t("Šiandien rezervacijų nėra", "No bookings today", "На сегодня записей нет"),
                message = if (state.can(Permission.ORDERS_CREATE)) {
                    L10n.t("Sukurkite rezervaciją — ji atsiras čia ir boksų grafike.", "Create a booking — it will appear here and in the bay schedule.", "Создайте запись — она появится здесь и в графике боксов.")
                } else {
                    L10n.t("Nauji automobiliai atsiras čia, kai tik juos užregistruos administratorius.", "New cars appear here as soon as the front desk books them.", "Новые машины появятся здесь, как только их запишет приёмка.")
                },
            )
        }
    } else {
        myJobs.forEach { job ->
            JobCard(job = job, photo = store.coverPhoto(job), showsPrice = showsMoney, place = Zones.placeLabel(state.zones, state.bays, job)) { onOpenJob(job.id) }
        }
    }
}

/**
 * Dense order row: thumbnail, identity, bay, window, service, checklist
 * progress and status. Masters see the card without money.
 */
@Composable
fun JobCard(job: Job, showsPrice: Boolean, place: String = "", photo: java.io.File? = null, onClick: () -> Unit) {
    BrandCard(onClick = onClick) {
        Row(horizontalArrangement = Arrangement.spacedBy(12.dp)) {
            VehicleThumb(assetName = job.assetName, plate = job.plate, photo = photo)
            Column(
                Modifier.weight(1f),
                verticalArrangement = Arrangement.spacedBy(8.dp),
            ) {
                Row(verticalAlignment = Alignment.Top) {
                    Column(Modifier.weight(1f)) {
                        Text(
                            text = job.vehicle,
                            fontSize = 17.sp,
                            fontWeight = FontWeight.Bold,
                            color = Brand.colors.textPrimary,
                            maxLines = 1,
                            overflow = TextOverflow.Ellipsis,
                        )
                        Text(
                            text = "${job.customerName} · ${job.plate}",
                            fontSize = 12.sp,
                            color = Brand.colors.textSecondary,
                            maxLines = 1,
                            overflow = TextOverflow.Ellipsis,
                        )
                    }
                    Spacer(Modifier.width(8.dp))
                    StatusBadge(job.status, compact = true)
                }

                Column(verticalArrangement = Arrangement.spacedBy(4.dp)) {
                    MetaLine(place.ifEmpty { L10n.t("Boksas ${job.bay}", "Bay ${job.bay}", "Бокс ${job.bay}") })
                    MetaLine(Fmt.timeRange(job.start, job.end))
                    MetaLine(job.service)
                }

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

        Spacer(Modifier.height(10.dp))
        Box(
            Modifier
                .fillMaxWidth()
                .height(1.dp)
                .background(Brand.colors.divider),
        )
        Spacer(Modifier.height(10.dp))

        Row(verticalAlignment = Alignment.CenterVertically) {
            Text(
                text = L10n.t("Baigta etapų: ${job.completedStepCount}/${job.steps.size}", "${job.completedStepCount}/${job.steps.size} steps done", "${job.completedStepCount}/${job.steps.size} этапов завершено"),
                fontSize = 13.sp,
                fontWeight = FontWeight.Medium,
                color = Brand.colors.textSecondary,
            )
            Spacer(Modifier.weight(1f))
            if (showsPrice) {
                Text(
                    text = Fmt.money(job.total),
                    fontSize = 13.sp,
                    fontWeight = FontWeight.SemiBold,
                    color = Brand.colors.textPrimary,
                )
            }
        }
    }
}

@Composable
private fun MetaLine(text: String) {
    Text(
        text = text,
        fontSize = 13.sp,
        color = Brand.colors.textSecondary,
        maxLines = 1,
        overflow = TextOverflow.Ellipsis,
    )
}

/** The shift clock: one tap starts the day, one ends it. */
@Composable
private fun ShiftCard(store: AppStore, state: StudioState) {
    val isOn = store.isOnShift()
    BrandCard {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Column(Modifier.weight(1f)) {
                Text(
                    text = if (isOn) L10n.t("Pamaina vyksta", "Shift in progress", "Смена идёт") else L10n.t("Pamaina nepradėta", "Shift not started", "Смена не начата"),
                    fontSize = 12.sp,
                    color = Brand.colors.textSecondary,
                )
                Text(
                    text = Fmt.clock(store.shiftSeconds()),
                    fontSize = 26.sp,
                    fontWeight = FontWeight.Bold,
                    color = Brand.colors.textPrimary,
                )
            }
            Row(
                Modifier
                    .defaultMinSize(minWidth = 136.dp, minHeight = Metrics.minTouchTarget)
                    .clip(CircleShape)
                    .background(if (isOn) Brand.colors.surfaceElevated else Brand.colors.accent)
                    .pressable { if (isOn) store.endShift() else store.startShift() }
                    .padding(horizontal = 16.dp, vertical = 12.dp),
                horizontalArrangement = Arrangement.Center,
                verticalAlignment = Alignment.CenterVertically,
            ) {
                Icon(
                    if (isOn) Icons.Filled.Stop else Icons.Filled.PlayArrow,
                    contentDescription = null,
                    tint = if (isOn) Brand.colors.textPrimary else Color.White,
                    modifier = Modifier.size(16.dp),
                )
                Spacer(Modifier.width(8.dp))
                Text(
                    text = if (isOn) L10n.t("Baigti", "End", "Завершить") else L10n.t("Pradėti pamainą", "Start shift", "Начать смену"),
                    fontSize = 15.sp,
                    fontWeight = FontWeight.Bold,
                    color = if (isOn) Brand.colors.textPrimary else Color.White,
                )
            }
        }
    }
}

@Composable
private fun MoneyCard(store: AppStore, state: StudioState) {
    BrandCard {
        Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
            SectionHeader(L10n.t("Pajamos", "Revenue", "Выручка"))
            Row(horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                StatBlock(L10n.t("Dienos pajamos", "Revenue today", "Выручка за день"), Fmt.money(store.todayRevenue()), Modifier.weight(1f))
                StatBlock(
                    L10n.t("Klientų skola", "Client debt", "Долг клиентов"),
                    Fmt.money(store.totalDebt()),
                    Modifier.weight(1f),
                    tint = if (store.totalDebt() > 0) Brand.colors.accent else null,
                )
            }
            if (state.role == StaffRole.MANAGER) {
                Box(Modifier.fillMaxWidth().height(1.dp).background(Brand.colors.divider))
                Row(horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                    StatBlock(L10n.t("Per savaitę", "This week", "За неделю"), Fmt.money(store.revenueThisWeek()), Modifier.weight(1f))
                    StatBlock(L10n.t("Per mėnesį", "This month", "За месяц"), Fmt.money(store.revenueThisMonth()), Modifier.weight(1f))
                }
            }
        }
    }
}

@Composable
private fun CountersCard(store: AppStore, todayJobs: List<Job>) {
    val scheduled = todayJobs.count { it.status == JobStatus.SCHEDULED }
    BrandCard {
        Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
            Row(horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                Counter(L10n.t("Užregistruoti", "Booked", "Записаны"), scheduled, Brand.colors.info, Modifier.weight(1f))
                Counter(L10n.t("Studijoje", "In studio", "В студии"), store.jobsInStudio().size, Brand.colors.warning, Modifier.weight(1f))
            }
            Row(horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                Counter(L10n.t("Paruošti", "Ready", "Готовы"), store.readyJobs().size, Brand.colors.success, Modifier.weight(1f))
                Counter(L10n.t("Skolos", "Debts", "Долги"), store.debtJobs().size, Brand.colors.accent, Modifier.weight(1f))
            }
        }
    }
}

@Composable
private fun Counter(label: String, value: Int, tint: Color, modifier: Modifier = Modifier) {
    Row(modifier, verticalAlignment = Alignment.CenterVertically) {
        Box(
            Modifier
                .size(36.dp)
                .clip(RoundedCornerShape(9.dp))
                .background(tint.copy(alpha = 0.12f)),
            contentAlignment = Alignment.Center,
        ) {
            Box(Modifier.size(8.dp).clip(CircleShape).background(tint))
        }
        Spacer(Modifier.width(10.dp))
        Column {
            Text(
                text = value.toString(),
                fontSize = 19.sp,
                fontWeight = FontWeight.Bold,
                color = Brand.colors.textPrimary,
            )
            Text(
                text = label,
                fontSize = 11.sp,
                color = Brand.colors.textSecondary,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
            )
        }
    }
}

/** Search by plate, phone or name — the fastest way to greet a client. */
@Composable
private fun SearchCard(store: AppStore, onOpenJob: (String) -> Unit) {
    var query by remember { mutableStateOf("") }
    val hits = store.search(query)

    BrandCard {
        Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
            BrandField(
                label = L10n.t("Paieška", "Search", "Поиск"),
                value = query,
                placeholder = L10n.t("Valst. numeris, telefonas ar vardas", "Plate, phone or name", "Госномер, телефон или имя"),
            ) { query = it }

            hits.forEach { hit ->
                Row(
                    Modifier
                        .fillMaxWidth()
                        .defaultMinSize(minHeight = Metrics.minTouchTarget)
                        .pressable { if (hit.isJob) onOpenJob(hit.id) }
                        .padding(vertical = 6.dp),
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    Icon(
                        if (hit.isJob) Icons.Filled.DirectionsCar else Icons.Filled.Person,
                        contentDescription = null,
                        tint = Brand.colors.textTertiary,
                        modifier = Modifier.size(16.dp),
                    )
                    Spacer(Modifier.width(10.dp))
                    Column(Modifier.weight(1f)) {
                        Text(
                            text = hit.title,
                            fontSize = 14.sp,
                            fontWeight = FontWeight.SemiBold,
                            color = Brand.colors.textPrimary,
                            maxLines = 1,
                            overflow = TextOverflow.Ellipsis,
                        )
                        Text(
                            text = hit.subtitle,
                            fontSize = 12.sp,
                            color = Brand.colors.textSecondary,
                            maxLines = 1,
                            overflow = TextOverflow.Ellipsis,
                        )
                    }
                }
            }

            if (hits.isEmpty() && query.trim().length >= 2) {
                Text(
                    text = L10n.t("Nieko nerasta.", "Nothing found.", "Ничего не найдено."),
                    fontSize = 13.sp,
                    color = Brand.colors.textSecondary,
                )
            }
        }
    }
}

@Composable
private fun CallbacksCard(store: AppStore) {
    val leads = store.leadsAwaitingCallback()
    BrandCard {
        Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
            SectionHeader(L10n.t("Perskambinti", "Call back", "Перезвонить"), leads.size.toString())
            leads.take(4).forEach { lead ->
                Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
                    Column(Modifier.weight(1f)) {
                        Text(
                            text = lead.fullName,
                            fontSize = 14.sp,
                            fontWeight = FontWeight.SemiBold,
                            color = Brand.colors.textPrimary,
                            maxLines = 1,
                            overflow = TextOverflow.Ellipsis,
                        )
                        Text(
                            text = lead.serviceName.ifEmpty { lead.vehicleModel.ifEmpty { lead.phone } },
                            fontSize = 12.sp,
                            color = Brand.colors.textSecondary,
                            maxLines = 1,
                            overflow = TextOverflow.Ellipsis,
                        )
                    }
                    lead.callbackAt?.let {
                        Text(
                            text = Fmt.time(it),
                            fontSize = 13.sp,
                            fontWeight = FontWeight.SemiBold,
                            color = Brand.colors.accent,
                        )
                    }
                }
            }
        }
    }
}

@Composable
private fun LowStockCard(store: AppStore, state: StudioState) {
    val items = store.lowStockItems()
    BrandCard(borderColor = Brand.colors.warning.copy(alpha = 0.35f)) {
        Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                Icon(
                    Icons.Filled.Inventory2,
                    contentDescription = null,
                    tint = Brand.colors.warning,
                    modifier = Modifier.size(17.dp),
                )
                Spacer(Modifier.width(8.dp))
                Text(
                    text = L10n.t("Sandėlis baigiasi", "Stock running low", "Склад на исходе"),
                    fontSize = 15.sp,
                    fontWeight = FontWeight.Bold,
                    color = Brand.colors.textPrimary,
                )
                Spacer(Modifier.weight(1f))
                Text(
                    text = items.size.toString(),
                    fontSize = 13.sp,
                    fontWeight = FontWeight.SemiBold,
                    color = Brand.colors.warning,
                )
            }
            items.take(5).forEach { item ->
                Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
                    Text(
                        text = item.name,
                        fontSize = 13.sp,
                        color = Brand.colors.textPrimary,
                        modifier = Modifier.weight(1f),
                        maxLines = 1,
                        overflow = TextOverflow.Ellipsis,
                    )
                    Text(
                        text = item.quantityText,
                        fontSize = 13.sp,
                        fontWeight = FontWeight.SemiBold,
                        color = Brand.colors.warning,
                    )
                }
            }
            if (state.can(Permission.INVENTORY_MANAGE)) {
                var orders by remember { mutableStateOf<List<com.rork.uniquedetailingopsandroid.data.SupplierOrder>?>(null) }
                PrimaryButton(
                    title = L10n.t("Užsakyti tiekėjui", "Order from supplier", "Заказать поставщику"),
                    tint = Brand.colors.surfaceElevated,
                ) { orders = store.reorderLowStock() }
                orders?.let { list -> SupplierOrdersSheet(list) { orders = null } }
            }
        }
    }
}


/**
 * Apžvalga — the workshop floor: every zone with its bays, the car in each and
 * whether it is free. Built from the synced zones, bays and jobs only, so a zone
 * or bay added in Studio appears here by itself.
 */
@OptIn(ExperimentalLayoutApi::class)
@Composable
private fun WorkshopBoard(state: StudioState, onOpenJob: (String) -> Unit, onBook: ((String) -> Unit)?) {
    val board = Zones.workshopBoard(state.zones, state.bays, state.jobs)
    // A tablet mounted in a zone is a live board: keep its screen on while
    // Apžvalga is showing (sync refreshes it every few seconds).
    val view = LocalView.current
    val isTablet = LocalConfiguration.current.screenWidthDp >= 600
    DisposableEffect(isTablet) {
        view.keepScreenOn = isTablet
        onDispose { view.keepScreenOn = false }
    }
    val total = board.sumOf { it.bays.size }
    val busy = board.sumOf { it.occupied }
    if (total == 0) {
        BrandCard(Modifier.fillMaxWidth()) {
            EmptyState(
                icon = Icons.Filled.DirectionsCar,
                title = L10n.t("Zonų dar nėra", "No zones yet", "Зон пока нет"),
                message = L10n.t("Zonas ir boksus administratorius sukuria skiltyje Studija → Zonos ir boksai.", "The administrator creates zones and bays in Studio → Zones and bays.", "Зоны и боксы администратор создаёт в разделе Студия → Зоны и боксы."),
            )
        }
        return
    }
    Text(
        L10n.t("$busy iš $total boksų užimta", "$busy of $total bays occupied", "$busy из $total боксов занято"),
        fontSize = 13.sp,
        color = Brand.colors.textSecondary,
        modifier = Modifier.testTag("board.summary"),
    )
    BoxWithConstraints(Modifier.fillMaxWidth().testTag("board")) {
        // Zones side by side when there is room (tablet in a zone, desktop), stacked on a phone.
        val perRow = maxOf(1, minOf(board.size, (maxWidth / 300.dp).toInt()))
        Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
            board.chunked(perRow).forEach { row ->
                Row(horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                    row.forEach { zone -> ZoneCard(zone, onOpenJob, onBook, Modifier.weight(1f)) }
                    repeat(perRow - row.size) { Spacer(Modifier.weight(1f)) }
                }
            }
        }
    }
}

@Composable
private fun ZoneCard(row: BoardZone, onOpenJob: (String) -> Unit, onBook: ((String) -> Unit)?, modifier: Modifier) {
    BrandCard(modifier.testTag("board.zone.${row.zone.id}")) {
        SectionHeader(title = Zones.zoneTitle(row.zone.name), trailing = "${row.occupied}/${row.bays.size}")
        Spacer(Modifier.height(12.dp))
        if (row.bays.isEmpty()) {
            Text(L10n.t("Boksų nėra.", "No bays.", "Боксов нет."), fontSize = 13.sp, color = Brand.colors.textSecondary)
        } else {
            BoxWithConstraints(Modifier.fillMaxWidth()) {
                val cols = maxOf(2, (maxWidth / 140.dp).toInt())
                Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                    row.bays.chunked(cols).forEach { line ->
                        Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                            line.forEach { BayTile(it, onOpenJob, onBook, Modifier.weight(1f)) }
                            repeat(cols - line.size) { Spacer(Modifier.weight(1f)) }
                        }
                    }
                }
            }
        }
    }
}

@Composable
private fun BayTile(item: BoardBay, onOpenJob: (String) -> Unit, onBook: ((String) -> Unit)?, modifier: Modifier) {
    val job = item.job
    val shape = RoundedCornerShape(12.dp)
    var m = modifier
        .clip(shape)
        .background(if (job == null) Brand.colors.surfaceElevated else Brand.colors.accent.copy(alpha = 0.12f))
        .border(1.dp, if (job == null) Brand.colors.divider else Brand.colors.accent.copy(alpha = 0.45f), shape)
        .testTag("board.bay.${item.bay.id}")
    if (job != null) m = m.pressable { onOpenJob(job.id) }
    else if (onBook != null) m = m.pressable { onBook(item.bay.id) }
    Column(m.padding(horizontal = 12.dp, vertical = 10.dp)) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Box(Modifier.size(7.dp).clip(CircleShape).background(if (job == null) Brand.colors.success else Brand.colors.accent))
            Spacer(Modifier.width(6.dp))
            Text(Zones.bayTitle(item.bay.name), fontSize = 12.sp, fontWeight = FontWeight.SemiBold, color = Brand.colors.textSecondary, maxLines = 1, overflow = TextOverflow.Ellipsis)
        }
        Spacer(Modifier.height(5.dp))
        Text(
            job?.vehicle ?: L10n.t("Laisvas", "Free", "Свободен"),
            fontSize = 15.sp, fontWeight = FontWeight.Bold,
            color = if (job == null) Brand.colors.success else Brand.colors.textPrimary,
            maxLines = 1, overflow = TextOverflow.Ellipsis,
        )
        Text(
            when {
                job == null -> L10n.t("Galima priimti", "Available", "Можно принять")
                item.more > 0 -> L10n.t("Užimtas · +${item.more}", "Occupied · +${item.more}", "Занят · +${item.more}")
                else -> L10n.t("Užimtas", "Occupied", "Занят")
            },
            fontSize = 12.sp, color = Brand.colors.textSecondary, maxLines = 1, overflow = TextOverflow.Ellipsis,
        )
    }
}


/**
 * Big zone switches above the tab bar on Šiandien: one per active zone; tapping
 * the selected zone again returns to all zones. New zones appear by themselves.
 */
@Composable
fun ZoneSwitcherBar(state: StudioState, selected: String?, onSelect: (String?) -> Unit) {
    val board = Zones.workshopBoard(state.zones, state.bays, state.jobs).filter { it.bays.isNotEmpty() }
    if (board.isEmpty()) return
    val scroll = rememberScrollState()
    Box(Modifier.fillMaxWidth().background(Brand.colors.surface).padding(horizontal = 12.dp, vertical = 8.dp)) {
        // Like the Apžvalga | Pajamos switch: one quiet track, full width.
        Row(
            Modifier
                .fillMaxWidth()
                .clip(RoundedCornerShape(12.dp))
                .background(Brand.colors.surfaceElevated.copy(alpha = 0.7f))
                .border(1.dp, Brand.colors.divider, RoundedCornerShape(12.dp))
                .then(if (board.size > 3) Modifier.horizontalScroll(scroll) else Modifier)
                .padding(3.dp)
                .testTag("zone.switches"),
            horizontalArrangement = Arrangement.spacedBy(3.dp),
        ) {
            board.forEach { row ->
                val on = selected == row.zone.id
                val m = if (board.size > 3) Modifier.widthIn(min = 112.dp) else Modifier.weight(1f)
                Column(
                    m
                        .heightIn(min = 44.dp)
                        .clip(RoundedCornerShape(9.dp))
                        .background(if (on) Brand.colors.textTertiary.copy(alpha = 0.5f) else Color.Transparent)
                        .pressable { onSelect(if (on) null else row.zone.id) }
                        .padding(horizontal = 4.dp, vertical = 4.dp)
                        .testTag("zone.switch.${row.zone.id}"),
                    horizontalAlignment = Alignment.CenterHorizontally,
                    verticalArrangement = Arrangement.Center,
                ) {
                    Text(
                        Zones.zoneTitle(row.zone.name), fontSize = 14.sp,
                        fontWeight = if (on) FontWeight.SemiBold else FontWeight.Medium,
                        color = if (on) Brand.colors.textPrimary else Brand.colors.textSecondary,
                        maxLines = 1, overflow = TextOverflow.Ellipsis,
                    )
                    Text(
                        "${row.occupied}/${row.bays.size}", fontSize = 11.sp, fontWeight = FontWeight.Medium,
                        color = if (on) Brand.colors.accent else Brand.colors.textTertiary,
                    )
                }
            }
        }
    }
}

/**
 * One zone in detail: every bay with the car, client, service, who is working,
 * the time, progress and (for roles that see money) the amount — then today's
 * queue for the zone.
 */
@Composable
private fun ZoneDashboard(state: StudioState, zoneID: String, onOpenJob: (String) -> Unit, onBook: ((String) -> Unit)?) {
    val row = Zones.workshopBoard(state.zones, state.bays, state.jobs).firstOrNull { it.zone.id == zoneID } ?: return
    val queue = com.rork.uniquedetailingopsandroid.data.zoneQueue(zoneID, state.bays, state.jobs)
    val ready = row.bays.count { it.job?.status == JobStatus.READY }
    val money = state.role.canSeeMoney
    val clients = state.can(Permission.CLIENTS_READ)
    Row(verticalAlignment = Alignment.CenterVertically) {
        Text(Zones.zoneTitle(row.zone.name), fontSize = 24.sp, fontWeight = FontWeight.Bold, color = Brand.colors.textPrimary, modifier = Modifier.weight(1f), maxLines = 1, overflow = TextOverflow.Ellipsis)
        Text(
            L10n.t("${row.occupied} iš ${row.bays.size} užimta", "${row.occupied} of ${row.bays.size} occupied", "${row.occupied} из ${row.bays.size} занято"),
            fontSize = 14.sp, fontWeight = FontWeight.SemiBold, color = Brand.colors.textSecondary,
        )
    }
    Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
        listOf(
            Triple(row.occupied, L10n.t("Viduje", "Inside", "Внутри"), Brand.colors.accent),
            Triple(ready, L10n.t("Paruošti", "Ready", "Готовы"), Brand.colors.success),
            Triple(queue.size, L10n.t("Atvyks šiandien", "Due today", "Приедут сегодня"), Brand.colors.warning),
        ).forEach { (value, label, tint) ->
            BrandCard(Modifier.weight(1f)) {
                Text("$value", fontSize = 22.sp, fontWeight = FontWeight.Bold, color = tint, modifier = Modifier.fillMaxWidth(), textAlign = androidx.compose.ui.text.style.TextAlign.Center)
                Text(label, fontSize = 12.sp, color = Brand.colors.textSecondary, maxLines = 1, overflow = TextOverflow.Ellipsis, modifier = Modifier.fillMaxWidth(), textAlign = androidx.compose.ui.text.style.TextAlign.Center)
            }
        }
    }
    BoxWithConstraints(Modifier.fillMaxWidth()) {
        val perRow = maxOf(1, (maxWidth / 300.dp).toInt())
        Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
            row.bays.chunked(perRow).forEach { line ->
                Row(horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                    line.forEach { item -> ZoneBayCard(state, item, money, clients, onOpenJob, onBook, Modifier.weight(1f)) }
                    repeat(perRow - line.size) { Spacer(Modifier.weight(1f)) }
                }
            }
        }
    }
    if (queue.isNotEmpty()) {
        BrandCard(Modifier.fillMaxWidth()) {
            SectionHeader(title = L10n.t("Eilė šiandien", "Today's queue", "Очередь на сегодня"), trailing = "${queue.size}")
            Spacer(Modifier.height(6.dp))
            queue.forEach { job ->
                Row(Modifier.fillMaxWidth().pressable { onOpenJob(job.id) }.padding(vertical = 8.dp), verticalAlignment = Alignment.CenterVertically) {
                    Text(Fmt.time(job.start), fontSize = 15.sp, fontWeight = FontWeight.Bold, color = Brand.colors.accent, modifier = Modifier.width(56.dp))
                    Column(Modifier.weight(1f)) {
                        Text(job.vehicle, fontSize = 15.sp, fontWeight = FontWeight.SemiBold, color = Brand.colors.textPrimary, maxLines = 1, overflow = TextOverflow.Ellipsis)
                        Text(listOf(job.service, if (clients) job.customerName else "", job.assignedTo).filter { it.isNotBlank() }.joinToString(" · "), fontSize = 12.sp, color = Brand.colors.textSecondary, maxLines = 1, overflow = TextOverflow.Ellipsis)
                    }
                }
            }
        }
    }
}

@Composable
private fun ZoneBayCard(state: StudioState, item: BoardBay, money: Boolean, clients: Boolean, onOpenJob: (String) -> Unit, onBook: ((String) -> Unit)?, modifier: Modifier) {
    val job = item.job
    val shape = RoundedCornerShape(16.dp)
    var m = modifier
        .clip(shape)
        .background(if (job == null) Brand.colors.surface else Brand.colors.accent.copy(alpha = 0.08f))
        .border(1.dp, if (job == null) Brand.colors.divider else Brand.colors.accent.copy(alpha = 0.4f), shape)
        .testTag("zone.bay.${item.bay.id}")
    if (job != null) m = m.pressable { onOpenJob(job.id) } else if (onBook != null) m = m.pressable { onBook(item.bay.id) }
    Column(m.padding(14.dp), verticalArrangement = Arrangement.spacedBy(4.dp)) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Box(Modifier.size(8.dp).clip(CircleShape).background(if (job == null) Brand.colors.success else Brand.colors.accent))
            Spacer(Modifier.width(8.dp))
            Text(Zones.bayTitle(item.bay.name), fontSize = 15.sp, fontWeight = FontWeight.Bold, color = Brand.colors.textPrimary, modifier = Modifier.weight(1f), maxLines = 1)
            if (job != null) StatusBadge(job.status, compact = true)
            else Text(L10n.t("Laisvas", "Free", "Свободен"), fontSize = 12.sp, fontWeight = FontWeight.SemiBold, color = Brand.colors.success)
        }
        if (job != null) {
            Text(job.vehicle, fontSize = 19.sp, fontWeight = FontWeight.Bold, color = Brand.colors.textPrimary, maxLines = 1, overflow = TextOverflow.Ellipsis)
            if (job.plate.isNotBlank()) Text(job.plate, fontSize = 13.sp, fontWeight = FontWeight.SemiBold, fontFamily = androidx.compose.ui.text.font.FontFamily.Monospace, color = Brand.colors.textSecondary)
            ZoneLine(job.service)
            if (clients) ZoneLine(if (job.customerPhone.isBlank()) job.customerName else "${job.customerName} · ${job.customerPhone}")
            ZoneLine(Fmt.timeRange(job.start, job.end))
            ZoneLine(job.assignedTo.ifBlank { L10n.t("Meistras nepriskirtas", "No technician yet", "Мастер не назначен") })
            if (job.steps.isNotEmpty()) {
                Box(Modifier.fillMaxWidth().height(6.dp).clip(RoundedCornerShape(3.dp)).background(Brand.colors.surfaceElevated)) {
                    Box(Modifier.fillMaxWidth(job.progress.toFloat()).height(6.dp).background(Brand.colors.accent))
                }
                Text(
                    L10n.t("Etapai: ${job.completedStepCount} iš ${job.steps.size}", "Steps: ${job.completedStepCount} of ${job.steps.size}", "Этапы: ${job.completedStepCount} из ${job.steps.size}"),
                    fontSize = 12.sp, color = Brand.colors.textSecondary,
                )
            }
            Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
                Text(
                    if (item.more > 0) L10n.t("Dar ${item.more} bokse", "+${item.more} more in bay", "Ещё ${item.more} в боксе") else "",
                    fontSize = 12.sp, fontWeight = FontWeight.SemiBold, color = Brand.colors.warning, modifier = Modifier.weight(1f),
                )
                if (money) Text(Fmt.money(job.total), fontSize = 17.sp, fontWeight = FontWeight.Bold, color = Brand.colors.textPrimary)
            }
        } else {
            val next = com.rork.uniquedetailingopsandroid.data.nextBooking(item.bay.id, state.jobs)
            ZoneLine(
                if (next != null) L10n.t("Kitas: ${Fmt.time(next.start)} · ${next.vehicle}", "Next: ${Fmt.time(next.start)} · ${next.vehicle}", "Следующий: ${Fmt.time(next.start)} · ${next.vehicle}")
                else L10n.t("Šiandien daugiau rezervacijų nėra", "No more bookings today", "Сегодня записей больше нет"),
            )
            if (onBook != null) Text(L10n.t("Paspauskite – nauja rezervacija", "Tap to book", "Нажмите – новая запись"), fontSize = 12.sp, fontWeight = FontWeight.SemiBold, color = Brand.colors.success)
        }
    }
}

@Composable
private fun ZoneLine(text: String) {
    Text(text, fontSize = 14.sp, color = Brand.colors.textSecondary, maxLines = 1, overflow = TextOverflow.Ellipsis)
}
