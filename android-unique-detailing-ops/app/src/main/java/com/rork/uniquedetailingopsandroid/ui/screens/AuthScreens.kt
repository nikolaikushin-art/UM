package com.rork.uniquedetailingopsandroid.ui.screens

import com.rork.uniquedetailingopsandroid.data.L10n
import com.rork.uniquedetailingopsandroid.data.Tr

import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.defaultMinSize
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Check
import androidx.compose.material.icons.filled.Lock
import androidx.compose.material.icons.filled.Login
import androidx.compose.material.icons.filled.Storefront
import androidx.compose.material.icons.filled.VerifiedUser
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.rork.uniquedetailingopsandroid.data.AppStore
import com.rork.uniquedetailingopsandroid.data.ConsentType
import com.rork.uniquedetailingopsandroid.data.SeedData
import com.rork.uniquedetailingopsandroid.data.StudioState
import com.rork.uniquedetailingopsandroid.ui.components.BrandCard
import com.rork.uniquedetailingopsandroid.ui.components.BrandMark
import com.rork.uniquedetailingopsandroid.ui.components.LanguageSwitcher
import com.rork.uniquedetailingopsandroid.ui.components.BrandSheet
import com.rork.uniquedetailingopsandroid.ui.components.InlineErrorBanner
import com.rork.uniquedetailingopsandroid.ui.components.SecondaryButton
import com.rork.uniquedetailingopsandroid.ui.components.PrimaryButton
import com.rork.uniquedetailingopsandroid.ui.components.pressable
import com.rork.uniquedetailingopsandroid.ui.theme.Brand
import com.rork.uniquedetailingopsandroid.ui.theme.Metrics
import kotlinx.coroutines.launch

/* -------------------------------------------------------------------------- */
/* Shared form controls                                                       */
/* -------------------------------------------------------------------------- */

@Composable
fun BrandField(
    label: String,
    value: String,
    modifier: Modifier = Modifier,
    placeholder: String = "",
    hint: String? = null,
    isPassword: Boolean = false,
    keyboardType: KeyboardType = KeyboardType.Text,
    minLines: Int = 1,
    onValueChange: (String) -> Unit,
) {
    Column(modifier.fillMaxWidth(), verticalArrangement = Arrangement.spacedBy(6.dp)) {
        Text(
            text = label.uppercase(),
            fontSize = 12.sp,
            fontWeight = FontWeight.SemiBold,
            letterSpacing = 0.5.sp,
            color = Brand.colors.textSecondary,
        )
        androidx.compose.foundation.text.BasicTextField(
            value = value,
            onValueChange = onValueChange,
            singleLine = minLines == 1,
            minLines = minLines,
            textStyle = androidx.compose.ui.text.TextStyle(
                color = Brand.colors.textPrimary,
                fontSize = 15.sp,
            ),
            cursorBrush = androidx.compose.ui.graphics.SolidColor(Brand.colors.accent),
            visualTransformation = if (isPassword) {
                androidx.compose.ui.text.input.PasswordVisualTransformation()
            } else {
                androidx.compose.ui.text.input.VisualTransformation.None
            },
            keyboardOptions = KeyboardOptions(keyboardType = keyboardType),
            modifier = Modifier
                .fillMaxWidth()
                .defaultMinSize(minHeight = Metrics.minTouchTarget)
                .clip(RoundedCornerShape(Metrics.controlRadius))
                .background(Brand.colors.canvas)
                .border(
                    BorderStroke(1.dp, Brand.colors.divider),
                    RoundedCornerShape(Metrics.controlRadius),
                )
                .padding(horizontal = 12.dp, vertical = 12.dp),
            decorationBox = { inner ->
                if (value.isEmpty() && placeholder.isNotEmpty()) {
                    Text(placeholder, fontSize = 15.sp, color = Brand.colors.textTertiary)
                }
                inner()
            },
        )
        if (hint != null) {
            Text(text = hint, fontSize = 11.sp, color = Brand.colors.textTertiary)
        }
    }
}

