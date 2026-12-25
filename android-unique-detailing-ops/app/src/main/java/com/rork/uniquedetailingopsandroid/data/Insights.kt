package com.rork.uniquedetailingopsandroid.data

import java.util.Calendar
import java.util.Locale
import kotlin.math.max
import kotlin.math.min
import kotlin.math.roundToInt
import kotlin.math.roundToLong

private const val DAY = 86_400_000L

private fun startOfDay(at: Long): Long = Calendar.getInstance().apply {
    timeInMillis = at; set(Calendar.HOUR_OF_DAY, 0); set(Calendar.MINUTE, 0); set(Calendar.SECOND, 0); set(Calendar.MILLISECOND, 0)
}.timeInMillis

private fun startOfMonth(at: Long, offset: Int = 0): Long = Calendar.getInstance().apply {
    timeInMillis = startOfDay(at); set(Calendar.DAY_OF_MONTH, 1); add(Calendar.MONTH, offset)
}.timeInMillis

private fun addDays(at: Long, days: Int): Long = Calendar.getInstance().apply { timeInMillis = at; add(Calendar.DAY_OF_MONTH, days) }.timeInMillis

private fun doneAt(job: Job): Long? = if (job.status == JobStatus.DONE) job.completedAt ?: job.end else null

/**
 * The owner's morning numbers: handed-over order value today / this week /
 * this month against the same stretch of the previous period, a 30-day trend,
 * the masters' output and how many clients come back.
 * Same rules as web lib/pulse.ts and iOS OwnerPulseCard.swift.
 */
data class OwnerPulse(
    val today: Figure,
    val week: Figure,
    val month: Figure,
    val averageCheck: Int,
    val trend: List<Int>,
    val masters: List<Master>,
    val returning: Double,
    val pipeline: Int,
) {
    data class Figure(val revenue: Int, val previous: Int, val orders: Int) {
        val change: Int? get() = if (previous > 0) ((revenue - previous).toDouble() / previous * 100).roundToInt() else null
    }

    data class Master(val name: String, val revenue: Int, val orders: Int)

    companion object {
        private fun revenue(jobs: List<Job>, from: Long, to: Long): Pair<Int, Int> {
            var revenue = 0
            var orders = 0
            for (job in jobs) {
                val at = doneAt(job) ?: continue
                if (at in from until to) { revenue += job.total; orders += 1 }
            }
            return revenue to orders
        }

        private fun figure(jobs: List<Job>, from: Long, now: Long, previousFrom: Long): Figure {
            val current = revenue(jobs, from, now + 1)
            val before = revenue(jobs, previousFrom, previousFrom + (now - from) + 1)
            return Figure(current.first, before.first, current.second)
        }

        fun of(jobs: List<Job>, now: Long = System.currentTimeMillis()): OwnerPulse {
            val today = startOfDay(now)
            val week = Calendar.getInstance().apply {
                timeInMillis = today
                val offset = (get(Calendar.DAY_OF_WEEK) + 5) % 7 // Monday first
                add(Calendar.DAY_OF_MONTH, -offset)
            }.timeInMillis
            val month = startOfMonth(now)
            val previousMonth = startOfMonth(now, -1)
            val monthEnd = startOfMonth(now, 1)

            val monthDone = jobs.filter { job -> doneAt(job)?.let { it in month..now } == true }
            val trend = (0 until 30).map { index ->
                val day = addDays(today, index - 29)
                // Today only up to now, like the "today" figure.
                val to = if (index == 29) now + 1 else addDays(day, 1)
                revenue(jobs, day, to).first
            }
            val masters = monthDone.groupBy { it.assignedTo.trim().ifEmpty { "—" } }
                .map { (name, list) -> Master(name, list.sumOf { it.total }, list.size) }
                .sortedByDescending { it.revenue }
            val key: (Job) -> String = { job -> job.clientID ?: job.customerPhone.filter(Char::isDigit).takeLast(8) }
            val monthClients = monthDone.map(key).filter { it.isNotEmpty() }.toSet()
            val earlier = jobs.filter { job -> doneAt(job)?.let { it < month } == true }.map(key).toSet()
            val returning = if (monthClients.isEmpty()) 0.0 else monthClients.count { it in earlier }.toDouble() / monthClients.size
            val pipeline = jobs.filter { it.status != JobStatus.DONE && it.start >= now && it.start < monthEnd }.sumOf { it.total }

            return OwnerPulse(
                today = figure(jobs, today, now, today - 7 * DAY),
                week = figure(jobs, week, now, week - 7 * DAY),
                month = figure(jobs, month, now, previousMonth),
                averageCheck = if (monthDone.isEmpty()) 0 else (monthDone.sumOf { it.total }.toDouble() / monthDone.size).roundToInt(),
                trend = trend,
                masters = masters,
                returning = returning,
                pipeline = pipeline,
            )
        }
    }
}

