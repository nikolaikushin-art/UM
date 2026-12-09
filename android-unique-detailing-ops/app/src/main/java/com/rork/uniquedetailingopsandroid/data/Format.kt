package com.rork.uniquedetailingopsandroid.data

import java.text.SimpleDateFormat
import java.util.Calendar
import java.util.Date
import java.util.Locale
import kotlin.math.abs
import kotlin.math.max

/**
 * Every readout in the app goes through here, so money, time and quantities
 * follow the language chosen in the studio rather than the device's.
 */
object Fmt {
    private val locale: Locale
        get() = L10n.locale

    private const val NBSP = '\u00A0'

    private fun grouped(value: Int): String {
        val text = abs(value).toString().reversed().chunked(3).joinToString(NBSP.toString()).reversed()
        return if (value < 0) "−$NBSP$text" else text
    }

    /** Studio currency. Every amount in the app is an `Int` number of **cents**. */
    const val CURRENCY = "€"

    /** Standard Lithuanian VAT (PVM) rate, percent. Studio prices include VAT. */
    const val VAT_RATE_PERCENT = 21

    /** "1 240 €" / "12,50 €" — cents shown only when there are any. */
    fun money(cents: Int): String = "${moneyNumber(cents)}$NBSP$CURRENCY"

    /** Catalogue price: the amount, or "price on request" when it is agreed per car (0). */
    fun servicePrice(cents: Int): String =
        if (cents > 0) money(cents) else L10n.t("Kaina derinama", "Price on request", "Цена по договорённости")

    /** Hides euro amounts for roles that may not see money ("Likutis 70 €" → "Likutis •••"). */
    fun hideMoney(text: String): String = Regex("-?\\d[\\d\\s\u00A0.,]*\\s?€").replace(text, "•••")

    /** The same price as the website shows it: "150 € + PVM" (net of 21 % VAT). */
    fun netPriceLabel(cents: Int): String {
        val net = money(cents - vatIncluded(cents))
        return L10n.t("$net + PVM", "$net + VAT", "$net + НДС")
    }

    /** Number part of [money]: "1 240" / "12,50". */
    fun moneyNumber(cents: Int): String {
        val absolute = abs(cents)
        val whole = grouped(absolute / 100)
        val rest = absolute % 100
        val body = if (rest == 0) whole else "$whole," + rest.toString().padStart(2, '0')
        return if (cents < 0) "−$body" else body
    }

    /** Plain editable value for a text field: "1240" / "12,50". */
    fun moneyInput(cents: Int): String {
        if (cents == 0) return ""
        val absolute = abs(cents)
        val rest = absolute % 100
        val body = if (rest == 0) "${absolute / 100}" else "${absolute / 100}," + rest.toString().padStart(2, '0')
        return if (cents < 0) "-$body" else body
    }

    /** Machine-readable amount for CSV exports: "1240.00". */
    fun moneyExport(cents: Int): String {
        val sign = if (cents < 0) "-" else ""
        return "$sign${abs(cents) / 100}." + (abs(cents) % 100).toString().padStart(2, '0')
    }

    /** Parses "12,50", "12.5", "1 240 €" into cents; null when it is not an amount. */
    fun parseMoney(text: String): Int? {
        var cleaned = text.filter { it.isDigit() || it == ',' || it == '.' || it == '-' }.replace(',', '.')
        if (cleaned.isEmpty()) return null
        val last = cleaned.lastIndexOf('.')
        if (last >= 0) cleaned = cleaned.substring(0, last).replace(".", "") + cleaned.substring(last)
        val value = cleaned.toBigDecimalOrNull() ?: return null
        return value.movePointRight(2).setScale(0, java.math.RoundingMode.HALF_UP).toInt()
    }

    /**
     * Normalises a phone number to E.164, mirroring the iOS validator:
     * `+370 612 34567`, `8 612 34567` and `612 34567` all become `+37061234567`;
     * foreign numbers keep their `+` / `00` country code. Anything that does not
     * look like a phone is returned trimmed, unchanged.
     */
    fun normalizePhone(value: String): String {
        val trimmed = value.trim()
        var digits = trimmed.filter { it.isDigit() }
        if (digits.isEmpty()) return trimmed
        val international = trimmed.startsWith("+") || digits.startsWith("00")
        if (digits.startsWith("00")) digits = digits.drop(2)
        return when {
            digits.startsWith("370") && digits.length == 11 -> "+$digits"
            international && digits.length in 8..15 -> "+$digits"
            digits.length == 9 && digits.startsWith("8") -> "+370" + digits.drop(1)
            digits.length == 8 -> "+370$digits"
            else -> trimmed
        }
    }

    /** VAT contained in a VAT-inclusive amount, in cents. */
    fun vatIncluded(cents: Int): Int = Math.round(cents * VAT_RATE_PERCENT.toDouble() / (100 + VAT_RATE_PERCENT)).toInt()

