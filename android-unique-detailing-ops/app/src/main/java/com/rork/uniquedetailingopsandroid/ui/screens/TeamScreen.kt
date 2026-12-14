package com.rork.uniquedetailingopsandroid.ui.screens

import com.rork.uniquedetailingopsandroid.data.L10n
import com.rork.uniquedetailingopsandroid.data.Tr

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Add
import androidx.compose.material.icons.filled.Badge
import androidx.compose.material.icons.filled.Groups
import androidx.compose.material.icons.filled.Logout
import androidx.compose.material.icons.filled.MailOutline
import androidx.compose.material.icons.filled.PersonRemove
import androidx.compose.material.icons.filled.Schedule
import androidx.compose.material.icons.filled.VerifiedUser
import androidx.compose.material.icons.filled.VpnKey
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.rork.uniquedetailingopsandroid.data.AppStore
import com.rork.uniquedetailingopsandroid.data.Fmt
import com.rork.uniquedetailingopsandroid.data.Permission
import com.rork.uniquedetailingopsandroid.data.StaffMember
import com.rork.uniquedetailingopsandroid.data.StaffRole
import com.rork.uniquedetailingopsandroid.data.StudioState
import com.rork.uniquedetailingopsandroid.data.newId
import com.rork.uniquedetailingopsandroid.ui.components.BrandCard
import com.rork.uniquedetailingopsandroid.ui.components.BrandSheet
import com.rork.uniquedetailingopsandroid.ui.components.DetailScreen
import com.rork.uniquedetailingopsandroid.ui.components.EmptyState
import com.rork.uniquedetailingopsandroid.ui.components.GroupedList
import com.rork.uniquedetailingopsandroid.ui.components.InlineErrorBanner
import com.rork.uniquedetailingopsandroid.ui.components.NavRow
import com.rork.uniquedetailingopsandroid.ui.components.PrimaryButton
import com.rork.uniquedetailingopsandroid.ui.components.RingGauge
import com.rork.uniquedetailingopsandroid.ui.components.RowDivider
import com.rork.uniquedetailingopsandroid.ui.components.Screen
import com.rork.uniquedetailingopsandroid.ui.components.SecondaryButton
import com.rork.uniquedetailingopsandroid.ui.components.SectionHeader
import com.rork.uniquedetailingopsandroid.ui.components.StatBlock
import com.rork.uniquedetailingopsandroid.ui.components.SuccessBanner
import com.rork.uniquedetailingopsandroid.ui.theme.Brand
import kotlinx.coroutines.launch

/**
 * Team — today's attendance and each person's hours. The signed-in person
 * also gets the shift clock and the account block; managers get one more row at
 * the bottom: «Staff and access».
 */
