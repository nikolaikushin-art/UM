package com.rork.uniquedetailingopsandroid.ui.components

import android.content.ActivityNotFoundException
import android.content.ClipData
import android.content.ClipboardManager
import android.content.Context
import android.content.Intent
import android.net.Uri
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.defaultMinSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.Chat
import androidx.compose.material.icons.automirrored.filled.Send
import androidx.compose.material.icons.filled.Call
import androidx.compose.material.icons.filled.Phone
import androidx.compose.material.icons.filled.Sms
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.rork.uniquedetailingopsandroid.data.Fmt
import com.rork.uniquedetailingopsandroid.data.L10n
import com.rork.uniquedetailingopsandroid.ui.theme.Brand

/** Ready-made texts to clients — the same wording as iOS and web. */
enum class ClientMessage { BLANK, BOOKING_CONFIRMED, CAR_READY, REMINDER;

    val title: String
        get() = when (this) {
            BLANK -> L10n.t("Tuščia žinutė", "Empty message", "Пустое сообщение")
            BOOKING_CONFIRMED -> L10n.t("Rezervacija patvirtinta", "Booking confirmed", "Запись подтверждена")
            CAR_READY -> L10n.t("Automobilis paruoštas", "Car is ready", "Машина готова")
            REMINDER -> L10n.t("Priminimas", "Reminder", "Напоминание")
        }

    fun text(name: String, vehicle: String, start: Long?, studio: String): String {
        val first = name.split(" ").firstOrNull()?.takeIf { it.isNotBlank() } ?: name
        val car = vehicle.ifBlank { L10n.t("automobilis", "car", "автомобиль") }
        val whenText = start?.let { "${Fmt.historyDate(it)}, ${Fmt.time(it)}" } ?: ""
        return when (this) {
            BLANK -> ""
            BOOKING_CONFIRMED -> L10n.t(
                "Sveiki, $first! Jūsų $car rezervacija $whenText patvirtinta. Iki pasimatymo! $studio",
                "Hello $first! Your booking for the $car on $whenText is confirmed. See you soon! $studio",
                "Здравствуйте, $first! Ваша запись на $car $whenText подтверждена. До встречи! $studio",
            )
            CAR_READY -> L10n.t(
                "Sveiki, $first! Jūsų $car paruoštas — galite atsiimti. Ačiū! $studio",
                "Hello $first! Your $car is ready for collection. Thank you! $studio",
                "Здравствуйте, $first! Ваш $car готов, можно забирать. Спасибо! $studio",
            )
            REMINDER -> L10n.t(
                "Sveiki, $first! Atėjo laikas pakartotinei $car priežiūrai. Parašykite, kada jums patogu. $studio",
                "Hello $first! It's time for your $car's next service. Let us know when suits you. $studio",
                "Здравствуйте, $first! Пора на повторное обслуживание $car. Напишите, когда вам удобно. $studio",
            )
        }
    }
}

object PhoneNumber {
    /** "+37061234567", or null when the number cannot be dialled. */
    fun international(raw: String): String? {
        val trimmed = raw.trim()
        var digits = trimmed.filter { it.isDigit() }
        if (!trimmed.startsWith("+")) {
            digits = when {
                digits.startsWith("00") -> digits.drop(2)
                digits.startsWith("8") && digits.length == 9 -> "370" + digits.drop(1)
                digits.startsWith("6") && digits.length == 8 -> "370$digits"
                else -> digits
            }
        }
        return if (digits.length >= 8) "+$digits" else null
    }
}

private enum class Channel(val label: String, val icon: ImageVector, val tint: Color) {
    CALL("call", Icons.Filled.Call, Color(0xFFE8123F)),
    SMS("SMS", Icons.Filled.Sms, Color(0xFF34C759)),
    WHATSAPP("WhatsApp", Icons.AutoMirrored.Filled.Chat, Color(0xFF25D366)),
    VIBER("Viber", Icons.Filled.Phone, Color(0xFF7360F2)),
    TELEGRAM("Telegram", Icons.AutoMirrored.Filled.Send, Color(0xFF2AABEE)),
}

