package com.rork.uniquedetailingopsandroid.data

import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.util.Base64
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.launch
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import kotlinx.coroutines.withContext
import kotlinx.serialization.Serializable
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonElement
import kotlinx.serialization.json.JsonNull
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.buildJsonObject
import kotlinx.serialization.json.booleanOrNull
import kotlinx.serialization.json.contentOrNull
import kotlinx.serialization.json.jsonArray
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive
import kotlinx.serialization.json.longOrNull
import kotlinx.serialization.json.put
import java.io.ByteArrayOutputStream
import java.net.HttpURLConnection
import java.net.URL
import java.security.MessageDigest
import java.security.SecureRandom
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale
import java.util.TimeZone
import java.util.UUID

/*
 * Studio sync — keeps every device of the studio (iPhone, iPad, Android,
 * browser, desktop) on the same data. Same protocol and wire format as the iOS
 * and desktop apps; server side is the Neon Function `backend/sync`.
 *
 *  - every shared record is a JSON document addressed by (collection, id);
 *  - push: records whose fingerprint changed are upserted, records that
 *    disappeared locally become tombstones (device clock = last write wins);
 *  - pull: everything above the last seen server revision is applied;
 *  - a device's first sync pulls before it pushes, so a new device never
 *    overwrites the studio with its empty defaults.
 *
 * Wire format: ISO-8601 dates, lower-case UUIDs, money in cents, photos and
 * signatures as data URLs.
 */

@Serializable
data class SyncConfig(val url: String, val anonKey: String, val studioKey: String) {
    val isValid: Boolean
        get() = Regex("^https?://.+").matches(url.trim()) && anonKey.trim().length > 20 && studioKey.trim().length >= 32
}

enum class SyncPhase { OFF, IDLE, SYNCING, ERROR, OFFLINE }

data class SyncStatus(
    val phase: SyncPhase = SyncPhase.OFF,
    val lastSyncAt: Long? = null,
    val lastError: String? = null,
    val pending: Int = 0,
    /** The server wants this person to sign in again (strict mode, session ran out). */
    val needsSignIn: Boolean = false,
)

/** One synced collection: list local records (local JSON) and apply remote ones (wire JSON). */
class SyncAdapter(
    val collection: String,
    val list: () -> Map<String, JsonObject>,
    val apply: (List<Pair<String, JsonObject?>>) -> Unit,
    /** Local JSON → wire JSON (photo files become data URLs, dates become ISO strings…). */
    val toWire: (JsonObject) -> JsonObject = { it },
)

@Serializable
private data class SyncStateData(
    val cursor: Long = 0,
    val initialised: Boolean = false,
    /** Fingerprint of each record's local JSON as last agreed with the server. */
    val local: Map<String, String> = emptyMap(),
    /** Fingerprint of each record's wire JSON as last sent / received. */
    val wire: Map<String, String> = emptyMap(),
)

/** "UMW1.<base64url json>" — the line a manager sends to a new device. */
object Pairing {
    fun encode(config: SyncConfig): String {
        val json = buildJsonObject {
            put("u", config.url.trim())
            put("k", config.anonKey.trim())
            put("s", config.studioKey.trim())
        }.toString()
        return "UMW1." + Base64.encodeToString(json.toByteArray(Charsets.UTF_8), Base64.URL_SAFE or Base64.NO_PADDING or Base64.NO_WRAP)
    }

    fun decode(code: String): SyncConfig? = runCatching {
        // Tolerates text around the code ("Susieti įrenginį: UMW1.…" from a message).
        val compact = code.filterNot { it.isWhitespace() }
        val at = compact.indexOf("UMW1.")
        if (at < 0) return null
        val trimmed = compact.substring(at)
        val json = String(Base64.decode(trimmed.removePrefix("UMW1."), Base64.URL_SAFE or Base64.NO_PADDING or Base64.NO_WRAP), Charsets.UTF_8)
        val obj = Json.parseToJsonElement(json).jsonObject
        SyncConfig(
            obj["u"]?.jsonPrimitive?.contentOrNull ?: "",
            obj["k"]?.jsonPrimitive?.contentOrNull ?: "",
            obj["s"]?.jsonPrimitive?.contentOrNull ?: "",
        ).takeIf { it.isValid }
    }.getOrNull()

