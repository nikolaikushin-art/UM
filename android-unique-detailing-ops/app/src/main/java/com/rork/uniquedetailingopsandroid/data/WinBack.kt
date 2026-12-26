package com.rork.uniquedetailingopsandroid.data

import java.util.Calendar

/**
 * "Time to come back": clients the studio should invite again.
 *
 * Two reasons, in this order:
 *  - repeat — a service with a repeat interval falls due within 30 days, or fell
 *    due up to 90 days ago, and nothing later was booked;
 *  - quiet  — no visit for 6–24 months (and no repeat still months ahead).
 *
 * A client drops off the list when they have anything booked, an open lead, or
 * were invited in the last 60 days (an invite is a lead with source
 * REPEAT_VISIT, so it syncs and waits in Leads for the follow-up call).
 *
 * Same rules as web lib/winback.ts and iOS WinBack.swift.
 */
object WinBack {
    enum class Kind { REPEAT, QUIET }

    data class Row(
        val key: String,
        val name: String,
        val phone: String,
        val vehicle: String,
        val kind: Kind,
        val service: String,
        val due: Long?,
        val lastVisit: Long,
        val months: Int,
        val visits: Int,
        val spent: Int,
    )

    private const val DAY = 86_400_000L

    fun phoneKey(phone: String): String = phone.filter(Char::isDigit).takeLast(8)

    fun monthsBetween(from: Long, to: Long): Int {
        val a = Calendar.getInstance().apply { timeInMillis = from }
        val b = Calendar.getInstance().apply { timeInMillis = to }
        var months = (b.get(Calendar.YEAR) - a.get(Calendar.YEAR)) * 12 + (b.get(Calendar.MONTH) - a.get(Calendar.MONTH))
        if (b.get(Calendar.DAY_OF_MONTH) < a.get(Calendar.DAY_OF_MONTH)) months -= 1
        return maxOf(months, 0)
    }

    /** Calendar clamps 31 Jan + 1 month to the end of February. */
    private fun addMonths(at: Long, months: Int): Long = Calendar.getInstance().apply { timeInMillis = at; add(Calendar.MONTH, months) }.timeInMillis

    fun rows(jobs: List<Job>, services: List<ServiceItem>, leads: List<Lead>, customers: List<Customer>, now: Long = System.currentTimeMillis()): List<Row> {
        val repeatOf = services.mapNotNull { service -> service.repeatMonths?.takeIf { it > 0 }?.let { service.name to it } }.toMap()
        val byPerson = linkedMapOf<String, MutableList<Job>>()
        for (job in jobs) {
            val key = phoneKey(job.customerPhone)
            if (key.length == 8) byPerson.getOrPut(key) { mutableListOf() }.add(job)
        }
        val busy = leads.filter { lead ->
            val recentInvite = lead.source == LeadSource.REPEAT_VISIT && now - lead.createdAt < 60 * DAY
            !lead.isConverted || recentInvite
        }.map { phoneKey(it.phone) }.filter { it.length == 8 }.toSet()

        val result = mutableListOf<Row>()
        for ((key, list) in byPerson) {
            if (key in busy) continue
            // Anything still to come (or in the bay) means they are already back.
            if (list.any { it.status != JobStatus.DONE && it.end >= now - DAY }) continue
            val done = list.filter { it.status == JobStatus.DONE }
                .map { it to (it.completedAt ?: it.end) }
                .filter { it.second <= now }
                .sortedByDescending { it.second }
            val (latest, latestAt) = done.firstOrNull() ?: continue
            val customer = latest.clientID?.let { id -> customers.firstOrNull { it.id == id } }
            val name = (customer?.fullName?.takeIf { it.isNotBlank() } ?: latest.customerName).trim().ifEmpty { "—" }
            val months = monthsBetween(latestAt, now)
            val base = Row(
                key = key,
                name = name,
                phone = customer?.phone?.takeIf { it.isNotBlank() } ?: latest.customerPhone,
                vehicle = latest.vehicle,
                kind = Kind.QUIET,
                service = "",
                due = null,
                lastVisit = latestAt,
                months = months,
                visits = done.size,
                spent = done.sumOf { it.first.total },
            )

            var best: Triple<String, Long, String>? = null
            val seen = mutableSetOf<String>()
            var repeatAhead = false
            for ((job, at) in done) {
                val interval = repeatOf[job.service] ?: continue
                if (!seen.add(job.service)) continue
                val due = addMonths(at, interval)
                val days = (due - now).toDouble() / DAY
                if (days > 30) repeatAhead = true
                if (days > 30 || days < -90) continue
                if (best == null || due < best.second) best = Triple(job.service, due, job.vehicle)
            }
            if (best != null) {
                result += base.copy(kind = Kind.REPEAT, service = best.first, due = best.second, vehicle = best.third)
            } else if (!repeatAhead && months in 6..24) {
                result += base
            }
        }
        return result.sortedWith { a, b ->
            when {
                a.kind != b.kind -> if (a.kind == Kind.REPEAT) -1 else 1
                a.kind == Kind.REPEAT -> (a.due ?: 0L).compareTo(b.due ?: 0L)
                a.spent != b.spent -> b.spent.compareTo(a.spent)
                else -> b.lastVisit.compareTo(a.lastVisit)
            }
        }
    }

