package com.rork.uniquedetailingopsandroid.data

import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import org.json.JSONArray
import org.json.JSONObject
import java.net.HttpURLConnection
import java.net.URL
import java.net.URLEncoder

/**
 * Staff side of the client pages (backend/sync/public.ts): publish a photo
 * report or a warranty certificate for an order, sell and redeem gift cards.
 * Same calls as web (lib/publicLinks.ts) and iOS (Services/PublicLinks.swift).
 */
class PublicLinks(private val credentials: () -> Pair<SyncConfig?, String?>) {

    class Failure(val status: Int) : Exception("HTTP $status") {
        /** A message a person can act on. */
        val text: String
            get() = when (status) {
                0 -> L10n.t("Nėra ryšio su serveriu. Patikrinkite internetą.", "No connection to the server. Check the internet.", "Нет связи с сервером. Проверьте интернет.")
                401 -> L10n.t("Prisijunkite iš naujo ir bandykite dar kartą.", "Sign in again and retry.", "Войдите заново и повторите.")
                403 -> L10n.t("Jūsų rolė to daryti neleidžia.", "Your role doesn't allow this.", "Ваша роль этого не позволяет.")
                404 -> L10n.t("Užsakymas dar nesinchronizuotas. Palaukite kelias sekundes.", "The order hasn't synced yet. Wait a few seconds.", "Заказ ещё не синхронизирован. Подождите пару секунд.")
                409 -> L10n.t("Nepakanka likučio (kupono sumos ar abonemento vizitų).", "Not enough left (gift card balance or package visits).", "Недостаточно остатка (суммы сертификата или визитов абонемента).")
                410 -> L10n.t("Kuponas ar abonementas nebegalioja.", "The gift card or package is no longer valid.", "Сертификат или абонемент больше не действует.")
                else -> L10n.t("Nepavyko. Bandykite dar kartą.", "That didn't work. Try again.", "Не получилось. Попробуйте ещё раз.")
            }
    }

    enum class Product(val wire: String, val defaultYears: Int) {
        CERAMIC("ceramic", 3), PPF("ppf", 5), WRAP("wrap", 3), TINT("tint", 5), POLISH("polish", 1), INTERIOR("interior", 1);

        val title: String
            get() = when (this) {
                CERAMIC -> L10n.t("Keraminė danga", "Ceramic coating", "Керамическое покрытие")
                PPF -> L10n.t("Apsauginė plėvelė (PPF)", "Paint protection film (PPF)", "Защитная плёнка (PPF)")
                WRAP -> L10n.t("Spalvos keitimo plėvelė", "Colour change wrap", "Плёнка для смены цвета")
                TINT -> L10n.t("Langų tamsinimas", "Window tint", "Тонировка стёкол")
                POLISH -> L10n.t("Kėbulo poliravimas", "Paint correction", "Полировка кузова")
                INTERIOR -> L10n.t("Salono apsauga", "Interior protection", "Защита салона")
            }

        companion object {
            /** A guess from the service name, so the usual case is one tap. */
            fun guess(service: String): Product {
                val name = service.lowercase()
                return when {
                    "ppf" in name -> PPF
                    "spalvos keitim" in name || "wrap" in name -> WRAP
                    "tamsin" in name || "tint" in name -> TINT
                    "kerami" in name || "nano" in name || "dang" in name -> CERAMIC
                    "salon" in name || "interjer" in name -> INTERIOR
                    "polirav" in name -> POLISH
                    else -> CERAMIC
                }
            }
        }
    }

    data class Gift(val token: String, val code: String, val amount: Int, val balance: Int, val recipient: String, val validUntil: Long?) {
        val isExpired: Boolean get() = (validUntil ?: Long.MAX_VALUE) < System.currentTimeMillis()
    }

    data class Package(val token: String, val code: String, val title: String, val visits: Int, val remaining: Int, val client: String, val validUntil: Long?) {
        val isExpired: Boolean get() = (validUntil ?: Long.MAX_VALUE) < System.currentTimeMillis()
    }

    /** Online booking settings: on/off, opening hours (weekday 0 = Sunday; absent = closed), review link, note. */
    data class BookingSettings(
        val enabled: Boolean = true,
        val hours: Map<Int, Pair<String, String>> = emptyMap(),
        val reviewUrl: String = "",
        val bookingNote: String = "",
    )

    val available: Boolean get() = credentials().first != null

    private suspend fun call(path: String, method: String = "GET", body: JSONObject? = null): String = withContext(Dispatchers.IO) {
        val (config, token) = credentials()
        config ?: throw Failure(0)
        val base = config.url.trim().trimEnd('/')
        val connection = try {
            (URL(base + path).openConnection() as HttpURLConnection)
        } catch (_: Exception) {
            throw Failure(0)
        }
        try {
            connection.requestMethod = method
            connection.connectTimeout = 15_000
            connection.readTimeout = 30_000
            connection.setRequestProperty("apikey", config.anonKey.trim())
            connection.setRequestProperty("x-studio-key", config.studioKey.trim())
            connection.setRequestProperty("Content-Type", "application/json")
            token?.let { connection.setRequestProperty("x-user-token", it) }
            if (body != null) {
                connection.doOutput = true
                connection.outputStream.use { it.write(body.toString().toByteArray()) }
            }
            val status = try {
                connection.responseCode
            } catch (_: Exception) {
                throw Failure(0)
            }
            if (status !in 200..299) throw Failure(status)
            connection.inputStream.bufferedReader().use { it.readText() }
        } finally {
            connection.disconnect()
        }
    }

