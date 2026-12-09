package com.rork.uniquedetailingopsandroid

import com.rork.uniquedetailingopsandroid.data.AppLanguage
import com.rork.uniquedetailingopsandroid.data.Fmt
import com.rork.uniquedetailingopsandroid.data.L10n
import com.rork.uniquedetailingopsandroid.data.SeedData
import com.rork.uniquedetailingopsandroid.data.WireDates
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/** Pure-JVM checks of the rules every platform must agree on. */
class StudioDataTest {
    private val nbsp = ' '

    @Test
    fun moneyIsEuroCents() {
        assertEquals("1${nbsp}499,99${nbsp}€", Fmt.money(149_999))
        assertEquals(149_999, Fmt.parseMoney("1499,99"))
        assertEquals(149_999, Fmt.parseMoney("1 499.99 €"))
        assertEquals(17_500, Fmt.parseMoney("175"))
        assertNull(Fmt.parseMoney("abc"))
        // 21 % PVM inside a VAT-inclusive price.
        assertEquals(1_909, Fmt.vatIncluded(11_000))
    }

    @Test
    fun techniciansNeverSeeAmounts() {
        assertEquals("Likutis ••• neapmokėtas", Fmt.hideMoney("Likutis 70${nbsp}€ neapmokėtas"))
        assertEquals("Mokėjimas •••", Fmt.hideMoney("Mokėjimas 1${nbsp}499,99${nbsp}€"))
        assertEquals("Boksas 2", Fmt.hideMoney("Boksas 2"))
    }

    @Test
    fun priceOnRequestForZero() {
        L10n.language = AppLanguage.LT
        assertEquals("Kaina derinama", Fmt.servicePrice(0))
        L10n.language = AppLanguage.EN
        assertEquals("Price on request", Fmt.servicePrice(0))
        L10n.language = AppLanguage.LT
    }

    @Test
    fun lithuanianPhonesNormalise() {
        assertEquals("+37061672999", Fmt.normalizePhone("8 616 72999").filter { it == '+' || it.isDigit() })
        assertEquals("+37061672999", Fmt.normalizePhone("+370 616 72999").filter { it == '+' || it.isDigit() })
    }

    @Test
    fun wireDatesMatchWebAndIos() {
        val millis = WireDates.parse("2026-12-07T05:30:00.000Z")!!
        assertEquals("2026-12-07T05:30:00.000Z", WireDates.format(millis))
        // iOS writes whole seconds, sometimes microseconds.
        assertEquals(millis, WireDates.parse("2026-12-07T05:30:00Z"))
        assertEquals(millis, WireDates.parse("2026-12-07T05:30:00.000000Z"))
    }

    @Test
    fun priceListMatchesTheWebsiteAndOtherPlatforms() {
        val services = SeedData.services
        assertEquals(17, services.size)
        assertEquals(17, services.map { it.id }.toSet().size)
        assertTrue(services.all { Regex("^5e100000-0000-0000-0000-0000000000\\d{2}$").matches(it.id) })
        fun price(name: String) = services.first { it.name == name }.price
        assertEquals(11_000, price("Detalus automobilio valymas"))
        assertEquals(25_000, price("Apsauginės kėbulo dangos padengimas"))
        assertEquals(17_000, price("Cheminis salono valymas"))
        // Homepage offers are "+ PVM": stored VAT-inclusive, shown net like the site.
        assertEquals(18_150, price("Žibintų priežiūra"))
        assertEquals(41_140, price("Kėbulo priežiūra"))
        assertEquals(48_400, price("Kėbulo priežiūra TOP"))
        assertEquals(21_780, price("Interjero priežiūra TOP"))
        L10n.language = AppLanguage.LT
        assertEquals("150${nbsp}€ + PVM", Fmt.netPriceLabel(18_150))
        assertEquals("340${nbsp}€ + PVM", Fmt.netPriceLabel(41_140))
        assertTrue(services.all { it.price >= 0 })
    }
}
