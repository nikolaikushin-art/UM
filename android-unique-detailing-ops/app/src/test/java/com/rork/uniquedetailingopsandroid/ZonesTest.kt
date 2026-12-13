package com.rork.uniquedetailingopsandroid

import com.rork.uniquedetailingopsandroid.data.DeleteCheck
import com.rork.uniquedetailingopsandroid.data.Job
import com.rork.uniquedetailingopsandroid.data.JobStatus
import com.rork.uniquedetailingopsandroid.data.StructureError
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
}
