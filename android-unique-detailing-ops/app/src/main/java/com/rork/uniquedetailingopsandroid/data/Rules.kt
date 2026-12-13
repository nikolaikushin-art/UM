package com.rork.uniquedetailingopsandroid.data

/*
 * Business rules of an order, in one place: the store refuses what breaks them
 * and the screens use them to show only the actions that make sense.
 * Same rules as web (src/lib/rules.ts) and iOS (Models/Rules.swift).
 */
object Rules {
    fun canCheckIn(status: JobStatus) = status == JobStatus.SCHEDULED
    fun canCompleteWork(status: JobStatus) =
        status == JobStatus.CHECKED_IN || status == JobStatus.PENDING || status == JobStatus.IN_PROGRESS
    fun canHandOver(status: JobStatus) = status == JobStatus.READY

    /** Statuses a booking may be set to directly ("ready" and "done" have their own flow). */
    val directStatuses = listOf(JobStatus.SCHEDULED, JobStatus.CHECKED_IN, JobStatus.PENDING, JobStatus.IN_PROGRESS)

    enum class DeleteBlock { PAYMENTS, INVOICE }

    /** An order with money on it or an issued invoice is bookkeeping: never deleted. */
    fun deleteJobBlock(job: Job, payments: List<Payment>): DeleteBlock? = when {
        payments.any { it.jobID == job.id } -> DeleteBlock.PAYMENTS
        job.invoice != null -> DeleteBlock.INVOICE
        else -> null
    }

    /** A payment is refundable once: positive and not refunded already. */
    fun canRefund(payment: Payment, payments: List<Payment>) =
        payment.amount > 0 && payment.refundOf == null && payments.none { it.refundOf == payment.id }

    fun fitsStock(onHand: Double, quantity: Double) = quantity > 0 && quantity <= onHand + 1e-9
}