@Composable
fun TeamScreen(
    store: AppStore,
    state: StudioState,
    onOpenStaff: (String) -> Unit,
    onOpenStaffManagement: () -> Unit,
) {
    val active = state.staff.filter { it.isActive }.sortedBy { it.role.sortOrder }
    // Counted from the moment someone clocks in, not after their first minute.
    val onShiftToday = active.count { member -> store.shiftSecondsFor(member.id, "day") > 0 || state.shifts.any { it.staffID == member.id && it.end == null } }

    Screen(title = L10n.t("Komanda", "Team", "Команда"), wide = true) {
        BrandCard {
            Row(horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                StatBlock(L10n.t("Darbuotojų", "Staff", "Сотрудников"), active.size.toString(), Modifier.weight(1f))
                StatBlock(
                    L10n.t("Dirbo šiandien", "Worked today", "Работали"),
                    onShiftToday.toString(),
                    Modifier.weight(1f),
                    tint = Brand.colors.success,
                )
                StatBlock(L10n.t("Baigta auto", "Cars done", "Готово авто"), store.completedToday().size.toString(), Modifier.weight(1f))
            }
        }

        SectionHeader(L10n.t("Darbuotojai", "Staff", "Сотрудники"), active.size.toString())

        if (active.isEmpty()) {
            BrandCard {
                EmptyState(
                    icon = Icons.Filled.Groups,
                    title = L10n.t("Darbuotojų nėra", "No staff", "Сотрудников нет"),
                    message = L10n.t("Pridėkite žmones skiltyje „Darbuotojai ir prieiga“.", "Add people under “Staff and access”.", "Добавьте людей в разделе «Сотрудники и доступ»."),
                )
            }
        } else {
            active.forEach { member ->
                val seconds = store.shiftSecondsFor(member.id, "day")
                val isWorking = state.shifts.any { it.staffID == member.id && it.end == null }

                BrandCard(onClick = { onOpenStaff(member.id) }) {
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        Box(Modifier.size(44.dp)) {
                            Box(
                                Modifier
                                    .size(44.dp)
                                    .clip(CircleShape)
                                    .background(Brand.colors.surfaceElevated),
                                contentAlignment = Alignment.Center,
                            ) {
                                Text(
                                    text = member.initials,
                                    fontSize = 14.sp,
                                    fontWeight = FontWeight.Bold,
                                    color = Brand.colors.textPrimary,
                                )
                            }
                            if (isWorking) {
                                Box(
                                    Modifier
                                        .align(Alignment.BottomEnd)
                                        .size(12.dp)
                                        .clip(CircleShape)
                                        .background(Brand.colors.success),
                                )
                            }
                        }
                        Spacer(Modifier.width(12.dp))
                        Column(Modifier.weight(1f)) {
                            Text(
                                text = member.fullName,
                                fontSize = 15.sp,
                                fontWeight = FontWeight.SemiBold,
                                color = Brand.colors.textPrimary,
                                maxLines = 1,
                                overflow = TextOverflow.Ellipsis,
                            )
                            Text(
                                text = member.role.title +
                                    if (member.id == state.account?.id) L10n.t(" · jūs", " · you", " · вы") else "",
                                fontSize = 12.sp,
                                color = Brand.colors.textSecondary,
                                maxLines = 1,
                                overflow = TextOverflow.Ellipsis,
                            )
                        }
                        Column(horizontalAlignment = Alignment.End) {
                            Text(
                                text = when {
                                    seconds >= 60 -> Fmt.duration(seconds)
                                    isWorking -> L10n.t("ką tik pradėjo", "just started", "только начал(а)")
                                    else -> "—"
                                },
                                fontSize = 14.sp,
                                fontWeight = FontWeight.SemiBold,
                                color = Brand.colors.textPrimary,
                            )
                            Text(
                                text = if (isWorking) L10n.t("pamainoje", "on shift", "на смене") else L10n.t("ne pamainoje", "off shift", "не на смене"),
                                fontSize = 11.sp,
                                color = Brand.colors.textTertiary,
                            )
                        }
                    }
                }
            }
        }

        if (state.can(Permission.STAFF_MANAGE)) {
            GroupedList {
                NavRow(
                    icon = Icons.Filled.VerifiedUser,
                    title = L10n.t("Darbuotojai ir prieiga", "Staff and access", "Сотрудники и доступ"),
                    detail = L10n.t("Rolės, pradiniai slaptažodžiai, prieigos uždarymas", "Roles, starting passwords, closing access", "Роли, стартовые пароли, закрытие доступа"),
                    tint = Brand.colors.accent,
                    onClick = onOpenStaffManagement,
                )
            }
        }
    }
}

/* -------------------------------------------------------------------------- */
/* Staff detail                                                               */
/* -------------------------------------------------------------------------- */