    /** 40 random characters from a URL-safe alphabet (~238 bits). */
    fun generateStudioKey(): String {
        val alphabet = "ABCDEFGHJKLMNPQRSTUVWXYZabcdefghijkmnopqrstuvwxyz23456789"
        val random = SecureRandom()
        return (1..40).map { alphabet[random.nextInt(alphabet.length)] }.joinToString("")
    }
}

/** ISO-8601 in UTC with milliseconds — what every platform writes. */
object WireDates {
    private fun formatter(pattern: String) = SimpleDateFormat(pattern, Locale.US).apply { timeZone = TimeZone.getTimeZone("UTC") }

    fun format(millis: Long): String = formatter("yyyy-MM-dd'T'HH:mm:ss.SSS'Z'").format(Date(millis))

    fun parse(text: String): Long? {
        // Normalise fractional seconds to exactly three digits.
        val normalised = Regex("""(\d{2}:\d{2}:\d{2})(\.\d+)?""").replace(text.trim()) { match ->
            val fraction = match.groupValues[2].drop(1).padEnd(3, '0').take(3)
            "${match.groupValues[1]}.$fraction"
        }
        for (pattern in listOf("yyyy-MM-dd'T'HH:mm:ss.SSSX", "yyyy-MM-dd'T'HH:mm:ss.SSS'Z'")) {
            runCatching { return formatter(pattern).parse(normalised)?.time }
        }
        return null
    }
}

/**
 * Converts between this app's local JSON (Long dates, photo file names) and the
 * shared wire JSON. Field names are otherwise identical across platforms.
 */
class WireCodec(private val store: LocalStore) {
    private val dateKeys = setOf(
        "start", "end", "date", "createdAt", "completedAt", "startedAt", "checkedAt",
        "handedAt", "issuedAt", "callbackAt", "dueAt", "closedAt", "lastSeenAt", "endedAt",
    )

    private fun datesToWire(element: JsonElement): JsonElement = when (element) {
        is JsonObject -> JsonObject(element.mapValues { (key, value) ->
            val number = (value as? JsonPrimitive)?.takeIf { !it.isString }?.longOrNull
            if (key in dateKeys && number != null) JsonPrimitive(WireDates.format(number)) else datesToWire(value)
        })
        is JsonArray -> JsonArray(element.map { datesToWire(it) })
        else -> element
    }

    private fun datesFromWire(element: JsonElement): JsonElement = when (element) {
        is JsonObject -> JsonObject(element.mapValues { (key, value) ->
            val text = (value as? JsonPrimitive)?.takeIf { it.isString }?.contentOrNull
            if (key in dateKeys && text != null) WireDates.parse(text)?.let { JsonPrimitive(it) } ?: value else datesFromWire(value)
        })
        is JsonArray -> JsonArray(element.map { datesFromWire(it) })
        else -> element
    }

    private fun fileToDataUrl(name: String?, mime: String = "image/jpeg"): JsonElement {
        if (name.isNullOrEmpty()) return JsonNull
        val file = store.photoFile(name)
        if (!file.exists()) return JsonNull
        val bytes = shrink(file.readBytes())
        val type = if (bytes.size > 3 && bytes[0] == 0x89.toByte() && bytes[1] == 'P'.code.toByte()) "image/png" else mime
        return JsonPrimitive("data:$type;base64," + Base64.encodeToString(bytes, Base64.NO_WRAP))
    }

