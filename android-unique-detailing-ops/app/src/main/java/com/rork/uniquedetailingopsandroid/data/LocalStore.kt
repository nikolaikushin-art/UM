package com.rork.uniquedetailingopsandroid.data

import android.content.Context
import android.util.Base64
import kotlinx.serialization.json.Json
import java.io.File
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.booleanOrNull
import kotlinx.serialization.json.buildJsonObject
import kotlinx.serialization.json.contentOrNull
import kotlinx.serialization.json.intOrNull
import kotlinx.serialization.json.jsonPrimitive
import kotlinx.serialization.json.put
import java.security.MessageDigest
import java.security.SecureRandom
import java.text.Normalizer
import javax.crypto.Mac
import javax.crypto.SecretKeyFactory
import javax.crypto.spec.PBEKeySpec
import javax.crypto.spec.SecretKeySpec

/**
 * Local persistence. The studio is local-first: state lives in the app's private
 * storage and survives relaunch, exactly as the iOS build persists to
 * Application Support. There is no remote backend and no network call.
 */
class LocalStore(private val context: Context) {

    private val json = Json {
        ignoreUnknownKeys = true
        coerceInputValues = true
        encodeDefaults = true
    }

    private val directory: File
        get() = File(context.filesDir, "studio").apply { if (!exists()) mkdirs() }

    /** Photos live in their own folder, deleted together with their owner. */
    val photosDirectory: File
        get() = File(context.filesDir, "photos").apply { if (!exists()) mkdirs() }

    private fun file(key: String) = File(directory, "$key.json")

    inline fun <reified T> load(key: String): T? = loadString(key)?.let {
        runCatching { jsonInstance.decodeFromString<T>(it) }.getOrNull()
    }

    inline fun <reified T> save(key: String, value: T) {
        saveString(key, jsonInstance.encodeToString(value))
    }

    /** Exposed so the inline functions above can reach the configured parser. */
    val jsonInstance: Json get() = json

    fun loadString(key: String): String? =
        runCatching { file(key).takeIf { it.exists() }?.readText() }.getOrNull()

    fun saveString(key: String, value: String) {
        runCatching { file(key).writeText(value) }
    }

    fun remove(key: String) {
        runCatching { file(key).delete() }
    }

    fun writePhoto(bytes: ByteArray): String {
        val name = "${newId()}.jpg"
        File(photosDirectory, name).writeBytes(bytes)
        return name
    }

    fun photoFile(name: String): File = File(photosDirectory, name)

    fun deletePhoto(name: String) {
        runCatching { File(photosDirectory, name).delete() }
    }
}

/**
 * Password verification without ever storing the password.
 *
 * PBKDF2-HMAC-SHA256 over the NFC-normalised password with a per-account random
 * salt — byte-for-byte the same derivation as the iOS and desktop apps, so a
 * password set on one synced device signs in on every other one. A password can
 * never be read back, only verified.
 *
 * Stored as one line per account:
 * `email|salt(base64)|hash(base64)|isTemporary|iterations|algorithm|updatedAtMillis`.
 * Lines with four fields come from the first build (PBKDF2-SHA1) and still verify.
 */
class CredentialStore(private val store: LocalStore) {

    private data class Record(
        val salt: String,
        val hash: String,
        val isTemporary: Boolean,
        val iterations: Int,
        val algorithm: String,
        val updatedAt: Long,
    )

    /** Notified after every change, so sync can push credentials promptly. */
    var onChange: (() -> Unit)? = null

    @Synchronized
    private fun readAll(): MutableMap<String, Record> {
        val raw = store.loadString("credentials") ?: return mutableMapOf()
        return raw.lineSequence()
            .filter { it.isNotBlank() }
            .mapNotNull { line ->
                val parts = line.split("|")
                when {
                    parts.size >= 7 -> parts[0] to Record(
                        parts[1], parts[2], parts[3].toBoolean(),
                        parts[4].toIntOrNull() ?: ROUNDS, parts[5], parts[6].toLongOrNull() ?: 0L,
                    )
                    parts.size >= 4 -> parts[0] to Record(parts[1], parts[2], parts[3].toBoolean(), ROUNDS, LEGACY_SHA1, 0L)
                    else -> null
                }
            }
            .toMap()
            .toMutableMap()
    }

    @Synchronized
    private fun writeAll(map: Map<String, Record>) {
        store.saveString(
            "credentials",
            map.entries.joinToString("\n") { (email, r) ->
                "$email|${r.salt}|${r.hash}|${r.isTemporary}|${r.iterations}|${r.algorithm}|${r.updatedAt}"
            },
        )
    }