    private fun parseDate(value: String?): Long? = value?.let { runCatching { java.time.Instant.parse(it).toEpochMilli() }.getOrNull() }

    suspend fun publishReport(jobId: String): String {
        val answer = JSONObject(call("/public/publish", "POST", JSONObject().put("kind", "report").put("jobId", jobId)))
        return reportUrl(answer.getString("token"))
    }

    suspend fun publishCertificate(jobId: String, product: Product, years: Int): Pair<String, String> {
        val answer = JSONObject(
            call("/public/publish", "POST", JSONObject().put("kind", "certificate").put("jobId", jobId).put("product", product.wire).put("years", years)),
        )
        return certificateUrl(answer.getString("token")) to answer.optString("number")
    }

    suspend fun createGift(amount: Int, recipient: String, buyer: String, message: String, months: Int): Pair<String, String> {
        val answer = JSONObject(
            call(
                "/public/gift",
                "POST",
                JSONObject().put("amount", amount).put("recipient", recipient).put("buyer", buyer).put("message", message).put("months", months),
            ),
        )
        return giftUrl(answer.getString("token")) to answer.optString("code")
    }

    suspend fun redeemGift(code: String, amount: Int): Int =
        JSONObject(call("/public/redeem", "POST", JSONObject().put("code", code.uppercase()).put("amount", amount))).optInt("balance")

    suspend fun createPackage(title: String, visits: Int, amount: Int, client: String, months: Int): Pair<String, String> {
        val answer = JSONObject(
            call(
                "/public/package",
                "POST",
                JSONObject().put("title", title).put("visits", visits).put("amount", amount).put("client", client).put("months", months),
            ),
        )
        return packageUrl(answer.getString("token")) to answer.optString("code")
    }

    /** One visit off a package: title, remaining, visits. */
    suspend fun markVisit(code: String): Triple<String, Int, Int> {
        val answer = JSONObject(call("/public/visit", "POST", JSONObject().put("code", code.uppercase())))
        return Triple(answer.optString("title"), answer.optInt("remaining"), answer.optInt("visits"))
    }

    suspend fun packages(): List<Package> {
        val rows = JSONArray(call("/public/links?kind=package"))
        return (0 until rows.length()).mapNotNull { index ->
            val row = rows.getJSONObject(index)
            if (row.optBoolean("revoked")) return@mapNotNull null
            val data = row.optJSONObject("data") ?: return@mapNotNull null
            Package(
                token = row.getString("token"),
                code = data.optString("code"),
                title = data.optString("title"),
                visits = data.optInt("visits"),
                remaining = data.optInt("remaining"),
                client = data.optString("client"),
                validUntil = parseDate(data.optString("validUntil").ifBlank { null }),
            )
        }
    }

    /** Pay rates (manager only; kept on the server outside sync). */
    suspend fun payrollRates(): Map<String, Payroll.Rate> = parseRates(JSONObject(call("/private/payroll")).optJSONObject("rates"))

    suspend fun savePayrollRates(rates: Map<String, Payroll.Rate>): Map<String, Payroll.Rate> {
        val body = JSONObject()
        for ((id, rate) in rates) body.put(id, JSONObject().put("percent", rate.percent).put("base", rate.base))
        return parseRates(JSONObject(call("/private/payroll", "POST", JSONObject().put("rates", body))).optJSONObject("rates"))
    }

    private fun parseRates(obj: JSONObject?): Map<String, Payroll.Rate> = buildMap {
        obj ?: return@buildMap
        for (id in obj.keys()) {
            val entry = obj.optJSONObject(id) ?: continue
            put(id, Payroll.Rate(entry.optDouble("percent", 0.0), entry.optInt("base", 0)))
        }
    }

    suspend fun bookingSettings(): BookingSettings {
        val obj = JSONObject(call("/public/settings"))
        val hoursObj = obj.optJSONObject("hours")
        val hours = buildMap {
            for (day in 0..6) {
                val pair = hoursObj?.optJSONArray(day.toString()) ?: continue
                if (pair.length() == 2) put(day, pair.getString(0) to pair.getString(1))
            }
        }
        val review = obj.optString("reviewUrl")
        return BookingSettings(
            enabled = obj.optBoolean("enabled", true),
            hours = hours,
            reviewUrl = if (review == obj.optString("defaultReviewUrl")) "" else review,
            bookingNote = obj.optString("bookingNote"),
        )
    }

