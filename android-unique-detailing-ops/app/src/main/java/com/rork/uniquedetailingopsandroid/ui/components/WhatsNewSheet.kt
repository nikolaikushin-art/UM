package com.rork.uniquedetailingopsandroid.ui.components

import android.content.Context
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.AdsClick
import androidx.compose.material.icons.filled.BarChart
import androidx.compose.material.icons.filled.CardGiftcard
import androidx.compose.material.icons.filled.DirectionsCar
import androidx.compose.material.icons.filled.EventAvailable
import androidx.compose.material.icons.filled.Favorite
import androidx.compose.material.icons.filled.PhotoCamera
import androidx.compose.material.icons.filled.Payments
import androidx.compose.material.icons.filled.VerifiedUser
import androidx.compose.material.icons.filled.Widgets
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.rork.uniquedetailingopsandroid.data.L10n
import com.rork.uniquedetailingopsandroid.data.Permission
import com.rork.uniquedetailingopsandroid.data.StaffRole
import com.rork.uniquedetailingopsandroid.data.StudioState
import com.rork.uniquedetailingopsandroid.ui.theme.Brand

/**
 * "What's new" — shown once after an update, so features don't stay hidden,
 * and again from Studio. Same list as iPhone and web; each person sees only
 * what their role can use.
 */
object WhatsNew {
    const val VERSION = "1.0.1"
    /** Raised when the list gains something, so people who saw an older list see it again. */
    private const val REVISION = "$VERSION#2"
    private const val KEY = "whatsNewSeen"

    fun isDue(context: Context): Boolean =
        context.getSharedPreferences("umw.ui", Context.MODE_PRIVATE).getString(KEY, null) != REVISION

    fun markSeen(context: Context) {
        context.getSharedPreferences("umw.ui", Context.MODE_PRIVATE).edit().putString(KEY, REVISION).apply()
    }
}

private data class WhatsNewRow(val icon: ImageVector, val title: String, val detail: String)

