package com.rork.uniquedetailingopsandroid

import com.rork.uniquedetailingopsandroid.data.Job
import com.rork.uniquedetailingopsandroid.data.JobStatus
import com.rork.uniquedetailingopsandroid.data.Lead
import com.rork.uniquedetailingopsandroid.data.LeadSource
import com.rork.uniquedetailingopsandroid.data.ServiceItem
import com.rork.uniquedetailingopsandroid.data.WinBack
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test
import java.time.LocalDateTime
import java.time.ZoneId
import java.util.Calendar

/** "Time to come back"; the same cases as web (winback.test.ts) and iOS. */
class WinBackTest {
    private fun at(y: Int, m: Int, d: Int, h: Int = 14) = LocalDateTime.of(y, m, d, h, 0).atZone(ZoneId.systemDefault()).toInstant().toEpochMilli()
    private val now = at(2026, 12, 20, 12)

    private fun job(phone: String, completed: Long, service: String = "Plovimas", price: Int = 10000, status: JobStatus = JobStatus.DONE) = Job(
        vehicle = "BMW X5", plate = "", customerName = "Jonas Petraitis", customerPhone = phone, service = service, bay = 1,
        start = completed, end = completed, price = price, status = status, assignedTo = "",
        completedAt = if (status == JobStatus.DONE) completed else null,
    )

    private val services = listOf(
        ServiceItem(name = "Keramika", price = 1, hours = 1.0, steps = emptyList(), repeatMonths = 12),
        ServiceItem(name = "Plovimas", price = 1, hours = 1.0, steps = emptyList()),
    )

    private fun rows(jobs: List<Job>, leads: List<Lead> = emptyList()) = WinBack.rows(jobs, services, leads, emptyList(), now)

    @Test
    fun repeatDueWithin30Days() {
        val result = rows(listOf(job("+37060000001", at(2026, 1, 5), "Keramika")))
        assertEquals(1, result.size)
        assertEquals(WinBack.Kind.REPEAT, result[0].kind)
        assertEquals("Keramika", result[0].service)
    }

    @Test
    fun repeatAheadIsNotQuiet() {
        assertTrue(rows(listOf(job("+37060000001", at(2026, 3, 1), "Keramika"))).isEmpty())
        assertEquals(listOf(WinBack.Kind.QUIET), rows(listOf(job("+37060000001", at(2025, 8, 1), "Keramika"))).map { it.kind })
    }

    @Test
    fun quietWindow() {
        val result = rows(listOf(job("+37060000002", at(2026, 4, 1)), job("+37060000003", at(2026, 11, 1)), job("+37060000004", at(2023, 1, 1))))
        assertEquals(listOf("+37060000002"), result.map { it.phone })
        assertEquals(8, result[0].months)
    }

    @Test
    fun bookedOrInvitedClientsDropOff() {
        val jobs = listOf(
            job("+37060000005", at(2026, 4, 1)),
            job("+37060000005", at(2026, 12, 28), status = JobStatus.SCHEDULED),
            job("+37060000006", at(2026, 4, 1)),
            job("+37060000007", at(2026, 4, 1)),
            job("+37060000008", at(2026, 4, 1)),
        )
        val leads = listOf(
            Lead(fullName = "", phone = "860000006", source = LeadSource.PHONE, createdAt = at(2026, 6, 1)),
            Lead(fullName = "", phone = "+370 600 00007", source = LeadSource.REPEAT_VISIT, createdAt = at(2026, 12, 1), isConverted = true),
            Lead(fullName = "", phone = "+37060000008", source = LeadSource.REPEAT_VISIT, createdAt = at(2026, 9, 1), isConverted = true),
        )
        assertEquals(listOf("+37060000008"), rows(jobs, leads).map { it.phone })
    }

    @Test
    fun repeatsFirstThenBySpend() {
        val result = rows(listOf(job("+37060000010", at(2026, 4, 1), price = 5000), job("+37060000011", at(2026, 4, 1), price = 90000), job("+37060000012", at(2026, 1, 2), "Keramika")))
        assertEquals(listOf("+37060000012", "+37060000011", "+37060000010"), result.map { it.phone })
    }

    @Test
    fun inviteTextAndLead() {
        val row = rows(listOf(job("+37060000001", at(2026, 1, 5), "Keramika"))).first()
        val text = WinBack.text(row, "Unique Motorworks", "https://umw.lt/book")
        assertTrue(text.contains("Jonas"))
        assertFalse(text.contains("Petraitis"))
        assertTrue(text.contains("https://umw.lt/book"))
        val lead = WinBack.lead(row, "WhatsApp", now)
        assertEquals(LeadSource.REPEAT_VISIT, lead.source)
        assertEquals(23, Calendar.getInstance().apply { timeInMillis = lead.callbackAt!! }.get(Calendar.DAY_OF_MONTH))
        assertTrue(rows(listOf(job("+37060000001", at(2026, 1, 5), "Keramika")), listOf(lead)).isEmpty())
    }

