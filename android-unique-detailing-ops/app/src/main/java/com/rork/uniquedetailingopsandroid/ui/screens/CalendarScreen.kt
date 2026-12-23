package com.rork.uniquedetailingopsandroid.ui.screens

import androidx.compose.material.icons.filled.FilterList
import androidx.compose.material.icons.filled.Today
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.DropdownMenu
import androidx.compose.foundation.ExperimentalFoundationApi
import androidx.compose.foundation.background
import androidx.compose.foundation.combinedClickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.aspectRatio
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.KeyboardArrowLeft
import androidx.compose.material.icons.automirrored.filled.KeyboardArrowRight
import androidx.compose.material.icons.filled.DateRange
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
import com.rork.uniquedetailingopsandroid.data.L10n
import com.rork.uniquedetailingopsandroid.data.Permission
import com.rork.uniquedetailingopsandroid.data.StudioState
import com.rork.uniquedetailingopsandroid.data.Zones
import com.rork.uniquedetailingopsandroid.data.Rules
import com.rork.uniquedetailingopsandroid.ui.components.ZoneBayPicker
import com.rork.uniquedetailingopsandroid.ui.components.BrandCard
import com.rork.uniquedetailingopsandroid.ui.components.BrandSheet
import com.rork.uniquedetailingopsandroid.ui.components.EmptyState
import com.rork.uniquedetailingopsandroid.ui.components.FilterPills
import com.rork.uniquedetailingopsandroid.ui.components.PillOption
import com.rork.uniquedetailingopsandroid.ui.components.PrimaryButton
import com.rork.uniquedetailingopsandroid.ui.components.Segmented
import com.rork.uniquedetailingopsandroid.ui.components.pressable
import com.rork.uniquedetailingopsandroid.ui.theme.Brand
import com.rork.uniquedetailingopsandroid.ui.theme.Metrics
import java.util.Calendar

/** Calendar views over the same `state.jobs` — a change in one shows in all. */
enum class CalendarMode { DAY, WEEK, MONTH, AGENDA }

private const val DAY_MS = 86_400_000L

/** Bay and master clash checks shared by the calendar and booking forms. */
object CalendarLogic {
    /** Clashes go by bay id: "Boksas 1" in two zones are two different bays. */
    fun bayConflicts(jobs: List<Job>, bayID: String, start: Long, end: Long, excluding: String? = null): List<Job> =
        Zones.bayConflicts(jobs, bayID, start, end, excluding)

    fun staffConflicts(jobs: List<Job>, master: String, start: Long, end: Long, excluding: String? = null): List<Job> =
        if (master.isEmpty()) emptyList()
        else jobs.filter { it.id != excluding && it.assignedTo == master && it.status != JobStatus.DONE && it.start < end && start < it.end }

    fun startOfWeek(millis: Long): Long = Calendar.getInstance().apply {
        timeInMillis = Fmt.startOfDay(millis)
        val shift = (get(Calendar.DAY_OF_WEEK) + 5) % 7 // Monday = 0
        add(Calendar.DAY_OF_YEAR, -shift)
    }.timeInMillis

    fun addDays(millis: Long, days: Int): Long = Calendar.getInstance().apply {
        timeInMillis = millis
        add(Calendar.DAY_OF_YEAR, days)
    }.timeInMillis

    fun addMonths(millis: Long, months: Int): Long = Calendar.getInstance().apply {
        timeInMillis = millis
        add(Calendar.MONTH, months)
    }.timeInMillis

    fun days(from: Long, count: Int): List<Long> = (0 until count).map { addDays(Fmt.startOfDay(from), it) }

    fun monthGrid(millis: Long): List<Long> {
        val first = Calendar.getInstance().apply {
            timeInMillis = Fmt.startOfDay(millis)
            set(Calendar.DAY_OF_MONTH, 1)
        }.timeInMillis
        return days(startOfWeek(first), 42)
    }

    fun sameDay(a: Long, b: Long): Boolean = Fmt.startOfDay(a) == Fmt.startOfDay(b)

