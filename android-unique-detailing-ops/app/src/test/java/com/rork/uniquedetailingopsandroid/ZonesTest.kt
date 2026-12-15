package com.rork.uniquedetailingopsandroid

import com.rork.uniquedetailingopsandroid.data.DeleteCheck
import com.rork.uniquedetailingopsandroid.data.Job
import com.rork.uniquedetailingopsandroid.data.JobStatus
import com.rork.uniquedetailingopsandroid.data.StructureError
import com.rork.uniquedetailingopsandroid.data.ServiceItem
import com.rork.uniquedetailingopsandroid.data.Zones
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/** Zona → Boksas rules; the same cases as web (zones.test.ts). */
class ZonesTest {
    private fun job(bay: Int, status: JobStatus = JobStatus.SCHEDULED, bayId: String? = null, start: Long = 10, end: Long = 20) = Job(
        vehicle = "BMW", plate = "", customerName = "", customerPhone = "", service = "", bay = bay, bayId = bayId,
        start = start, end = end, price = 0, status = status, assignedTo = "",
    )

    @Test
    fun defaultsOnceAndLegacyBaysInDetailingas() {
        val (zones, bays) = Zones.missingStructure(emptyList(), emptyList(), listOf(job(1), job(2)), initialized = false)
        assertEquals(listOf("Plovykla", "Detailingas", "Klijavimas"), zones.map { it.name })
        assertEquals("zone-detailingas", bays.first { it.id == "bay-2" }.zoneId)
        assertTrue(Zones.missingStructure(emptyList(), emptyList(), emptyList(), initialized = true).first.isEmpty())
        val (_, extra) = Zones.missingStructure(Zones.defaultZones(), Zones.defaultBays(), listOf(job(5), job(5), job(2)), true)
        assertEquals(listOf("bay-5"), extra.map { it.id })
    }

    @Test
    fun workshopBoardPutsCarsInTheirBaysAndGrows() {
        var board = Zones.workshopBoard(Zones.defaultZones(), Zones.defaultBays(), emptyList())
        assertEquals(listOf("Plovykla", "Detailingas", "Klijavimas"), board.map { it.zone.name })
        assertEquals(listOf(2, 3, 2), board.map { it.bays.size })
        val jobs = listOf(
            job(1, JobStatus.CHECKED_IN, "bay-plovykla-1").copy(vehicle = "Audi A6"),
            job(2, JobStatus.READY, start = 5).copy(vehicle = "Old"),
            job(2, JobStatus.IN_PROGRESS, start = 9).copy(vehicle = "Tesla 3"),
            job(1, JobStatus.SCHEDULED, "bay-klijavimas-1"),
            job(2, JobStatus.DONE, "bay-klijavimas-2"),
        )
        board = Zones.workshopBoard(Zones.defaultZones(), Zones.defaultBays(), jobs)
        assertEquals("Audi A6", board[0].bays[0].job?.vehicle)
        assertEquals("Tesla 3", board[1].bays[1].job?.vehicle)
        assertEquals(1, board[1].bays[1].more)
        assertEquals(listOf(1, 1, 0), board.map { it.occupied })
        val zones = Zones.defaultZones() + Zones.defaultZones()[0].copy(id = "z4", name = "Poliravimas", order = 4)
        val bays = Zones.defaultBays() + (1..6).map { Zones.defaultBays()[0].copy(id = "p$it", zoneId = "z4", name = "Boksas $it", order = it) }
        board = Zones.workshopBoard(zones, bays, listOf(job(0, JobStatus.PENDING, "p6")))
        assertEquals("Poliravimas", board.last().zone.name)
        assertEquals(6, board.last().bays.size)
        assertEquals(1, board.last().occupied)
    }

    @Test
    fun labelsAndBookableBays() {
        assertEquals("Detailingas · Boksas 2", Zones.placeLabel(Zones.defaultZones(), Zones.defaultBays(), job(2)))
        val zones = Zones.defaultZones().map { if (it.name == "Klijavimas") it.copy(active = false) else it }
        val bays = Zones.defaultBays().map { if (it.id == "bay-plovykla-2") it.copy(active = false) else it }
        assertEquals(listOf("bay-plovykla-1", "bay-1", "bay-2", "bay-3"), Zones.calendarBays(zones, bays).filter { it.bookable }.map { it.id })
    }

    @Test
    fun namesAndDeletion() {
        assertEquals(StructureError.DUPLICATE, Zones.zoneNameError(Zones.defaultZones(), " plovykla "))
        assertNull(Zones.bayNameError(Zones.defaultBays(), "zone-plovykla", "Boksas 3"))
        assertEquals(StructureError.DUPLICATE, Zones.bayNameError(Zones.defaultBays(), "zone-plovykla", "boksas 1"))
        assertEquals(DeleteCheck.Blocked(1), Zones.checkDeleteBay(listOf(job(1)), "bay-1"))
        assertEquals(DeleteCheck.Allowed(true), Zones.checkDeleteBay(listOf(job(1, JobStatus.DONE)), "bay-1"))
        assertEquals(DeleteCheck.Allowed(false), Zones.checkDeleteZone(listOf(job(2)), Zones.defaultBays(), "zone-plovykla"))
        assertEquals(listOf("Boksas 3", "Boksas 4"), Zones.nextBayNames(Zones.defaultBays(), "zone-plovykla", 2))
    }

    @Test
    fun clashesGoByBayIdNotName() {
        val jobs = listOf(job(0, bayId = "bay-plovykla-1"))
        assertTrue(Zones.bayConflicts(jobs, "bay-1", 10, 20).isEmpty())
        assertEquals(1, Zones.bayConflicts(jobs, "bay-plovykla-1", 15, 25).size)
    }

    @Test
    fun servicesBelongToAZone() {
        val zones = Zones.defaultZones()
        fun svc(name: String, zoneId: String? = null) = ServiceItem(name = name, price = 0, hours = 1.0, steps = emptyList(), zoneId = zoneId)
        assertEquals("zone-plovykla", Zones.serviceZoneID(svc("Išorės plovimas"), zones))
        assertEquals("zone-klijavimas", Zones.serviceZoneID(svc("PPF apsauginė plėvelė"), zones))
        assertEquals("zone-detailingas", Zones.serviceZoneID(svc("Keraminė danga"), zones))
        assertEquals("zone-detailingas", Zones.serviceZoneID(svc("Išorės plovimas", "zone-detailingas"), zones))
        assertEquals("zone-detailingas", Zones.serviceZoneID(svc("Keraminė danga", "zone-gone"), zones))
        val list = listOf(svc("Plovimas"), svc("Poliravimas"), svc("Spalvos keitimas plėvele"))
        assertEquals(listOf("Plovimas"), Zones.servicesInZone(list, "zone-plovykla", zones).map { it.name })
        assertEquals(listOf("Spalvos keitimas plėvele"), Zones.servicesInZone(list, "zone-klijavimas", zones).map { it.name })
    }
}
