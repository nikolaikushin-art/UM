package com.rork.uniquedetailingopsandroid.ui.screens

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Cloud
import androidx.compose.material.icons.filled.CloudOff
import androidx.compose.material.icons.filled.ContentCopy
import androidx.compose.material.icons.filled.Dns
import androidx.compose.material.icons.filled.Key
import androidx.compose.material.icons.filled.Link
import androidx.compose.material.icons.filled.LinkOff
import androidx.compose.material.icons.filled.Sync
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.platform.LocalClipboardManager
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import com.rork.uniquedetailingopsandroid.data.AppStore
import com.rork.uniquedetailingopsandroid.data.Fmt
import com.rork.uniquedetailingopsandroid.data.L10n
import com.rork.uniquedetailingopsandroid.data.Pairing
import com.rork.uniquedetailingopsandroid.data.Permission
import com.rork.uniquedetailingopsandroid.data.StudioState
import com.rork.uniquedetailingopsandroid.data.SyncConfig
import com.rork.uniquedetailingopsandroid.data.SyncPhase
import com.rork.uniquedetailingopsandroid.data.SyncStatus
import com.rork.uniquedetailingopsandroid.ui.components.BrandCard
import com.rork.uniquedetailingopsandroid.ui.components.DetailScreen
import com.rork.uniquedetailingopsandroid.ui.components.InfoRow
import com.rork.uniquedetailingopsandroid.ui.components.InlineErrorBanner
import com.rork.uniquedetailingopsandroid.ui.components.PrimaryButton
import com.rork.uniquedetailingopsandroid.ui.components.SecondaryButton
import com.rork.uniquedetailingopsandroid.ui.components.SectionHeader
import com.rork.uniquedetailingopsandroid.ui.theme.Brand

fun syncPhaseTitle(status: SyncStatus): String = when (status.phase) {
    SyncPhase.OFF -> L10n.t("Neprijungta", "Not connected", "Не подключено")
    SyncPhase.SYNCING -> L10n.t("Sinchronizuojama…", "Syncing…", "Синхронизация…")
    SyncPhase.IDLE -> L10n.t("Sinchronizuota", "Up to date", "Синхронизировано")
    SyncPhase.OFFLINE -> L10n.t("Nėra ryšio — pakeitimai išsaugoti įrenginyje", "Offline — changes are kept on this device", "Нет связи — изменения сохранены на устройстве")
    SyncPhase.ERROR -> L10n.t("Sinchronizavimo klaida", "Sync error", "Ошибка синхронизации")
}

/** Paste-a-code form, used on the first-run screen and on the sync page. */
@Composable
fun JoinWithCode(store: AppStore) {
    var code by remember { mutableStateOf("") }
    var error by remember { mutableStateOf<String?>(null) }
    Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
        error?.let { InlineErrorBanner(it) }
        BrandField(
            label = L10n.t("Susiejimo kodas", "Pairing code", "Код подключения"),
            value = code,
            placeholder = "UMW1.…",
            minLines = 3,
        ) { code = it }
        PrimaryButton(
            title = L10n.t("Prisijungti prie studijos", "Join the studio", "Подключиться к студии"),
            icon = Icons.Filled.Link,
            enabled = code.isNotBlank(),
        ) {
            val config = Pairing.decode(code)
            if (config == null) {
                error = L10n.t("Neteisingas susiejimo kodas.", "Invalid pairing code.", "Неверный код подключения.")
            } else {
                error = null
                store.joinStudio(config)
            }
        }
        Text(
            text = L10n.t(
                "Šio įrenginio įrašai bus pakeisti studijos duomenimis; po to prisijunkite savo paskyra.",
                "This device's records are replaced by the studio's data; then sign in with your own account.",
                "Записи этого устройства будут заменены данными студии; затем войдите своей учётной записью.",
            ),
            fontSize = 12.sp,
            color = Brand.colors.textTertiary,
        )
    }
}

