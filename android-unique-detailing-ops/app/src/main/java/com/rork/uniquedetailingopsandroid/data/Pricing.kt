package com.rork.uniquedetailingopsandroid.data

import kotlinx.serialization.SerialName
import kotlinx.serialization.Serializable
import java.time.Instant
import java.time.LocalDate
import java.time.ZoneId
import kotlin.math.floor
import kotlin.math.roundToInt

/*
 * Prices, offers and discounts — the same rules as web (src/lib/pricing.ts)
 * and iOS (Models/Pricing.swift).
 *  - a discount is never negative and never more than the price;
 *  - the front desk gives a manual discount up to 10 %; more needs a manager;
 *  - after handover only a manager changes the discount;
 *  - an offer is snapshotted on the order (offerId, offerName), so editing or
 *    deleting the offer later never reprices an order.
 * Offers are the synced `offers` collection, edited on web/desktop (Studio → Offers).
 */

@Serializable
enum class OfferKind { @SerialName("percent") PERCENT, @SerialName("amount") AMOUNT }

@Serializable
data class Offer(
    val id: String = newId(),
    val name: String,
    val kind: OfferKind = OfferKind.PERCENT,
    /** Percent (1–100) for PERCENT, cents for AMOUNT. */
    val value: Int,
    /** Empty = every service (orders store the service by name). */
    val services: List<String> = emptyList(),
    /** ISO dates (yyyy-MM-dd), inclusive; null = open-ended. */
    val startsOn: String? = null,
    val endsOn: String? = null,
    val code: String = "",
    /** Loyalty: completed visits the client needs (0 = anyone). */
    val minVisits: Int = 0,
    val active: Boolean = true,
    val createdAt: String = "",
)

data class OfferMatch(val offer: Offer, val discount: Int)

object Pricing {
    const val FRONT_DESK_MANUAL_LIMIT_PERCENT = 10

    enum class OfferBlock { INACTIVE, NOT_STARTED, ENDED, SERVICE, VISITS, CODE }

    enum class DiscountBlock(private val tr: Tr) {
        NEGATIVE(Tr("Neteisinga suma.", "Invalid amount.", "Неверная сумма.")),
        OVER_PRICE(Tr("Nuolaida negali viršyti kainos.", "The discount cannot exceed the price.", "Скидка не может превышать цену.")),
        NEEDS_MANAGER(Tr(
            "Administratorius gali suteikti iki $FRONT_DESK_MANUAL_LIMIT_PERCENT % — didesnei nuolaidai reikia vadovo.",
            "The front desk may give up to $FRONT_DESK_MANUAL_LIMIT_PERCENT% — a bigger discount needs a manager.",
            "Администратор может дать до $FRONT_DESK_MANUAL_LIMIT_PERCENT % — для большей скидки нужен руководитель.",
        )),
        HANDED_OVER(Tr(
            "Atiduoto užsakymo nuolaidą keičia tik vadovas.",
            "Only a manager changes the discount of a handed-over order.",
            "Скидку выданного заказа меняет только руководитель.",
        )),
        REASON(Tr("Nurodykite nuolaidos priežastį.", "Give a reason for the discount.", "Укажите причину скидки."));

        val message: String get() = tr.value
    }

    private fun day(iso: String): LocalDate? = runCatching { LocalDate.parse(iso.take(10)) }.getOrNull()

    fun offerBlock(offer: Offer, service: String, date: Long, clientVisits: Int, code: String = ""): OfferBlock? {
        if (!offer.active) return OfferBlock.INACTIVE
        val today = Instant.ofEpochMilli(date).atZone(ZoneId.systemDefault()).toLocalDate()
        offer.startsOn?.let(::day)?.let { if (today.isBefore(it)) return OfferBlock.NOT_STARTED }
        offer.endsOn?.let(::day)?.let { if (today.isAfter(it)) return OfferBlock.ENDED }
        if (offer.services.isNotEmpty() && service !in offer.services) return OfferBlock.SERVICE
        if (clientVisits < offer.minVisits) return OfferBlock.VISITS
        if (offer.code.isNotBlank() && !offer.code.trim().equals(code.trim(), ignoreCase = true)) return OfferBlock.CODE
        return null
    }

    fun offerDiscount(offer: Offer, price: Int): Int {
        if (price <= 0) return 0
        val raw = when (offer.kind) {
            OfferKind.PERCENT -> (price * offer.value.coerceIn(0, 100) / 100.0).roundToInt()
            OfferKind.AMOUNT -> offer.value.coerceAtLeast(0)
        }
        return minOf(raw, price)
    }

    /** Offers that apply, best first (ones needing a code only when it is named). */
    fun applicableOffers(offers: List<Offer>, service: String, date: Long, clientVisits: Int, price: Int, code: String = ""): List<OfferMatch> =
        offers
            .filter { offerBlock(it, service, date, clientVisits, code) == null }
            .map { OfferMatch(it, offerDiscount(it, price)) }
            .filter { it.discount > 0 }
            .sortedWith(compareByDescending<OfferMatch> { it.discount }.thenBy { it.offer.name })

