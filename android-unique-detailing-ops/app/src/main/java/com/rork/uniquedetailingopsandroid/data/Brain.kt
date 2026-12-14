package com.rork.uniquedetailingopsandroid.data

import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.buildJsonArray
import kotlinx.serialization.json.buildJsonObject
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive
import kotlinx.serialization.json.put
import java.net.HttpURLConnection
import java.net.URL
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale
import java.util.TimeZone

/**
 * Senis' big brain: when the on-device engine doesn't understand, ask the
 * studio's sync server (POST /assistant), which answers from the studio's
 * synced data with a language model. Read-only; returns null when offline,
 * not linked, rate-limited or the server has no AI — the device reply stays.
 */
object Brain {
    data class Turn(val fromMe: Boolean, val text: String)

    suspend fun ask(config: SyncConfig?, question: String, history: List<Turn>, role: String, name: String, userToken: String? = null): String? {
        if (config == null) return null
        return withContext(Dispatchers.IO) {
            runCatching {
                val now = SimpleDateFormat("yyyy-MM-dd HH:mm", Locale.US).format(Date()) + " (" + TimeZone.getDefault().id + ")"
                val body = buildJsonObject {
                    put("question", question)
                    put("lang", AssistantEngine.replyLanguage(question, L10n.language).name.lowercase())
                    put("now", now)
                    put("role", role)
                    put("name", name)
                    put("history", buildJsonArray {
                        history.takeLast(6).forEach { turn ->
                            add(buildJsonObject { put("from", if (turn.fromMe) "me" else "senis"); put("text", turn.text) })
                        }
                    })
                }.toString()
                val connection = URL(config.url.trim().trimEnd('/') + "/assistant").openConnection() as HttpURLConnection
                try {
                    connection.requestMethod = "POST"
                    connection.connectTimeout = 10_000
                    connection.readTimeout = 30_000
                    connection.setRequestProperty("apikey", config.anonKey.trim())
                    connection.setRequestProperty("x-studio-key", config.studioKey.trim())
                    // The server then uses the signed-in person's real role, not what the app says.
                    userToken?.let { connection.setRequestProperty("x-user-token", it) }
                    connection.setRequestProperty("Content-Type", "application/json")
                    connection.doOutput = true
                    connection.outputStream.use { it.write(body.toByteArray(Charsets.UTF_8)) }
                    if (connection.responseCode !in 200..299) return@runCatching null
                    val text = connection.inputStream.bufferedReader(Charsets.UTF_8).use { it.readText() }
                    (Json.parseToJsonElement(text).jsonObject["text"] as? JsonPrimitive)?.content?.trim()?.takeIf { it.isNotEmpty() }
                } finally {
                    connection.disconnect()
                }
            }.getOrNull()
        }
    }

    /** Splits the AI answer into the text to show and the "DO: …" commands for the device engine. */
    fun splitCommands(answer: String): Pair<String, List<String>> {
        val commands = mutableListOf<String>()
        val pattern = Regex("^\\s*[-•]?\\s*DO:\\s*(.+?)\\s*$", RegexOption.IGNORE_CASE)
        val kept = answer.lines().filter { line ->
            val match = pattern.find(line)
            if (match != null) {
                if (commands.size < 3) commands.add(match.groupValues[1].trim('"', '„', '“', '”'))
                false
            } else true
        }
        return kept.joinToString("\n").trim() to commands
    }
}