/** A row of mutually exclusive choices, used where a picker would be overkill. */
@Composable
fun <T> ChoiceRow(
    options: List<Pair<T, String>>,
    selection: T,
    modifier: Modifier = Modifier,
    onSelect: (T) -> Unit,
) {
    Column(modifier.fillMaxWidth(), verticalArrangement = Arrangement.spacedBy(6.dp)) {
        options.chunked(2).forEach { row ->
            Row(horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                row.forEach { (id, label) ->
                    val isActive = id == selection
                    Box(
                        Modifier
                            .weight(1f)
                            .defaultMinSize(minHeight = Metrics.minTouchTarget)
                            .clip(RoundedCornerShape(Metrics.controlRadius))
                            .background(if (isActive) Brand.colors.accent else Brand.colors.canvas)
                            .border(
                                BorderStroke(
                                    1.dp,
                                    if (isActive) Brand.colors.accent else Brand.colors.divider,
                                ),
                                RoundedCornerShape(Metrics.controlRadius),
                            )
                            .pressable { onSelect(id) },
                        contentAlignment = Alignment.Center,
                    ) {
                        Text(
                            text = label,
                            fontSize = 14.sp,
                            fontWeight = FontWeight.SemiBold,
                            color = if (isActive) Color.White else Brand.colors.textSecondary,
                        )
                    }
                }
                if (row.size == 1) Spacer(Modifier.weight(1f))
            }
        }
    }
}

@Composable
fun BrandSwitch(checked: Boolean, enabled: Boolean = true, onChange: (Boolean) -> Unit) {
    Box(
        Modifier
            .width(50.dp)
            .height(30.dp)
            .clip(CircleShape)
            .background(
                when {
                    !enabled -> Brand.colors.surfaceElevated.copy(alpha = 0.5f)
                    checked -> Brand.colors.success
                    else -> Brand.colors.surfaceElevated
                },
            )
            .pressable(enabled) { onChange(!checked) },
        contentAlignment = if (checked) Alignment.CenterEnd else Alignment.CenterStart,
    ) {
        Box(
            Modifier
                .padding(horizontal = 3.dp)
                .size(24.dp)
                .clip(CircleShape)
                .background(Color.White),
        )
    }
}

/** Password strength meter, mirroring the iOS validator. */
@Composable
fun StrengthBar(password: String) {
    var score = 0
    if (password.length >= 8) score++
    if (password.length >= 12) score++
    if (password.any { it.isUpperCase() } && password.any { it.isLowerCase() }) score++
    if (password.any { it.isDigit() }) score++
    if (password.any { !it.isLetterOrDigit() }) score++

    val label = listOf(L10n.t("Labai silpnas", "Very weak", "Очень слабый"), L10n.t("Silpnas", "Weak", "Слабый"), L10n.t("Vidutinis", "Fair", "Средний"), L10n.t("Geras", "Good", "Хороший"), L10n.t("Patikimas", "Strong", "Надёжный"), L10n.t("Patikimas", "Strong", "Надёжный"))[score]
    val tint = when {
        score <= 1 -> Brand.colors.accent
        score <= 3 -> Brand.colors.warning
        else -> Brand.colors.success
    }

    Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
        Box(
            Modifier
                .weight(1f)
                .height(6.dp)
                .clip(CircleShape)
                .background(Brand.colors.surfaceElevated),
        ) {
            Box(
                Modifier
                    .fillMaxWidth((score + 1) / 6f)
                    .height(6.dp)
                    .clip(CircleShape)
                    .background(tint),
            )
        }
        Text(text = label, fontSize = 11.sp, fontWeight = FontWeight.SemiBold, color = Brand.colors.textSecondary)
    }
}

/* -------------------------------------------------------------------------- */
/* Sign in                                                                    */
/* -------------------------------------------------------------------------- */

/* -------------------------------------------------------------------------- */
/* Clean auth card — the same frame on every screen before the app            */
/* -------------------------------------------------------------------------- */

private val EMAIL_PATTERN = Regex("^[^\\s@]+@[^\\s@]+\\.[^\\s@]+$")

/**
 * One centred card: logo, one quiet line, the form, then a single row with the
 * language and the legal links. A soft brand-red glow sits at the very top.
 */