    /** Keeps synced photos light: anything over 400 KB is re-encoded at ≤1600 px. */
    private fun shrink(bytes: ByteArray): ByteArray {
        if (bytes.size <= 400_000) return bytes
        return runCatching {
            val bitmap = BitmapFactory.decodeByteArray(bytes, 0, bytes.size) ?: return bytes
            val scale = minOf(1f, 1600f / maxOf(bitmap.width, bitmap.height))
            val scaled = if (scale < 1f) Bitmap.createScaledBitmap(bitmap, (bitmap.width * scale).toInt(), (bitmap.height * scale).toInt(), true) else bitmap
            ByteArrayOutputStream().use { out ->
                scaled.compress(Bitmap.CompressFormat.JPEG, 75, out)
                out.toByteArray()
            }
        }.getOrDefault(bytes)
    }

    /** Writes a data URL to a deterministic file (reused when it already exists). */
    private fun dataUrlToFile(data: JsonElement?, name: String): JsonElement {
        val text = (data as? JsonPrimitive)?.contentOrNull ?: return JsonNull
        val comma = text.indexOf(',')
        if (!text.startsWith("data:") || comma < 0) return JsonNull
        val file = store.photoFile(name)
        if (!file.exists()) {
            runCatching { file.writeBytes(Base64.decode(text.substring(comma + 1), Base64.DEFAULT)) }
                .onFailure { return JsonNull }
        }
        return JsonPrimitive(name)
    }

    private fun JsonObject.rename(from: String, to: String, transform: (JsonElement?) -> JsonElement): JsonObject {
        val map = toMutableMap()
        val value = map.remove(from)
        map[to] = transform(value)
        return JsonObject(map)
    }

    fun toWire(collection: String, local: JsonObject): JsonObject {
        var obj = datesToWire(local).jsonObject
        when (collection) {
            "jobs" -> {
                val photos = obj["photos"]?.jsonArray?.map { photo ->
                    photo.jsonObject.rename("fileName", "data") { fileToDataUrl((it as? JsonPrimitive)?.contentOrNull) }
                }
                if (photos != null) obj = JsonObject(obj + ("photos" to JsonArray(photos)))
                val checkIn = obj["checkIn"] as? JsonObject
                if (checkIn != null) {
                    obj = JsonObject(obj + ("checkIn" to checkIn.rename("signatureFile", "signature") {
                        fileToDataUrl((it as? JsonPrimitive)?.contentOrNull, "image/png")
                    }))
                }
            }
            "inventory" -> obj = obj.rename("photoFileName", "photo") { fileToDataUrl((it as? JsonPrimitive)?.contentOrNull) }
            "audit" -> obj = obj.rename("objectName", "object") { it ?: JsonPrimitive("") }
        }
        return obj
    }

    fun fromWire(collection: String, wire: JsonObject, existing: JsonObject?): JsonObject {
        var obj = datesFromWire(wire).jsonObject
        when (collection) {
            "jobs" -> {
                val known = existing?.get("photos")?.jsonArray?.associate {
                    val photo = it.jsonObject
                    photo["id"]?.jsonPrimitive?.contentOrNull to photo["fileName"]?.jsonPrimitive?.contentOrNull
                } ?: emptyMap()
                val photos = obj["photos"]?.jsonArray?.map { element ->
                    val photo = element.jsonObject
                    val id = photo["id"]?.jsonPrimitive?.contentOrNull ?: UUID.randomUUID().toString()
                    val reuse = known[id]
                    photo.rename("data", "fileName") { data ->
                        if (reuse != null && store.photoFile(reuse).exists()) JsonPrimitive(reuse) else dataUrlToFile(data, "$id.jpg")
                    }
                }?.filter { it["fileName"] !is JsonNull }
                if (photos != null) obj = JsonObject(obj + ("photos" to JsonArray(photos)))
                val checkIn = obj["checkIn"] as? JsonObject
                if (checkIn != null) {
                    val id = obj["id"]?.jsonPrimitive?.contentOrNull ?: "job"
                    val reuse = (existing?.get("checkIn") as? JsonObject)?.get("signatureFile")?.jsonPrimitive?.contentOrNull
                    obj = JsonObject(obj + ("checkIn" to checkIn.rename("signature", "signatureFile") { data ->
                        if (data == null || data is JsonNull) JsonNull
                        else if (reuse != null && store.photoFile(reuse).exists()) JsonPrimitive(reuse)
                        else dataUrlToFile(data, "sig-$id.png")
                    }))
                }
            }
            "inventory" -> {
                val id = obj["id"]?.jsonPrimitive?.contentOrNull ?: "item"
                val reuse = existing?.get("photoFileName")?.jsonPrimitive?.contentOrNull
                obj = obj.rename("photo", "photoFileName") { data ->
                    if (data == null || data is JsonNull) JsonNull
                    else if (reuse != null && store.photoFile(reuse).exists()) JsonPrimitive(reuse)
                    else dataUrlToFile(data, "inv-$id.jpg")
                }
            }
            "audit" -> obj = obj.rename("object", "objectName") { it ?: JsonPrimitive("") }
        }
        return obj
    }
}