/**
 * Pay for a calendar month: each person's handed-over orders (by the name the
 * order is assigned to), their commission and fixed pay, and hours from shifts.
 * Rates live on the server (manager only, backend/sync/private.ts), never in
 * sync. Same rules as web lib/payroll.ts and iOS Payroll.swift.
 */
data class Payroll(val from: Long, val to: Long, val rows: List<Row>) {
    data class Rate(val percent: Double, val base: Int)

    data class Row(
        val staffId: String?,
        val name: String,
        val orders: Int = 0,
        val revenue: Int = 0,
        val percent: Double = 0.0,
        val commission: Int = 0,
        val base: Int = 0,
        val total: Int = 0,
        val hours: Double = 0.0,
    )

    val totalRevenue: Int get() = rows.sumOf { it.revenue }
    val totalPay: Int get() = rows.sumOf { it.total }

    /** CSV for the accountant (semicolon, comma decimals — opens right in Lithuanian Excel). */
    fun csv(): String {
        fun euros(cents: Int) = String.format(Locale.US, "%.2f", cents / 100.0).replace('.', ',')
        fun quote(text: String) = "\"" + text.replace("\"", "\"\"") + "\""
        val lines = mutableListOf(
            listOf(
                L10n.t("Darbuotojas", "Employee", "Сотрудник"), L10n.t("Užsakymai", "Orders", "Заказы"),
                L10n.t("Pajamos, €", "Revenue, €", "Выручка, €"), "%", L10n.t("Komisinis, €", "Commission, €", "Процент, €"),
                L10n.t("Bazė, €", "Fixed, €", "Оклад, €"), L10n.t("Iš viso, €", "Total, €", "Итого, €"), L10n.t("Valandos", "Hours", "Часы"),
            ).joinToString(";") { quote(it) },
        )
        for (row in rows) {
            lines += listOf(quote(row.name), row.orders.toString(), euros(row.revenue), number(row.percent), euros(row.commission), euros(row.base), euros(row.total), number(row.hours)).joinToString(";")
        }
        return "\uFEFF" + lines.joinToString("\r\n")
    }

    companion object {
        fun number(value: Double): String =
            (if (value == Math.rint(value)) value.toLong().toString() else value.toString()).replace('.', ',')

        private fun key(name: String) = name.trim().lowercase(Locale.forLanguageTag("lt")).split(Regex("\\s+")).filter { it.isNotEmpty() }.joinToString(" ")

        /** `offset` 0 = this month (up to now), -1 = last month, … */
        fun monthRange(offset: Int, now: Long = System.currentTimeMillis()): Pair<Long, Long> {
            val from = startOfMonth(now, offset)
            val end = startOfMonth(now, offset + 1)
            return from to min(end, now)
        }

        fun of(jobs: List<Job>, staff: List<StaffMember>, shifts: List<ShiftRecord>, rates: Map<String, Rate>, offset: Int = 0, now: Long = System.currentTimeMillis()): Payroll {
            val (from, to) = monthRange(offset, now)
            val byName = staff.associateBy { key(it.fullName) }
            val table = linkedMapOf<String, Row>()
            fun touch(person: StaffMember?, name: String, change: (Row) -> Row) {
                val id = person?.id ?: "name:${key(name).ifEmpty { "—" }}"
                val row = table[id] ?: run {
                    val rate = person?.let { rates[it.id.lowercase()] }
                    Row(person?.id, person?.fullName ?: name.trim().ifEmpty { "—" }, percent = rate?.percent ?: 0.0, base = rate?.base ?: 0)
                }
                table[id] = change(row)
            }

            for (job in jobs) {
                if (job.status != JobStatus.DONE) continue
                val at = job.completedAt ?: job.end
                if (at < from || at >= to) continue
                touch(byName[key(job.assignedTo)], job.assignedTo) { it.copy(orders = it.orders + 1, revenue = it.revenue + job.total) }
            }
            for (shift in shifts) {
                val person = staff.firstOrNull { it.id == shift.staffID } ?: continue
                val start = max(shift.start, from)
                val end = min(shift.end ?: to, to)
                if (end > start) touch(person, person.fullName) { it.copy(hours = it.hours + (end - start) / 3_600_000.0) }
            }
            // Everyone with a rate appears, even in a month without orders (fixed pay).
            for (person in staff) {
                val rate = rates[person.id.lowercase()] ?: continue
                if (person.isActive && (rate.percent > 0 || rate.base > 0)) touch(person, person.fullName) { it }
            }

            val rows = table.values.map { row ->
                val commission = (row.revenue * row.percent / 100).roundToLong().toInt()
                row.copy(commission = commission, total = commission + row.base, hours = (row.hours * 10).roundToLong() / 10.0)
            }.sortedWith(compareByDescending<Row> { it.total }.thenByDescending { it.revenue }.thenBy { it.name })
            return Payroll(from, to, rows)
        }
    }
}