@Composable
fun StaffDetailScreen(
    store: AppStore,
    state: StudioState,
    staffID: String,
    onBack: () -> Unit,
) {
    val member = state.staff.firstOrNull { it.id == staffID }
    var isChangingPassword by remember { mutableStateOf(false) }

    if (member == null) {
        DetailScreen(title = L10n.t("Darbuotojas", "Staff member", "Сотрудник"), onBack = onBack) {
            BrandCard {
                EmptyState(
                    icon = Icons.Filled.Groups,
                    title = L10n.t("Darbuotojas nerastas", "Staff member not found", "Сотрудник не найден"),
                    message = L10n.t("Galbūt prieiga buvo uždaryta.", "Access may have been closed.", "Возможно, доступ был закрыт."),
                )
            }
        }
        return
    }

    val isSelf = member.id == state.account?.id
    val completed = store.completedTodayFor(member.fullName)
    val target = maxOf(member.dailyTarget, 1)

    DetailScreen(title = member.fullName, subtitle = member.role.title, onBack = onBack) {
        BrandCard {
            Row(verticalAlignment = Alignment.CenterVertically) {
                RingGauge(
                    progress = completed.size.toFloat() / target,
                    value = completed.size.toString(),
                    caption = L10n.t("iš ${target}", "of ${target}", "из ${target}"),
                )
                Spacer(Modifier.width(16.dp))
                Column(Modifier.weight(1f)) {
                    Text(
                        text = member.fullName,
                        fontSize = 17.sp,
                        fontWeight = FontWeight.Bold,
                        color = Brand.colors.textPrimary,
                    )
                    Text(
                        text = member.role.subtitle,
                        fontSize = 13.sp,
                        color = Brand.colors.textSecondary,
                    )
                    Text(
                        text = member.email,
                        fontSize = 12.sp,
                        color = Brand.colors.textTertiary,
                        maxLines = 1,
                        overflow = TextOverflow.Ellipsis,
                    )
                }
            }
        }

        BrandCard {
            Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
                SectionHeader(L10n.t("Valandos", "Hours", "Часы"))
                Row(horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                    StatBlock(L10n.t("Per dieną", "Today", "За день"), Fmt.duration(store.shiftSecondsFor(member.id, "day")), Modifier.weight(1f))
                    StatBlock(L10n.t("Per savaitę", "This week", "За неделю"), Fmt.duration(store.shiftSecondsFor(member.id, "week")), Modifier.weight(1f))
                    StatBlock(L10n.t("Per mėnesį", "This month", "За месяц"), Fmt.duration(store.shiftSecondsFor(member.id, "month")), Modifier.weight(1f))
                }
            }
        }

        BrandCard {
            Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
                SectionHeader(L10n.t("Našumas", "Output", "Выработка"), L10n.t("Šiandien: ${completed.size}", "${completed.size} today", "${completed.size} сегодня"))
                if (completed.isEmpty()) {
                    Text(
                        text = L10n.t("Šiandien baigtų automobilių nėra.", "No cars completed today.", "Сегодня завершённых машин нет."),
                        fontSize = 13.sp,
                        color = Brand.colors.textSecondary,
                    )
                } else {
                    completed.forEach { job ->
                        Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
                            Text(
                                text = "${job.vehicle} · ${job.service}",
                                fontSize = 14.sp,
                                color = Brand.colors.textPrimary,
                                modifier = Modifier.weight(1f),
                                maxLines = 1,
                                overflow = TextOverflow.Ellipsis,
                            )
                            Text(
                                text = job.completedAt?.let { Fmt.time(it) } ?: "—",
                                fontSize = 12.sp,
                                color = Brand.colors.textSecondary,
                            )
                        }
                    }
                }
            }
        }

        if (isSelf) {
            BrandCard {
                Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
                    SectionHeader(L10n.t("Pamaina", "Shift", "Смена"))
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        Column(Modifier.weight(1f)) {
                            Text(
                                text = if (store.isOnShift()) L10n.t("Pamaina vyksta", "Shift in progress", "Смена идёт") else L10n.t("Pamaina nepradėta", "Shift not started", "Смена не начата"),
                                fontSize = 12.sp,
                                color = Brand.colors.textSecondary,
                            )
                            Text(
                                text = Fmt.clock(store.shiftSeconds()),
                                fontSize = 24.sp,
                                fontWeight = FontWeight.Bold,
                                color = Brand.colors.textPrimary,
                            )
                        }
                        SecondaryButton(
                            title = if (store.isOnShift()) L10n.t("Baigti", "End", "Завершить") else L10n.t("Pradėti", "Start", "Начать"),
                            icon = Icons.Filled.Schedule,
                        ) { if (store.isOnShift()) store.endShift() else store.startShift() }
                    }
                }
            }

            GroupedList(title = L10n.t("Paskyra", "Account", "Аккаунт")) {
                NavRow(Icons.Filled.MailOutline, L10n.t("El. paštas", "Email", "Почта"), value = member.email)
                RowDivider()
                NavRow(Icons.Filled.Badge, L10n.t("Rolė", "Role", "Роль"), value = member.role.title)
                RowDivider()
                NavRow(Icons.Filled.VpnKey, L10n.t("Keisti slaptažodį", "Change password", "Сменить пароль")) { isChangingPassword = true }
                RowDivider()
                NavRow(
                    Icons.Filled.Logout,
                    L10n.t("Atsijungti nuo paskyros", "Sign out of the account", "Выйти из аккаунта"),
                    tint = Brand.colors.accent,
                ) { store.signOut() }
            }
        }
    }

    if (isChangingPassword) {
        ChangePasswordSheet(store) { isChangingPassword = false }
    }
}