    /** Any part of the booking falls on `day` (a 48-hour wrap shows on each of its days). */
    fun occursOn(start: Long, end: Long, day: Long): Boolean {
        val from = Fmt.startOfDay(day)
        val to = Calendar.getInstance().apply { timeInMillis = from; add(Calendar.DAY_OF_YEAR, 1) }.timeInMillis
        return start < to && maxOf(end, start + 1) > from
    }

    fun month(millis: Long): Int = Calendar.getInstance().apply { timeInMillis = millis }.get(Calendar.MONTH)

    fun dayOfMonth(millis: Long): Int = Calendar.getInstance().apply { timeInMillis = millis }.get(Calendar.DAY_OF_MONTH)
}

internal fun statusColor(status: JobStatus): Color = when (status) {
    JobStatus.SCHEDULED -> Color(0xFF8E8E93)
    JobStatus.CHECKED_IN -> Color(0xFF3B82F6)
    JobStatus.PENDING -> Color(0xFFF59E0B)
    JobStatus.IN_PROGRESS -> Color(0xFFF10D43)
    JobStatus.READY -> Color(0xFF22C55E)
    JobStatus.DONE -> Color(0xFF15803D)
}

@Composable
fun BookingCalendar(store: AppStore, state: StudioState, onOpenJob: (String) -> Unit) {
    var mode by remember {
        val shot = com.rork.uniquedetailingopsandroid.UiScreenshots
        mutableStateOf(
            if (!shot.enabled) CalendarMode.DAY
            else CalendarMode.entries.firstOrNull { shot.screen.endsWith("-" + it.name.lowercase()) } ?: CalendarMode.DAY
        )
    }
    var anchor by remember { mutableStateOf(Fmt.startOfDay(state.now)) }
    var editing by remember { mutableStateOf<Job?>(null) }
    var zoneFilter by remember { mutableStateOf("") }
    val canEdit = state.can(Permission.ORDERS_CREATE)
    val allBays = Zones.calendarBays(state.zones, state.bays, state.jobs)
    val zoneOf = { job: Job -> state.bays.firstOrNull { it.id == Zones.jobBayID(job) }?.zoneId ?: "" }
    val label = { job: Job -> Zones.placeLabel(state.zones, state.bays, job) }

    fun jobsOn(day: Long) = state.jobs
        .filter { CalendarLogic.occursOn(it.start, it.end, day) && (zoneFilter.isEmpty() || zoneOf(it) == zoneFilter) }
        .sortedBy { it.start }

    fun shift(direction: Int) {
        anchor = when (mode) {
            CalendarMode.DAY -> CalendarLogic.addDays(anchor, direction)
            CalendarMode.WEEK -> CalendarLogic.addDays(anchor, 7 * direction)
            CalendarMode.AGENDA -> CalendarLogic.addDays(anchor, 14 * direction)
            CalendarMode.MONTH -> CalendarLogic.addMonths(anchor, direction)
        }
    }

    val weekDays = CalendarLogic.days(CalendarLogic.startOfWeek(anchor), 7)
    val title = when (mode) {
        // Short on purpose: the day strip and list headers already spell the date out.
        CalendarMode.DAY -> java.text.SimpleDateFormat("MMM d, EEE", java.util.Locale.forLanguageTag(L10n.language.localeTag)).format(java.util.Date(anchor))
        CalendarMode.WEEK -> "${shortDay(weekDays.first())} – ${shortDay(weekDays.last())}"
        CalendarMode.AGENDA -> "${shortDay(anchor)} – ${shortDay(CalendarLogic.addDays(anchor, 13))}"
        CalendarMode.MONTH -> java.text.SimpleDateFormat("LLLL yyyy", java.util.Locale.forLanguageTag(L10n.language.localeTag)).format(java.util.Date(anchor))
            .replaceFirstChar { it.titlecase(java.util.Locale.forLanguageTag(L10n.language.localeTag)) }
    }

    Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
        BrandCard {
            Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
                Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    NavIcon(left = true) { shift(-1) }
                    // "Today" as a round button: on a small phone the range
                    // title needs the width more than the word does.
                    Box(
                        Modifier
                            .size(38.dp)
                            .clip(CircleShape)
                            .background(Brand.colors.canvas)
                            .pressable { anchor = Fmt.startOfDay(System.currentTimeMillis()) },
                        contentAlignment = Alignment.Center,
                    ) {
                        Icon(
                            androidx.compose.material.icons.Icons.Filled.Today,
                            contentDescription = L10n.t("Šiandien", "Today", "Сегодня"),
                            tint = Brand.colors.textPrimary,
                            modifier = Modifier.size(20.dp),
                        )
                    }
                    NavIcon(left = false) { shift(1) }
                    Text(
                        text = title,
                        fontSize = 15.sp,
                        fontWeight = FontWeight.Bold,
                        color = Brand.colors.textPrimary,
                        maxLines = 1,
                        overflow = TextOverflow.Ellipsis,
                        modifier = Modifier.weight(1f),
                    )
                    // Zone filter folded into one button (like iOS) so the
                    // schedule itself keeps the screen on small phones.
                    val activeZones = Zones.activeZones(state.zones)
                    if (activeZones.size > 1) {
                        var zoneMenu by remember { mutableStateOf(false) }
                        Box {
                            Box(
                                Modifier
                                    .size(38.dp)
                                    .clip(CircleShape)
                                    .background(if (zoneFilter.isEmpty()) Brand.colors.canvas else Brand.colors.accent)
                                    .pressable { zoneMenu = true },
                                contentAlignment = Alignment.Center,
                            ) {
                                Icon(
                                    androidx.compose.material.icons.Icons.Filled.FilterList,
                                    contentDescription = L10n.t("Zona", "Zone", "Зона"),
                                    tint = if (zoneFilter.isEmpty()) Brand.colors.textPrimary else Color.White,
                                    modifier = Modifier.size(20.dp),
                                )
                            }
                            DropdownMenu(expanded = zoneMenu, onDismissRequest = { zoneMenu = false }) {
                                (listOf("" to L10n.t("Visos zonos", "All zones", "Все зоны")) + activeZones.map { it.id to it.name }).forEach { (id, name) ->
                                    DropdownMenuItem(
                                        text = { Text(name + if (id == zoneFilter) "  ✓" else "") },
                                        onClick = { zoneFilter = id; zoneMenu = false },
                                    )
                                }
                            }
                        }
                    }
                }
                Segmented(
                    options = listOf(
                        PillOption(CalendarMode.DAY, L10n.t("Diena", "Day", "День")),
                        PillOption(CalendarMode.WEEK, L10n.t("Savaitė", "Week", "Неделя")),
                        PillOption(CalendarMode.MONTH, L10n.t("Mėnuo", "Month", "Месяц")),
                        PillOption(CalendarMode.AGENDA, L10n.t("Sąrašas", "Agenda", "Список")),
                    ),
                    selection = mode,
                ) { mode = it }
            }
        }

        when (mode) {
            CalendarMode.DAY -> {
                DayStrip(weekDays, anchor) { anchor = it }
                val dayJobs = jobsOn(anchor)
                val rows = allBays.filter { bay ->
                    (zoneFilter.isEmpty() || bay.zoneId == zoneFilter) && (bay.bookable || dayJobs.any { Zones.jobBayID(it) == bay.id })
                }
                ScheduleCard(dayJobs, rows, onOpenJob, onLongPress = if (canEdit) ({ editing = it }) else null)
            }
            CalendarMode.WEEK -> DayList(weekDays, showEmpty = true, ::jobsOn, label, onOpenJob, if (canEdit) ({ editing = it }) else null) {
                anchor = it
                mode = CalendarMode.DAY
            }
            CalendarMode.AGENDA -> DayList(CalendarLogic.days(anchor, 14), showEmpty = false, ::jobsOn, label, onOpenJob, if (canEdit) ({ editing = it }) else null) {
                anchor = it
                mode = CalendarMode.DAY
            }
            CalendarMode.MONTH -> MonthGrid(anchor, ::jobsOn) {
                anchor = it
                mode = CalendarMode.DAY
            }
        }

        if (canEdit) {
            Text(
                text = L10n.t("Ilgai palaikykite rezervaciją, kad pakeistumėte laiką, boksą ar meistrą.", "Long-press a booking to change its time, bay or master.", "Удерживайте запись, чтобы изменить время, бокс или мастера."),
                fontSize = 11.sp,
                color = Brand.colors.textTertiary,
            )
        }
    }

    editing?.let { job -> BookingEditSheet(store, state, job) { editing = null } }
}