@Composable
internal fun AuthCard(
    store: AppStore,
    subtitle: String = L10n.t("Vidinė studijos sistema · tik darbuotojams", "Internal studio system · staff only", "Внутренняя система студии · только для сотрудников"),
    content: @Composable () -> Unit,
) {
    Box(
        Modifier
            .fillMaxSize()
            .background(Brand.colors.canvas)
            .background(
                androidx.compose.ui.graphics.Brush.verticalGradient(
                    0f to Brand.colors.accent.copy(alpha = 0.14f),
                    0.35f to Color.Transparent,
                ),
            )
            .verticalScroll(rememberScrollState())
            .padding(horizontal = Metrics.gutter, vertical = 40.dp),
        contentAlignment = Alignment.Center,
    ) {
        Column(
            Modifier
                .widthIn(max = 440.dp)
                .fillMaxWidth()
                .clip(RoundedCornerShape(28.dp))
                .background(Brand.colors.surface.copy(alpha = 0.85f))
                .border(BorderStroke(1.dp, Brand.colors.divider), RoundedCornerShape(28.dp))
                .padding(horizontal = 24.dp, vertical = 28.dp),
            verticalArrangement = Arrangement.spacedBy(16.dp),
        ) {
            Box(Modifier.fillMaxWidth(), contentAlignment = Alignment.Center) { BrandMark(large = true) }
            Text(
                text = subtitle,
                fontSize = 15.sp,
                color = Brand.colors.textSecondary,
                textAlign = TextAlign.Center,
                modifier = Modifier.fillMaxWidth(),
            )
            Spacer(Modifier.height(4.dp))
            content()
            LegalNote(store)
        }
    }
}

/** Plain text link used for “Change” / “Show” and the footer. */
@Composable
private fun AuthLink(text: String, onClick: () -> Unit) {
    Text(
        text = text,
        fontSize = 14.sp,
        fontWeight = FontWeight.Medium,
        color = Brand.colors.textSecondary,
        modifier = Modifier
            .defaultMinSize(minHeight = 44.dp)
            .pressable(onClick = onClick)
            .padding(horizontal = 8.dp, vertical = 12.dp),
    )
}

/**
 * E-mail first, then the password — the same two steps on every platform. A
 * wrong password and an unknown address give the *same* answer, so the form
 * never reveals who works here.
 */