@Composable
internal fun ChangePasswordSheet(store: AppStore, onDismiss: () -> Unit) {
    var current by remember { mutableStateOf("") }
    var next by remember { mutableStateOf("") }
    var repeat by remember { mutableStateOf("") }
    var error by remember { mutableStateOf<String?>(null) }
    val scope = rememberCoroutineScope()

    BrandSheet(title = L10n.t("Slaptažodžio keitimas", "Change password", "Смена пароля"), onDismiss = onDismiss) {
        error?.let { InlineErrorBanner(it) }
        BrandField(L10n.t("Dabartinis slaptažodis", "Current password", "Текущий пароль"), current, isPassword = true) { current = it }
        BrandField(L10n.t("Naujas slaptažodis", "New password", "Новый пароль"), next, hint = L10n.t("Mažiausiai 8 simboliai.", "At least 8 characters.", "Минимум 8 символов."), isPassword = true) { next = it }
        if (next.isNotEmpty()) StrengthBar(next)
        BrandField(L10n.t("Pakartokite slaptažodį", "Repeat password", "Повторите пароль"), repeat, isPassword = true) { repeat = it }

        PrimaryButton(
            title = L10n.t("Išsaugoti", "Save", "Сохранить"),
            enabled = next.length >= 8 && next == repeat && current.isNotBlank(),
        ) {
            scope.launch {
                val result = store.changePassword(current, next)
                if (result.isSuccess) onDismiss() else error = result.exceptionOrNull()?.message
            }
        }
    }
}

/* -------------------------------------------------------------------------- */
/* Staff management (manager only)                                            */
/* -------------------------------------------------------------------------- */

/**
 * Who works here. A manager sets only a starting password and never learns the
 * one the person ends up using; people who left keep a dimmed section of their
 * own.
 */
