package com.rork.uniquedetailingopsandroid.data

import java.text.Normalizer
import java.util.Calendar

/**
 * Assistant language understanding — pure functions, no data access, no network.
 *
 * Line-for-line the same algorithm as the web (assistantNlu.ts) and iOS
 * (AssistantNlu.swift), reading the same generated vocabulary, so a sentence is
 * understood identically everywhere. shared/assistant/cases.json runs on both
 * the web and this file.
 */
object AssistantNlu {

    data class Data(
        val services: List<String>,
        val staff: List<String>,
        val customers: List<String>,
        val items: List<String>,
    )

    data class Parsed(
        val raw: String,
        val tokens: List<String>,
        val intent: String?,
        val intentScore: Int,
        val ranking: List<String>,
        val plate: String?,
        val phone: String?,
        val amount: Double?,
        val hour: Int?,
        val minute: Int?,
        val dayOffset: Int?,
        val period: String?,
        val method: String?,
        val status: String?,
        val verb: String?,
        val section: String?,
        val language: String?,
        val theme: String?,
        val question: Boolean,
        val pronoun: Boolean,
        val service: Int,
        val staff: Int,
        val customers: List<Int>,
        val item: Int,
        /** "urgent" | "serious" | "casual" — null is ordinary work talk. */
        val tone: String? = null,
        /** The person called Senis by name (seni, senuk, senukai). */
        val wake: Boolean = false,
        /** "po 2 val." / "in 30 min" / "через час" in minutes. */
        val inMinutes: Int? = null,
    )

    /* ------------------------------------------------------------ matching */

    private val MARKS = Regex("\\p{M}+")
    private val NON_WORD = Regex("[^\\p{L}\\p{N}+]+")

    fun fold(text: String): String = MARKS.replace(Normalizer.normalize(text.lowercase(), Normalizer.Form.NFD), "")

    fun tokenize(text: String): List<String> =
        NON_WORD.replace(fold(text), " ").trim().split(" ").filter { it.isNotEmpty() }

    /** Optimal string alignment distance (Levenshtein + adjacent swaps). */
    fun osa(a: String, b: String): Int {
        val d = Array(a.length + 1) { i -> IntArray(b.length + 1) { j -> if (i == 0) j else if (j == 0) i else 0 } }
        for (i in 1..a.length) {
            for (j in 1..b.length) {
                val cost = if (a[i - 1] == b[j - 1]) 0 else 1
                var value = minOf(d[i - 1][j] + 1, d[i][j - 1] + 1, d[i - 1][j - 1] + cost)
                if (i > 1 && j > 1 && a[i - 1] == b[j - 2] && a[i - 2] == b[j - 1]) value = minOf(value, d[i - 2][j - 2] + 1)
                d[i][j] = value
            }
        }
        return d[a.length][b.length]
    }

    fun wordMatches(token: String, word: String): Boolean {
        if (word.endsWith("$")) return token == word.dropLast(1)
        if (token.startsWith(word)) return true
        if (word.length >= 5 && token.length >= word.length - 1) {
            for (length in (word.length - 1)..(word.length + 1)) {
                if (length <= token.length && osa(token.substring(0, length), word) <= 1) return true
            }
        }
        return false
    }

    /** Weight of an entry when it matches the tokens, 0 when it doesn't. */
    fun entryWeight(tokens: List<String>, entry: String): Int {
        val strong = entry.startsWith("!")
        val words = (if (strong) entry.drop(1) else entry).split(" ")
        var start = 0
        while (start + words.size <= tokens.size) {
            var all = true
            for (k in words.indices) {
                if (!wordMatches(tokens[start + k], words[k])) { all = false; break }
            }
            if (all) return (if (strong) 2 else 1) + (words.size - 1)
            start++
        }
        return 0
    }

    fun anyMatch(tokens: List<String>, entries: List<String>): Boolean = entries.any { entryWeight(tokens, it) > 0 }

