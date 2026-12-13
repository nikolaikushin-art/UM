package com.rork.uniquedetailingopsandroid

import com.rork.uniquedetailingopsandroid.data.CashClosing
import com.rork.uniquedetailingopsandroid.data.CashClosings
import com.rork.uniquedetailingopsandroid.data.Job
import com.rork.uniquedetailingopsandroid.data.JobStatus
import com.rork.uniquedetailingopsandroid.data.Offer
import com.rork.uniquedetailingopsandroid.data.OfferKind
import com.rork.uniquedetailingopsandroid.data.Payment
import com.rork.uniquedetailingopsandroid.data.PaymentMethod
import com.rork.uniquedetailingopsandroid.data.Pricing
import com.rork.uniquedetailingopsandroid.data.StaffRole
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.time.LocalDate
import java.time.ZoneId

/** Offers and discounts; the same cases as web (pricing.test.ts). */
class PricingTest {
    private val job = Job(id = "j", vehicle = "BMW", plate = "", customerName = "", customerPhone = "+370 600 00001", service = "Poliravimas", bay = 1,
        start = 0, end = 1, price = 10000, status = JobStatus.SCHEDULED, assignedTo = "")
    private val noon = LocalDate.of(2026, 12, 13).atTime(12, 0).atZone(ZoneId.systemDefault()).toInstant().toEpochMilli()

    @Test
    fun offerDiscountNeverExceedsPrice() {
        assertEquals(2000, Pricing.offerDiscount(Offer(name = "a", kind = OfferKind.PERCENT, value = 20), 10000))
        assertEquals(5000, Pricing.offerDiscount(Offer(name = "b", kind = OfferKind.AMOUNT, value = 9000), 5000))
    }

    @Test
    fun offerRulesDatesServicesCodesLoyalty() {
        val winter = Offer(name = "Žiema", value = 10, startsOn = "2026-12-01", endsOn = "2026-12-13", services = listOf("Poliravimas"))
        assertNull(Pricing.offerBlock(winter, "Poliravimas", noon, 0))
        assertEquals(Pricing.OfferBlock.SERVICE, Pricing.offerBlock(winter, "Plovimas", noon, 0))
        assertEquals(Pricing.OfferBlock.ENDED, Pricing.offerBlock(winter.copy(endsOn = "2026-12-12"), "Poliravimas", noon, 0))
        assertEquals(Pricing.OfferBlock.CODE, Pricing.offerBlock(winter.copy(code = "ZIEMA"), "Poliravimas", noon, 0))
        assertNull(Pricing.offerBlock(winter.copy(code = "ZIEMA"), "Poliravimas", noon, 0, "ziema"))
        assertEquals(Pricing.OfferBlock.VISITS, Pricing.offerBlock(winter.copy(minVisits = 3), "Poliravimas", noon, 2))
        val best = Pricing.applicableOffers(listOf(winter, Offer(name = "Big", kind = OfferKind.AMOUNT, value = 3000)), "Poliravimas", noon, 0, 10000)
        assertEquals("Big", best.first().offer.name)
    }

    @Test
    fun manualDiscountLimits() {
        assertEquals(Pricing.DiscountBlock.REASON, Pricing.manualDiscountBlock(job, 500, " ", StaffRole.RECEPTION))
        assertNull(Pricing.manualDiscountBlock(job, 1000, "Vėlavimas", StaffRole.RECEPTION))
        assertEquals(Pricing.DiscountBlock.NEEDS_MANAGER, Pricing.manualDiscountBlock(job, 1001, "Vėlavimas", StaffRole.RECEPTION))
        assertNull(Pricing.manualDiscountBlock(job, 5000, "Vėlavimas", StaffRole.MANAGER))
        assertEquals(Pricing.DiscountBlock.OVER_PRICE, Pricing.manualDiscountBlock(job, 10001, "x", StaffRole.MANAGER))
        val done = job.copy(status = JobStatus.DONE)
        assertEquals(Pricing.DiscountBlock.HANDED_OVER, Pricing.manualDiscountBlock(done, 100, "x", StaffRole.RECEPTION))
        assertFalse(Pricing.canChangeDiscount(done, StaffRole.RECEPTION))
        assertTrue(Pricing.canChangeDiscount(done, StaffRole.MANAGER))
        assertFalse(Pricing.canChangeDiscount(job, StaffRole.MASTER))
    }

    @Test
    fun visitsAndCashUp() {
        val jobs = listOf(job.copy(id = "1", status = JobStatus.DONE), job.copy(id = "2", status = JobStatus.DONE, customerPhone = "37060000001"), job.copy(id = "3"))
        assertEquals(2, Pricing.clientVisits(jobs, null, "+370 600 00001"))
        val payments = listOf(
            Payment(jobID = "1", amount = 5000, method = PaymentMethod.CARD, date = 100),
            Payment(jobID = "1", amount = 2000, method = PaymentMethod.CASH, date = 200),
            Payment(jobID = "1", amount = -2000, method = PaymentMethod.CASH, date = 300, refundOf = "x"),
            Payment(jobID = "1", amount = 999, method = PaymentMethod.CASH, date = 5000),
        )
        val cash = Pricing.cashUp(payments, 0, 1000)
        assertEquals(7000, cash.received); assertEquals(2000, cash.refunded); assertEquals(5000, cash.net)
        assertEquals(0, cash.byMethod[PaymentMethod.CASH])
    }

    @Test
    fun cashClosingRules() {
        val closed = listOf(CashClosing(day = "2026-12-12", expected = 0, counted = 0, difference = 0))
        assertEquals(CashClosings.Block.ALREADY_CLOSED, CashClosings.block(closed, "2026-12-12", 100, 100, "", "2026-12-13"))
        assertEquals(CashClosings.Block.FUTURE, CashClosings.block(closed, "2026-12-14", 100, 100, "", "2026-12-13"))
        assertEquals(CashClosings.Block.NOTE, CashClosings.block(closed, "2026-12-13", 100, 90, " ", "2026-12-13"))
        assertNull(CashClosings.block(closed, "2026-12-13", 100, 90, "Grąža", "2026-12-13"))
        assertNull(CashClosings.block(closed, "2026-12-13", 100, 100, "", "2026-12-13"))
        val (from, to) = CashClosings.dayRange("2026-03-29")
        assertEquals("2026-03-29", CashClosings.dayKey(from))
        assertTrue(to > from)
    }

    @Test
    fun offerEditorValidation() {
        assertEquals(null, Pricing.offerError(emptyList(), Offer(name = "Žiema", value = 10)))
        assertTrue(Pricing.offerError(emptyList(), Offer(name = " ", value = 10)) != null)
        assertTrue(Pricing.offerError(emptyList(), Offer(name = "a", value = 101)) != null)
        assertTrue(Pricing.offerError(listOf(Offer(id = "x", name = "ŽIEMA", value = 5)), Offer(name = "žiema", value = 10)) != null)
        assertTrue(Pricing.offerError(emptyList(), Offer(name = "a", value = 10, startsOn = "2026-12-10", endsOn = "2026-12-01")) != null)
    }
}