    fun manualDiscountBlock(job: Job, amount: Int, reason: String, role: StaffRole): DiscountBlock? {
        if (amount < 0) return DiscountBlock.NEGATIVE
        if (amount > job.price) return DiscountBlock.OVER_PRICE
        if (job.status == JobStatus.DONE && role != StaffRole.MANAGER) return DiscountBlock.HANDED_OVER
        if (amount > 0 && reason.isBlank()) return DiscountBlock.REASON
        if (role != StaffRole.MANAGER && amount > floor(job.price * FRONT_DESK_MANUAL_LIMIT_PERCENT / 100.0).toInt()) return DiscountBlock.NEEDS_MANAGER
        return null
    }

    /** Validation for the offer editor (same as web). */
    fun offerError(offers: List<Offer>, offer: Offer): String? = when {
        offer.name.isBlank() -> L10n.t("Įveskite pavadinimą.", "Enter a name.", "Введите название.")
        offer.kind == OfferKind.PERCENT && offer.value !in 1..100 -> L10n.t("Procentas nuo 1 iki 100.", "Percent from 1 to 100.", "Процент от 1 до 100.")
        offer.kind == OfferKind.AMOUNT && offer.value <= 0 -> L10n.t("Suma turi būti didesnė už nulį.", "The amount must be above zero.", "Сумма должна быть больше нуля.")
        offer.startsOn != null && offer.endsOn != null && offer.endsOn < offer.startsOn -> L10n.t("Pabaiga negali būti anksčiau už pradžią.", "The end cannot be before the start.", "Конец не может быть раньше начала.")
        offers.any { it.id != offer.id && it.name.trim().equals(offer.name.trim(), ignoreCase = true) } -> L10n.t("Tokia akcija jau yra.", "An offer with this name exists.", "Такая акция уже есть.")
        else -> null
    }

    fun canChangeDiscount(job: Job, role: StaffRole): Boolean =
        role == StaffRole.MANAGER || (role == StaffRole.RECEPTION && job.status != JobStatus.DONE)

    fun discountPercent(price: Int, discount: Int): Int =
        if (price > 0) (discount * 100.0 / price).roundToInt() else 0

    /** Completed (handed-over) orders of the client, excluding `excludeJobID`. */
    fun clientVisits(jobs: List<Job>, clientID: String?, phone: String, excludeJobID: String? = null): Int {
        val digits = phone.filter { it.isDigit() }
        return jobs.count { job ->
            job.id != excludeJobID && job.status == JobStatus.DONE &&
                ((clientID != null && job.clientID == clientID) || (digits.isNotEmpty() && job.customerPhone.filter { it.isDigit() } == digits))
        }
    }

    data class CashUp(val byMethod: Map<PaymentMethod, Int>, val received: Int, val refunded: Int, val count: Int) {
        val net: Int get() = received - refunded
    }

    /** Takings between `from` (inclusive) and `to` (exclusive), by method, refunds apart. */
    fun cashUp(payments: List<Payment>, from: Long, to: Long): CashUp {
        val inRange = payments.filter { it.date in from until to }
        return CashUp(
            byMethod = inRange.groupBy { it.method }.mapValues { (_, list) -> list.sumOf { it.amount } },
            received = inRange.filter { it.amount >= 0 }.sumOf { it.amount },
            refunded = inRange.filter { it.amount < 0 }.sumOf { -it.amount },
            count = inRange.size,
        )
    }
}

/**
 * End-of-day cash closing: the counted drawer against the system's cash for
 * that day. Written once per day, never edited (the server keeps it append-only).
 */
@Serializable
data class CashClosing(
    val id: String = newId(),
    /** Local day, yyyy-MM-dd. */
    val day: String,
    val expected: Int,
    val counted: Int,
    val difference: Int,
    val note: String = "",
    val closedBy: String = "",
    val closedAt: String = "",
)

object CashClosings {
    enum class Block(private val tr: Tr) {
        ALREADY_CLOSED(Tr("Ši diena jau uždaryta.", "This day is already closed.", "Этот день уже закрыт.")),
        FUTURE(Tr("Būsimos dienos uždaryti negalima.", "A future day cannot be closed.", "Нельзя закрыть будущий день.")),
        NEGATIVE(Tr("Įveskite suskaičiuotą sumą.", "Enter the counted amount.", "Введите посчитанную сумму.")),
        NOTE(Tr("Suma nesutampa — parašykite priežastį.", "The amounts differ — write the reason.", "Суммы не совпадают — укажите причину."));

        val message: String get() = tr.value
    }

    fun dayKey(millis: Long): String = Instant.ofEpochMilli(millis).atZone(ZoneId.systemDefault()).toLocalDate().toString()

    /** [start of day, start of next day) in local time, DST-safe. */
    fun dayRange(day: String): Pair<Long, Long> {
        val date = LocalDate.parse(day)
        val zone = ZoneId.systemDefault()
        return date.atStartOfDay(zone).toInstant().toEpochMilli() to date.plusDays(1).atStartOfDay(zone).toInstant().toEpochMilli()
    }

    fun closingFor(closings: List<CashClosing>, day: String): CashClosing? = closings.firstOrNull { it.day == day }

    fun block(closings: List<CashClosing>, day: String, expected: Int, counted: Int, note: String, today: String): Block? = when {
        closingFor(closings, day) != null -> Block.ALREADY_CLOSED
        day > today -> Block.FUTURE
        counted < 0 -> Block.NEGATIVE
        counted != expected && note.isBlank() -> Block.NOTE
        else -> null
    }
}
