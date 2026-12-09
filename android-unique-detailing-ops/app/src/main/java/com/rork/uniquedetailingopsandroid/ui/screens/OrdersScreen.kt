package com.rork.uniquedetailingopsandroid.ui.screens

import com.rork.uniquedetailingopsandroid.data.L10n
import com.rork.uniquedetailingopsandroid.data.Tr

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Add
import androidx.compose.material.icons.filled.DateRange
import androidx.compose.material.icons.filled.DirectionsCar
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
import com.rork.uniquedetailingopsandroid.data.StudioState
import com.rork.uniquedetailingopsandroid.ui.components.AdaptiveGrid
import com.rork.uniquedetailingopsandroid.ui.components.BrandCard
import com.rork.uniquedetailingopsandroid.ui.components.EmptyState
import com.rork.uniquedetailingopsandroid.ui.components.FilterPills
import com.rork.uniquedetailingopsandroid.ui.components.PillOption
import com.rork.uniquedetailingopsandroid.ui.components.PrimaryButton
import com.rork.uniquedetailingopsandroid.ui.components.Screen
import com.rork.uniquedetailingopsandroid.ui.components.Segmented
import com.rork.uniquedetailingopsandroid.ui.components.pressable
import com.rork.uniquedetailingopsandroid.ui.theme.Brand
import com.rork.uniquedetailingopsandroid.ui.theme.Metrics
import java.util.Calendar

private enum class OrderFilter { ALL, SCHEDULED, STUDIO, READY, DONE }
private enum class OrderMode { LIST, SCHEDULE }

private fun matches(job: Job, filter: OrderFilter): Boolean = when (filter) {
    OrderFilter.ALL -> true
    OrderFilter.SCHEDULED -> job.status == JobStatus.SCHEDULED
    OrderFilter.STUDIO -> job.status.isInStudio && job.status != JobStatus.READY
    OrderFilter.READY -> job.status == JobStatus.READY
    OrderFilter.DONE -> job.status == JobStatus.DONE
}

/**
 * Orders — today's queue with lifecycle filters and a List/Schedule toggle:
 * the bay schedule lives in the same section, it is not a separate module.
 */
@Composable
fun OrdersScreen(
    store: AppStore,
    state: StudioState,
    onOpenJob: (String) -> Unit,
    onNewOrder: () -> Unit,
) {
    var filter by remember { mutableStateOf(OrderFilter.ALL) }
    var mode by remember { mutableStateOf(OrderMode.LIST) }
    var query by remember { mutableStateOf("") }

    val todayJobs = store.todayJobs()
    val needle = query.trim().lowercase()
    val visible = todayJobs.filter { job ->
        matches(job, filter) && (
            needle.isEmpty() ||
                job.plate.lowercase().contains(needle) ||
                job.vehicle.lowercase().contains(needle) ||
                job.customerName.lowercase().contains(needle) ||
                job.service.lowercase().contains(needle)
            )
    }

    Screen(
        title = L10n.t("Užsakymai", "Orders", "Заказы"),
        subtitle = Fmt.longDate(state.now),
        wide = true,
        actionBar = if (state.can(Permission.ORDERS_CREATE)) {
            {
                PrimaryButton(title = L10n.t("Nauja rezervacija", "New booking", "Новая запись"), icon = Icons.Filled.Add, onClick = onNewOrder)
            }
        } else {
            null
        },
    ) {
        Segmented(
            options = listOf(
                PillOption(OrderMode.LIST, L10n.t("Sąrašas", "List", "Список")),
                PillOption(OrderMode.SCHEDULE, L10n.t("Grafikas", "Schedule", "График")),
            ),
            selection = mode,
        ) { mode = it }

        if (mode == OrderMode.LIST) {
            // The plate is the key the front desk actually holds when a car
            // rolls in, so it filters the queue directly.
            BrandField(
                label = L10n.t("Paieška", "Search", "Поиск"),
                value = query,
                placeholder = L10n.t("Valst. numeris, klientas, paslauga", "Plate, client, service", "Госномер, клиент, услуга"),
            ) { query = it }

            FilterPills(
                options = listOf(
                    PillOption(OrderFilter.ALL, L10n.t("Visi", "All", "Все"), todayJobs.count { matches(it, OrderFilter.ALL) }),
                    PillOption(OrderFilter.SCHEDULED, L10n.t("Rezervacijos", "Bookings", "Записи"), todayJobs.count { matches(it, OrderFilter.SCHEDULED) }),
                    PillOption(OrderFilter.STUDIO, L10n.t("Studijoje", "In studio", "В студии"), todayJobs.count { matches(it, OrderFilter.STUDIO) }),
                    PillOption(OrderFilter.READY, L10n.t("Paruošti", "Ready", "Готовы"), todayJobs.count { matches(it, OrderFilter.READY) }),
                    PillOption(OrderFilter.DONE, L10n.t("Atiduoti", "Handed over", "Выданы"), todayJobs.count { matches(it, OrderFilter.DONE) }),
                ),
                selection = filter,
                // The pills carry their own gutter, so they scroll edge to edge.
                modifier = Modifier.offset(x = (-Metrics.gutter)).width(0.dp).fillMaxWidth(),
            ) { filter = it }

            if (visible.isEmpty()) {
                BrandCard {
                    EmptyState(
                        icon = Icons.Filled.DirectionsCar,
                        title = L10n.t("Įrašų nėra", "No records", "Записей нет"),
                        message = L10n.t("Šiame etape šiuo metu automobilių nėra.", "No cars at this stage right now.", "В этой стадии сейчас нет машин."),
                    )
                }
            } else {
                AdaptiveGrid(visible) { job ->
                    JobCard(job = job, showsPrice = state.role.canSeeMoney) { onOpenJob(job.id) }
                }
            }
        } else {
            ScheduleCard(todayJobs, onOpenJob)
        }
    }
}

