package com.rork.uniquedetailingopsandroid.ui.screens

import com.rork.uniquedetailingopsandroid.data.L10n
import com.rork.uniquedetailingopsandroid.data.isErased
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
import com.rork.uniquedetailingopsandroid.ui.components.pressable
import androidx.compose.material3.Icon
import androidx.compose.material.icons.filled.PushPin
import androidx.compose.material.icons.filled.Delete
import androidx.compose.material.icons.filled.Lock
import androidx.compose.material.icons.filled.Notifications
import androidx.compose.material.icons.filled.Devices
import androidx.compose.material.icons.filled.Search
import androidx.compose.material.icons.filled.AutoAwesome
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.rork.uniquedetailingopsandroid.data.AppStore
import com.rork.uniquedetailingopsandroid.data.Fmt
import com.rork.uniquedetailingopsandroid.data.Permission
import com.rork.uniquedetailingopsandroid.data.StudioState
import com.rork.uniquedetailingopsandroid.ui.components.BrandCard
import com.rork.uniquedetailingopsandroid.ui.components.EmptyState
import com.rork.uniquedetailingopsandroid.ui.components.GroupedList
import com.rork.uniquedetailingopsandroid.ui.components.NavRow
import com.rork.uniquedetailingopsandroid.ui.components.RowDivider
import com.rork.uniquedetailingopsandroid.ui.components.Screen
import com.rork.uniquedetailingopsandroid.ui.components.SectionHeader
import com.rork.uniquedetailingopsandroid.ui.components.StatBlock
import com.rork.uniquedetailingopsandroid.ui.theme.Brand
import com.rork.uniquedetailingopsandroid.ui.theme.UMIcons

/** Every Studio destination the app can open. */
enum class StudioRoute {
    INVENTORY, ZONES, OFFERS, ONLINE, GIFTS, PRICES, REQUISITES, REPORTS, SECURITY, AUDIT, COMPLIANCE, REQUESTS, STAFF,
    APPEARANCE, NOTIFICATIONS, SESSIONS, PERMISSIONS, PAYMENTS, INTEGRATIONS,
    SYSTEM, SUPPORT, ACCOUNT, SYNC,
}

private enum class StudioGroup(private val tr: Tr) {
    WORKSPACE(Tr("Studija", "Workspace", "Студия")),
    PEOPLE(Tr("Komanda ir prieiga", "Team & access", "Команда и доступ")),
    FINANCE(Tr("Finansai", "Finance", "Финансы")),
    PRIVACY(Tr("Privatumas", "Privacy", "Приватность")),
    SECURITY(Tr("Saugumas", "Security", "Безопасность")),
    SYSTEM(Tr("Sistema", "System", "Система"));

    val title: String get() = tr.value
}

private data class StudioSection(
    val route: StudioRoute,
    val title: String,
    val detail: String,
    val icon: ImageVector,
    val tint: Color?,
    val group: StudioGroup,
    val permission: Permission? = null,
)

/**
 * One catalogue feeds the home screen and the search, filtered once by
 * permission — a section can never appear in one place and be missing from
 * another.
 */