    /** Keys of a group ranked by score (ties keep the vocabulary's order). */
    fun rank(tokens: List<String>, group: List<Pair<String, List<String>>>): List<Pair<String, Int>> =
        group.mapIndexed { order, (key, entries) -> Triple(key, order, entries.sumOf { entryWeight(tokens, it) }) }
            .filter { it.third > 0 }
            .sortedWith(compareByDescending<Triple<String, Int, Int>> { it.third }.thenBy { it.second })
            .map { it.first to it.third }

    fun firstKey(tokens: List<String>, group: List<Pair<String, List<String>>>): String? =
        group.firstOrNull { anyMatch(tokens, it.second) }?.first

    /* ------------------------------------------------------------ names */

    fun nameStem(word: String): String = when {
        word.length <= 3 -> word
        word.length <= 5 -> word.substring(0, 3)
        else -> word.substring(0, maxOf(4, word.length - 2))
    }

    /** Lithuanian names change their ending (Tomas → Tomui, Tomo): compare stems. */
    private fun nameWordHit(tokens: List<String>, word: String): Boolean = tokens.any { token ->
        token.length >= 3 && (
            token == word ||
                (token.length <= word.length + 3 && (token.startsWith(nameStem(word)) || (word.length >= 4 && token.length >= 4 && nameStem(token) == nameStem(word))))
            )
    }

    /** Indices of the names with the most matching words (empty when none match). */
    fun matchNames(tokens: List<String>, names: List<String>, minWord: Int = 3): List<Int> {
        var best = 0
        var hits = mutableListOf<Int>()
        names.forEachIndexed { index, name ->
            val words = tokenize(name).filter { it.length >= minWord }
            val count = words.count { nameWordHit(tokens, it) }
            if (count == 0) return@forEachIndexed
            if (count > best) { best = count; hits = mutableListOf(index) } else if (count == best) hits.add(index)
        }
        return hits
    }

    fun matchService(tokens: List<String>, services: List<String>): Int {
        val targets = AssistantLexicon.serviceAliases.filter { entryWeight(tokens, it.first) > 0 }.map { it.second }
        val longTokens = tokens.filter { it.length >= 4 }
        var best = -1
        var bestScore = 0
        var bestRatio = 0.0
        services.forEachIndexed { index, name ->
            val folded = fold(name)
            val words = tokenize(name).filter { it.length >= 4 }
            var score = words.count { nameWordHit(longTokens, it) }
            for (target in targets) if (folded.contains(target)) score += 1
            if (tokens.contains("top") && folded.contains("top")) score += 1
            if (score == 0) return@forEachIndexed
            val ratio = score.toDouble() / maxOf(1, words.size)
            if (score > bestScore || (score == bestScore && ratio > bestRatio)) {
                best = index; bestScore = score; bestRatio = ratio
            }
        }
        return best
    }

    /* ------------------------------------------------------------ entities */

    private val PLATE = Regex("(?<![A-Za-z])([A-Za-z]{3})([\\s-]?)(\\d{3})(?!\\d)")
    private val PHONE = Regex("\\+?\\d[\\d\\s-]{6,}\\d")
    private val CLOCK = Regex("(?<!\\d)([01]?\\d|2[0-3])[:.](\\d{2})(?!\\d)")
    private val HOURS = Regex("(?iu)(?<!\\d)([01]?\\d|2[0-3])\\s?(?:val|valand|h|час)(?![\\p{L}])")
    private val AT_HOUR = Regex("(?iu)(?:^|\\s)(?:at|nuo|в|к)\\s+([01]?\\d|2[0-3])(?![\\d:.])")
    private val ISO_DATE = Regex("(?<!\\d)(20\\d{2})-(\\d{1,2})-(\\d{1,2})(?!\\d)")
    private val SHORT_DATE = Regex("(?<!\\d)(\\d{1,2})-(\\d{1,2})(?!\\d)")
    private val NUMBER = Regex("(?<![\\d.,])(\\d+(?:[.,]\\d{1,2})?)(?!\\d)")
    private val IN_TIME = Regex("(?iu)(?:^|\\s)(?:po|in|через)\\s+(\\d{1,3})\\s*(min\\p{L}*|val\\p{L}*|h|hours?|час\\p{L}*|мин\\p{L}*)(?![\\p{L}])")

