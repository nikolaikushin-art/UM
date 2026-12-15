package com.rork.uniquedetailingopsandroid.data

import kotlinx.serialization.Serializable

/*
 * Zones and bays: the studio's operational structure (Zona → Boksas), synced
 * as the `zones` and `bays` collections and edited in Studio → Zones and bays.
 * Same rules as web (src/lib/zones.ts) and iOS (Models/Zones.swift):
 *  - jobs made before zones carry only a bay number N; they belong to the bay
 *    with id "bay-N", which the migration creates in Detailingas;
 *  - zones and bays used by jobs are archived, never removed, so history keeps
 *    its labels; ones with unfinished jobs cannot be deleted at all.
 */

@Serializable
data class Zone(
    val id: String = newId(),
    val name: String,
    val order: Int,
    val active: Boolean = true,
    val archived: Boolean = false,
    val createdAt: Long = System.currentTimeMillis(),
)

@Serializable
data class Bay(
    val id: String = newId(),
    val zoneId: String,
    val name: String,
    val order: Int,
    val active: Boolean = true,
    val archived: Boolean = false,
    val createdAt: Long = System.currentTimeMillis(),
)

/** A bay as booking forms and the calendar use it. */
data class BayOption(
    val id: String,
    /** Legacy number written to `job.bay` for older app versions. */
    val number: Int,
    val zoneId: String,
    val zoneName: String,
    val bayName: String,
    /** "Detailingas · Boksas 2" */
    val label: String,
    val bookable: Boolean,
)

enum class StructureError { EMPTY, TOO_LONG, DUPLICATE }

sealed class DeleteCheck {
    data class Allowed(val archive: Boolean) : DeleteCheck()
    data class Blocked(val activeJobs: Int) : DeleteCheck()
}

object Zones {
    const val WASH = "zone-plovykla"
    const val DETAILING = "zone-detailingas"
    const val WRAP = "zone-klijavimas"

    /**
     * How long one booking or service may take, by zone: wrapping (PPF, colour
     * change) runs 6–72 h, every other zone 0.5–12 h. Same rule as iOS and web.
     */
    fun durationRange(zoneId: String?): ClosedFloatingPointRange<Double> =
        if (zoneId == WRAP) 6.0..72.0 else 0.5..12.0

    private const val SEEDED_AT = 1_797_120_000_000L // 2026-12-13T00:00:00Z

    fun defaultZones(): List<Zone> = listOf(
        Zone(WASH, "Plovykla", 1, createdAt = SEEDED_AT),
        Zone(DETAILING, "Detailingas", 2, createdAt = SEEDED_AT),
        Zone(WRAP, "Klijavimas", 3, createdAt = SEEDED_AT),
    )

    fun legacyBayID(number: Int): String = "bay-$number"

    fun defaultBays(): List<Bay> = listOf(
        Bay("bay-plovykla-1", WASH, "Boksas 1", 1, createdAt = SEEDED_AT),
        Bay("bay-plovykla-2", WASH, "Boksas 2", 2, createdAt = SEEDED_AT),
        Bay(legacyBayID(1), DETAILING, "Boksas 1", 1, createdAt = SEEDED_AT),
        Bay(legacyBayID(2), DETAILING, "Boksas 2", 2, createdAt = SEEDED_AT),
        Bay(legacyBayID(3), DETAILING, "Boksas 3", 3, createdAt = SEEDED_AT),
        Bay("bay-klijavimas-1", WRAP, "Boksas 1", 1, createdAt = SEEDED_AT),
        Bay("bay-klijavimas-2", WRAP, "Boksas 2", 2, createdAt = SEEDED_AT),
    )

    fun jobBayID(job: Job): String = job.bayId?.takeIf { it.isNotEmpty() } ?: legacyBayID(job.bay)

    /** Defaults (first time only) plus a Detailingas bay for any legacy bay number no bay covers. */
    fun missingStructure(zones: List<Zone>, bays: List<Bay>, jobs: List<Job>, initialized: Boolean): Pair<List<Zone>, List<Bay>> {
        val addZones = mutableListOf<Zone>()
        val addBays = mutableListOf<Bay>()
        if (!initialized && zones.isEmpty()) {
            addZones += defaultZones()
            addBays += defaultBays().filter { d -> bays.none { it.id == d.id } }
        }
        val known = (bays + addBays).map { it.id }.toMutableSet()
        val allZones = zones + addZones
        val legacyZone = if (allZones.any { it.id == DETAILING }) DETAILING else allZones.minByOrNull { it.order }?.id
        if (legacyZone != null) {
            for (job in jobs) {
                if (!job.bayId.isNullOrEmpty() || job.bay <= 0) continue
                val id = legacyBayID(job.bay)
                if (!known.add(id)) continue
                addBays += Bay(id, legacyZone, "Boksas ${job.bay}", job.bay, createdAt = SEEDED_AT)
            }
        }
        return addZones to addBays
    }

    private val byOrder = compareBy<Zone>({ it.order }, { it.name })
    private val bayOrder = compareBy<Bay>({ it.order }, { it.name })

