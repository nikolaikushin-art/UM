package com.rork.uniquedetailingopsandroid

import com.rork.uniquedetailingopsandroid.data.InvoiceRecord
import com.rork.uniquedetailingopsandroid.data.Job
import com.rork.uniquedetailingopsandroid.data.JobStatus
import com.rork.uniquedetailingopsandroid.data.Payment
import com.rork.uniquedetailingopsandroid.data.PaymentMethod
import com.rork.uniquedetailingopsandroid.data.Rules
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/** Order rules; the same cases as web (rules.test.ts). */
class RulesTest {
    private val job = Job(id = "j", vehicle = "BMW", plate = "", customerName = "", customerPhone = "", service = "", bay = 1,
        start = 0, end = 1, price = 100, status = JobStatus.SCHEDULED, assignedTo = "")

    @Test
    fun lifecycleInOrder() {
        assertTrue(Rules.canCheckIn(JobStatus.SCHEDULED))
        assertFalse(Rules.canCompleteWork(JobStatus.SCHEDULED))
        assertTrue(Rules.canCompleteWork(JobStatus.IN_PROGRESS))
        assertFalse(Rules.canHandOver(JobStatus.IN_PROGRESS))
        assertTrue(Rules.canHandOver(JobStatus.READY))
        assertFalse(JobStatus.DONE in Rules.directStatuses)
    }

    @Test
    fun ordersWithMoneyOrInvoiceAreKept() {
        val paid = Payment(jobID = "j", amount = 100, method = PaymentMethod.entries.first())
        assertEquals(Rules.DeleteBlock.PAYMENTS, Rules.deleteJobBlock(job, listOf(paid)))
        assertEquals(Rules.DeleteBlock.INVOICE, Rules.deleteJobBlock(job.copy(invoice = InvoiceRecord(number = 1, sentTo = "")), emptyList()))
        assertNull(Rules.deleteJobBlock(job, emptyList()))
    }

    @Test
    fun refundOnceAndStockLimit() {
        val paid = Payment(id = "p", jobID = "j", amount = 100, method = PaymentMethod.entries.first())
        assertTrue(Rules.canRefund(paid, listOf(paid)))
        val refund = paid.copy(id = "r", amount = -100, refundOf = "p")
        assertFalse(Rules.canRefund(paid, listOf(paid, refund)))
        assertFalse(Rules.canRefund(refund, listOf(paid, refund)))
        assertTrue(Rules.fitsStock(2.0, 2.0))
        assertFalse(Rules.fitsStock(2.0, 2.5))
    }
}