    data class Found(val value: String, val text: String)

    fun findPlate(raw: String): Found? {
        for (match in PLATE.findAll(raw)) {
            val letters = match.groupValues[1]
            if (match.groupValues[2] == " " && letters != letters.uppercase()) continue
            return Found((letters + match.groupValues[3]).uppercase(), match.value)
        }
        return null
    }

    fun findPhone(raw: String): Found? {
        val match = PHONE.find(raw) ?: return null
        val digits = match.value.filter { it.isDigit() }
        if (digits.length < 8) return null
        return Found((if (match.value.trim().startsWith("+")) "+" else "") + digits, match.value)
    }

    private fun dayStart(millis: Long): Long = Calendar.getInstance().apply {
        timeInMillis = millis
        set(Calendar.HOUR_OF_DAY, 0); set(Calendar.MINUTE, 0); set(Calendar.SECOND, 0); set(Calendar.MILLISECOND, 0)
    }.timeInMillis

    private fun dateOf(year: Int, month: Int, day: Int): Long = Calendar.getInstance().apply {
        clear(); set(year, month - 1, day, 0, 0, 0)
    }.timeInMillis

    private fun daysBetween(from: Long, to: Long): Int = Math.round((dayStart(to) - dayStart(from)) / 86_400_000.0).toInt()

    /* ------------------------------------------------------------ parse */

    fun understand(raw: String, data: Data, now: Long = System.currentTimeMillis()): Parsed {
        val tokens = tokenize(raw)
        val ranking = rank(tokens, AssistantLexicon.intents)

        var rest = raw
        val plate = findPlate(raw)
        if (plate != null) rest = rest.replaceFirst(plate.text, " ")
        val phone = findPhone(rest)
        if (phone != null) rest = rest.replaceFirst(phone.text, " ")

        val calendar = Calendar.getInstance().apply { timeInMillis = now }
        var dayOffset: Int? = null
        val iso = ISO_DATE.find(rest)
        val short = if (iso == null) SHORT_DATE.find(rest) else null
        if (iso != null) {
            val (y, m, d) = iso.destructured
            dayOffset = daysBetween(now, dateOf(y.toInt(), m.toInt(), d.toInt()))
            rest = rest.replaceFirst(iso.value, " ")
        } else if (short != null) {
            val month = short.groupValues[1].toInt()
            val day = short.groupValues[2].toInt()
            if (month in 1..12 && day in 1..31) {
                var target = dateOf(calendar.get(Calendar.YEAR), month, day)
                if (daysBetween(now, target) < -60) target = dateOf(calendar.get(Calendar.YEAR) + 1, month, day)
                dayOffset = daysBetween(now, target)
                rest = rest.replaceFirst(short.value, " ")
            }
        }

        var inMinutes: Int? = null
        val inTime = IN_TIME.find(rest)
        if (inTime != null) {
            val unit = fold(inTime.groupValues[2])
            inMinutes = inTime.groupValues[1].toInt() * (if (unit.startsWith("min") || unit.startsWith("мин")) 1 else 60)
            rest = rest.replaceFirst(inTime.value, " ")
        }

        var hour: Int? = null
        var minute: Int? = null
        val clock = CLOCK.find(rest)
        val hours = if (clock == null) HOURS.find(rest) else null
        val atHour = if (clock == null && hours == null) AT_HOUR.find(rest) else null
        when {
            clock != null -> { hour = clock.groupValues[1].toInt(); minute = clock.groupValues[2].toInt(); rest = rest.replaceFirst(clock.value, " ") }
            hours != null -> { hour = hours.groupValues[1].toInt(); minute = 0; rest = rest.replaceFirst(hours.value, " ") }
            atHour != null -> { hour = atHour.groupValues[1].toInt(); minute = 0; rest = rest.replaceFirst(atHour.value, " ") }
        }

        val amount = NUMBER.find(rest)?.groupValues?.get(1)?.replace(",", ".")?.toDoubleOrNull()

        if (dayOffset == null) {
            val relative = firstKey(tokens, AssistantLexicon.relativeDays)
            if (relative != null) {
                dayOffset = relative.toInt()
            } else {
                val weekday = firstKey(tokens, AssistantLexicon.weekdays)
                if (weekday != null) {
                    val today = (calendar.get(Calendar.DAY_OF_WEEK) + 5) % 7 // Monday = 0
                    dayOffset = (weekday.toInt() - today + 7) % 7
                }
            }
        }

        val unit = firstKey(tokens, AssistantLexicon.periodUnits)
        val last = anyMatch(tokens, AssistantLexicon.last)
        val period = when {
            unit == "week" -> if (last) "lastWeek" else "week"
            unit == "month" -> if (last) "lastMonth" else "month"
            unit == "year" -> if (last) "lastYear" else "year"
            dayOffset == -1 -> "yesterday"
            dayOffset == 0 -> "day"
            else -> null
        }

        val staff = matchNames(tokens, data.staff)
        val items = matchNames(tokens, data.items, 4)

        return Parsed(
            raw = raw,
            tokens = tokens,
            intent = ranking.firstOrNull()?.first,
            intentScore = ranking.firstOrNull()?.second ?: 0,
            ranking = ranking.map { it.first },
            plate = plate?.value,
            phone = phone?.value,
            amount = amount,
            hour = hour,
            minute = minute,
            dayOffset = dayOffset,
            period = period,
            method = firstKey(tokens, AssistantLexicon.methods),
            status = firstKey(tokens, AssistantLexicon.statuses),
            verb = firstKey(tokens, AssistantLexicon.orderVerbs),
            section = rank(tokens, AssistantLexicon.sections).firstOrNull()?.first,
            language = firstKey(tokens, AssistantLexicon.languages),
            theme = firstKey(tokens, AssistantLexicon.themes),
            question = anyMatch(tokens, AssistantLexicon.questions) || raw.trim().endsWith("?"),
            pronoun = anyMatch(tokens, AssistantLexicon.pronouns),
            service = matchService(tokens, data.services),
            staff = if (staff.size == 1) staff[0] else -1,
            customers = matchNames(tokens, data.customers),
            item = items.firstOrNull() ?: -1,
            tone = firstKey(tokens, AssistantLexicon.tones),
            wake = anyMatch(tokens, AssistantLexicon.wake),
            inMinutes = inMinutes,
        )
    }