@Composable
private fun NavIcon(left: Boolean, onClick: () -> Unit) {
    Box(
        Modifier
            .size(38.dp)
            .clip(RoundedCornerShape(Metrics.controlRadius))
            .background(Brand.colors.canvas)
            .pressable(onClick = onClick),
        contentAlignment = Alignment.Center,
    ) {
        Icon(
            imageVector = if (left) Icons.AutoMirrored.Filled.KeyboardArrowLeft else Icons.AutoMirrored.Filled.KeyboardArrowRight,
            contentDescription = if (left) L10n.t("Ankstesnis", "Previous", "Назад") else L10n.t("Kitas", "Next", "Вперёд"),
            tint = Brand.colors.textPrimary,
        )
    }
}

@Composable
private fun DayStrip(days: List<Long>, selected: Long, onSelect: (Long) -> Unit) {
    Row(horizontalArrangement = Arrangement.spacedBy(6.dp), modifier = Modifier.fillMaxWidth()) {
        days.forEach { day ->
            val isSelected = CalendarLogic.sameDay(day, selected)
            Column(
                Modifier
                    .weight(1f)
                    .clip(RoundedCornerShape(12.dp))
                    .background(if (isSelected) Brand.colors.accent else Brand.colors.surface)
                    .pressable { onSelect(day) }
                    .padding(vertical = 8.dp),
                horizontalAlignment = Alignment.CenterHorizontally,
            ) {
                Text(Fmt.shortWeekday(day), fontSize = 11.sp, color = if (isSelected) Color.White else Brand.colors.textSecondary, maxLines = 1)
                Text("${CalendarLogic.dayOfMonth(day)}", fontSize = 15.sp, fontWeight = FontWeight.Bold, color = if (isSelected) Color.White else Brand.colors.textPrimary)
            }
        }
    }
}