class SyncEngine(private val store: LocalStore, private val scope: CoroutineScope) {
    private val json = Json { ignoreUnknownKeys = true; encodeDefaults = true }
    private val mutex = Mutex()
    private var adapters: List<SyncAdapter> = emptyList()
    private var loop: Job? = null
    private var pushJob: Job? = null
    private var state = SyncStateData()

    private val _status = MutableStateFlow(SyncStatus())
    val status: StateFlow<SyncStatus> = _status.asStateFlow()

    val deviceID: String by lazy {
        store.loadString("syncDevice") ?: UUID.randomUUID().toString().also { store.saveString("syncDevice", it) }
    }

    var config: SyncConfig? = loadConfig()
        private set

    private fun loadConfig(): SyncConfig? =
        store.loadString("syncConfig")?.let { runCatching { json.decodeFromString(SyncConfig.serializer(), it) }.getOrNull() }
            ?.takeIf { it.isValid }

    fun register(list: List<SyncAdapter>) {
        adapters = list
    }

    fun configure(next: SyncConfig?) {
        config = next
        if (next != null) store.saveString("syncConfig", json.encodeToString(SyncConfig.serializer(), next)) else store.remove("syncConfig")
        state = SyncStateData()
        saveState()
    }

    /** Starts the background loop: pull every few seconds, push soon after edits. */
    fun start(intervalMs: Long = 5000) {
        loop?.cancel()
        state = store.loadString("syncState")?.let { runCatching { json.decodeFromString(SyncStateData.serializer(), it) }.getOrNull() } ?: SyncStateData()
        if (config == null) {
            _status.value = SyncStatus(SyncPhase.OFF)
            return
        }
        _status.value = _status.value.copy(phase = SyncPhase.IDLE)
        loop = scope.launch(Dispatchers.IO) {
            while (true) {
                syncNow()
                delay(intervalMs)
            }
        }
    }

    fun stop() {
        loop?.cancel()
        pushJob?.cancel()
        loop = null
    }

    /** Called after any local edit: syncs shortly, coalescing bursts of edits. */
    fun schedulePush(delayMs: Long = 700) {
        if (config == null) return
        pushJob?.cancel()
        pushJob = scope.launch(Dispatchers.IO) {
            delay(delayMs)
            syncNow()
        }
    }

    private fun saveState() {
        store.saveString("syncState", json.encodeToString(SyncStateData.serializer(), state))
    }

    // ---- Server session (role checks on the server) ----
    //
    // The signed-in person's server token (POST /auth/session). With it the
    // server applies that person's role to what this device may read and
    // write. Without it (offline sign-in, older server) sync works as before.

    /** The current token, when present and not expired. */
    val userToken: String?
        get() {
            val raw = store.loadString(USER_SESSION_KEY) ?: return null
            val obj = runCatching { Json.parseToJsonElement(raw).jsonObject }.getOrNull() ?: return null
            val token = (obj["token"] as? JsonPrimitive)?.content ?: return null
            val expires = (obj["expiresAt"] as? JsonPrimitive)?.content ?: return null
            val expiry = runCatching { java.time.Instant.parse(expires).toEpochMilli() }.getOrNull() ?: return null
            return token.takeIf { expiry > System.currentTimeMillis() }
        }