    fun activeZones(zones: List<Zone>): List<Zone> = zones.filter { it.active && !it.archived }.sortedWith(byOrder)
    fun visibleZones(zones: List<Zone>): List<Zone> = zones.filter { !it.archived }.sortedWith(byOrder)
    fun zoneBays(bays: List<Bay>, zoneID: String, includeInactive: Boolean = false): List<Bay> =
        bays.filter { it.zoneId == zoneID && !it.archived && (includeInactive || it.active) }.sortedWith(bayOrder)

    fun legacyNumber(bay: Bay): Int =
        Regex("^bay-(\\d+)$").find(bay.id)?.groupValues?.get(1)?.toIntOrNull()
            ?: Regex("(\\d+)\\s*$").find(bay.name)?.groupValues?.get(1)?.toIntOrNull()
            ?: bay.order

    /** Bookable bays zone by zone, then bays kept only because `jobs` use them. */
    fun calendarBays(zones: List<Zone>, bays: List<Bay>, jobs: List<Job> = emptyList()): List<BayOption> {
        fun option(zone: Zone?, bay: Bay, bookable: Boolean) = BayOption(
            id = bay.id, number = legacyNumber(bay), zoneId = zone?.id ?: "", zoneName = zone?.let { zoneTitle(it.name) } ?: "",
            bayName = bayTitle(bay.name), label = if (zone != null) "${zoneTitle(zone.name)} · ${bayTitle(bay.name)}" else bayTitle(bay.name), bookable = bookable,
        )
        val list = activeZones(zones).flatMap { zone -> zoneBays(bays, zone.id).map { option(zone, it, true) } }.toMutableList()
        for (job in jobs) {
            val id = jobBayID(job)
            if (list.any { it.id == id }) continue
            val bay = bays.firstOrNull { it.id == id }
            list += if (bay != null) option(zones.firstOrNull { it.id == bay.zoneId }, bay, false)
            else BayOption(id, job.bay, "", "", bayTitle("Boksas ${job.bay}"), bayTitle("Boksas ${job.bay}"), false)
        }
        return list
    }

    /** "Detailingas · Boksas 2" (falls back to the bay number of old jobs). */
    fun placeLabel(zones: List<Zone>, bays: List<Bay>, job: Job): String {
        val bay = bays.firstOrNull { it.id == jobBayID(job) }
        if (bay != null) {
            val zone = zones.firstOrNull { it.id == bay.zoneId }
            return if (zone != null) "${zoneTitle(zone.name)} · ${bayTitle(bay.name)}" else bayTitle(bay.name)
        }
        return if (job.bay > 0) "${L10n.t("Boksas", "Bay", "Бокс")} ${job.bay}" else "—"
    }

    private fun norm(value: String) = value.trim().replace(Regex("\\s+"), " ").lowercase()

    fun zoneNameError(zones: List<Zone>, name: String, exceptID: String? = null): StructureError? = when {
        name.isBlank() -> StructureError.EMPTY
        name.trim().length > 40 -> StructureError.TOO_LONG
        zones.any { !it.archived && it.id != exceptID && norm(it.name) == norm(name) } -> StructureError.DUPLICATE
        else -> null
    }

    fun bayNameError(bays: List<Bay>, zoneID: String, name: String, exceptID: String? = null): StructureError? = when {
        name.isBlank() -> StructureError.EMPTY
        name.trim().length > 40 -> StructureError.TOO_LONG
        bays.any { !it.archived && it.zoneId == zoneID && it.id != exceptID && norm(it.name) == norm(name) } -> StructureError.DUPLICATE
        else -> null
    }

    fun activeJobsInBay(jobs: List<Job>, bayID: String): Int = jobs.count { jobBayID(it) == bayID && it.status != JobStatus.DONE }

    fun checkDeleteBay(jobs: List<Job>, bayID: String): DeleteCheck {
        val active = activeJobsInBay(jobs, bayID)
        return if (active > 0) DeleteCheck.Blocked(active) else DeleteCheck.Allowed(jobs.any { jobBayID(it) == bayID })
    }

    fun checkDeleteZone(jobs: List<Job>, bays: List<Bay>, zoneID: String): DeleteCheck {
        val ids = bays.filter { it.zoneId == zoneID }.map { it.id }
        val active = ids.sumOf { activeJobsInBay(jobs, it) }
        return if (active > 0) DeleteCheck.Blocked(active) else DeleteCheck.Allowed(ids.any { id -> jobs.any { jobBayID(it) == id } })
    }

    /**
     * Display names. Records keep the names the studio gave them (defaults are
     * Lithuanian); the three default zone names and "Boksas N" are shown in the
     * interface language. A name the manager typed is shown exactly as typed.
     */
    fun zoneTitle(name: String): String = when (name.trim().lowercase()) {
        "plovykla" -> L10n.t("Plovykla", "Wash", "Мойка")
        "detailingas" -> L10n.t("Detailingas", "Detailing", "Детейлинг")
        "klijavimas" -> L10n.t("Klijavimas", "Wrapping", "Оклейка")
        else -> name
    }