@OptIn(ExperimentalFoundationApi::class)
@Composable
private fun DayList(
    days: List<Long>,
    showEmpty: Boolean,
    jobsOn: (Long) -> List<Job>,
    place: (Job) -> String,
    onOpenJob: (String) -> Unit,
    onEdit: ((Job) -> Unit)?,
    onPickDay: (Long) -> Unit,
) {
    val groups = days.map { it to jobsOn(it) }.filter { showEmpty || it.second.isNotEmpty() }
    if (groups.isEmpty()) {
        BrandCard {
            EmptyState(
                icon = Icons.Filled.DateRange,
                title = L10n.t("Rezervacijų nėra", "No bookings", "Записей нет"),
                message = L10n.t("Per šias dvi savaites rezervacijų nėra.", "No bookings in these two weeks.", "За эти две недели записей нет."),
            )
        }
        return
    }
    groups.forEach { (day, jobs) ->
        BrandCard {
            Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
                Row(Modifier.fillMaxWidth().pressable { onPickDay(day) }, verticalAlignment = Alignment.CenterVertically) {
                    Text(
                        text = "${Fmt.weekdayName(day)}, ${Fmt.longDate(day)}",
                        fontSize = 14.sp,
                        fontWeight = FontWeight.Bold,
                        color = if (CalendarLogic.sameDay(day, System.currentTimeMillis())) Brand.colors.accent else Brand.colors.textPrimary,
                        modifier = Modifier.weight(1f),
                    )
                    val hours = jobs.sumOf { (it.end - it.start) / 3_600_000.0 }
                    Text(
                        text = if (jobs.isEmpty()) L10n.t("laisva", "free", "свободно") else "${jobs.size} · ${"%.1f".format(hours)} h",
                        fontSize = 12.sp,
                        color = Brand.colors.textTertiary,
                    )
                }
                jobs.forEach { job ->
                    Row(
                        Modifier
                            .fillMaxWidth()
                            .clip(RoundedCornerShape(10.dp))
                            .combinedClickable(onClick = { onOpenJob(job.id) }, onLongClick = { onEdit?.invoke(job) })
                            .padding(vertical = 6.dp),
                        verticalAlignment = Alignment.CenterVertically,
                    ) {
                        Box(Modifier.width(4.dp).height(36.dp).clip(RoundedCornerShape(2.dp)).background(statusColor(job.status)))
                        Spacer(Modifier.width(10.dp))
                        Column(Modifier.weight(1f)) {
                            Text("${job.vehicle} ${job.plate}", fontSize = 14.sp, fontWeight = FontWeight.SemiBold, color = Brand.colors.textPrimary, maxLines = 1, overflow = TextOverflow.Ellipsis)
                            Text(
                                "${job.service} · ${place(job)} · ${job.assignedTo}",
                                fontSize = 12.sp,
                                color = Brand.colors.textSecondary,
                                maxLines = 1,
                                overflow = TextOverflow.Ellipsis,
                            )
                        }
                        Column(horizontalAlignment = Alignment.End) {
                            Text(Fmt.timeRange(job.start, job.end), fontSize = 13.sp, fontWeight = FontWeight.SemiBold, color = Brand.colors.textPrimary)
                            Text(job.status.title, fontSize = 11.sp, color = statusColor(job.status))
                        }
                    }
                }
            }
        }
    }
}