@Composable
fun StaffManagementScreen(store: AppStore, state: StudioState, onBack: () -> Unit) {
    var isAdding by remember { mutableStateOf(false) }
    var reissueFor by remember { mutableStateOf<String?>(null) }
    var closing by remember { mutableStateOf<String?>(null) }

    val active = state.staff.filter { it.isActive }.sortedBy { it.role.sortOrder }
    val former = state.staff.filter { !it.isActive }

    DetailScreen(
        title = L10n.t("Darbuotojai ir prieiga", "Staff and access", "Сотрудники и доступ"),
        onBack = onBack,
        actionBar = {
            PrimaryButton(title = L10n.t("Pridėti darbuotoją", "Add staff member", "Добавить сотрудника"), icon = Icons.Filled.Add) {
                isAdding = true
            }
        },
    ) {
        GroupedList(title = L10n.t("Dirba dabar", "Working now", "Работают сейчас")) {
            active.forEachIndexed { index, member ->
                if (index > 0) RowDivider()
                Column {
                    NavRow(
                        icon = Icons.Filled.Badge,
                        title = member.fullName,
                        detail = "${member.email} · ${member.role.title}",
                    )
                    Row(
                        Modifier.padding(start = 16.dp, end = 16.dp, bottom = 10.dp),
                        horizontalArrangement = Arrangement.spacedBy(8.dp),
                    ) {
                        SecondaryButton(
                            title = L10n.t("Naujas slaptažodis", "New password", "Новый пароль"),
                            icon = Icons.Filled.VpnKey,
                        ) { reissueFor = member.id }
                        if (member.id != state.account?.id) {
                            SecondaryButton(
                                title = if (closing == member.id) L10n.t("Patvirtinti: uždaryti prieigą", "Confirm: close access", "Подтвердить: закрыть доступ")
                                else L10n.t("Uždaryti prieigą", "Close access", "Закрыть доступ"),
                                icon = Icons.Filled.PersonRemove,
                                tint = Brand.colors.accent,
                            ) {
                                if (closing == member.id) {
                                    store.deactivateStaff(member.id)
                                    closing = null
                                } else closing = member.id
                            }
                        }
                    }
                    if (member.id != state.account?.id) {
                        Row(
                            Modifier.padding(start = 16.dp, end = 16.dp, bottom = 12.dp),
                            horizontalArrangement = Arrangement.spacedBy(6.dp),
                        ) {
                            StaffRole.entries.forEach { role ->
                                val isActive = member.role == role
                                Text(
                                    text = role.title,
                                    fontSize = 12.sp,
                                    fontWeight = FontWeight.SemiBold,
                                    color = if (isActive) Brand.colors.accent else Brand.colors.textSecondary,
                                    modifier = Modifier
                                        .clip(CircleShape)
                                        .background(
                                            if (isActive) Brand.colors.accent.copy(alpha = 0.12f)
                                            else Brand.colors.surfaceElevated,
                                        )
                                        .then(
                                            Modifier.padding(horizontal = 10.dp, vertical = 8.dp),
                                        ),
                                )
                            }
                        }
                    }
                }
            }
        }

        if (former.isNotEmpty()) {
            GroupedList(title = L10n.t("Nebedirba", "No longer working", "Больше не работают")) {
                former.forEachIndexed { index, member ->
                    if (index > 0) RowDivider()
                    NavRow(Icons.Filled.PersonRemove, member.fullName, detail = member.email)
                }
            }
        }

        BrandCard {
            Text(
                text = L10n.t("Vadovas nustato tik pradinį slaptažodį. Pirmą kartą prisijungęs darbuotojas ", "The manager only sets a starting password. At first sign-in the staff member ", "Руководитель задаёт только стартовый пароль. При первом входе сотрудник ") +
                    L10n.t("privalo pakeisti jį savuoju — šio slaptažodžio nežino ir negali sužinoti niekas, ", "must replace it with their own — nobody knows or can learn it, ", "обязан заменить его на свой — этот пароль не знает и не может узнать никто, ") +
                    L10n.t("įskaitant vadovą. Pamiršto slaptažodžio neatkuriame — išduodame naują.", "including the manager. A forgotten password is not recovered — a new one is issued.", "включая руководителя. Забытый пароль не восстанавливают, а выдают заново."),
                fontSize = 13.sp,
                color = Brand.colors.textSecondary,
            )
        }
    }

    if (isAdding) AddStaffSheet(store) { isAdding = false }
    reissueFor?.let { id ->
        ReissuePasswordSheet(store, state, id) { reissueFor = null }
    }
}