    fun clearUserSession() = store.remove(USER_SESSION_KEY)

    /** Renews the token when fewer than 10 days are left; never throws. */
    private fun renewUserSession(config: SyncConfig) {
        val raw = store.loadString(USER_SESSION_KEY) ?: return
        val obj = runCatching { Json.parseToJsonElement(raw).jsonObject }.getOrNull() ?: return
        val token = (obj["token"] as? JsonPrimitive)?.content ?: return
        val expiry = (obj["expiresAt"] as? JsonPrimitive)?.content?.let { runCatching { java.time.Instant.parse(it).toEpochMilli() }.getOrNull() } ?: return
        val left = expiry - System.currentTimeMillis()
        if (left <= 0 || left > 10L * 86_400_000) return
        val fresh = runCatching {
            val connection = URL(config.url.trim().trimEnd('/') + "/auth/refresh").openConnection() as HttpURLConnection
            try {
                connection.requestMethod = "POST"
                connection.connectTimeout = 10_000
                connection.readTimeout = 20_000
                connection.setRequestProperty("apikey", config.anonKey.trim())
                connection.setRequestProperty("x-studio-key", config.studioKey.trim())
                connection.setRequestProperty("x-user-token", token)
                if (connection.responseCode != 200) null
                else connection.inputStream.bufferedReader(Charsets.UTF_8).use { it.readText() }
            } finally {
                connection.disconnect()
            }
        }.getOrNull() ?: return
        val parsed = runCatching { Json.parseToJsonElement(fresh).jsonObject }.getOrNull() ?: return
        if ((parsed["token"] as? JsonPrimitive)?.content.isNullOrEmpty()) return
        store.saveString(USER_SESSION_KEY, fresh)
    }

    /** Signs the person in on the server in the background; never throws. */
    suspend fun signInOnServer(email: String, password: String) = withContext(Dispatchers.IO) {
        val config = config ?: return@withContext
        val result = runCatching {
            val connection = URL(config.url.trim().trimEnd('/') + "/auth/session").openConnection() as HttpURLConnection
            try {
                connection.requestMethod = "POST"
                connection.connectTimeout = 10_000
                connection.readTimeout = 20_000
                connection.setRequestProperty("apikey", config.anonKey.trim())
                connection.setRequestProperty("x-studio-key", config.studioKey.trim())
                connection.setRequestProperty("Content-Type", "application/json")
                connection.doOutput = true
                val body = buildJsonObject { put("email", email); put("password", password) }.toString()
                connection.outputStream.use { it.write(body.toByteArray(Charsets.UTF_8)) }
                if (connection.responseCode != 200) null
                else connection.inputStream.bufferedReader(Charsets.UTF_8).use { it.readText() }
            } finally {
                connection.disconnect()
            }
        }.getOrNull() ?: return@withContext
        val obj = runCatching { Json.parseToJsonElement(result).jsonObject }.getOrNull() ?: return@withContext
        val staffId = (obj["staffId"] as? JsonPrimitive)?.content ?: return@withContext
        if ((obj["token"] as? JsonPrimitive)?.content.isNullOrEmpty()) return@withContext
        val previous = store.loadString(USER_SESSION_KEY)?.let { runCatching { Json.parseToJsonElement(it).jsonObject }.getOrNull() }
        store.saveString(USER_SESSION_KEY, result)
        // Another person on this device (a shared zone tablet): read everything
        // again with their rights, so nothing their role may see is missing.
        if (previous != null && (previous["staffId"] as? JsonPrimitive)?.content != staffId) {
            state = state.copy(cursor = 0)
            saveState()
        }
        syncNow()
    }