@Composable
private fun MonthGrid(anchor: Long, jobsOn: (Long) -> List<Job>, onPickDay: (Long) -> Unit) {
    val grid = CalendarLogic.monthGrid(anchor)
    val month = CalendarLogic.month(anchor)
    BrandCard {
        Column(verticalArrangement = Arrangement.spacedBy(4.dp)) {
            Row {
                grid.take(7).forEach { day ->
                    Text(Fmt.shortWeekday(day), fontSize = 11.sp, color = Brand.colors.textTertiary, modifier = Modifier.weight(1f), maxLines = 1)
                }
            }
            grid.chunked(7).forEach { week ->
                Row(horizontalArrangement = Arrangement.spacedBy(4.dp)) {
                    week.forEach { day ->
                        val jobs = jobsOn(day)
                        val isToday = CalendarLogic.sameDay(day, System.currentTimeMillis())
                        Column(
                            Modifier
                                .weight(1f)
                                .aspectRatio(0.8f)
                                .clip(RoundedCornerShape(10.dp))
                                .background(Brand.colors.canvas.copy(alpha = if (CalendarLogic.month(day) == month) 1f else 0.4f))
                                .pressable { onPickDay(day) }
                                .padding(4.dp),
                            horizontalAlignment = Alignment.CenterHorizontally,
                        ) {
                            Box(
                                Modifier.size(24.dp).clip(CircleShape).background(if (isToday) Brand.colors.accent else Color.Transparent),
                                contentAlignment = Alignment.Center,
                            ) {
                                Text("${CalendarLogic.dayOfMonth(day)}", fontSize = 12.sp, fontWeight = FontWeight.SemiBold, color = if (isToday) Color.White else Brand.colors.textPrimary)
                            }
                            Row(horizontalArrangement = Arrangement.spacedBy(2.dp), modifier = Modifier.padding(top = 3.dp)) {
                                jobs.take(3).forEach { Box(Modifier.size(5.dp).clip(CircleShape).background(statusColor(it.status))) }
                            }
                            if (jobs.isNotEmpty()) Text("${jobs.size}", fontSize = 10.sp, color = Brand.colors.textSecondary)
                        }
                    }
                }
            }
        }
    }
}