    private fun derive(password: String, salt: ByteArray, iterations: Int, algorithm: String): ByteArray =
        if (algorithm == LEGACY_SHA1) {
            val spec = PBEKeySpec(password.toCharArray(), salt, iterations, 256)
            SecretKeyFactory.getInstance("PBKDF2WithHmacSHA1").generateSecret(spec).encoded
        } else {
            pbkdf2Sha256(Normalizer.normalize(password, Normalizer.Form.NFC).toByteArray(Charsets.UTF_8), salt, iterations)
        }

    /** RFC 8018 PBKDF2 with HMAC-SHA256, one 32-byte block (works on every API level). */
    private fun pbkdf2Sha256(password: ByteArray, salt: ByteArray, iterations: Int): ByteArray {
        val mac = Mac.getInstance("HmacSHA256")
        mac.init(SecretKeySpec(password, "HmacSHA256"))
        mac.update(salt)
        mac.update(byteArrayOf(0, 0, 0, 1))
        var block = mac.doFinal()
        val result = block.copyOf()
        repeat(iterations - 1) {
            block = mac.doFinal(block)
            for (i in result.indices) result[i] = (result[i].toInt() xor block[i].toInt()).toByte()
        }
        return result
    }

    private fun b64(bytes: ByteArray) = Base64.encodeToString(bytes, Base64.NO_WRAP)
    private fun unb64(text: String) = Base64.decode(text, Base64.NO_WRAP)

    val isEmpty: Boolean get() = readAll().isEmpty()

    fun set(email: String, password: String, isTemporary: Boolean = false) {
        val salt = ByteArray(16).also { SecureRandom().nextBytes(it) }
        val map = readAll()
        map[email.trim().lowercase()] = Record(
            salt = b64(salt),
            hash = b64(derive(password, salt, ROUNDS, SHA256)),
            isTemporary = isTemporary,
            iterations = ROUNDS,
            algorithm = SHA256,
            updatedAt = System.currentTimeMillis(),
        )
        writeAll(map)
        onChange?.invoke()
    }

    /**
     * Returns false both when the password is wrong and when the address does
     * not exist — a sign-in form must not double as a staff directory.
     */
    fun verify(email: String, password: String): Boolean {
        val record = readAll()[email.trim().lowercase()] ?: return false
        if (password.isEmpty()) return false
        val derived = derive(password, unb64(record.salt), record.iterations, record.algorithm)
        return MessageDigest.isEqual(derived, unb64(record.hash))
    }

    fun isTemporary(email: String): Boolean =
        readAll()[email.trim().lowercase()]?.isTemporary ?: false

    /** Forgets every password on this device (joining another studio). */
    fun clear() {
        writeAll(emptyMap())
        onChange?.invoke()
    }

    fun remove(email: String) {
        val map = readAll()
        map.remove(email.trim().lowercase())
        writeAll(map)
        onChange?.invoke()
    }

    /** Credentials in the shared wire format (only the cross-platform algorithm travels). */
    fun exportWire(): Map<String, JsonObject> =
        readAll().filterValues { it.algorithm == SHA256 }.mapValues { (email, r) ->
            buildJsonObject {
                put("email", email)
                put("algorithm", "pbkdf2-sha256")
                put("iterations", r.iterations)
                put("salt", r.salt)
                put("hash", r.hash)
                put("mustChangePassword", r.isTemporary)
                put("updatedAt", WireDates.format(r.updatedAt))
            }
        }

    /** Applies credentials that arrived from another device (null = removed). */
    fun importWire(changes: List<Pair<String, JsonObject?>>) {
        val map = readAll()
        for ((id, data) in changes) {
            val email = id.trim().lowercase()
            if (data == null) {
                map.remove(email)
                continue
            }
            if (data["algorithm"]?.jsonPrimitive?.contentOrNull != "pbkdf2-sha256") continue
            map[email] = Record(
                salt = data["salt"]?.jsonPrimitive?.contentOrNull ?: continue,
                hash = data["hash"]?.jsonPrimitive?.contentOrNull ?: continue,
                isTemporary = data["mustChangePassword"]?.jsonPrimitive?.booleanOrNull ?: false,
                iterations = data["iterations"]?.jsonPrimitive?.intOrNull ?: ROUNDS,
                algorithm = SHA256,
                updatedAt = data["updatedAt"]?.jsonPrimitive?.contentOrNull?.let { WireDates.parse(it) } ?: 0L,
            )
        }
        writeAll(map)
    }

    private companion object {
        const val ROUNDS = 150_000
        const val SHA256 = "pbkdf2-sha256"
        const val LEGACY_SHA1 = "pbkdf2-sha1"
    }
}