    suspend fun syncNow() = withContext(Dispatchers.IO) {
        val config = config ?: run {
            _status.value = SyncStatus(SyncPhase.OFF)
            return@withContext
        }
        if (adapters.isEmpty()) return@withContext
        if (!mutex.tryLock()) return@withContext
        try {
            _status.value = _status.value.copy(phase = SyncPhase.SYNCING)
            renewUserSession(config)
            val studio = sha256Hex(config.studioKey.trim())
            if (!state.initialised) {
                pull(config, studio)
                state = state.copy(initialised = true)
                saveState()
                push(config, studio)
            } else {
                push(config, studio)
                pull(config, studio)
            }
            _status.value = _status.value.copy(phase = SyncPhase.IDLE, lastSyncAt = System.currentTimeMillis(), lastError = null, pending = 0, needsSignIn = false)
        } catch (error: java.io.IOException) {
            _status.value = _status.value.copy(phase = SyncPhase.OFFLINE, lastError = error.message)
        } catch (error: Exception) {
            val message = error.message ?: ""
            _status.value = _status.value.copy(
                phase = SyncPhase.ERROR,
                lastError = message,
                needsSignIn = Regex(" 401: .*sign in again").containsMatchIn(message),
            )
        } finally {
            mutex.unlock()
        }
    }

    private fun push(config: SyncConfig, studio: String) {
        val local = state.local.toMutableMap()
        val wire = state.wire.toMutableMap()
        val now = System.currentTimeMillis()
        val rows = mutableListOf<JsonObject>()
        val onAccepted = mutableListOf<() -> Unit>()

        for (adapter in adapters) {
            val records = adapter.list()
            val prefix = "${adapter.collection}/"
            for ((id, record) in records) {
                val key = prefix + id
                val print = fingerprint(record)
                if (local[key] == print) continue
                val data = adapter.toWire(record)
                val wirePrint = fingerprint(data)
                rows += row(studio, adapter.collection, id, data, false, now)
                onAccepted += {
                    local[key] = print
                    wire[key] = wirePrint
                }
            }
            for (key in local.keys.filter { it.startsWith(prefix) }) {
                val id = key.removePrefix(prefix)
                if (records.containsKey(id)) continue
                rows += row(studio, adapter.collection, id, null, true, now)
                onAccepted += {
                    local.remove(key)
                    wire.remove(key)
                }
            }
        }
        _status.value = _status.value.copy(pending = rows.size)
        if (rows.isEmpty()) return

        var batch = mutableListOf<JsonObject>()
        var done = mutableListOf<() -> Unit>()
        var size = 0
        fun flush() {
            if (batch.isEmpty()) return
            request(config, "POST", "?on_conflict=studio,collection,id", JsonArray(batch).toString())
            done.forEach { it() }
            state = state.copy(local = local.toMap(), wire = wire.toMap())
            saveState()
            batch = mutableListOf()
            done = mutableListOf()
            size = 0
        }
        rows.forEachIndexed { index, item ->
            val length = item.toString().length
            if (batch.isNotEmpty() && size + length > 900_000) flush()
            batch += item
            done += onAccepted[index]
            size += length
        }
        flush()
    }

    private fun pull(config: SyncConfig, studio: String) {
        var from = maxOf(0L, state.cursor - 200)
        val byCollection = adapters.associateBy { it.collection }
        while (true) {
            val body = request(
                config, "GET",
                "?select=collection,id,data,deleted,client_ts,rev&studio=eq.$studio&rev=gt.$from&order=rev.asc&limit=500",
                null,
            )
            val rows = Json.parseToJsonElement(body).jsonArray.map { it.jsonObject }
            if (rows.isEmpty()) break
            val local = state.local.toMutableMap()
            val wire = state.wire.toMutableMap()
            rows.groupBy { it["collection"]?.jsonPrimitive?.contentOrNull ?: "" }.forEach { (collection, group) ->
                val adapter = byCollection[collection] ?: return@forEach
                val changes = group.mapNotNull { r ->
                    val id = r["id"]?.jsonPrimitive?.contentOrNull ?: return@mapNotNull null
                    val deleted = r["deleted"]?.jsonPrimitive?.booleanOrNull ?: false
                    val data = (r["data"] as? JsonObject)?.takeUnless { deleted }
                    val key = "$collection/$id"
                    // Our own echo, or a version we already hold: skip.
                    if (data != null && wire[key] == fingerprint(data)) return@mapNotNull null
                    id to data
                }
                if (changes.isEmpty()) return@forEach
                adapter.apply(changes)
                val now = adapter.list()
                for ((id, data) in changes) {
                    val key = "$collection/$id"
                    val record = now[id]
                    if (data == null || record == null) {
                        local.remove(key)
                        wire.remove(key)
                    } else {
                        local[key] = fingerprint(record)
                        wire[key] = fingerprint(data)
                    }
                }
            }
            val last = rows.last()["rev"]?.jsonPrimitive?.longOrNull ?: from
            state = state.copy(cursor = maxOf(state.cursor, last), local = local.toMap(), wire = wire.toMap())
            saveState()
            from = last
            if (rows.size < 500) break
        }
    }