    suspend fun saveBookingSettings(settings: BookingSettings) {
        val hours = JSONObject()
        for (day in 0..6) {
            val pair = settings.hours[day]
            hours.put(day.toString(), if (pair == null) JSONObject.NULL else JSONArray(listOf(pair.first, pair.second)))
        }
        call(
            "/public/settings",
            "POST",
            JSONObject()
                .put("enabled", settings.enabled)
                .put("hours", hours)
                .put("reviewUrl", settings.reviewUrl.trim())
                .put("bookingNote", settings.bookingNote.trim()),
        )
    }

    suspend fun revoke(token: String) {
        call("/public/revoke", "POST", JSONObject().put("token", token))
    }

    suspend fun gifts(): List<Gift> {
        val rows = JSONArray(call("/public/links?kind=gift"))
        return (0 until rows.length()).mapNotNull { index ->
            val row = rows.getJSONObject(index)
            if (row.optBoolean("revoked")) return@mapNotNull null
            val data = row.optJSONObject("data") ?: return@mapNotNull null
            Gift(
                token = row.getString("token"),
                code = data.optString("code"),
                amount = data.optInt("amount"),
                balance = data.optInt("balance"),
                recipient = data.optString("recipient"),
                validUntil = parseDate(data.optString("validUntil").ifBlank { null }),
            )
        }
    }

    /** Links already made for an order (on any device): report url, certificate url and number. */
    suspend fun existing(jobId: String): Triple<String?, String?, String> {
        val rows = runCatching { JSONArray(call("/public/links?ref=${URLEncoder.encode(jobId, "UTF-8")}")) }.getOrNull()
            ?: return Triple(null, null, "")
        var report: String? = null
        var certificate: String? = null
        var number = ""
        for (index in 0 until rows.length()) {
            val row = rows.getJSONObject(index)
            if (row.optBoolean("revoked")) continue
            when (row.optString("kind")) {
                "report" -> if (report == null) report = reportUrl(row.getString("token"))
                "certificate" -> if (certificate == null) {
                    certificate = certificateUrl(row.getString("token"))
                    number = row.optJSONObject("data")?.optString("number").orEmpty()
                }
            }
        }
        return Triple(report, certificate, number)
    }

    companion object {
        /** Where clients open the pages. */
        const val SITE = "https://umw-web.vercel.app"
        fun reportUrl(token: String) = "$SITE/r/$token"
        fun certificateUrl(token: String) = "$SITE/c/$token"
        fun giftUrl(token: String) = "$SITE/g/$token"
        fun packageUrl(token: String) = "$SITE/p/$token"
        const val BOOKING_URL = "$SITE/book"
        const val STUDIO_URL = "$SITE/studio"

        private fun hello(first: String, lt: Boolean = true) = if (first.isBlank()) "" else if (lt) ", $first" else " $first"

        fun reportMessage(first: String, vehicle: String, url: String) = L10n.t(
            "Sveiki${hello(first)}! Jūsų $vehicle paruoštas. Darbų nuotraukos ir ataskaita: $url\nAčiū, kad renkatės Unique Motorworks!",
            "Hello${hello(first, false)}! Your $vehicle is ready. Photos and the work report: $url\nThank you for choosing Unique Motorworks!",
            "Здравствуйте${hello(first)}! Ваш $vehicle готов. Фото и отчёт о работе: $url\nСпасибо, что выбрали Unique Motorworks!",
        )

        fun certificateMessage(first: String, vehicle: String, url: String) = L10n.t(
            "Sveiki${hello(first)}! Jūsų $vehicle garantijos sertifikatas: $url\nJį galite atsisiųsti PDF formatu.",
            "Hello${hello(first, false)}! The warranty certificate for your $vehicle: $url\nYou can download it as a PDF.",
            "Здравствуйте${hello(first)}! Гарантийный сертификат на ваш $vehicle: $url\nЕго можно скачать в PDF.",
        )

        fun packageMessage(url: String) = L10n.t(
            "Jūsų Unique Motorworks abonementas: $url",
            "Your Unique Motorworks package: $url",
            "Ваш абонемент Unique Motorworks: $url",
        )

        fun giftMessage(url: String) = L10n.t(
            "Jūsų Unique Motorworks dovanų kuponas: $url",
            "Your Unique Motorworks gift card: $url",
            "Ваш подарочный сертификат Unique Motorworks: $url",
        )

        /** WhatsApp with the text ready; null when the number can't be dialled. */
        fun whatsApp(phone: String, text: String): String? {
            val digits = phone.filter { it.isDigit() }.let { d ->
                when {
                    phone.trim().startsWith("+") -> d
                    d.startsWith("00") -> d.drop(2)
                    d.startsWith("8") && d.length == 9 -> "370" + d.drop(1)
                    d.startsWith("6") && d.length == 8 -> "370$d"
                    else -> d
                }
            }
            if (digits.length < 8) return null
            return "https://wa.me/$digits?text=${URLEncoder.encode(text, "UTF-8").replace("+", "%20")}"
        }
    }
}