    /** "45 900 km" — a missing reading is «—», never a fabricated zero. */
    fun mileage(value: Int): String = if (value <= 0) "—" else L10n.t("${grouped(value)}${NBSP}km", "${grouped(value)}${NBSP}km", "${grouped(value)}${NBSP}км")

    /** "1,5" / "2" — quantity without a trailing ".0" on whole numbers. */
    fun decimal(value: Double): String {
        val rounded = Math.round(value).toDouble()
        return if (abs(value - rounded) < 0.01) rounded.toInt().toString()
        else String.format(locale, "%.1f", value)
    }

    fun quantity(value: Double, unit: String): String = "${decimal(value)} $unit"

    /** "3 val. 42 min." — compact duration. */
    fun duration(seconds: Int): String {
        val safe = max(seconds, 0)
        val hours = safe / 3600
        val minutes = (safe % 3600) / 60
        return when {
            hours > 0 -> L10n.t("${hours} val. ${minutes} min.", "${hours}h ${minutes}m", "${hours} ч ${minutes} мин")
            minutes > 0 -> L10n.t("${minutes} min.", "${minutes}m", "${minutes} мин")
            else -> L10n.t("${safe} s", "${safe}s", "${safe} сек")
        }
    }

    /** "02:14:09" — live shift and step timers. */
    fun clock(seconds: Int): String {
        val safe = max(seconds, 0)
        val h = safe / 3600
        val m = (safe % 3600) / 60
        val s = safe % 60
        return if (h > 0) String.format(Locale.ROOT, "%02d:%02d:%02d", h, m, s)
        else String.format(Locale.ROOT, "%02d:%02d", m, s)
    }

    fun time(millis: Long): String = SimpleDateFormat("HH:mm", Locale.ROOT).format(Date(millis))

    /** Locale-correct pattern for a skeleton ("dMMMM" → "MMMM d 'd'." in Lithuanian). */
    private fun pattern(skeleton: String): String =
        android.text.format.DateFormat.getBestDateTimePattern(locale, skeleton)

    /** "rugsėjo 12 d." / "12 September" */
    fun longDate(millis: Long): String = SimpleDateFormat(pattern("dMMMM"), locale).format(Date(millis))

    /** "2026 m. rugsėjo 12 d." — invoice header date. */
    fun invoiceDate(millis: Long): String =
        SimpleDateFormat(pattern("dMMMMyyyy"), locale).format(Date(millis))

    /** "rugs. 12 d. 14:30" — history timeline stamp. */
    fun historyDate(millis: Long): String =
        SimpleDateFormat(pattern("dMMMHHmm"), locale).format(Date(millis))

    fun weekdayName(millis: Long): String =
        SimpleDateFormat("EEEE", locale).format(Date(millis))
            .replaceFirstChar { it.uppercase() }

    fun shortWeekday(millis: Long): String =
        SimpleDateFormat("EE", locale).format(Date(millis))
            .replaceFirstChar { it.uppercase() }

    /** "09:30–12:00" — the order's window. */
    fun timeRange(start: Long, end: Long): String = "${time(start)}–${time(end)}"

    fun isSameDay(a: Long, b: Long): Boolean {
        val left = Calendar.getInstance().apply { timeInMillis = a }
        val right = Calendar.getInstance().apply { timeInMillis = b }
        return left.get(Calendar.YEAR) == right.get(Calendar.YEAR) &&
            left.get(Calendar.DAY_OF_YEAR) == right.get(Calendar.DAY_OF_YEAR)
    }

    fun startOfDay(millis: Long = System.currentTimeMillis()): Long =
        Calendar.getInstance().apply {
            timeInMillis = millis
            set(Calendar.HOUR_OF_DAY, 0)
            set(Calendar.MINUTE, 0)
            set(Calendar.SECOND, 0)
            set(Calendar.MILLISECOND, 0)
        }.timeInMillis

    /** Monday-based week start, as the studio's reports expect. */
    fun startOfWeek(millis: Long = System.currentTimeMillis()): Long =
        Calendar.getInstance().apply {
            timeInMillis = startOfDay(millis)
            firstDayOfWeek = Calendar.MONDAY
            set(Calendar.DAY_OF_WEEK, Calendar.MONDAY)
        }.timeInMillis

    fun startOfMonth(millis: Long = System.currentTimeMillis()): Long =
        Calendar.getInstance().apply {
            timeInMillis = startOfDay(millis)
            set(Calendar.DAY_OF_MONTH, 1)
        }.timeInMillis

    fun addDays(millis: Long, days: Int): Long =
        Calendar.getInstance().apply {
            timeInMillis = millis
            add(Calendar.DAY_OF_YEAR, days)
        }.timeInMillis

    fun at(hour: Int, minute: Int, dayOffset: Int = 0): Long =
        Calendar.getInstance().apply {
            timeInMillis = startOfDay()
            add(Calendar.DAY_OF_YEAR, dayOffset)
            set(Calendar.HOUR_OF_DAY, hour)
            set(Calendar.MINUTE, minute)
        }.timeInMillis
}