    fun bayTitle(name: String): String {
        val number = Regex("^[Bb]oksas\\s+(\\d+)$").find(name.trim())?.groupValues?.get(1) ?: return name
        return L10n.t("Boksas $number", "Bay $number", "Бокс $number")
    }

    fun nextBayNames(bays: List<Bay>, zoneID: String, count: Int, word: String = "Boksas"): List<String> {
        val taken = bays.filter { it.zoneId == zoneID && !it.archived }.map { norm(it.name) }.toSet()
        val names = mutableListOf<String>()
        var n = 1
        while (names.size < count && n < 10_000) {
            val name = "$word $n"
            if (norm(name) !in taken) names += name
            n++
        }
        return names
    }

    fun nextOrder(orders: List<Int>): Int = (orders.maxOrNull() ?: 0) + 1

    /** Bookings that clash with `bayID` from `start` to `end` (handed-over jobs free the bay). */
    fun bayConflicts(jobs: List<Job>, bayID: String, start: Long, end: Long, excludeID: String? = null): List<Job> =
        jobs.filter { it.id != excludeID && jobBayID(it) == bayID && it.status != JobStatus.DONE && start < it.end && it.start < end }

    /** A car physically in the studio occupies its bay until it is handed over. */
    private fun occupyRank(status: JobStatus): Int? = when (status) {
        JobStatus.IN_PROGRESS -> 0
        JobStatus.CHECKED_IN -> 1
        JobStatus.PENDING -> 2
        JobStatus.READY -> 3
        else -> null
    }

    /**
     * Apžvalga: every active zone with its active bays and the car in each,
     * built only from the synced zones, bays and jobs (same rule as web
     * `workshopBoard` and iOS `Zones.workshopBoard`).
     */
    fun workshopBoard(zones: List<Zone>, bays: List<Bay>, jobs: List<Job>): List<BoardZone> {
        val inside = jobs.filter { occupyRank(it.status) != null }.groupBy { jobBayID(it) }
        return activeZones(zones).map { zone ->
            BoardZone(zone, zoneBays(bays, zone.id).map { bay ->
                val cars = (inside[bay.id] ?: emptyList()).sortedWith(compareBy<Job>({ occupyRank(it.status) ?: 9 }, { it.start }))
                BoardBay(bay, cars.firstOrNull(), maxOf(0, cars.size - 1))
            })
        }
    }

    /**
     * The zone a service belongs to: the one set in the price list if it still
     * exists, otherwise inferred from the name (washing → Plovykla, film and
     * colour change → Klijavimas, the rest → Detailingas). null = every zone.
     */
    fun serviceZoneID(service: ServiceItem, zones: List<Zone>): String? {
        val active = activeZones(zones).map { it.id }.toSet()
        service.zoneId?.let { if (it in active) return it }
        val name = service.name.lowercase()
        val guess = when {
            Regex("plovim|wash|мойк").containsMatchIn(name) -> "zone-plovykla"
            Regex("klijav|ppf|plėvel|spalvos keitim|wrap|оклей|плёнк|пленк").containsMatchIn(name) -> "zone-klijavimas"
            else -> "zone-detailingas"
        }
        return guess.takeIf { it in active }
    }

    /** Services offered in a zone, in price-list order (services without a zone are offered everywhere). */
    fun servicesInZone(services: List<ServiceItem>, zoneID: String, zones: List<Zone>): List<ServiceItem> =
        services.filter { service -> serviceZoneID(service, zones).let { it == null || it == zoneID } }
}

/** Today's bookings in a zone that are not in yet, earliest first. */
fun zoneQueue(zoneID: String, bays: List<Bay>, jobs: List<Job>, now: Long = System.currentTimeMillis()): List<Job> {
    val ids = bays.filter { it.zoneId == zoneID }.map { it.id }.toSet()
    return jobs.filter { it.status == JobStatus.SCHEDULED && Zones.jobBayID(it) in ids && sameDay(it.start, now) }.sortedBy { it.start }
}

/** The next booking in a bay today (shown on a free bay). */
fun nextBooking(bayID: String, jobs: List<Job>, now: Long = System.currentTimeMillis()): Job? =
    jobs.filter { it.status == JobStatus.SCHEDULED && Zones.jobBayID(it) == bayID && sameDay(it.start, now) && it.end > now }.minByOrNull { it.start }

private fun sameDay(a: Long, b: Long): Boolean {
    val x = java.util.Calendar.getInstance().apply { timeInMillis = a }
    val y = java.util.Calendar.getInstance().apply { timeInMillis = b }
    return x.get(java.util.Calendar.YEAR) == y.get(java.util.Calendar.YEAR) && x.get(java.util.Calendar.DAY_OF_YEAR) == y.get(java.util.Calendar.DAY_OF_YEAR)
}

data class BoardBay(val bay: Bay, val job: Job?, val more: Int)

data class BoardZone(val zone: Zone, val bays: List<BoardBay>) {
    val occupied: Int get() = bays.count { it.job != null }
}