@Composable
private fun catalog(): List<StudioSection> = listOf(
    StudioSection(StudioRoute.INVENTORY, L10n.t("Sandėlis", "Stock", "Склад"), L10n.t("Medžiagos, nurašymai, judėjimas", "Materials, write-offs, movement", "Материалы, списания, движение"), UMIcons.Inventory, Brand.colors.info, StudioGroup.WORKSPACE, Permission.INVENTORY_READ),
    StudioSection(StudioRoute.ZONES, L10n.t("Zonos ir boksai", "Zones and bays", "Зоны и боксы"), L10n.t("Plovykla, Detailingas, Klijavimas ir jų boksai", "Wash, detailing, wrapping and their bays", "Мойка, детейлинг, оклейка и их боксы"), UMIcons.Requisites, Brand.colors.warning, StudioGroup.WORKSPACE, Permission.ORDERS_READ),
    StudioSection(StudioRoute.OFFERS, L10n.t("Akcijos ir nuolaidos", "Offers and discounts", "Акции и скидки"), L10n.t("Akcijos, kodai, nuolaidos nuolatiniams klientams", "Promotions, codes, loyalty discounts", "Акции, коды, скидки постоянным клиентам"), UMIcons.Payments, Brand.colors.success, StudioGroup.WORKSPACE, Permission.PRICES_READ),
    StudioSection(StudioRoute.ONLINE, L10n.t("Registracija internetu", "Online booking", "Онлайн-запись"), L10n.t("Nuoroda, QR, studijos puslapis, užklausos", "Link, QR, studio page, requests", "Ссылка, QR, страница студии, заявки"), UMIcons.Sync, Brand.colors.success, StudioGroup.WORKSPACE, Permission.ORDERS_READ),
    StudioSection(StudioRoute.GIFTS, L10n.t("Kuponai ir abonementai", "Gift cards & packages", "Сертификаты и абонементы"), L10n.t("Dovanų kuponai, vizitų abonementai", "Gift cards, prepaid visit packages", "Подарочные сертификаты, абонементы на визиты"), UMIcons.Payments, Brand.colors.accent, StudioGroup.FINANCE, Permission.PAYMENTS_CREATE),
    StudioSection(StudioRoute.PRICES, L10n.t("Paslaugų kainoraštis", "Service prices", "Прайс услуг"), L10n.t("Kainos, trukmė, kontroliniai sąrašai", "Prices, duration, checklists", "Цены, длительность, чек-листы"), UMIcons.Prices, Brand.colors.accent, StudioGroup.WORKSPACE, Permission.PRICES_READ),
    StudioSection(StudioRoute.REQUISITES, L10n.t("Studijos rekvizitai", "Studio details", "Реквизиты студии"), L10n.t("Pavadinimas, juridinis asmuo, kontaktai dokumentuose", "Name, legal entity, document contacts", "Название, юрлицо, контакты в документах"), UMIcons.Requisites, null, StudioGroup.WORKSPACE, Permission.STAFF_MANAGE),
    StudioSection(StudioRoute.SYNC, L10n.t("Sinchronizavimas", "Sync between devices", "Синхронизация"), L10n.t("iPhone, Android ir kompiuteriai kartu", "iPhone, Android and computers together", "iPhone, Android и компьютеры вместе"), UMIcons.Sync, Brand.colors.info, StudioGroup.WORKSPACE),
    StudioSection(StudioRoute.APPEARANCE, L10n.t("Išvaizda", "Appearance", "Оформление"), L10n.t("Tema, kalba, prieinamumas", "Theme, language, accessibility", "Тема, язык, доступность"), UMIcons.Appearance, null, StudioGroup.WORKSPACE),
    StudioSection(StudioRoute.STAFF, L10n.t("Darbuotojai ir prieiga", "Staff and access", "Сотрудники и доступ"), L10n.t("Paskyros, rolės, slaptažodžiai", "Accounts, roles, passwords", "Учётные записи, роли, пароли"), UMIcons.Staff, Brand.colors.accent, StudioGroup.PEOPLE, Permission.STAFF_MANAGE),
    StudioSection(StudioRoute.PERMISSIONS, L10n.t("Rolių teisės", "Role permissions", "Права ролей"), L10n.t("Matrica: kas ką gali", "Matrix: who may do what", "Матрица: кто что может"), UMIcons.Permissions, null, StudioGroup.PEOPLE, Permission.STAFF_MANAGE),
    StudioSection(StudioRoute.ACCOUNT, L10n.t("Paskyra", "Account", "Аккаунт"), L10n.t("Profilis, slaptažodžio keitimas, atsijungimas", "Profile, password, sign out", "Профиль, смена пароля, выход"), UMIcons.Account, null, StudioGroup.PEOPLE),
    StudioSection(StudioRoute.REPORTS, L10n.t("Ataskaitos", "Reports", "Отчёты"), L10n.t("Pajamos, skolos, našumas", "Revenue, debts, output", "Выручка, долги, выработка"), UMIcons.Reports, Brand.colors.success, StudioGroup.FINANCE, Permission.REPORTS_READ),
    StudioSection(StudioRoute.PAYMENTS, L10n.t("Mokėjimai ir grąžinimai", "Payments and refunds", "Оплаты и возвраты"), L10n.t("Pajamos, grąžinimai, sąskaitos", "Income, refunds, invoices", "Приход, возвраты, счета"), UMIcons.Payments, Brand.colors.success, StudioGroup.FINANCE, Permission.PAYMENTS_READ),
    StudioSection(StudioRoute.COMPLIANCE, L10n.t("Atitiktis", "Compliance", "Соответствие"), L10n.t("Pasirengimas pagal BDAR", "GDPR readiness", "Готовность по GDPR"), UMIcons.Compliance, Brand.colors.info, StudioGroup.PRIVACY, Permission.COMPLIANCE_READ),
    StudioSection(StudioRoute.REQUESTS, L10n.t("Duomenų prašymai", "Data requests", "Обращения по данным"), L10n.t("Eksportas, taisymas, ištrynimas", "Export, correction, deletion", "Выгрузка, исправление, удаление"), UMIcons.Requests, Brand.colors.warning, StudioGroup.PRIVACY, Permission.DATAREQUESTS_MANAGE),
    StudioSection(StudioRoute.SECURITY, L10n.t("Saugumo centras", "Security centre", "Центр безопасности"), L10n.t("Užraktas, sutikimai, duomenys", "Lock, consents, data", "Блокировка, согласия, данные"), UMIcons.Security, Brand.colors.accent, StudioGroup.SECURITY),
    StudioSection(StudioRoute.SESSIONS, L10n.t("Aktyvios sesijos", "Active sessions", "Активные сессии"), L10n.t("Įrenginiai ir prisijungimai", "Devices and sign-ins", "Устройства и входы"), UMIcons.Sessions, null, StudioGroup.SECURITY),
    StudioSection(StudioRoute.NOTIFICATIONS, L10n.t("Pranešimai", "Notifications", "Уведомления"), L10n.t("Kategorijos ir pristatymo būdas", "Categories and delivery", "Категории и способ доставки"), UMIcons.Notifications, null, StudioGroup.SECURITY),
    StudioSection(StudioRoute.AUDIT, L10n.t("Veiksmų žurnalas", "Audit journal", "Журнал действий"), L10n.t("Kas, ką ir kada padarė", "Who did what, and when", "Кто, что и когда сделал"), UMIcons.Audit, Brand.colors.warning, StudioGroup.SECURITY, Permission.AUDIT_READ),
    StudioSection(StudioRoute.INTEGRATIONS, L10n.t("Integracijos", "Integrations", "Интеграции"), L10n.t("Mokėjimai, SMS, paštas, pranešimai", "Payments, SMS, mail, alerts", "Оплаты, SMS, почта, уведомления"), UMIcons.Integrations, null, StudioGroup.SYSTEM),
    StudioSection(StudioRoute.SYSTEM, L10n.t("Sistemos būklė", "System health", "Состояние системы"), L10n.t("Komponentai, diagnostika, versija", "Components, diagnostics, version", "Компоненты, диагностика, версия"), UMIcons.System, null, StudioGroup.SYSTEM),
    StudioSection(StudioRoute.SUPPORT, L10n.t("Pagalba", "Support", "Поддержка"), L10n.t("Dokumentai, pagalba, apie programėlę", "Documents, help, about", "Документы, помощь, о приложении"), UMIcons.Support, null, StudioGroup.SYSTEM),
)