@Composable
fun SignInScreen(store: AppStore, state: StudioState) {
    var email by remember { mutableStateOf("") }
    var password by remember { mutableStateOf("") }
    var askPassword by remember { mutableStateOf(false) }
    var showPassword by remember { mutableStateOf(false) }
    var error by remember { mutableStateOf<String?>(null) }
    var isBusy by remember { mutableStateOf(false) }
    var linking by remember { mutableStateOf(false) }
    val scope = rememberCoroutineScope()
    val syncConfig by store.syncConfig.collectAsState()

    // A device not yet linked to the studio has no accounts to check against:
    // one quiet link pairs it with the code the manager provides.
    if (linking && syncConfig == null) {
        AuthCard(store, subtitle = L10n.t("Susieti įrenginį su studija", "Link this device to the studio", "Подключить устройство к студии")) {
            JoinWithCode(store)
            AuthLink(L10n.t("Atgal", "Back", "Назад")) { linking = false }
        }
        return
    }

    AuthCard(store) {
        error?.let { InlineErrorBanner(it) }
        if (state.lockoutRemaining > 0) {
            Text(
                text = L10n.t("Per daug bandymų. Pakartokite po ${state.lockoutRemaining} s.", "Too many attempts. Try again in ${state.lockoutRemaining} s.", "Слишком много попыток. Повторите через ${state.lockoutRemaining} с."),
                fontSize = 13.sp,
                color = Brand.colors.warning,
            )
        }

        if (!askPassword) {
            BrandField(
                label = L10n.t("El. paštas", "E-mail", "Почта"),
                value = email,
                placeholder = "vardas@uniquemotorworks.lt",
                keyboardType = KeyboardType.Email,
            ) {
                email = it
                error = null
            }
            PrimaryButton(
                title = L10n.t("Toliau", "Next", "Далее"),
                enabled = email.isNotBlank(),
            ) {
                if (EMAIL_PATTERN.matches(email.trim())) {
                    askPassword = true
                } else {
                    error = L10n.t("Patikrinkite el. pašto adresą.", "Check the e-mail address.", "Проверьте адрес почты.")
                }
            }
        } else {
            Row(
                Modifier
                    .fillMaxWidth()
                    .clip(RoundedCornerShape(14.dp))
                    .background(Brand.colors.canvas)
                    .border(BorderStroke(1.dp, Brand.colors.divider), RoundedCornerShape(14.dp))
                    .padding(start = 16.dp, end = 6.dp),
                verticalAlignment = Alignment.CenterVertically,
            ) {
                Text(
                    text = email.trim(),
                    fontSize = 15.sp,
                    color = Brand.colors.textPrimary,
                    maxLines = 1,
                    overflow = androidx.compose.ui.text.style.TextOverflow.Ellipsis,
                    modifier = Modifier.weight(1f),
                )
                AuthLink(L10n.t("Keisti", "Change", "Изменить")) {
                    askPassword = false
                    password = ""
                    error = null
                }
            }
            Box {
                BrandField(
                    label = L10n.t("Slaptažodis", "Password", "Пароль"),
                    value = password,
                    placeholder = L10n.t("Įveskite slaptažodį", "Enter password", "Введите пароль"),
                    isPassword = !showPassword,
                    keyboardType = KeyboardType.Password,
                ) {
                    password = it
                    error = null
                }
                Box(Modifier.align(Alignment.BottomEnd)) {
                    AuthLink(if (showPassword) L10n.t("Slėpti", "Hide", "Скрыть") else L10n.t("Rodyti", "Show", "Показать")) {
                        showPassword = !showPassword
                    }
                }
            }
            PrimaryButton(
                title = if (isBusy) L10n.t("Tikrinama…", "Checking…", "Проверяем…") else L10n.t("Prisijungti", "Sign in", "Войти"),
                enabled = !isBusy && state.lockoutRemaining == 0 && password.isNotEmpty(),
            ) {
                isBusy = true
                error = null
                scope.launch {
                    val result = store.signIn(email.trim(), password)
                    error = result.exceptionOrNull()?.message
                    isBusy = false
                }
            }
        }

        Text(
            text = L10n.t("Prieiga tik vadovo pakvietimu", "Access by manager invitation only", "Доступ только по приглашению руководителя"),
            fontSize = 13.sp,
            color = Brand.colors.textTertiary,
            textAlign = TextAlign.Center,
            modifier = Modifier.fillMaxWidth(),
        )

        if (syncConfig == null) {
            Box(Modifier.fillMaxWidth(), contentAlignment = Alignment.Center) {
                AuthLink(L10n.t("Susieti įrenginį", "Link this device", "Подключить устройство")) { linking = true }
            }
        }

    }
}