@Composable
fun WhatsNewSheet(state: StudioState, onDismiss: () -> Unit) {
    val context = androidx.compose.ui.platform.LocalContext.current
    val frontDesk = state.can(Permission.ORDERS_CREATE)
    val rows = buildList {
        add(WhatsNewRow(Icons.Filled.Widgets, L10n.t("Valdiklis ekrane", "Home Screen widget", "Виджет на экране"), L10n.t("Šiandienos automobiliai ir kiti užsakymai — pagrindiniame ekrane.", "Today's cars and the next bookings — on the Home Screen.", "Машины на сегодня и ближайшие записи — на главном экране.")))
        if (frontDesk) add(WhatsNewRow(Icons.Filled.EventAvailable, L10n.t("Registracija internetu", "Online booking", "Онлайн-запись"), L10n.t("Klientai registruojasi patys — registracija iškart kalendoriuje. Studija → Registracija internetu.", "Clients book themselves — straight into the calendar. Studio → Online booking.", "Клиенты записываются сами — сразу в календарь. Студия → Онлайн-запись.")))
        if (state.can(Permission.CLIENTS_CREATE)) add(WhatsNewRow(Icons.Filled.Favorite, L10n.t("Laikas sugrįžti", "Time to come back", "Пора вернуться"), L10n.t("Klientai → kam laikas pakartoti paslaugą ar kas seniai lankėsi; kvietimas vienu paspaudimu.", "Clients → who is due for a repeat or hasn't visited for a while; invite in one tap.", "Клиенты → кому пора повторить услугу или кто давно не был; приглашение в одно касание.")))
        if (frontDesk) add(WhatsNewRow(Icons.Filled.CardGiftcard, L10n.t("Kuponai ir abonementai", "Gift cards & packages", "Сертификаты и абонементы"), L10n.t("Dovanų kuponai ir vizitų abonementai su QR kodu.", "Gift cards and visit packages with a QR code.", "Подарочные сертификаты и абонементы с QR-кодом.")))
        add(WhatsNewRow(Icons.Filled.PhotoCamera, L10n.t("Foto ataskaita klientui", "Photo report for the client", "Фотоотчёт клиенту"), L10n.t("Užsakyme → „Klientui“: nuotraukos prieš ir po, sertifikatas, siuntimas per WhatsApp.", "In an order → “For the client”: before/after photos, certificate, send via WhatsApp.", "В заказе → «Клиенту»: фото до и после, сертификат, отправка в WhatsApp.")))
        add(WhatsNewRow(Icons.Filled.DirectionsCar, L10n.t("Užrakinimo ekrane", "On the lock screen", "На экране блокировки"), L10n.t("Automobilis, kurį dabar ruošiate: atlikti žingsniai ir likęs laikas.", "The car you are working on: steps done and time left.", "Машина в работе: выполненные этапы и оставшееся время.")))
        add(WhatsNewRow(Icons.Filled.VerifiedUser, L10n.t("Kliento vertė ir priežiūros planas", "Client value and care plan", "Ценность клиента и план ухода"), L10n.t("Kliento puslapyje: vizitai, išleista suma ir kada kartoti keramiką ar PPF.", "On the client page: visits, amount spent and when ceramic or PPF is due.", "На странице клиента: визиты, потраченная сумма и когда повторить керамику или PPF.")))
        add(WhatsNewRow(Icons.Filled.AdsClick, L10n.t("Greiti veiksmai", "Quick actions", "Быстрые действия"), L10n.t("Ilgai paspauskite programėlės ikoną: naujas užsakymas, šiandien, užsakymai.", "Touch and hold the app icon: new order, today, orders.", "Удерживайте иконку приложения: новый заказ, сегодня, заказы.")))
        if (state.role == StaffRole.MANAGER) {
            add(WhatsNewRow(Icons.Filled.BarChart, L10n.t("Savininko pulsas", "Owner's pulse", "Пульс владельца"), L10n.t("Ataskaitose: pajamos, palyginimas, meistrai, grįžtantys klientai.", "In Reports: revenue, comparison, masters, returning clients.", "В отчётах: выручка, сравнение, мастера, постоянные клиенты.")))
            add(WhatsNewRow(Icons.Filled.Payments, L10n.t("Atlyginimai", "Pay", "Зарплаты"), L10n.t("Ataskaitose: meistrų procentai ir bazė, suma už mėnesį, CSV buhalterei.", "In Reports: masters' percent and fixed pay, the month's total, CSV for the accountant.", "В отчётах: проценты и оклад мастеров, сумма за месяц, CSV для бухгалтера.")))
        }
    }
    val close = {
        WhatsNew.markSeen(context)
        onDismiss()
    }
    BrandSheet(title = L10n.t("Kas naujo", "What's new", "Что нового"), onDismiss = close) {
        Column(
            Modifier
                .weight(1f, fill = false)
                .verticalScroll(rememberScrollState())
                .padding(horizontal = 20.dp, vertical = 8.dp),
            verticalArrangement = Arrangement.spacedBy(18.dp),
        ) {
            Text("Unique Motorworks ${WhatsNew.VERSION}", fontSize = 14.sp, color = Brand.colors.textSecondary)
            rows.forEach { row ->
                Row(
                    Modifier.clearAndSetSemantics { contentDescription = "${row.title}. ${row.detail}" },
                    horizontalArrangement = Arrangement.spacedBy(16.dp),
                    verticalAlignment = Alignment.Top,
                ) {
                    Icon(row.icon, contentDescription = null, tint = Brand.colors.accent, modifier = Modifier.size(24.dp))
                    Column(verticalArrangement = Arrangement.spacedBy(2.dp)) {
                        Text(row.title, fontSize = 16.sp, fontWeight = FontWeight.SemiBold, color = Brand.colors.textPrimary)
                        Text(row.detail, fontSize = 14.sp, color = Brand.colors.textSecondary)
                    }
                }
            }
        }
        PrimaryButton(L10n.t("Tęsti", "Continue", "Продолжить"), Modifier.fillMaxWidth().padding(horizontal = 20.dp, vertical = 12.dp)) { close() }
    }
}