    @Test
    fun wholeMonths() {
        assertEquals(0, WinBack.monthsBetween(at(2026, 1, 31), at(2026, 2, 28)))
        assertEquals(6, WinBack.monthsBetween(at(2026, 1, 15), at(2026, 7, 15)))
    }
}

/** The lock-screen notification follows the order this person is working on (same cases as iOS). */
class WorkNotificationTest {
    private fun job(who: String, status: JobStatus, start: Long) = Job(
        vehicle = "Audi Q7", plate = "", customerName = "Rūta K.", customerPhone = "+37060000001", service = "Poliravimas", bay = 2,
        start = start, end = start + 4 * 3_600_000, price = 1, status = status, assignedTo = who,
        steps = listOf(true, false, false).mapIndexed { index, done -> com.rork.uniquedetailingopsandroid.data.ChecklistStep(title = "Žingsnis ${index + 1}", isDone = done) },
    )

    @Test
    fun picksMyOrderInTheBay() {
        val me = com.rork.uniquedetailingopsandroid.data.StaffMember(fullName = "Tomas Kazlauskas", email = "t@um.lt", initials = "TK")
        val now = System.currentTimeMillis()
        val jobs = listOf(
            job("Kitas Meistras", JobStatus.IN_PROGRESS, now - 7_200_000),
            job("tomas  kazlauskas", JobStatus.SCHEDULED, now - 9_000_000),
            job("Tomas Kazlauskas", JobStatus.IN_PROGRESS, now - 3_600_000),
        )
        val target = com.rork.uniquedetailingopsandroid.ui.components.WorkNotification.target(jobs, me)!!
        assertEquals(jobs[2].id, target.jobId)
        assertEquals(1, target.done)
        assertEquals(3, target.total)
        assertEquals("Žingsnis 2", target.step)
        assertEquals(null, com.rork.uniquedetailingopsandroid.ui.components.WorkNotification.target(listOf(job("Tomas Kazlauskas", JobStatus.READY, now)), me))
    }
}

/** Same cases as web clientInsights.test.ts and iOS. */
class ClientInsightsTest {
    private fun at(y: Int, m: Int, d: Int) = LocalDateTime.of(y, m, d, 14, 0).atZone(ZoneId.systemDefault()).toInstant().toEpochMilli()
    private val now = LocalDateTime.of(2026, 12, 20, 12, 0).atZone(ZoneId.systemDefault()).toInstant().toEpochMilli()
    private val services = listOf(
        ServiceItem(name = "Keramika", price = 1, hours = 1.0, steps = emptyList(), repeatMonths = 12),
        ServiceItem(name = "PPF", price = 1, hours = 1.0, steps = emptyList(), repeatMonths = 24),
        ServiceItem(name = "Plovimas", price = 1, hours = 1.0, steps = emptyList()),
    )
    private fun job(service: String, at: Long, price: Int = 10000, discount: Int = 0, status: JobStatus = JobStatus.DONE, car: String = "car-1", vehicle: String = "Audi Q7") = Job(
        vehicle = vehicle, plate = "", customerName = "", customerPhone = "", service = service, bay = 1, start = at, end = at,
        price = price, discount = discount, status = status, assignedTo = "", vehicleID = car, completedAt = if (status == JobStatus.DONE) at else null,
    )

    @Test
    fun handedOverOrdersOnly() {
        val result = com.rork.uniquedetailingopsandroid.data.ClientInsights.of(
            listOf(job("Plovimas", at(2026, 1, 10), 5000), job("Keramika", at(2026, 6, 1), 90000, 10000), job("Plovimas", at(2026, 12, 28), 6000, status = JobStatus.SCHEDULED)),
            services, now,
        )
        assertEquals(85000, result.spent)
        assertEquals(2, result.visits)
        assertEquals(42500, result.average)
        assertEquals(6000, result.upcoming)
    }

    @Test
    fun planPerCarLatestWins() {
        val result = com.rork.uniquedetailingopsandroid.data.ClientInsights.of(
            listOf(job("Keramika", at(2025, 1, 5)), job("Keramika", at(2026, 1, 5)), job("Keramika", at(2025, 12, 1), car = "car-2", vehicle = "BMW X5"), job("PPF", at(2026, 3, 1))),
            services, now,
        )
        assertEquals(listOf("BMW X5", "Audi Q7", "Audi Q7"), result.plan.map { it.vehicle })
        assertEquals(listOf("Keramika", "Keramika", "PPF"), result.plan.map { it.service })
        assertEquals(
            listOf(com.rork.uniquedetailingopsandroid.data.ClientInsights.PlanState.OVERDUE, com.rork.uniquedetailingopsandroid.data.ClientInsights.PlanState.SOON, com.rork.uniquedetailingopsandroid.data.ClientInsights.PlanState.OK),
            result.plan.map { it.state },
        )
    }
}