@Composable
private fun LegalNote(store: AppStore) {
    var showing by remember { mutableStateOf<String?>(null) }
    val language = store.state.value.settings.language

    Box(Modifier.fillMaxWidth().height(1.dp).background(Brand.colors.divider))
    Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
        com.rork.uniquedetailingopsandroid.data.AppLanguage.entries.forEach { option ->
            val isOn = option == language
            Text(
                text = option.code,
                fontSize = 12.sp,
                fontWeight = FontWeight.Bold,
                color = if (isOn) Brand.colors.textPrimary else Brand.colors.textTertiary,
                modifier = Modifier
                    .clip(CircleShape)
                    .background(if (isOn) Brand.colors.surfaceElevated else Color.Transparent)
                    .pressable { store.setLanguage(option) }
                    .defaultMinSize(minWidth = 40.dp, minHeight = 32.dp)
                    .padding(horizontal = 10.dp, vertical = 8.dp),
                textAlign = TextAlign.Center,
            )
        }
        Spacer(Modifier.weight(1f))
        Text(
            text = L10n.t("Sąlygos", "Terms", "Условия"),
            fontSize = 12.sp,
            color = Brand.colors.textTertiary,
            modifier = Modifier.pressable { showing = "terms" }.padding(horizontal = 6.dp, vertical = 12.dp),
        )
        Text(
            text = L10n.t("Privatumas", "Privacy", "Конфиденциальность"),
            fontSize = 12.sp,
            color = Brand.colors.textTertiary,
            modifier = Modifier.pressable { showing = "privacy" }.padding(horizontal = 6.dp, vertical = 12.dp),
        )
    }

    // Legal documents are reachable *before* an account exists — a person has a
    // right to read what they are agreeing to before they type a password.
    showing?.let { document ->
        BrandSheet(
            title = if (document == "terms") L10n.t("Naudojimo sąlygos", "Terms of use", "Условия использования") else L10n.t("Privatumo politika", "Privacy policy", "Политика обработки данных"),
            onDismiss = { showing = null },
        ) {
            val paragraphs = if (document == "terms") {
                listOf(
                    L10n.t("Programėlė skirta automobilių estetikos centro „Unique Motorworks“ darbuotojams ir naudojama užsakymams, klientams, sandėliui ir pamainoms tvarkyti.", "The app is intended for staff of the Unique Motorworks car aesthetics centre and is used to manage orders, clients, stock and shifts.", "Приложение предназначено для сотрудников центра эстетики автомобилей Unique Motorworks и используется для ведения заказов, клиентов, склада и смен."),
                    L10n.t("Prieigą suteikia studijos vadovas. Paskyra asmeninė: perduoti slaptažodį kitiems asmenims draudžiama. Visi veiksmai su užsakymais, mokėjimais ir asmens duomenimis įrašomi į veiksmų žurnalą.", "Access is granted by the studio manager. The account is personal: sharing the password is prohibited. Every action with orders, payments and personal data is written to the audit journal.", "Доступ выдаётся руководителем студии. Учётная запись персональна: передавать пароль другим лицам запрещено. Все действия с заказами, оплатами и персональными данными записываются в журнал действий."),
                    L10n.t("Studija atsako už darbuotojų įvedamų duomenų teisingumą ir už savalaikį prieigos uždarymą išėjusiems darbuotojams.", "The studio is responsible for the accuracy of data entered by staff and for closing access promptly when people leave.", "Студия отвечает за достоверность данных, которые вносят сотрудники, и за своевременное закрытие доступа уволившимся работникам."),
                    L10n.t("Dokumento versija 1.0", "Document version 1.0", "Версия документа 1.0"),
                )
            } else {
                listOf(
                    L10n.t("Programėlėje tvarkomi studijos klientų duomenys: vardas, telefonas, el. pašto adresas, automobilis ir aptarnavimo istorija. Tvarkymo pagrindas — duomenų subjekto sutikimas ir paslaugų sutarties vykdymas (BDAR 6 str.).", "The app processes studio client data: name, phone, e-mail, car and service history. The legal basis is the data subject's consent and performance of the service contract (GDPR Art. 6).", "В приложении обрабатываются данные клиентов студии: имя, телефон, адрес электронной почты, автомобиль и история обслуживания. Основание обработки — согласие субъекта и исполнение договора оказания услуг (ст. 6 GDPR)."),
                    L10n.t("Duomenys saugomi studijos įrenginiuose; įjungus sinchronizavimą — ir studijos serveryje (šifruotu ryšiu). Programėlė neperduoda jų tretiesiems asmenims ir nenaudoja išorinės analitikos.", "Data is stored on the studio's devices; with sync turned on, also on the studio's own server (encrypted connection). The app does not pass it to third parties and uses no external analytics.", "Данные хранятся на устройствах студии; при включённой синхронизации — также на сервере студии (по зашифрованному соединению). Приложение не передаёт их третьим лицам и не использует внешнюю аналитику."),
                    L10n.t("Klientas turi teisę prašyti pateikti, ištaisyti ar ištrinti savo duomenis. Prašymas registruojamas skiltyje „Prašymai“ ir turi būti išnagrinėtas per 30 dienų.", "The client may request access to, correction or deletion of their data. The request is logged under “Requests” and must be handled within 30 days.", "Клиент вправе запросить выдачу, исправление или удаление своих данных. Обращение регистрируется в разделе «Обращения» и должно быть рассмотрено в течение 30 дней."),
                    L10n.t("Finansiniai įrašai išsaugomi net ir ištrynus darbuotojo paskyrą — studija privalo juos saugoti.", "Financial records are kept even after a staff account is deleted — the studio is required to keep them.", "Финансовые записи сохраняются даже после удаления учётной записи сотрудника — студия обязана их хранить."),
                    L10n.t("Dokumento versija 1.0", "Document version 1.0", "Версия документа 1.0"),
                )
            }
            paragraphs.forEach {
                Text(text = it, fontSize = 13.sp, color = Brand.colors.textSecondary)
            }
        }
    }
}