    /** The invitation the client receives (first name only, booking link when online booking is on). */
    fun text(row: Row, studio: String, bookUrl: String?): String {
        val first = row.name.split(" ").firstOrNull()?.ifEmpty { null } ?: row.name
        val car = row.vehicle.ifEmpty { L10n.t("automobilis", "car", "автомобиль") }
        val link = bookUrl?.let { L10n.t(" Laiką galite pasirinkti čia: $it", " Pick a time here: $it", " Выбрать время можно здесь: $it") }
            ?: L10n.t(" Parašykite, kada jums patogu.", " Let us know when suits you.", " Напишите, когда вам удобно.")
        return if (row.kind == Kind.REPEAT) {
            L10n.t(
                "Sveiki, $first! Jūsų $car laikas pakartoti „${row.service}“ — taip apsauga ir išvaizda išliks kaip naujos.$link $studio",
                "Hello $first! It's time to repeat “${row.service}” on your $car, so the protection and finish stay like new.$link $studio",
                "Здравствуйте, $first! Вашему $car пора повторить «${row.service}», чтобы защита и вид оставались как новые.$link $studio",
            )
        } else {
            L10n.t(
                "Sveiki, $first! Seniai matėme jūsų $car — gal metas jį atgaivinti? Mielai pasirūpinsime.$link $studio",
                "Hello $first! We haven't seen your $car for a while — time for a refresh? We'd be glad to take care of it.$link $studio",
                "Здравствуйте, $first! Давно не видели ваш $car — может, пора его освежить? С радостью позаботимся.$link $studio",
            )
        }
    }

    /** The lead that records the invite: drops the client off the list, waits in Leads for a call-back in 3 days. */
    fun lead(row: Row, channel: String, now: Long = System.currentTimeMillis()): Lead {
        val callback = Calendar.getInstance().apply {
            timeInMillis = now
            add(Calendar.DAY_OF_MONTH, 3)
            set(Calendar.HOUR_OF_DAY, 10); set(Calendar.MINUTE, 0); set(Calendar.SECOND, 0); set(Calendar.MILLISECOND, 0)
        }.timeInMillis
        val note = if (row.kind == Kind.REPEAT) {
            L10n.t("Pakviesta ($channel): laikas pakartoti paslaugą.", "Invited ($channel): repeat service due.", "Приглашён ($channel): пора повторить услугу.")
        } else {
            L10n.t("Pakviesta ($channel): nesilankė ${row.months} mėn.", "Invited ($channel): no visit for ${row.months} months.", "Приглашён ($channel): не был ${row.months} мес.")
        }
        return Lead(fullName = row.name, phone = row.phone, vehicleModel = row.vehicle, serviceName = row.service, source = LeadSource.REPEAT_VISIT, callbackAt = callback, note = note, createdAt = now)
    }
}