/** Studio → Sync between devices. */
@Composable
fun SyncPage(store: AppStore, state: StudioState, onBack: () -> Unit) {
    val status by store.syncStatus.collectAsStateWithLifecycle()
    val config by store.syncConfig.collectAsStateWithLifecycle()
    val isManager = state.can(Permission.STAFF_MANAGE)
    val clipboard = LocalClipboardManager.current
    var url by remember { mutableStateOf("") }
    var anonKey by remember { mutableStateOf("") }
    var studioKey by remember { mutableStateOf("") }
    var error by remember { mutableStateOf<String?>(null) }
    var copied by remember { mutableStateOf(false) }

    DetailScreen(
        title = L10n.t("Sinchronizavimas", "Sync between devices", "Синхронизация"),
        subtitle = syncPhaseTitle(status),
        onBack = onBack,
    ) {
        BrandCard {
            Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                SectionHeader(L10n.t("Būsena", "Status", "Состояние"))
                InfoRow(
                    if (config != null) Icons.Filled.Cloud else Icons.Filled.CloudOff,
                    L10n.t("Ryšys", "Connection", "Связь"),
                    syncPhaseTitle(status),
                    when (status.phase) {
                        SyncPhase.IDLE -> Brand.colors.success
                        SyncPhase.ERROR -> Brand.colors.accent
                        SyncPhase.OFFLINE -> Brand.colors.warning
                        else -> null
                    },
                )
                InfoRow(
                    Icons.Filled.Sync,
                    L10n.t("Paskutinis sinchronizavimas", "Last sync", "Последняя синхронизация"),
                    status.lastSyncAt?.let { Fmt.historyDate(it) } ?: "—",
                )
                config?.let { InfoRow(Icons.Filled.Dns, L10n.t("Serveris", "Server", "Сервер"), runCatching { java.net.URL(it.url).host }.getOrDefault(it.url)) }
                if (status.phase == SyncPhase.ERROR) status.lastError?.let { InlineErrorBanner(it) }
                Text(
                    text = L10n.t(
                        "Visi studijos įrenginiai — iPhone, iPad, Android ir kompiuteriai — mato tuos pačius užsakymus, klientus, sandėlį, kainas ir darbuotojus. Pakeitimai persiunčiami per kelias sekundes; be ryšio programa dirba toliau ir išsiunčia pakeitimus vėliau.",
                        "Every studio device — iPhone, iPad, Android and computers — sees the same orders, clients, stock, prices and staff. Changes travel within seconds; offline, the app keeps working and sends changes later.",
                        "Все устройства студии — iPhone, iPad, Android и компьютеры — видят одни и те же заказы, клиентов, склад, цены и сотрудников. Изменения доходят за несколько секунд; без связи приложение работает дальше и отправит изменения позже.",
                    ),
                    fontSize = 12.sp,
                    color = Brand.colors.textTertiary,
                )
            }
        }

        val current = config
        if (current != null) {
            SecondaryButton(L10n.t("Sinchronizuoti dabar", "Sync now", "Синхронизировать сейчас"), icon = Icons.Filled.Sync) { store.syncNow() }
            if (isManager) {
                BrandCard {
                    Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
                        SectionHeader(L10n.t("Prijungti kitą įrenginį", "Connect another device", "Подключить другое устройство"))
                        Text(
                            text = L10n.t(
                                "Nukopijuokite kodą ir įklijuokite jį naujame įrenginyje: pirmame programos ekrane pasirinkite „Prisijungti prie esamos studijos“. Kodą laikykite paslaptyje — jis atveria studijos duomenis.",
                                "Copy the code and paste it on the new device: on the app's first screen choose “Join an existing studio”. Keep the code secret — it unlocks the studio's data.",
                                "Скопируйте код и вставьте его на новом устройстве: на первом экране приложения выберите «Подключиться к существующей студии». Храните код в секрете — он открывает данные студии.",
                            ),
                            fontSize = 13.sp,
                            color = Brand.colors.textSecondary,
                        )
                        Text(text = Pairing.encode(current), fontSize = 11.sp, fontFamily = FontFamily.Monospace, color = Brand.colors.textSecondary)
                        PrimaryButton(
                            title = if (copied) L10n.t("Nukopijuota", "Copied", "Скопировано") else L10n.t("Kopijuoti susiejimo kodą", "Copy pairing code", "Скопировать код подключения"),
                            icon = Icons.Filled.ContentCopy,
                        ) {
                            clipboard.setText(AnnotatedString(Pairing.encode(current)))
                            copied = true
                        }
                        SecondaryButton(L10n.t("Atjungti šį įrenginį", "Disconnect this device", "Отключить это устройство"), icon = Icons.Filled.LinkOff) {
                            store.disconnectSync()
                        }
                    }
                }
            }
        } else if (isManager) {
            BrandCard {
                Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
                    SectionHeader(L10n.t("Prisijungti su kodu", "Join with a code", "Подключиться по коду"))
                    JoinWithCode(store)
                }
            }
            BrandCard {
                Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
                    SectionHeader(L10n.t("Sukurti studijos sinchronizavimą", "Set up studio sync", "Настроить синхронизацию студии"))
                    Text(
                        text = L10n.t(
                            "Paprastai nereikia: įrenginys susiejamas kodu. Rankiniu būdu — sinchronizavimo API adresas ir programėlės raktas (docs/DEPLOY.md).",
                            "Usually not needed: devices are linked with a code. Manually: the sync API address and the app key (docs/DEPLOY.md).",
                            "Обычно не нужно: устройство подключается кодом. Вручную — адрес API синхронизации и ключ приложения (docs/DEPLOY.md).",
                        ),
                        fontSize = 13.sp,
                        color = Brand.colors.textSecondary,
                    )
                    error?.let { InlineErrorBanner(it) }
                    BrandField(L10n.t("Serverio adresas", "Server URL", "Адрес сервера"), url, placeholder = "https://…neon.tech") { url = it.trim() }
                    BrandField(L10n.t("Programėlės raktas", "App key", "Ключ приложения"), anonKey, placeholder = "eyJhbGciOi…") { anonKey = it.trim() }
                    BrandField(L10n.t("Studijos raktas", "Studio key", "Ключ студии"), studioKey) { studioKey = it.trim() }
                    SecondaryButton(L10n.t("Sugeneruoti studijos raktą", "Generate studio key", "Создать ключ студии"), icon = Icons.Filled.Key) {
                        studioKey = Pairing.generateStudioKey()
                    }
                    PrimaryButton(L10n.t("Įjungti sinchronizavimą", "Turn on sync", "Включить синхронизацию"), icon = Icons.Filled.Cloud) {
                        val next = SyncConfig(url.trim(), anonKey.trim(), studioKey.trim())
                        if (!next.isValid) {
                            error = L10n.t(
                                "Patikrinkite adresą (https://…), programėlės raktą ir studijos raktą (bent 32 simboliai).",
                                "Check the address (https://…), the app key and the studio key (32+ characters).",
                                "Проверьте адрес (https://…), ключ приложения и ключ студии (не короче 32 символов).",
                            )
                        } else {
                            error = null
                            store.connectSync(next)
                        }
                    }
                }
            }
        } else {
            BrandCard {
                Text(
                    text = L10n.t("Sinchronizavimą įjungia studijos vadovas.", "Sync is set up by the studio manager.", "Синхронизацию настраивает руководитель студии."),
                    fontSize = 13.sp,
                    color = Brand.colors.textSecondary,
                )
            }
        }
    }
}