/* -------------------------------------------------------------------------- */
/* Owner setup                                                                */
/* -------------------------------------------------------------------------- */

/* -------------------------------------------------------------------------- */
/* Consent, lock, forced password change                                      */
/* -------------------------------------------------------------------------- */

/**
 * Consent, asked once, with nothing pre-ticked and exactly one required item.
 * Cannot be dismissed — it is a gate, not a notice.
 */
@Composable
fun ConsentGate(store: AppStore) {
    var granted by remember { mutableStateOf(setOf<ConsentType>()) }

    BrandSheet(title = L10n.t("Sutikimai", "Consents", "Согласия"), onDismiss = {}, dismissible = false) {
        Text(
            text = L10n.t("Prieš pradėdami darbą patvirtinkite, kam studija gauna sutikimą. ", "Before you start, confirm what the studio has consent for. ", "Прежде чем начать работу, подтвердите, на что студия получает согласие. ") +
                L10n.t("Būtina pažymėti bent asmens duomenų tvarkymą — be jo klientų tvarkyti negalima.", "At least personal data processing must be ticked — clients cannot be managed without it.", "Отметить нужно как минимум обработку персональных данных — без неё вести клиентов нельзя."),
            fontSize = 13.sp,
            color = Brand.colors.textSecondary,
        )

        ConsentType.entries.forEach { type ->
            val isOn = granted.contains(type)
            Row(
                Modifier
                    .fillMaxWidth()
                    .clip(RoundedCornerShape(Metrics.controlRadius))
                    .background(Brand.colors.canvas)
                    .border(BorderStroke(1.dp, Brand.colors.divider), RoundedCornerShape(Metrics.controlRadius))
                    .pressable {
                        granted = if (isOn) granted - type else granted + type
                    }
                    .padding(12.dp),
                horizontalArrangement = Arrangement.spacedBy(12.dp),
            ) {
                Box(
                    Modifier
                        .size(20.dp)
                        .clip(RoundedCornerShape(6.dp))
                        .background(if (isOn) Brand.colors.accent else Color.Transparent)
                        .border(
                            BorderStroke(1.dp, if (isOn) Brand.colors.accent else Brand.colors.divider),
                            RoundedCornerShape(6.dp),
                        ),
                    contentAlignment = Alignment.Center,
                ) {
                    if (isOn) {
                        Icon(
                            Icons.Filled.Check,
                            contentDescription = null,
                            tint = Color.White,
                            modifier = Modifier.size(13.dp),
                        )
                    }
                }
                Column(verticalArrangement = Arrangement.spacedBy(4.dp)) {
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        Text(
                            text = type.title,
                            fontSize = 14.sp,
                            fontWeight = FontWeight.SemiBold,
                            color = Brand.colors.textPrimary,
                        )
                        if (type.isRequired) {
                            Spacer(Modifier.width(8.dp))
                            Text(
                                text = L10n.t("privaloma", "required", "обязательно"),
                                fontSize = 10.sp,
                                fontWeight = FontWeight.Bold,
                                color = Color.White,
                                modifier = Modifier
                                    .clip(CircleShape)
                                    .background(Brand.colors.accent)
                                    .padding(horizontal = 8.dp, vertical = 2.dp),
                            )
                        }
                    }
                    Text(text = type.detail, fontSize = 12.sp, color = Brand.colors.textSecondary)
                }
            }
        }

        PrimaryButton(
            title = L10n.t("Tęsti", "Continue", "Продолжить"),
            enabled = granted.contains(ConsentType.DATA_PROCESSING),
        ) {
            granted.forEach { store.grantConsent(it) }
        }
    }
}