@Composable
private fun AddStaffSheet(store: AppStore, onDismiss: () -> Unit) {
    var fullName by remember { mutableStateOf("") }
    var email by remember { mutableStateOf("") }
    var role by remember { mutableStateOf(StaffRole.MASTER) }
    var password by remember { mutableStateOf("") }
    val scope = rememberCoroutineScope()

    BrandSheet(title = L10n.t("Naujas darbuotojas", "New staff member", "Новый сотрудник"), onDismiss = onDismiss) {
        BrandField(L10n.t("Vardas ir pavardė", "Full name", "Имя и фамилия"), fullName, placeholder = "Tomas Kazlauskas") { fullName = it }
        BrandField(
            L10n.t("Darbo el. paštas", "Work e-mail", "Рабочая почта"), email,
            placeholder = "name@uniquemotorworks.lt",
            keyboardType = KeyboardType.Email,
        ) { email = it }

        Text(
            text = L10n.t("ROLĖ", "ROLE", "РОЛЬ"),
            fontSize = 12.sp,
            fontWeight = FontWeight.SemiBold,
            color = Brand.colors.textSecondary,
        )
        ChoiceRow(
            options = StaffRole.entries.map { it to it.title },
            selection = role,
        ) { role = it }
        Text(text = role.subtitle, fontSize = 11.sp, color = Brand.colors.textTertiary)

        BrandField(
            L10n.t("Pradinis slaptažodis", "Starting password", "Стартовый пароль"), password,
            placeholder = L10n.t("Mažiausiai 8 simboliai", "At least 8 characters", "Минимум 8 символов"),
            hint = L10n.t("Bent 8 simboliai. Darbuotojas privalo jį pakeisti pirmą kartą prisijungdamas.", "At least 8 characters. The staff member must change it at first sign-in.", "Не короче 8 символов. Сотрудник обязан сменить его при первом входе."),
        ) { password = it }

        PrimaryButton(
            title = L10n.t("Pridėti", "Add", "Добавить"),
            enabled = fullName.isNotBlank() &&
                Regex(".+@.+\\..+").matches(email.trim()) && password.length >= 8,
        ) {
            val initials = fullName.split(" ").take(2)
                .mapNotNull { it.firstOrNull()?.toString() }
                .joinToString("").uppercase()
            scope.launch {
                store.addStaff(
                    StaffMember(
                        id = newId(),
                        fullName = fullName.trim(),
                        email = email.trim().lowercase(),
                        role = role,
                        initials = initials,
                    ),
                    password,
                )
                onDismiss()
            }
        }
    }
}

@Composable
private fun ReissuePasswordSheet(
    store: AppStore,
    state: StudioState,
    staffID: String,
    onDismiss: () -> Unit,
) {
    val member = state.staff.firstOrNull { it.id == staffID } ?: return
    var password by remember { mutableStateOf("") }
    var isDone by remember { mutableStateOf(false) }
    val scope = rememberCoroutineScope()

    BrandSheet(title = L10n.t("Naujas pradinis slaptažodis", "New starting password", "Новый стартовый пароль"), onDismiss = onDismiss) {
        Text(
            text = L10n.t("Išduokite ${member.fullName} naują pradinį slaptažodį. Kitą kartą prisijungdamas ", "Issue ${member.fullName} a new starting password. At the next sign-in ", "Выдайте ${member.fullName} новый стартовый пароль. При следующем входе ") +
                L10n.t("darbuotojas privalo jį pakeisti — jūs šio slaptažodžio nematysite.", "they must replace it — you will not see that password.", "сотрудник обязан заменить его — вы этот пароль не увидите."),
            fontSize = 13.sp,
            color = Brand.colors.textSecondary,
        )
        BrandField(L10n.t("Pradinis slaptažodis", "Starting password", "Стартовый пароль"), password, placeholder = L10n.t("Mažiausiai 8 simboliai", "At least 8 characters", "Минимум 8 символов")) {
            password = it
        }
        if (isDone) SuccessBanner(L10n.t("Slaptažodis išduotas. Perduokite jį darbuotojui asmeniškai.", "Password issued. Hand it to the staff member in person.", "Пароль выдан. Передайте его сотруднику лично."))

        PrimaryButton(title = L10n.t("Išduoti slaptažodį", "Issue password", "Выдать пароль"), enabled = password.length >= 8 && !isDone) {
            scope.launch {
                store.reissuePassword(staffID, password)
                isDone = true
            }
        }
    }
}