    private fun row(studio: String, collection: String, id: String, data: JsonObject?, deleted: Boolean, now: Long) = buildJsonObject {
        put("studio", studio)
        put("collection", collection)
        put("id", id)
        put("data", data ?: JsonNull)
        put("deleted", deleted)
        put("client_ts", now)
        put("device", deviceID)
    }

    private fun request(config: SyncConfig, method: String, query: String, body: String?): String {
        val url = URL(config.url.trim().trimEnd('/') + "/rest/v1/sync_records" + query)
        val connection = url.openConnection() as HttpURLConnection
        try {
            connection.requestMethod = method
            connection.connectTimeout = 15_000
            connection.readTimeout = 30_000
            connection.setRequestProperty("apikey", config.anonKey.trim())
            connection.setRequestProperty("Authorization", "Bearer ${config.anonKey.trim()}")
            connection.setRequestProperty("x-studio-key", config.studioKey.trim())
            userToken?.let { connection.setRequestProperty("x-user-token", it) }
            connection.setRequestProperty("Content-Type", "application/json")
            connection.setRequestProperty("Accept", "application/json")
            if (body != null) {
                connection.setRequestProperty("Prefer", "resolution=merge-duplicates,return=minimal")
                connection.doOutput = true
                connection.outputStream.use { it.write(body.toByteArray(Charsets.UTF_8)) }
            }
            val code = connection.responseCode
            // The person's token no longer works (left, deactivated, expired).
            if (connection.getHeaderField("x-user-session") == "invalid") clearUserSession()
            val stream = if (code in 200..299) connection.inputStream else connection.errorStream
            val text = stream?.bufferedReader(Charsets.UTF_8)?.use { it.readText() } ?: ""
            if (code !in 200..299) throw IllegalStateException("Sync $method $code: ${text.take(200)}")
            return text
        } finally {
            connection.disconnect()
        }
    }

    companion object {
        const val USER_SESSION_KEY = "syncUserSession"

        fun sha256Hex(text: String): String =
            MessageDigest.getInstance("SHA-256").digest(text.toByteArray(Charsets.UTF_8)).joinToString("") { "%02x".format(it) }

        /** Sorted-key JSON → SHA-1: equal records always give the same print on this device. */
        fun fingerprint(element: JsonElement): String =
            MessageDigest.getInstance("SHA-1").digest(canonical(element).toByteArray(Charsets.UTF_8)).joinToString("") { "%02x".format(it) }

        private fun canonical(element: JsonElement): String = when (element) {
            is JsonObject -> element.keys.sorted().joinToString(",", "{", "}") { key -> JsonPrimitive(key).toString() + ":" + canonical(element.getValue(key)) }
            is JsonArray -> element.joinToString(",", "[", "]") { canonical(it) }
            else -> element.toString()
        }
    }
}

/** Lists a typed collection as local JSON keyed by id. */
internal fun <T> Json.keyed(items: List<T>, serializer: kotlinx.serialization.KSerializer<T>, id: (T) -> String): Map<String, JsonObject> =
    items.associate { id(it) to encodeToJsonElement(serializer, it).jsonObject }