/** Lock cover: the same clean card, password only. */
@Composable
fun AppLockScreen(store: AppStore, state: StudioState) {
    var password by remember { mutableStateOf("") }
    var error by remember { mutableStateOf<String?>(null) }
    val scope = rememberCoroutineScope()
    val name = state.account?.fullName
    AuthCard(
        store,
        subtitle = L10n.t("Programėlė užrakinta", "App locked", "Приложение заблокировано") + (name?.let { " · $it" } ?: ""),
    ) {
        error?.let { InlineErrorBanner(it) }
        BrandField(
            L10n.t("Slaptažodis", "Password", "Пароль"), password,
            placeholder = L10n.t("Įveskite slaptažodį", "Enter password", "Введите пароль"),
            isPassword = true,
            keyboardType = KeyboardType.Password,
        ) {
            password = it
            error = null
        }
        PrimaryButton(
            title = L10n.t("Atrakinti", "Unlock", "Разблокировать"),
            icon = Icons.Filled.Lock,
            enabled = password.isNotEmpty(),
        ) {
            scope.launch {
                if (!store.unlock(password)) {
                    error = L10n.t("Neteisingas slaptažodis.", "Wrong password.", "Неверный пароль.")
                    password = ""
                }
            }
        }
        AuthLink(L10n.t("Atsijungti", "Sign out", "Выйти")) { store.signOut() }
    }
}

/**
 * A manager-issued password must be replaced before any work happens: the sheet
 * cannot be dismissed, the only way past it is a new password or signing out.
 */
@Composable
fun ForcedPasswordChange(store: AppStore) {
    var current by remember { mutableStateOf("") }
    var next by remember { mutableStateOf("") }
    var repeat by remember { mutableStateOf("") }
    var error by remember { mutableStateOf<String?>(null) }
    val scope = rememberCoroutineScope()

    BrandSheet(title = L10n.t("Slaptažodžio keitimas", "Change password", "Смена пароля"), onDismiss = {}, dismissible = false) {
        Text(
            text = L10n.t("Prisijungėte su vadovo išduotu slaptažodžiu. Nustatykite savąjį — vadovas jo nematys.", "You signed in with a password issued by the manager. Set your own — the manager will not see it.", "Вы вошли с паролем, который выдал руководитель. Задайте свой — руководитель его не увидит."),
            fontSize = 13.sp,
            color = Brand.colors.textSecondary,
        )
        error?.let { InlineErrorBanner(it) }
        BrandField(L10n.t("Dabartinis slaptažodis", "Current password", "Текущий пароль"), current, isPassword = true) { current = it }
        BrandField(L10n.t("Naujas slaptažodis", "New password", "Новый пароль"), next, isPassword = true) { next = it }
        if (next.isNotEmpty()) StrengthBar(next)
        BrandField(L10n.t("Pakartokite naują slaptažodį", "Repeat the new password", "Повторите новый пароль"), repeat, isPassword = true) { repeat = it }

        PrimaryButton(
            title = L10n.t("Keisti slaptažodį", "Change password", "Сменить пароль"),
            enabled = next.length >= 8 && next == repeat && current.isNotBlank(),
        ) {
            scope.launch {
                val result = store.changePassword(current, next)
                error = result.exceptionOrNull()?.message
            }
        }
        Text(
            text = L10n.t("Atsijungti nuo paskyros", "Sign out of the account", "Выйти из аккаунта"),
            fontSize = 14.sp,
            fontWeight = FontWeight.SemiBold,
            color = Brand.colors.textSecondary,
            textAlign = TextAlign.Center,
            modifier = Modifier
                .fillMaxWidth()
                .defaultMinSize(minHeight = Metrics.minTouchTarget)
                .pressable { store.signOut() }
                .padding(vertical = 12.dp),
        )
    }
}