    /* ------------------------------------------------------------ details */

    private val NAME = Regex("^\\p{Lu}[\\p{L}'-]+$")
    private val EDGES = Regex("^[^\\p{L}\\p{N}+]+|[^\\p{L}\\p{N}]+$")
    private val LONG_DIGITS = Regex("^\\+?\\d{6,}$")
    private val PLATE_WORD = Regex("^[A-Za-z]{3}\\d{3}$")

    private fun isNameCandidate(word: String, data: Data): Boolean {
        if (!NAME.matches(word)) return false
        val folded = fold(word)
        if (AssistantLexicon.stop.contains(folded) || AssistantLexicon.makes.contains(folded)) return false
        val groups = AssistantLexicon.intents + AssistantLexicon.weekdays + AssistantLexicon.relativeDays + AssistantLexicon.sections
        for ((_, entries) in groups) {
            for (entry in entries) {
                val words = entry.removePrefix("!").split(" ")
                val stem = words[0].replace("$", "")
                if (words.size == 1 && stem.length >= 4 && folded.startsWith(stem)) return false
            }
        }
        if (data.services.any { name -> tokenize(name).any { part -> part.length >= 4 && folded.startsWith(nameStem(part)) } }) return false
        return true
    }

    private fun cleanWord(word: String): String = EDGES.replace(word, "")