/**
 * Studio — a control centre, not a list of settings. Answers three questions in
 * order: what is happening, what needs attention, what can safely be changed.
 * Drawn in the Settings idiom so nobody has to learn the screen.
 */
@Composable
fun StudioScreen(
    store: AppStore,
    state: StudioState,
    onOpen: (StudioRoute) -> Unit,
) {
    var query by remember { mutableStateOf("") }
    var showsWhatsNew by remember { mutableStateOf(false) }
    val available = catalog().filter { it.permission == null || state.can(it.permission) }
    val needle = query.trim().lowercase()
    val results = if (needle.length >= 2) {
        available.filter {
            it.title.lowercase().contains(needle) || it.detail.lowercase().contains(needle)
        }
    } else {
        null
    }

    Screen(title = L10n.t("Studija", "Studio", "Студия")) {
        BrandField(label = L10n.t("Paieška", "Search", "Поиск"), value = query, placeholder = L10n.t("Paieška skiltyse", "Search sections", "Поиск по разделам")) {
            query = it
        }

        if (results != null) {
            if (results.isEmpty()) {
                BrandCard {
                    EmptyState(
                        icon = Icons.Filled.Search,
                        title = L10n.t("Nieko nerasta", "Nothing found", "Ничего не найдено"),
                        message = L10n.t("Pabandykite kitą žodį — pavyzdžiui, „sandėlis“ arba „žurnalas“.", "Try another word — for example “inventory” or “journal”.", "Попробуйте другое слово — например «склад» или «журнал»."),
                    )
                }
            } else {
                GroupedList(title = L10n.t("Rezultatai", "Results", "Результаты")) {
                    results.forEachIndexed { index, section ->
                        if (index > 0) RowDivider()
                        NavRow(
                            icon = section.icon,
                            title = section.title,
                            detail = section.detail,
                            tint = section.tint,
                        ) { onOpen(section.route) }
                    }
                }
            }
            return@Screen
        }

        // Command header
        BrandCard {
            Row(verticalAlignment = Alignment.CenterVertically) {
                Box(
                    Modifier
                        .size(48.dp)
                        .clip(CircleShape)
                        .background(Brand.colors.surfaceElevated),
                    contentAlignment = Alignment.Center,
                ) {
                    Text(
                        text = state.account?.initials ?: "—",
                        fontSize = 15.sp,
                        fontWeight = FontWeight.Bold,
                        color = Brand.colors.textPrimary,
                    )
                }
                Spacer(Modifier.width(12.dp))
                Column(Modifier.weight(1f)) {
                    Text(
                        text = state.account?.fullName ?: L10n.t("Studija", "Studio", "Студия"),
                        fontSize = 17.sp,
                        fontWeight = FontWeight.Bold,
                        color = Brand.colors.textPrimary,
                        maxLines = 1,
                        overflow = TextOverflow.Ellipsis,
                    )
                    Text(
                        text = "${state.role.title} · ${state.studioProfile.name}",
                        fontSize = 13.sp,
                        color = Brand.colors.textSecondary,
                        maxLines = 1,
                        overflow = TextOverflow.Ellipsis,
                    )
                }
                Spacer(Modifier.width(8.dp))
                Row(
                    Modifier
                        .clip(CircleShape)
                        .background(Brand.colors.surfaceElevated)
                        .pressable { showsWhatsNew = true }
                        .padding(horizontal = 12.dp, vertical = 9.dp),
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    Icon(Icons.Filled.AutoAwesome, contentDescription = null, tint = Brand.colors.accent, modifier = Modifier.size(14.dp))
                    Spacer(Modifier.width(6.dp))
                    Text(L10n.t("Kas naujo", "What's new", "Что нового"), fontSize = 13.sp, fontWeight = FontWeight.SemiBold, color = Brand.colors.textPrimary, maxLines = 1)
                }
            }
        }
        if (showsWhatsNew) com.rork.uniquedetailingopsandroid.ui.components.WhatsNewSheet(state) { showsWhatsNew = false }

        // Attention is derived from real data. A section with nothing to report
        // is absent, not empty — which is how Settings itself behaves.
        val attention = buildList {
            if (store.lowStockItems().isNotEmpty() && state.can(Permission.INVENTORY_READ)) {
                add(
                    Triple(
                        L10n.t("Medžiagos baigiasi", "Materials running out", "Материалы заканчиваются"),
                        L10n.t("Pozicijų žemiau minimumo: ${store.lowStockItems().size}", "${store.lowStockItems().size} items below minimum", "${store.lowStockItems().size} позиц. ниже минимума"),
                        StudioRoute.INVENTORY,
                    ),
                )
            }
            if (store.debtJobs().isNotEmpty() && state.can(Permission.PAYMENTS_READ)) {
                add(
                    Triple(
                        L10n.t("Neapmokėti užsakymai", "Unpaid orders", "Неоплаченные заказы"),
                        L10n.t("${store.debtJobs().size} už ${Fmt.money(store.totalDebt())}", "${store.debtJobs().size} worth ${Fmt.money(store.totalDebt())}", "${store.debtJobs().size} на ${Fmt.money(store.totalDebt())}"),
                        StudioRoute.REPORTS,
                    ),
                )
            }
            val overdue = state.dataRequests.count { it.isOverdue }
            if (overdue > 0 && state.can(Permission.DATAREQUESTS_MANAGE)) {
                add(
                    Triple(
                        L10n.t("Pavėluoti prašymai", "Overdue requests", "Просроченные обращения"),
                        L10n.t("Laukia atsakymo: ${overdue}", "${overdue} need an answer", "${overdue} требуют ответа"),
                        StudioRoute.REQUESTS,
                    ),
                )
            }
        }

        if (attention.isNotEmpty()) {
            SectionHeader(L10n.t("Reikia dėmesio", "Attention required", "Требует внимания"))
            attention.forEach { (title, detail, route) ->
                BrandCard(
                    borderColor = Brand.colors.warning.copy(alpha = 0.35f),
                    onClick = { onOpen(route) },
                ) {
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        Box(
                            Modifier
                                .size(8.dp)
                                .clip(CircleShape)
                                .background(Brand.colors.warning),
                        )
                        Spacer(Modifier.width(12.dp))
                        Column(Modifier.weight(1f)) {
                            Text(
                                text = title,
                                fontSize = 14.sp,
                                fontWeight = FontWeight.SemiBold,
                                color = Brand.colors.textPrimary,
                            )
                            Text(
                                text = detail,
                                fontSize = 12.sp,
                                color = Brand.colors.textSecondary,
                            )
                        }
                    }
                }
            }
        }

        // Pin: the tap on the pin icon keeps a section at the top (same as iOS / desktop).
        val pinToggle: @Composable (StudioSection) -> Unit = { section ->
            val isPinned = state.settings.pinnedStudioSections.contains(section.route.name)
            Box(
                Modifier
                    .size(36.dp)
                    .clip(CircleShape)
                    .pressable { store.toggleStudioPin(section.route.name) },
                contentAlignment = Alignment.Center,
            ) {
                Icon(
                    Icons.Filled.PushPin,
                    contentDescription = if (isPinned) L10n.t("Atsegti", "Unpin", "Открепить") else L10n.t("Prisegti viršuje", "Pin to top", "Закрепить наверху"),
                    tint = if (isPinned) Brand.colors.accent else Brand.colors.textTertiary.copy(alpha = 0.5f),
                    modifier = Modifier.size(16.dp),
                )
            }
        }

        val pinned = available.filter { state.settings.pinnedStudioSections.contains(it.route.name) }
        if (pinned.isNotEmpty()) {
            GroupedList(title = L10n.t("Prisegta", "Pinned", "Закреплено")) {
                pinned.forEachIndexed { index, section ->
                    if (index > 0) RowDivider()
                    NavRow(
                        icon = section.icon,
                        title = section.title,
                        detail = section.detail,
                        tint = section.tint,
                        onClick = { onOpen(section.route) },
                        trailing = { pinToggle(section) },
                    )
                }
            }
        }

        StudioGroup.entries.forEach { group ->
            val sections = available.filter { it.group == group }
            if (sections.isNotEmpty()) {
                GroupedList(title = group.title) {
                    sections.forEachIndexed { index, section ->
                        if (index > 0) RowDivider()
                        NavRow(
                            icon = section.icon,
                            title = section.title,
                            detail = section.detail,
                            tint = section.tint,
                            onClick = { onOpen(section.route) },
                            trailing = { pinToggle(section) },
                        )
                    }
                }
            }
        }

        // Studio in numbers — a missing value reads «—», never a fabricated number.
        BrandCard {
            Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
                SectionHeader(L10n.t("Studija skaičiais", "Studio in numbers", "Студия в цифрах"))
                Row(horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                    StatBlock(L10n.t("Iš viso užsakymų", "Orders total", "Заказов всего"), state.jobs.size.toString(), Modifier.weight(1f))
                    StatBlock(L10n.t("Klientų", "Clients", "Клиентов"), state.customers.count { !it.isErased }.toString(), Modifier.weight(1f))
                    StatBlock(L10n.t("Pozicijų", "Items", "Позиций"), state.inventory.size.toString(), Modifier.weight(1f))
                }
                Box(Modifier.fillMaxWidth().height(1.dp).background(Brand.colors.divider))
                Row(horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                    StatBlock(
                        L10n.t("Vidutinis darbas", "Average job", "Средняя работа"),
                        if (store.averageJobSeconds() > 0) {
                            Fmt.duration(store.averageJobSeconds())
                        } else {
                            "—"
                        },
                        Modifier.weight(1f),
                    )
                    StatBlock(
                        L10n.t("Įrašų žurnale", "Journal records", "Записей в журнале"),
                        if (state.auditEvents.isNotEmpty()) state.auditEvents.size.toString() else "—",
                        Modifier.weight(1f),
                    )
                }
            }
        }

        if (state.can(Permission.DATA_PURGE)) {
            GroupedList(
                footer = L10n.t("Ištrina užsakymus, klientus ir sandėlį. Veiksmų žurnalas išsaugomas — ", "Deletes orders, clients and stock. The audit journal is kept — ", "Удаляет заказы, клиентов и склад. Журнал действий сохраняется — ") +
                    L10n.t("studija privalo jį saugoti.", "the studio is required to keep it.", "студия обязана его хранить."),
            ) {
                NavRow(
                    icon = Icons.Filled.Delete,
                    title = L10n.t("Išvalyti studijos duomenis", "Clear studio data", "Очистить данные студии"),
                    tint = Brand.colors.accent,
                ) { store.purgeAllData() }
            }
        }
    }
}