/** The bay schedule: every bay fits without sideways scrolling. */
@Composable
private fun ScheduleCard(jobs: List<Job>, onOpenJob: (String) -> Unit) {
    if (jobs.isEmpty()) {
        BrandCard {
            EmptyState(
                icon = Icons.Filled.DateRange,
                title = L10n.t("Grafikas tuščias", "Schedule is empty", "График пуст"),
                message = L10n.t("Šiandien boksuose suplanuotų automobilių nėra.", "No cars scheduled in the bays today.", "Сегодня в боксах нет запланированных машин."),
            )
        }
        return
    }

    val bays = jobs.map { it.bay }.distinct().sorted().ifEmpty { listOf(1, 2, 3) }
    val startHour = 8
    val endHour = 21
    val span = (endHour - startHour).toFloat()

    fun hourOf(millis: Long): Float {
        val calendar = Calendar.getInstance().apply { timeInMillis = millis }
        return calendar.get(Calendar.HOUR_OF_DAY) + calendar.get(Calendar.MINUTE) / 60f
    }

    BrandCard {
        Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
            // Hour ruler
            Row(Modifier.fillMaxWidth().padding(start = 60.dp)) {
                for (hour in startHour until endHour) {
                    Text(
                        text = hour.toString().padStart(2, '0'),
                        fontSize = 9.sp,
                        color = Brand.colors.textTertiary,
                        modifier = Modifier.weight(1f),
                        maxLines = 1,
                    )
                }
            }

            bays.forEach { bay ->
                Row(verticalAlignment = Alignment.CenterVertically) {
                    Text(
                        text = L10n.t("Boksas ${bay}", "Bay ${bay}", "Бокс ${bay}"),
                        fontSize = 12.sp,
                        fontWeight = FontWeight.SemiBold,
                        color = Brand.colors.textSecondary,
                        modifier = Modifier.width(56.dp),
                        maxLines = 1,
                    )
                    Spacer(Modifier.width(4.dp))
                    BoxWithConstraints(
                        Modifier
                            .weight(1f)
                            .height(46.dp)
                            .clip(RoundedCornerShape(Metrics.controlRadius))
                            .background(Brand.colors.canvas),
                    ) {
                        val trackWidth = maxWidth
                        jobs.filter { it.bay == bay }.forEach { job ->
                            val from = ((hourOf(job.start) - startHour) / span).coerceIn(0f, 1f)
                            val duration = ((hourOf(job.end) - hourOf(job.start)) / span)
                                .coerceIn(0.04f, 1f - from)
                            Box(
                                Modifier
                                    .offset(x = trackWidth * from, y = 4.dp)
                                    .width(trackWidth * duration)
                                    .height(38.dp)
                                    .clip(RoundedCornerShape(9.dp))
                                    .background(
                                        when (job.status) {
                                            JobStatus.DONE -> Brand.colors.success
                                            JobStatus.IN_PROGRESS -> Brand.colors.accent
                                            else -> Brand.colors.surfaceElevated
                                        },
                                    )
                                    .pressable { onOpenJob(job.id) }
                                    .padding(horizontal = 6.dp),
                                contentAlignment = Alignment.CenterStart,
                            ) {
                                Text(
                                    text = job.vehicle,
                                    fontSize = 11.sp,
                                    fontWeight = FontWeight.SemiBold,
                                    color = when (job.status) {
                                        JobStatus.SCHEDULED, JobStatus.CHECKED_IN ->
                                            Brand.colors.textPrimary
                                        else -> Color.White
                                    },
                                    maxLines = 1,
                                    overflow = TextOverflow.Ellipsis,
                                )
                            }
                        }
                    }
                }
            }

            Row(horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                Legend(Brand.colors.surfaceElevated, L10n.t("Užregistruotas", "Booked", "Записан"))
                Legend(Brand.colors.accent, L10n.t("Vykdoma", "In progress", "В работе"))
                Legend(Brand.colors.success, L10n.t("Atiduotas", "Handed over", "Выдан"))
            }
        }
    }
}

@Composable
private fun Legend(color: Color, label: String) {
    Row(verticalAlignment = Alignment.CenterVertically) {
        Box(Modifier.width(16.dp).height(10.dp).clip(RoundedCornerShape(3.dp)).background(color))
        Spacer(Modifier.width(6.dp))
        Text(text = label, fontSize = 11.sp, color = Brand.colors.textSecondary)
    }
}