/** Edit, reschedule or cancel a booking, with clash checks before saving. */
@Composable
private fun BookingEditSheet(store: AppStore, state: StudioState, job: Job, onDismiss: () -> Unit) {
    val today = Fmt.startOfDay(state.now)
    val jobDay = Fmt.startOfDay(job.start)
    val startCal = Calendar.getInstance().apply { timeInMillis = job.start }
    var dayOffset by remember { mutableStateOf(((jobDay - today) / DAY_MS).toInt()) }
    var hour by remember { mutableStateOf(startCal.get(Calendar.HOUR_OF_DAY)) }
    var minute by remember { mutableStateOf(if (startCal.get(Calendar.MINUTE) >= 30) 30 else 0) }
    var hours by remember { mutableStateOf(((job.end - job.start) / 1_800_000L).toInt().coerceAtLeast(1) / 2.0) }
    var bay by remember { mutableStateOf(Zones.jobBayID(job)) }
    var master by remember { mutableStateOf(job.assignedTo) }
    var status by remember { mutableStateOf(job.status) }
    var confirmCancel by remember { mutableStateOf(false) }
    var cancelBlocked by remember { mutableStateOf(false) }

    val start = Fmt.at(hour, minute, dayOffset)
    val end = start + (hours * 3_600_000).toLong()
    val bayClash = CalendarLogic.bayConflicts(state.jobs, bay, start, end, job.id)
    val masterClash = CalendarLogic.staffConflicts(state.jobs, master, start, end, job.id)
    // Bookable bays, plus this booking's own bay even if it was deactivated since.
    val bays = Zones.calendarBays(state.zones, state.bays, listOf(job)).filter { it.bookable || it.id == Zones.jobBayID(job) }
    val bayOption = bays.firstOrNull { it.id == bay }
    val where = bayOption?.label ?: Zones.placeLabel(state.zones, state.bays, job)
    val masters = (listOf(job.assignedTo) + state.staff.filter { it.isActive }.map { it.fullName }).filter { it.isNotEmpty() }.distinct()
    val dayRange = (minOf(dayOffset, 0)..maxOf(dayOffset, 0) + 30)

    BrandSheet(title = if (job.plate.isEmpty()) job.vehicle else "${job.vehicle} · ${job.plate}", onDismiss = onDismiss) {
        Text("${job.service} · ${job.customerName}", fontSize = 13.sp, color = Brand.colors.textSecondary)

        Label(L10n.t("DIENA", "DAY", "ДЕНЬ"))
        FilterPills(
            options = dayRange.map { offset ->
                PillOption(offset, when (offset) {
                    0 -> L10n.t("Šiandien", "Today", "Сегодня")
                    1 -> L10n.t("Rytoj", "Tomorrow", "Завтра")
                    else -> "${Fmt.shortWeekday(Fmt.at(12, 0, offset))} ${Fmt.longDate(Fmt.at(12, 0, offset))}"
                })
            },
            selection = dayOffset,
        ) { dayOffset = it }

        Label(L10n.t("PRADŽIA", "START", "НАЧАЛО"))
        FilterPills(
            options = (8..20).flatMap { h -> listOf(h * 60, h * 60 + 30) }.map { PillOption(it, "%02d:%02d".format(it / 60, it % 60)) },
            selection = hour * 60 + minute,
        ) {
            hour = it / 60
            minute = it % 60
        }

        Label(L10n.t("TRUKMĖ", "DURATION", "ДЛИТЕЛЬНОСТЬ"))
        FilterPills(
            // Klijavimas (wrapping) runs 6–72 h, so it gets its own, longer list.
            options = ((if (bayOption?.zoneId == Zones.WRAP) listOf(6.0, 8.0, 10.0, 12.0, 16.0, 24.0, 36.0, 48.0, 60.0, 72.0)
                else listOf(0.5, 1.0, 1.5, 2.0, 3.0, 4.0, 5.0, 6.0, 8.0, 10.0, 12.0, 24.0)) + hours).distinct().sorted()
                .map { PillOption(it, L10n.t("$it val.", "$it h", "$it ч").replace(".0 ", " ")) },
            selection = hours,
        ) { hours = it }

        ZoneBayPicker(options = bays, selection = bay) { bay = it }

        Label(L10n.t("MEISTRAS", "MASTER", "МАСТЕР"))
        FilterPills(options = masters.map { PillOption(it, it) }, selection = master) { master = it }

        Label(L10n.t("BŪSENA", "STATUS", "СТАТУС"))
        // "Ready" and "handed over" come from the order's own flow, never from here.
        val statusOptions = if (job.status in Rules.directStatuses) Rules.directStatuses else listOf(job.status)
        FilterPills(options = statusOptions.map { PillOption(it, it.title) }, selection = status) { status = it }

        bayClash.firstOrNull()?.let {
            Text(
                L10n.t("$where užimtas: ${it.vehicle} ${Fmt.timeRange(it.start, it.end)}", "$where is taken: ${it.vehicle} ${Fmt.timeRange(it.start, it.end)}", "$where занят: ${it.vehicle} ${Fmt.timeRange(it.start, it.end)}"),
                fontSize = 13.sp,
                color = Brand.colors.accent,
            )
        }
        masterClash.firstOrNull()?.let {
            Text(
                L10n.t("$master tuo metu dirba su ${it.vehicle}", "$master is busy with ${it.vehicle}", "$master занят: ${it.vehicle}"),
                fontSize = 12.sp,
                color = Brand.colors.warning,
            )
        }

        PrimaryButton(title = L10n.t("Išsaugoti", "Save", "Сохранить"), enabled = bayClash.isEmpty()) {
            store.updateJob(job.copy(start = start, end = end, bay = bayOption?.number ?: job.bay, bayId = bay, assignedTo = master, status = if (status in Rules.directStatuses) status else job.status))
            onDismiss()
        }

        if (cancelBlocked) {
            Text(
                L10n.t("Rezervacija turi mokėjimą — pirmiausia jį grąžinkite.", "The booking has a payment — refund it first.", "У записи есть оплата — сначала оформите возврат."),
                fontSize = 13.sp,
                color = Brand.colors.accent,
            )
        }
        val canCancel = (job.status == JobStatus.SCHEDULED || job.status == JobStatus.CHECKED_IN) && state.can(Permission.ORDERS_DELETE)
        if (canCancel) {
            Text(
                text = if (confirmCancel) {
                    L10n.t("Paspauskite dar kartą, kad atšauktumėte rezervaciją", "Tap again to cancel the booking", "Нажмите ещё раз, чтобы отменить запись")
                } else {
                    L10n.t("Atšaukti rezervaciją", "Cancel booking", "Отменить запись")
                },
                fontSize = 14.sp,
                fontWeight = FontWeight.SemiBold,
                color = Brand.colors.accent,
                modifier = Modifier.fillMaxWidth().pressable {
                    if (confirmCancel) {
                        // A booking with a deposit is refunded first; the store refuses otherwise.
                        if (store.deleteJob(job.id) == null) onDismiss() else cancelBlocked = true
                    } else {
                        confirmCancel = true
                    }
                }.padding(vertical = 10.dp),
            )
        }
    }
}

@Composable
private fun Label(text: String) {
    Text(text, fontSize = 12.sp, fontWeight = FontWeight.SemiBold, letterSpacing = 0.5.sp, color = Brand.colors.textSecondary)
}


/** "12-14" — month and day, for the compact schedule title. */
private fun shortDay(millis: Long): String =
    java.text.SimpleDateFormat("MM-dd", java.util.Locale.ROOT).format(java.util.Date(millis))