/**
 * Call, SMS, WhatsApp, Viber and Telegram for one client, with ready-made texts.
 * Messages go from the staff member's own apps — no SMS provider involved.
 */
@Composable
fun ContactActions(
    name: String,
    phone: String,
    studio: String,
    vehicle: String = "",
    start: Long? = null,
    suggested: List<ClientMessage> = ClientMessage.entries,
) {
    val context = LocalContext.current
    var message by remember(suggested) { mutableStateOf(suggested.firstOrNull() ?: ClientMessage.BLANK) }
    var notice by remember { mutableStateOf<String?>(null) }
    val number = PhoneNumber.international(phone)

    if (number == null) {
        Text(L10n.t("Telefono numeris neteisingas", "The phone number is not valid", "Неверный номер телефона"), fontSize = 12.sp, color = Brand.colors.warning)
        return
    }

    Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
        FilterPills(options = suggested.map { PillOption(it, it.title) }, selection = message) { message = it }
        Row(horizontalArrangement = Arrangement.spacedBy(8.dp), modifier = Modifier.fillMaxWidth()) {
            Channel.entries.forEach { channel ->
                val label = if (channel == Channel.CALL) L10n.t("Skambinti", "Call", "Звонок") else channel.label
                Column(
                    horizontalAlignment = Alignment.CenterHorizontally,
                    verticalArrangement = Arrangement.spacedBy(4.dp, Alignment.CenterVertically),
                    modifier = Modifier
                        .weight(1f)
                        .defaultMinSize(minHeight = 58.dp)
                        .background(Brand.colors.surfaceElevated, RoundedCornerShape(12.dp))
                        .clickable { notice = open(context, channel, number, if (channel == Channel.CALL) "" else message.text(name, vehicle, start, studio)) }
                        .semantics { contentDescription = "$label: $name" }
                        .padding(vertical = 8.dp),
                ) {
                    Icon(channel.icon, contentDescription = null, tint = channel.tint, modifier = Modifier.size(20.dp))
                    Text(label, fontSize = 11.sp, fontWeight = FontWeight.Medium, color = Brand.colors.textSecondary, maxLines = 1, overflow = TextOverflow.Ellipsis)
                }
            }
        }
        notice?.let { Text(it, fontSize = 12.sp, color = Brand.colors.textSecondary) }
    }
}

/** Opens the channel; returns a note for the person, or null. */
private fun open(context: Context, channel: Channel, phone: String, text: String): String? {
    val digits = phone.filter { it.isDigit() }
    val body = Uri.encode(text)
    val uri = when (channel) {
        Channel.CALL -> Uri.parse("tel:$phone")
        Channel.SMS -> Uri.parse(if (text.isEmpty()) "smsto:$phone" else "smsto:$phone?body=$body")
        Channel.WHATSAPP -> Uri.parse(if (text.isEmpty()) "https://wa.me/$digits" else "https://wa.me/$digits?text=$body")
        Channel.VIBER -> Uri.parse("viber://chat?number=%2B$digits")
        Channel.TELEGRAM -> Uri.parse("https://t.me/+$digits")
    }
    val action = when (channel) {
        Channel.CALL -> Intent.ACTION_DIAL
        Channel.SMS -> Intent.ACTION_SENDTO
        else -> Intent.ACTION_VIEW
    }
    val intent = Intent(action, uri).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
    if (channel == Channel.SMS && text.isNotEmpty()) intent.putExtra("sms_body", text)
    val copies = text.isNotEmpty() && (channel == Channel.VIBER || channel == Channel.TELEGRAM)
    if (copies) {
        (context.getSystemService(Context.CLIPBOARD_SERVICE) as? ClipboardManager)?.setPrimaryClip(ClipData.newPlainText("message", text))
    }
    return try {
        context.startActivity(intent)
        if (copies) L10n.t("Tekstas nukopijuotas — įklijuokite jį pokalbyje.", "Text copied — paste it into the chat.", "Текст скопирован — вставьте его в чат.") else null
    } catch (_: ActivityNotFoundException) {
        L10n.t("${channel.label} šiame įrenginyje neįdiegtas.", "${channel.label} is not installed on this device.", "${channel.label} не установлен на этом устройстве.")
    }
}
