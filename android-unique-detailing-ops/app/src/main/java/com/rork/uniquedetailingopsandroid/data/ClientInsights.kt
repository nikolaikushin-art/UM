package com.rork.uniquedetailingopsandroid.data

import java.util.Calendar
import kotlin.math.roundToInt

/**
 * One client at a glance: what they are worth to the studio and which
 * protection or care services are coming due on each car.
 *
 * Only handed-over orders count. A repeatable service (repeatMonths) done on a
 * car shows when it falls due; a later visit for the same service on the same
 * car replaces it. Same rules as web lib/clientInsights.ts and iOS.
 */
data class ClientInsights(
    val spent: Int,
    val visits: Int,
    val average: Int,
    val firstVisit: Long?,
    val lastVisit: Long?,
    /** Booked and not yet handed over. */
    val upcoming: Int,
    val plan: List<PlanItem>,
) {
    enum class PlanState { OK, SOON, OVERDUE }

    data class PlanItem(val service: String, val vehicle: String, val doneAt: Long, val due: Long, val state: PlanState)

    companion object {
        private const val DAY = 86_400_000L

        /** SOON is within 30 days. */
        fun state(due: Long, now: Long): PlanState {
            val days = (due - now).toDouble() / DAY
            return if (days < 0) PlanState.OVERDUE else if (days <= 30) PlanState.SOON else PlanState.OK
        }

        fun of(jobs: List<Job>, services: List<ServiceItem>, now: Long = System.currentTimeMillis()): ClientInsights {
            val done = jobs.filter { it.status == JobStatus.DONE }.map { it to (it.completedAt ?: it.end) }.sortedByDescending { it.second }
            val spent = done.sumOf { it.first.total }
            val repeatOf = services.mapNotNull { service -> service.repeatMonths?.takeIf { it > 0 }?.let { service.name to it } }.toMap()
            val seen = mutableSetOf<String>()
            val plan = mutableListOf<PlanItem>()
            for ((job, at) in done) {
                val months = repeatOf[job.service] ?: continue
                val car = job.vehicleID?.lowercase() ?: job.vehicle.trim().lowercase()
                if (!seen.add("$car|${job.service}")) continue
                val due = Calendar.getInstance().apply { timeInMillis = at; add(Calendar.MONTH, months) }.timeInMillis
                plan += PlanItem(job.service, job.vehicle, at, due, state(due, now))
            }
            return ClientInsights(
                spent = spent,
                visits = done.size,
                average = if (done.isEmpty()) 0 else (spent.toDouble() / done.size).roundToInt(),
                firstVisit = done.lastOrNull()?.second,
                lastVisit = done.firstOrNull()?.second,
                upcoming = jobs.filter { it.status != JobStatus.DONE }.sumOf { it.total },
                plan = plan.sortedBy { it.due },
            )
        }
    }
}