    /** Vehicle like "BMW X5" or "Land Rover Defender", by a known make. */
    fun findVehicle(raw: String): String {
        val words = raw.split(Regex("\\s+")).map { cleanWord(it) }.filter { it.isNotEmpty() }
        val index = words.indexOfFirst { AssistantLexicon.makes.contains(fold(it)) }
        if (index < 0) return ""
        val take = if (fold(words[index]) in listOf("land", "range", "alfa", "rolls", "mercedes")) 2 else 1
        val parts = mutableListOf(words[index])
        for (k in 1..take) {
            if (index + k >= words.size) break
            val next = words[index + k]
            if (LONG_DIGITS.matches(next) || next.length > 14 || AssistantLexicon.stop.contains(fold(next))) break
            if (PLATE_WORD.matches(next)) break
            parts.add(next)
        }
        return parts.joinToString(" ")
    }

    /** A person's name: capitalised words that are not commands, cars or services. */
    fun findPersonName(raw: String, data: Data): String {
        val vehicle = findVehicle(raw).split(" ").map { fold(it) }
        val words = raw.split(Regex("\\s+")).map { cleanWord(it) }.filter { it.isNotEmpty() }
        return words.filter { !vehicle.contains(fold(it)) && isNameCandidate(it, data) }.take(2).joinToString(" ")
    }

    /** Text after "pastaba:" / "note:" / the note word. */
    fun findNoteText(raw: String): String {
        val colon = raw.indexOf(':')
        if (colon >= 0 && raw.substring(colon + 1).trim().firstOrNull()?.isDigit() != true) return raw.substring(colon + 1).trim()
        val words = raw.split(Regex("\\s+"))
        val noteEntries = AssistantLexicon.orderVerbs.firstOrNull { it.first == "note" }?.second ?: emptyList()
        val index = words.indexOfFirst { anyMatch(tokenize(it), noteEntries) }
        return if (index >= 0) words.drop(index + 1).joinToString(" ").trim() else ""
    }

    private val FILLER = setOf("kad", "jog", "man", "sau", "prasau", "please", "pls", "nu", "that", "me", "мне", "что", "пожалуиста", "iki", "until", "до", "to")
    private val LEADING = Regex("^[\\s,.;:!?-]+|[\\s,;:-]+$")
    private val STARTS_DIGIT = Regex("^\\d")
    private val ENDS_DIGIT = Regex("\\d$")

    /**
     * The free text of a task, reminder or note: the sentence without the command
     * word, the name Senis is called by, dates and times, and filler words.
     */
    fun findContent(raw: String, intent: String?, staffNames: List<String> = emptyList()): String {
        var text = raw
        val colon = text.indexOf(':')
        if (colon >= 0 && !STARTS_DIGIT.containsMatchIn(text.substring(colon + 1).trim()) && !ENDS_DIGIT.containsMatchIn(text.substring(0, colon).trim())) text = text.substring(colon + 1)
        for (expression in listOf(IN_TIME, ISO_DATE, SHORT_DATE, CLOCK, HOURS, AT_HOUR)) {
            val match = expression.find(text)
            if (match != null) text = text.replaceFirst(match.value, " ")
        }
        val triggers = (AssistantLexicon.intents.firstOrNull { it.first == intent }?.second ?: emptyList())
            .flatMap { it.removePrefix("!").split(" ") }
            .map { it.replace("$", "") }
            .filter { it.length >= 3 }
            .map { it.substring(0, maxOf(4, it.length - 2).coerceAtMost(it.length)) }
        val dateWords = (AssistantLexicon.relativeDays + AssistantLexicon.weekdays).flatMap { (_, entries) -> entries.filter { !it.contains(" ") } }
        val staffWords = staffNames.flatMap { tokenize(it) }.filter { it.length >= 3 }
        val kept = text.split(Regex("\\s+")).filter { word ->
            val token = tokenize(word).firstOrNull() ?: return@filter false
            when {
                token in FILLER || anyMatch(listOf(token), AssistantLexicon.wake) -> false
                dateWords.any { wordMatches(token, it) } -> false
                triggers.any { token.startsWith(it) } -> false
                staffWords.any { name -> token == name || (token.length >= 4 && token.startsWith(nameStem(name))) } -> false
                else -> true
            }
        }
        val joined = LEADING.replace(kept.joinToString(" "), "").trim()
        return if (joined.isEmpty()) "" else joined.substring(0, 1).uppercase() + joined.substring(1)
    }
}
