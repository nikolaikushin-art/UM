package com.rork.uniquedetailingopsandroid.ui.screens

import com.rork.uniquedetailingopsandroid.data.CashClosings
import com.rork.uniquedetailingopsandroid.data.Pricing
import com.rork.uniquedetailingopsandroid.data.PaymentMethod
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
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Add
import androidx.compose.material.icons.filled.CheckCircle
import androidx.compose.material.icons.filled.CreditCard
import androidx.compose.material.icons.filled.Delete
import androidx.compose.material.icons.filled.Devices
import androidx.compose.material.icons.filled.FactCheck
import androidx.compose.material.icons.filled.History
import androidx.compose.material.icons.filled.Inbox
import androidx.compose.material.icons.filled.Inventory2
import androidx.compose.material.icons.filled.Language
import androidx.compose.material.icons.filled.LocalShipping
import androidx.compose.material.icons.filled.Lock
import androidx.compose.material.icons.filled.Logout
import androidx.compose.material.icons.filled.MonitorHeart
import androidx.compose.material.icons.filled.Notifications
import androidx.compose.material.icons.filled.Palette
import androidx.compose.material.icons.filled.RadioButtonUnchecked
import androidx.compose.material.icons.filled.Receipt
import androidx.compose.material.icons.filled.Sell
import androidx.compose.material.icons.filled.Speed
import androidx.compose.material.icons.filled.VerifiedUser
import androidx.compose.material.icons.filled.VpnKey
import androidx.compose.material.icons.filled.Warning
import androidx.compose.material3.Icon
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
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.rork.uniquedetailingopsandroid.data.AppAppearance
import com.rork.uniquedetailingopsandroid.data.AppLanguage
import com.rork.uniquedetailingopsandroid.data.AppStore
import com.rork.uniquedetailingopsandroid.data.AuditGroup
import com.rork.uniquedetailingopsandroid.data.ConsentType
import com.rork.uniquedetailingopsandroid.data.DataRequestKind
import com.rork.uniquedetailingopsandroid.data.DataRequestStatus
import com.rork.uniquedetailingopsandroid.data.Fmt
import com.rork.uniquedetailingopsandroid.data.InventoryCategory
import com.rork.uniquedetailingopsandroid.data.InventoryItem
import com.rork.uniquedetailingopsandroid.data.NotificationKind
import com.rork.uniquedetailingopsandroid.data.Permission
import com.rork.uniquedetailingopsandroid.data.StaffRole
import com.rork.uniquedetailingopsandroid.data.StudioState
import com.rork.uniquedetailingopsandroid.data.SupplierOrder
import com.rork.uniquedetailingopsandroid.data.newId
import com.rork.uniquedetailingopsandroid.data.ServiceItem
import com.rork.uniquedetailingopsandroid.data.Zones
import com.rork.uniquedetailingopsandroid.ui.components.BrandIconButton
import com.rork.uniquedetailingopsandroid.ui.components.Segmented
import com.rork.uniquedetailingopsandroid.ui.components.BrandCard
import com.rork.uniquedetailingopsandroid.ui.components.InlineErrorBanner
import com.rork.uniquedetailingopsandroid.ui.components.pressable
import com.rork.uniquedetailingopsandroid.ui.components.BrandProgressBar
import com.rork.uniquedetailingopsandroid.ui.components.BrandSheet
import com.rork.uniquedetailingopsandroid.ui.components.DetailScreen
import com.rork.uniquedetailingopsandroid.ui.components.EmptyState
import com.rork.uniquedetailingopsandroid.ui.components.FilterPills
import com.rork.uniquedetailingopsandroid.ui.components.GroupedList
import com.rork.uniquedetailingopsandroid.ui.components.InfoRow
import com.rork.uniquedetailingopsandroid.ui.components.NavRow
import com.rork.uniquedetailingopsandroid.ui.components.PillOption
import com.rork.uniquedetailingopsandroid.ui.components.PrimaryButton
import com.rork.uniquedetailingopsandroid.ui.components.RowDivider
import com.rork.uniquedetailingopsandroid.ui.components.SecondaryButton
import com.rork.uniquedetailingopsandroid.ui.components.SuccessBanner
import com.rork.uniquedetailingopsandroid.ui.components.SectionHeader
import com.rork.uniquedetailingopsandroid.ui.components.StatBlock
import com.rork.uniquedetailingopsandroid.ui.theme.Brand
import com.rork.uniquedetailingopsandroid.ui.theme.Metrics

/** Routes the catalogue in one place, so navigation cannot disagree with it. */
@Composable
fun StudioPage(
    store: AppStore,
    state: StudioState,
    route: StudioRoute,
    onBack: () -> Unit,
    onOpen: (StudioRoute) -> Unit,
) {
    when (route) {
        StudioRoute.INVENTORY -> InventoryPage(store, state, onBack)
        StudioRoute.ZONES -> ZonesPage(store, state, onBack)
        StudioRoute.OFFERS -> OffersPage(store, state, onBack)
        StudioRoute.ONLINE -> OnlineBookingPage(store, state, onBack)
        StudioRoute.GIFTS -> GiftCardsPage(store, state, onBack)
        StudioRoute.PRICES -> PricesPage(store, state, onBack)
        StudioRoute.REPORTS -> ReportsPage(store, state, onBack)
        StudioRoute.SECURITY -> SecurityPage(store, state, onBack, onOpen)
        StudioRoute.AUDIT -> AuditPage(store, state, onBack)
        StudioRoute.COMPLIANCE -> CompliancePage(state, onBack)
        StudioRoute.REQUESTS -> RequestsPage(store, state, onBack)
        StudioRoute.APPEARANCE -> AppearancePage(store, state, onBack)
        StudioRoute.NOTIFICATIONS -> NotificationsPage(store, state, onBack)
        StudioRoute.SESSIONS -> SessionsPage(store, onBack)
        StudioRoute.PERMISSIONS -> PermissionsPage(onBack)
        StudioRoute.PAYMENTS -> PaymentsPage(store, state, onBack)
        StudioRoute.SYSTEM -> SystemPage(state, onBack)
        StudioRoute.INTEGRATIONS -> IntegrationsPage(onBack)
        StudioRoute.SUPPORT -> SupportPage(state, onBack)
        StudioRoute.REQUISITES -> StudioDetailsPage(store, state, onBack)
        StudioRoute.ACCOUNT -> AccountPage(store, state, onBack)
        StudioRoute.STAFF -> StaffManagementScreen(store, state, onBack)
        StudioRoute.SYNC -> SyncPage(store, state, onBack)
    }
}

/* -------------------------------------------------------------------------- */
/* Warehouse                                                                  */
/* -------------------------------------------------------------------------- */

@Composable
private fun InventoryPage(store: AppStore, state: StudioState, onBack: () -> Unit) {
    var filter by remember { mutableStateOf<InventoryCategory?>(null) }
    var selected by remember { mutableStateOf<String?>(null) }
    var isAdding by remember { mutableStateOf(false) }
    var orders by remember { mutableStateOf<List<SupplierOrder>?>(null) }

    val visible = state.inventory.filter { filter == null || it.category == filter }
    val low = store.lowStockItems()

    DetailScreen(
        title = L10n.t("Sandėlis", "Stock", "Склад"),
        subtitle = L10n.t("Pozicijų: ${state.inventory.size}", "${state.inventory.size} items", "${state.inventory.size} позиций"),
        onBack = onBack,
        // Shown only when there is genuinely something to order — an
        // always-disabled control is worse than an absent one.
        actionBar = if (low.isNotEmpty() && state.can(Permission.INVENTORY_MANAGE)) {
            {
                PrimaryButton(L10n.t("Užsakyti pozicijų: ${low.size}", "Order ${low.size} items", "Заказать ${low.size} позиц."), icon = Icons.Filled.Add) {
                    orders = store.reorderLowStock()
                }
            }
        } else {
            null
        },
    ) {
        FilterPills(
            options = listOf(PillOption<InventoryCategory?>(null, L10n.t("Visi", "All", "Все"), state.inventory.size)) +
                InventoryCategory.entries.map { category ->
                    PillOption<InventoryCategory?>(
                        category,
                        category.title,
                        state.inventory.count { it.category == category },
                    )
                },
            selection = filter,
        ) { filter = it }

        if (state.can(Permission.INVENTORY_MANAGE)) {
            SecondaryButton(
                L10n.t("Nauja pozicija", "New item", "Новая позиция"),
                icon = Icons.Filled.Add,
                modifier = Modifier.fillMaxWidth(),
            ) { isAdding = true }
        }

        if (visible.isEmpty()) {
            BrandCard {
                EmptyState(
                    icon = Icons.Filled.Inventory2,
                    title = L10n.t("Pozicijų nėra", "No items", "Позиций нет"),
                    message = L10n.t("Pridėkite medžiagas, kurias studija nurašo darbuose.", "Add the materials the studio uses in its work.", "Добавьте материалы, которые студия списывает в работах."),
                )
            }
        } else {
            visible.forEach { item ->
                BrandCard(onClick = { selected = item.id }) {
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        Box(
                            Modifier
                                .size(44.dp)
                                .clip(RoundedCornerShape(Metrics.controlRadius))
                                .background(Brand.colors.surfaceElevated),
                            contentAlignment = Alignment.Center,
                        ) {
                            Icon(
                                Icons.Filled.Inventory2,
                                contentDescription = null,
                                tint = Brand.colors.textTertiary,
                                modifier = Modifier.size(18.dp),
                            )
                        }
                        Spacer(Modifier.width(12.dp))
                        Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(6.dp)) {
                            Row(verticalAlignment = Alignment.CenterVertically) {
                                Text(
                                    text = item.name,
                                    fontSize = 15.sp,
                                    fontWeight = FontWeight.SemiBold,
                                    color = Brand.colors.textPrimary,
                                    modifier = Modifier.weight(1f),
                                    maxLines = 1,
                                    overflow = TextOverflow.Ellipsis,
                                )
                                Text(
                                    text = item.quantityText,
                                    fontSize = 13.sp,
                                    fontWeight = FontWeight.SemiBold,
                                    color = if (item.isLow) Brand.colors.warning
                                    else Brand.colors.textSecondary,
                                )
                            }
                            BrandProgressBar(
                                value = item.fillRatio.toFloat(),
                                height = 4.dp,
                                tint = if (item.isLow) Brand.colors.warning else null,
                            )
                            Text(
                                text = item.subtitle,
                                fontSize = 12.sp,
                                color = Brand.colors.textSecondary,
                                maxLines = 1,
                                overflow = TextOverflow.Ellipsis,
                            )
                        }
                    }
                }
            }
        }

        if (state.movements.isNotEmpty()) {
            BrandCard {
                Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
                    SectionHeader(L10n.t("Judėjimai", "Movements", "Движения"), state.movements.size.toString())
                    state.movements.take(10).forEach { movement ->
                        Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
                            Box(
                                Modifier
                                    .size(8.dp)
                                    .clip(CircleShape)
                                    .background(
                                        if (movement.kind.name == "ISSUED") Brand.colors.accent
                                        else Brand.colors.success,
                                    ),
                            )
                            Spacer(Modifier.width(10.dp))
                            Column(Modifier.weight(1f)) {
                                Text(
                                    text = movement.itemName,
                                    fontSize = 13.sp,
                                    fontWeight = FontWeight.Medium,
                                    color = Brand.colors.textPrimary,
                                    maxLines = 1,
                                    overflow = TextOverflow.Ellipsis,
                                )
                                Text(
                                    text = "${movement.kind.title} · ${movement.reason}",
                                    fontSize = 11.sp,
                                    color = Brand.colors.textTertiary,
                                    maxLines = 1,
                                    overflow = TextOverflow.Ellipsis,
                                )
                            }
                            Text(
                                text = (if (movement.kind.name == "ISSUED") "−" else "+") +
                                    Fmt.quantity(movement.quantity, movement.unit),
                                fontSize = 12.sp,
                                fontWeight = FontWeight.SemiBold,
                                color = Brand.colors.textPrimary,
                            )
                        }
                    }
                }
            }
        }
    }

    selected?.let { id ->
        InventoryDetailSheet(store, state, id) { selected = null }
    }
    if (isAdding) NewInventorySheet(store) { isAdding = false }
    orders?.let { list -> SupplierOrdersSheet(list) { orders = null } }
}

@Composable
private fun InventoryDetailSheet(
    store: AppStore,
    state: StudioState,
    itemID: String,
    onDismiss: () -> Unit,
) {
    val item = state.inventory.firstOrNull { it.id == itemID } ?: return
    var amount by remember { mutableStateOf("1") }
    val value = amount.replace(",", ".").toDoubleOrNull() ?: 0.0
    val canManage = state.can(Permission.INVENTORY_MANAGE)

    BrandSheet(title = item.name, onDismiss = onDismiss) {
        InfoRow(Icons.Filled.Inventory2, L10n.t("Kategorija", "Category", "Категория"), item.category.title)
        InfoRow(
            Icons.Filled.Speed, L10n.t("Likutis", "Balance", "Остаток"), item.quantityText,
            if (item.isLow) Brand.colors.warning else null,
        )
        InfoRow(Icons.Filled.Warning, L10n.t("Minimumas", "Minimum", "Минимум"), Fmt.quantity(item.lowThreshold, item.unit))
        InfoRow(Icons.Filled.CreditCard, L10n.t("Vieneto kaina", "Unit price", "Цена за единицу"), Fmt.money(item.pricePerUnit))
        InfoRow(Icons.Filled.LocalShipping, L10n.t("Tiekėjas", "Supplier", "Поставщик"), item.supplier.ifBlank { "—" })
        BrandProgressBar(
            value = item.fillRatio.toFloat(),
            tint = if (item.isLow) Brand.colors.warning else null,
        )

        if (canManage) {
            BrandField(
                label = L10n.t("Kiekis, ${item.unit}", "Quantity, ${item.unit}", "Количество, ${item.unit}"),
                value = amount,
                keyboardType = KeyboardType.Decimal,
            ) { amount = it }

            Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                SecondaryButton(
                    L10n.t("Gavimas", "Receipt", "Поступление"),
                    modifier = Modifier.weight(1f),
                    enabled = value > 0,
                ) { store.restock(item.id, value, L10n.t("Gavimas", "Receipt", "Поступление")) }
                SecondaryButton(
                    L10n.t("Nurašymas", "Write-off", "Списание"),
                    modifier = Modifier.weight(1f),
                    enabled = value > 0 && item.quantity >= value,
                ) { store.consumeStock(item.id, value, L10n.t("Rankinis nurašymas", "Manual write-off", "Ручное списание")) }
            }

            var supplier by remember(item.id) { mutableStateOf(item.supplier) }
            var supplierEmail by remember(item.id) { mutableStateOf(item.supplierEmail) }
            BrandField(L10n.t("Tiekėjas", "Supplier", "Поставщик"), supplier) { supplier = it }
            BrandField(
                L10n.t("Tiekėjo el. paštas", "Supplier e-mail", "Почта поставщика"), supplierEmail,
                placeholder = "uzsakymai@tiekejas.lt",
                keyboardType = KeyboardType.Email,
            ) { supplierEmail = it }
            if (supplier.trim() != item.supplier || supplierEmail.trim() != item.supplierEmail) {
                SecondaryButton(L10n.t("Išsaugoti tiekėją", "Save supplier", "Сохранить поставщика"), modifier = Modifier.fillMaxWidth()) {
                    store.updateInventoryItem(item.copy(supplier = supplier.trim(), supplierEmail = supplierEmail.trim()))
                }
            }

            SecondaryButton(
                L10n.t("Pašalinti poziciją", "Delete item", "Удалить позицию"),
                icon = Icons.Filled.Delete,
                modifier = Modifier.fillMaxWidth(),
                tint = Brand.colors.accent,
            ) {
                store.deleteInventoryItem(item.id)
                onDismiss()
            }
        }
    }
}

@Composable
private fun NewInventorySheet(store: AppStore, onDismiss: () -> Unit) {
    var name by remember { mutableStateOf("") }
    var subtitle by remember { mutableStateOf("") }
    var category by remember { mutableStateOf(InventoryCategory.CHEMICALS) }
    var unit by remember { mutableStateOf(L10n.t("vnt.", "pcs", "шт")) }
    var quantity by remember { mutableStateOf("0") }
    var capacity by remember { mutableStateOf("0") }
    var threshold by remember { mutableStateOf("0") }
    var price by remember { mutableStateOf("") }
    var supplier by remember { mutableStateOf("") }
    var supplierEmail by remember { mutableStateOf("") }

    fun numeric(value: String) = value.replace(",", ".").toDoubleOrNull() ?: 0.0

    BrandSheet(title = L10n.t("Nauja pozicija", "New item", "Новая позиция"), onDismiss = onDismiss) {
        BrandField(L10n.t("Pavadinimas", "Name", "Название"), name, placeholder = L10n.t("Vaškas Carbon Wax", "Carbon Wax", "Воск Carbon Wax")) { name = it }
        BrandField(L10n.t("Aprašymas", "Description", "Описание"), subtitle, placeholder = L10n.t("Apsauginis vaškas, premium", "Protective wax, premium", "Защитный воск, премиум")) { subtitle = it }

        Text(
            text = L10n.t("KATEGORIJA", "CATEGORY", "КАТЕГОРИЯ"),
            fontSize = 12.sp,
            fontWeight = FontWeight.SemiBold,
            color = Brand.colors.textSecondary,
        )
        ChoiceRow(
            options = InventoryCategory.entries.map { it to it.title },
            selection = category,
        ) { category = it }

        BrandField(L10n.t("Vienetas", "Unit", "Единица"), unit, placeholder = L10n.t("l / ml / vnt.", "l / ml / pcs", "л / мл / шт")) { unit = it }
        BrandField(L10n.t("Likutis", "In stock", "Остаток"), quantity, keyboardType = KeyboardType.Decimal) { quantity = it }
        BrandField(L10n.t("Talpa", "Capacity", "Ёмкость"), capacity, keyboardType = KeyboardType.Decimal) { capacity = it }
        BrandField(L10n.t("Minimumas", "Minimum", "Минимум"), threshold, keyboardType = KeyboardType.Decimal) { threshold = it }
        BrandField(L10n.t("Vieneto kaina, €", "Unit price, €", "Цена за единицу, €"), price, placeholder = "12,50", keyboardType = KeyboardType.Decimal) { price = it }
        BrandField(L10n.t("Tiekėjas", "Supplier", "Поставщик"), supplier, placeholder = "UAB „…“") { supplier = it }
        BrandField(L10n.t("Tiekėjo el. paštas", "Supplier e-mail", "Почта поставщика"), supplierEmail, placeholder = "uzsakymai@tiekejas.lt", keyboardType = KeyboardType.Email) { supplierEmail = it }

        PrimaryButton(title = L10n.t("Pridėti", "Add", "Добавить"), enabled = name.isNotBlank()) {
            store.addInventoryItem(
                InventoryItem(
                    id = newId(),
                    name = name.trim(),
                    subtitle = subtitle.trim(),
                    category = category,
                    unit = unit.trim().ifEmpty { L10n.t("vnt.", "pcs", "шт") },
                    quantity = numeric(quantity),
                    capacity = maxOf(numeric(capacity), numeric(quantity)),
                    lowThreshold = numeric(threshold),
                    pricePerUnit = maxOf(Fmt.parseMoney(price) ?: 0, 0),
                    supplier = supplier.trim(),
                    supplierEmail = supplierEmail.trim(),
                ),
            )
            onDismiss()
        }
    }
}

/* -------------------------------------------------------------------------- */
/* Price list                                                                 */
/* -------------------------------------------------------------------------- */

@Composable
private fun PricesPage(store: AppStore, state: StudioState, onBack: () -> Unit) {
    var editing by remember { mutableStateOf<String?>(null) }
    var adding by remember { mutableStateOf(false) }
    val canEdit = state.can(Permission.PRICES_EDIT)
    // Price list grouped by physical zone (zone → its services); services of no zone last.
    val groups = Zones.activeZones(state.zones).map { zone ->
        Zones.zoneTitle(zone.name) to state.services.filter { Zones.serviceZoneID(it, state.zones) == zone.id }
    } + listOf(L10n.t("Visos zonos", "All zones", "Все зоны") to state.services.filter { Zones.serviceZoneID(it, state.zones) == null })

    DetailScreen(
        title = L10n.t("Paslaugų kainoraštis", "Service prices", "Прайс услуг"),
        subtitle = L10n.t("Paslaugų: ${state.services.size}", "${state.services.size} services", "${state.services.size} услуг"),
        onBack = onBack,
        toolbar = {
            if (canEdit) {
                BrandIconButton(icon = Icons.Filled.Add, contentDescription = L10n.t("Nauja paslauga", "New service", "Новая услуга")) { adding = true }
            }
        },
    ) {
        groups.filter { it.second.isNotEmpty() }.forEach { (title, services) ->
            Text(
                text = title.uppercase(),
                fontSize = 13.sp,
                fontWeight = FontWeight.SemiBold,
                color = Brand.colors.textSecondary,
                modifier = Modifier.padding(start = 4.dp, top = 8.dp),
            )
            services.forEach { service ->
                BrandCard(onClick = if (canEdit) ({ editing = service.id }) else null) {
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        Box(
                            Modifier
                                .size(40.dp)
                                .clip(RoundedCornerShape(Metrics.controlRadius))
                                .background(Brand.colors.surfaceElevated),
                            contentAlignment = Alignment.Center,
                        ) {
                            Icon(
                                Icons.Filled.Sell,
                                contentDescription = null,
                                tint = Brand.colors.textTertiary,
                                modifier = Modifier.size(17.dp),
                            )
                        }
                        Spacer(Modifier.width(12.dp))
                        Column(Modifier.weight(1f)) {
                            Text(
                                text = service.name,
                                fontSize = 15.sp,
                                fontWeight = FontWeight.SemiBold,
                                color = Brand.colors.textPrimary,
                                maxLines = 2,
                                overflow = TextOverflow.Ellipsis,
                            )
                            Text(
                                text = L10n.t("Etapų: ${service.steps.size} · ", "${service.steps.size} steps · ", "${service.steps.size} этапов · ") +
                                    Fmt.duration((service.hours * 3600).toInt()) +
                                    (service.repeatMonths?.let { L10n.t(" · pakartoti po ${it} mėn.", " · repeat in ${it} mo", " · повтор через ${it} мес.") } ?: ""),
                                fontSize = 12.sp,
                                color = Brand.colors.textSecondary,
                                maxLines = 1,
                                overflow = TextOverflow.Ellipsis,
                            )
                        }
                        Column(Modifier.widthIn(max = 110.dp), horizontalAlignment = Alignment.End) {
                            Text(
                                text = Fmt.servicePrice(service.price),
                                fontSize = if (service.price > 0) 15.sp else 12.sp,
                                textAlign = androidx.compose.ui.text.style.TextAlign.End,
                                fontWeight = FontWeight.Bold,
                                color = Brand.colors.textPrimary,
                            )
                            if (service.price > 0) {
                                Text(
                                    text = Fmt.netPriceLabel(service.price),
                                    fontSize = 11.sp,
                                    color = Brand.colors.textTertiary,
                                )
                            }
                        }
                    }
                }
            }
        }
    }

    if (adding || editing != null) {
        val service = editing?.let { id -> state.services.firstOrNull { it.id == id } }
        val key = editing ?: "new"
        val zones = Zones.activeZones(state.zones)
        var name by remember(key) { mutableStateOf(service?.name ?: "") }
        var price by remember(key) { mutableStateOf(Fmt.moneyInput(service?.price ?: 0)) }
        var hours by remember(key) { mutableStateOf((service?.hours ?: 2.0).toString()) }
        var zoneID by remember(key) {
            mutableStateOf(service?.let { Zones.serviceZoneID(it, state.zones) } ?: zones.firstOrNull()?.id ?: "")
        }
        val close: () -> Unit = {
            editing = null
            adding = false
        }

        BrandSheet(title = service?.name ?: L10n.t("Nauja paslauga", "New service", "Новая услуга"), onDismiss = close) {
            // 1. The physical zone where the service is done.
            Text(
                text = L10n.t("ZONA", "ZONE", "ЗОНА"),
                fontSize = 12.sp,
                fontWeight = FontWeight.SemiBold,
                color = Brand.colors.textSecondary,
            )
            Segmented(
                options = zones.map { PillOption(it.id, Zones.zoneTitle(it.name)) },
                selection = zoneID,
            ) { zoneID = it }
            BrandField(L10n.t("Pavadinimas", "Name", "Название"), name) { name = it.take(80) }
            val nameTaken = name.isNotBlank() && store.serviceNameTaken(name, service?.id)
            if (nameTaken) {
                Text(
                    text = L10n.t("Tokia paslauga jau yra", "A service with this name already exists", "Такая услуга уже есть"),
                    fontSize = 12.sp,
                    color = Brand.colors.accent,
                )
            }
            BrandField(L10n.t("Kaina, €", "Price, €", "Цена, €"), price, keyboardType = KeyboardType.Decimal) {
                price = it.filter { char -> char.isDigit() || char == ',' || char == '.' }
            }
            val range = Zones.durationRange(zoneID)
            fun plain(value: Double) = if (value % 1.0 == 0.0) value.toInt().toString() else value.toString().replace(".", ",")
            val rangeText = "${plain(range.start)}–${plain(range.endInclusive)}"
            BrandField(L10n.t("Trukmė, valandomis ($rangeText)", "Duration, hours ($rangeText)", "Длительность, часов ($rangeText)"), hours, keyboardType = KeyboardType.Decimal) {
                hours = it
            }
            if (service != null && service.steps.isNotEmpty()) {
                Text(
                    text = L10n.t("DARBŲ ETAPAI", "WORK STEPS", "ЭТАПЫ РАБОТ"),
                    fontSize = 12.sp,
                    fontWeight = FontWeight.SemiBold,
                    color = Brand.colors.textSecondary,
                )
                service.steps.forEachIndexed { index, step ->
                    Text(
                        text = "${index + 1}. $step",
                        fontSize = 13.sp,
                        color = Brand.colors.textSecondary,
                    )
                }
            }
            PrimaryButton(
                title = L10n.t("Išsaugoti", "Save", "Сохранить"),
                enabled = zoneID.isNotEmpty() && name.isNotBlank() && !nameTaken &&
                    hours.replace(",", ".").toDoubleOrNull()?.let { it in Zones.durationRange(zoneID) } == true,
            ) {
                val parsedHours = hours.replace(",", ".").toDoubleOrNull()?.takeIf { it in Zones.durationRange(zoneID) }
                if (service != null) {
                    store.updateService(
                        service.copy(
                            name = name.trim(),
                            price = if (price.isBlank()) 0 else Fmt.parseMoney(price)?.coerceAtLeast(0) ?: service.price,
                            hours = parsedHours ?: service.hours,
                            zoneId = zoneID,
                        ),
                    )
                } else {
                    store.addService(
                        ServiceItem(
                            name = name.trim(),
                            price = Fmt.parseMoney(price)?.coerceAtLeast(0) ?: 0,
                            hours = parsedHours ?: maxOf(2.0, Zones.durationRange(zoneID).start),
                            steps = emptyList(),
                            zoneId = zoneID,
                        ),
                    )
                }
                close()
            }
            if (service != null) {
                var confirmDelete by remember(key) { mutableStateOf(false) }
                SecondaryButton(
                    if (confirmDelete) L10n.t("Patvirtinti pašalinimą — užsakymai nepasikeis", "Confirm delete — orders stay as they are", "Подтвердить удаление — заказы не изменятся")
                    else L10n.t("Pašalinti paslaugą", "Delete service", "Удалить услугу"),
                ) {
                    if (!confirmDelete) confirmDelete = true else { store.deleteService(service.id); close() }
                }
            }
        }
    }
}

/* -------------------------------------------------------------------------- */
/* Reports                                                                    */
/* -------------------------------------------------------------------------- */

@Composable
private fun ReportsPage(store: AppStore, state: StudioState, onBack: () -> Unit) {
    val week = store.weeklyCompletion()
    val peak = maxOf(week.maxOfOrNull { it.second } ?: 1, 1)
    val monthJobs = store.jobsCompleted(Fmt.startOfMonth(), state.now)

    DetailScreen(title = L10n.t("Ataskaitos", "Reports", "Отчёты"), onBack = onBack) {
        com.rork.uniquedetailingopsandroid.ui.components.OwnerPulseCard(state)
        com.rork.uniquedetailingopsandroid.ui.components.PayrollCard(store, state)
        BrandCard {
            Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
                SectionHeader(L10n.t("Gauti mokėjimai", "Payments received", "Полученные оплаты"))
                Row(horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                    StatBlock(L10n.t("Per dieną", "Today", "За день"), Fmt.money(store.todayRevenue()), Modifier.weight(1f))
                    StatBlock(L10n.t("Per savaitę", "This week", "За неделю"), Fmt.money(store.revenueThisWeek()), Modifier.weight(1f))
                    StatBlock(L10n.t("Per mėnesį", "This month", "За месяц"), Fmt.money(store.revenueThisMonth()), Modifier.weight(1f))
                }
            }
        }

        CashUpCard(store, state)

        BrandCard {
            Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
                SectionHeader(L10n.t("Užsakymai", "Orders", "Заказы"))
                Row(horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                    StatBlock(L10n.t("Baigta", "Completed", "Завершено"), monthJobs.size.toString(), Modifier.weight(1f))
                    StatBlock(
                        L10n.t("Vidutinis čekis", "Average ticket", "Средний чек"),
                        if (store.averageCheck() > 0) Fmt.money(store.averageCheck()) else "—",
                        Modifier.weight(1f),
                    )
                    StatBlock(
                        L10n.t("Vidutinis darbas", "Average job", "Средняя работа"),
                        if (store.averageJobSeconds() > 0) Fmt.duration(store.averageJobSeconds()) else "—",
                        Modifier.weight(1f),
                    )
                }
            }
        }

        BrandCard {
            Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
                SectionHeader(L10n.t("Savaitė", "Week", "Неделя"), L10n.t("baigta automobilių", "cars completed", "завершено машин"))
                Row(
                    Modifier.fillMaxWidth().height(110.dp),
                    horizontalArrangement = Arrangement.spacedBy(8.dp),
                    verticalAlignment = Alignment.Bottom,
                ) {
                    week.forEach { (label, count) ->
                        Column(
                            Modifier.weight(1f),
                            horizontalAlignment = Alignment.CenterHorizontally,
                            verticalArrangement = Arrangement.spacedBy(6.dp),
                        ) {
                            Text(
                                text = if (count > 0) count.toString() else "",
                                fontSize = 11.sp,
                                fontWeight = FontWeight.SemiBold,
                                color = Brand.colors.textSecondary,
                            )
                            Box(
                                Modifier
                                    .fillMaxWidth()
                                    .height((count.toFloat() / peak * 70f).coerceAtLeast(3f).dp)
                                    .clip(RoundedCornerShape(topStart = 5.dp, topEnd = 5.dp))
                                    .background(Brand.colors.accent),
                            )
                            Text(text = label, fontSize = 10.sp, color = Brand.colors.textTertiary)
                        }
                    }
                }
            }
        }

        if (store.debtJobs().isNotEmpty()) {
            BrandCard {
                Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
                    SectionHeader(L10n.t("Skolos", "Debts", "Долги"), Fmt.money(store.totalDebt()))
                    store.debtJobs().forEach { job ->
                        Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
                            Column(Modifier.weight(1f)) {
                                Text(
                                    text = job.customerName,
                                    fontSize = 14.sp,
                                    fontWeight = FontWeight.Medium,
                                    color = Brand.colors.textPrimary,
                                    maxLines = 1,
                                    overflow = TextOverflow.Ellipsis,
                                )
                                Text(
                                    text = "${job.vehicle} · ${job.service}",
                                    fontSize = 12.sp,
                                    color = Brand.colors.textSecondary,
                                    maxLines = 1,
                                    overflow = TextOverflow.Ellipsis,
                                )
                            }
                            Text(
                                text = Fmt.money(store.dueAmount(job)),
                                fontSize = 13.sp,
                                fontWeight = FontWeight.SemiBold,
                                color = Brand.colors.accent,
                            )
                        }
                    }
                }
            }
        }

        val services = store.topServices()
        if (services.isNotEmpty()) {
            BrandCard {
                Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
                    SectionHeader(L10n.t("Populiariausios paslaugos", "Top services", "Топ услуг"))
                    services.forEach { (name, count, revenue) ->
                        Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
                            Text(
                                text = name,
                                fontSize = 14.sp,
                                color = Brand.colors.textPrimary,
                                modifier = Modifier.weight(1f),
                                maxLines = 1,
                                overflow = TextOverflow.Ellipsis,
                            )
                            Text(
                                text = L10n.t("${count} vnt.", "${count} pcs", "${count} шт"),
                                fontSize = 12.sp,
                                color = Brand.colors.textSecondary,
                            )
                            Spacer(Modifier.width(12.dp))
                            Text(
                                text = Fmt.money(revenue),
                                fontSize = 13.sp,
                                fontWeight = FontWeight.SemiBold,
                                color = Brand.colors.textPrimary,
                            )
                        }
                    }
                }
            }
        }

        if (state.can(Permission.DATA_EXPORT)) {
            BrandCard {
                Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
                    SectionHeader(L10n.t("Eksportas", "Export", "Выгрузка"))
                    Text(
                        text = L10n.t("Užsakymų lentelė Excel formatu: skirtukas ", "Orders table in a format Excel opens: separator ", "Таблица заказов в формате, который открывает Excel: разделитель ") +
                            L10n.t("„kabliataškis“, koduotė UTF-8. Kiekvienas eksportas įrašomas į žurnalą.", "“semicolon”, UTF-8 encoding. Every export is written to the journal.", "«точка с запятой», кодировка UTF-8. Каждая выгрузка записывается в журнал."),
                        fontSize = 13.sp,
                        color = Brand.colors.textSecondary,
                    )
                    val context = androidx.compose.ui.platform.LocalContext.current
                    SecondaryButton(
                        L10n.t("Eksportuoti užsakymus (CSV)", "Export orders (CSV)", "Выгрузить заказы (CSV)"),
                        icon = Icons.Filled.Receipt,
                        modifier = Modifier.fillMaxWidth(),
                    ) {
                        // Documents leave the app only through the system share
                        // sheet — the app never sends a file anywhere itself.
                        val csv = store.exportJobsCsv()
                        val intent = android.content.Intent(android.content.Intent.ACTION_SEND).apply {
                            type = "text/csv"
                            putExtra(android.content.Intent.EXTRA_TITLE, "unique-otchet.csv")
                            putExtra(android.content.Intent.EXTRA_TEXT, csv)
                        }
                        context.startActivity(
                            android.content.Intent.createChooser(intent, L10n.t("Užsakymų eksportas", "Orders export", "Выгрузка заказов")),
                        )
                    }
                }
            }
        }
    }
}

/* -------------------------------------------------------------------------- */
/* Security                                                                   */
/* -------------------------------------------------------------------------- */

@Composable
private fun SecurityPage(
    store: AppStore,
    state: StudioState,
    onBack: () -> Unit,
    onOpen: (StudioRoute) -> Unit,
) {
    DetailScreen(title = L10n.t("Saugumo centras", "Security centre", "Центр безопасности"), onBack = onBack) {
        BrandCard {
            Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                SectionHeader(L10n.t("Kur saugomi duomenys", "Where the data lives", "Где живут данные"))
                Text(
                    text = L10n.t(
                        "Visi įrašai saugomi šiame įrenginyje, programėlės vidinėje atmintyje. Įjungus „Sinchronizavimą“ jie šifruotu ryšiu siunčiami tik į studijos serverį, kad visi studijos įrenginiai matytų tuos pačius duomenis. Programėlė nenaudoja analitikos ir neperduoda duomenų tretiesiems asmenims.",
                        "All records are stored on this device, in the app's internal storage. With “Sync between devices” on, they travel over an encrypted connection only to the studio's own server, so every studio device sees the same data. The app uses no analytics and shares no data with third parties.",
                        "Все записи хранятся на этом устройстве, во внутренней памяти приложения. При включённой «Синхронизации» они по зашифрованному соединению передаются только на сервер студии, чтобы все устройства студии видели одни и те же данные. Приложение не использует аналитику и не передаёт данные третьим лицам.",
                    ),
                    fontSize = 13.sp,
                    color = Brand.colors.textSecondary,
                )
            }
        }

        GroupedList(title = L10n.t("Prieiga", "Access", "Доступ")) {
            NavRow(
                icon = Icons.Filled.Lock,
                title = L10n.t("Programėlės užraktas", "App lock", "Блокировка приложения"),
                detail = L10n.t("Prašyti atrakinti grįžus", "Require unlock on return", "Запрашивать разблокировку при возврате"),
                trailing = {
                    BrandSwitch(checked = state.settings.isAppLockEnabled) {
                        store.setAppLock(it)
                    }
                },
            )
            RowDivider()
            NavRow(
                icon = Icons.Filled.Devices,
                title = L10n.t("Aktyvios sesijos", "Active sessions", "Активные сессии"),
                value = store.accountSessions().count { it.isActive }.toString(),
            ) { onOpen(StudioRoute.SESSIONS) }
            RowDivider()
            NavRow(Icons.Filled.VpnKey, L10n.t("Rolių teisės", "Role permissions", "Права ролей")) { onOpen(StudioRoute.PERMISSIONS) }
        }

        GroupedList(title = L10n.t("Sutikimai", "Consents", "Согласия")) {
            ConsentType.entries.forEachIndexed { index, type ->
                if (index > 0) RowDivider()
                NavRow(
                    icon = Icons.Filled.FactCheck,
                    title = type.title,
                    trailing = {
                        BrandSwitch(
                            checked = store.hasConsent(type),
                            enabled = type != ConsentType.DATA_PROCESSING,
                        ) { granted ->
                            if (granted) store.grantConsent(type, "settings")
                            else store.revokeConsent(type)
                        }
                    },
                )
            }
        }

        GroupedList(title = L10n.t("Ataskaitos", "Reporting", "Отчётность")) {
            if (state.can(Permission.AUDIT_READ)) {
                NavRow(
                    icon = Icons.Filled.History,
                    title = L10n.t("Veiksmų žurnalas", "Audit journal", "Журнал действий"),
                    tint = Brand.colors.warning,
                    value = state.auditEvents.size.toString(),
                ) { onOpen(StudioRoute.AUDIT) }
                RowDivider()
            }
            if (state.can(Permission.COMPLIANCE_READ)) {
                NavRow(
                    icon = Icons.Filled.FactCheck,
                    title = L10n.t("Atitiktis", "Compliance", "Соответствие"),
                    tint = Brand.colors.info,
                ) { onOpen(StudioRoute.COMPLIANCE) }
                RowDivider()
            }
            NavRow(
                icon = Icons.Filled.Notifications,
                title = L10n.t("Pranešimai", "Notifications", "Уведомления"),
            ) { onOpen(StudioRoute.NOTIFICATIONS) }
        }

        GroupedList(
            footer = L10n.t("Ištrina jūsų paskyrą ir slaptažodį: šiuo adresu nebebus galima prisijungti. ", "Deletes your account and password: this address will no longer sign in. ", "Удаляет вашу учётную запись и пароль: этим адресом больше нельзя войти. ") +
                L10n.t("Užsakymai, mokėjimai ir žurnalas lieka — studija privalo juos saugoti.", "Orders, payments and the journal remain — the studio is required to keep them.", "Заказы, оплаты и журнал остаются — студия обязана их хранить."),
        ) {
            NavRow(
                icon = Icons.Filled.Delete,
                title = L10n.t("Ištrinti paskyrą", "Delete account", "Удалить аккаунт"),
                tint = Brand.colors.accent,
            ) { store.deleteAccount() }
        }
    }
}

/* -------------------------------------------------------------------------- */
/* Audit journal                                                              */
/* -------------------------------------------------------------------------- */

@Composable
private fun AuditPage(store: AppStore, state: StudioState, onBack: () -> Unit) {
    var group by remember { mutableStateOf(AuditGroup.ALL) }
    val events = store.auditEvents(group)

    DetailScreen(
        title = L10n.t("Veiksmų žurnalas", "Audit journal", "Журнал действий"),
        subtitle = L10n.t("Įrašų: ${state.auditEvents.size}", "${state.auditEvents.size} records", "${state.auditEvents.size} записей"),
        onBack = onBack,
    ) {
        FilterPills(
            options = AuditGroup.entries.map { entry ->
                PillOption(entry, entry.title, store.auditEvents(entry).size)
            },
            selection = group,
        ) { group = it }

        if (events.isEmpty()) {
            BrandCard {
                EmptyState(
                    icon = Icons.Filled.History,
                    title = L10n.t("Įrašų nėra", "No records", "Записей нет"),
                    message = L10n.t("Čia atsiras viskas, kas keičia pinigus, sandėlį ar asmens duomenis.", "Everything that changes money, stock or personal data appears here.", "Здесь появится всё, что меняет деньги, склад или персональные данные."),
                )
            }
        } else {
            BrandCard {
                Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
                    events.take(200).forEach { event ->
                        Row(Modifier.fillMaxWidth()) {
                            Box(
                                Modifier
                                    .padding(top = 5.dp)
                                    .size(8.dp)
                                    .clip(CircleShape)
                                    .background(
                                        if (event.action.isSecurity) Brand.colors.accent
                                        else Brand.colors.textTertiary,
                                    ),
                            )
                            Spacer(Modifier.width(12.dp))
                            Column(Modifier.weight(1f)) {
                                Text(
                                    text = event.action.title,
                                    fontSize = 14.sp,
                                    fontWeight = FontWeight.SemiBold,
                                    color = Brand.colors.textPrimary,
                                )
                                val detail = listOf(event.objectName, event.details)
                                    .filter { it.isNotEmpty() }
                                    .joinToString(" · ")
                                if (detail.isNotEmpty()) {
                                    Text(
                                        text = detail,
                                        fontSize = 12.sp,
                                        color = Brand.colors.textSecondary,
                                        maxLines = 2,
                                        overflow = TextOverflow.Ellipsis,
                                    )
                                }
                                Text(
                                    text = "${Fmt.historyDate(event.date)} · ${event.actor}",
                                    fontSize = 11.sp,
                                    color = Brand.colors.textTertiary,
                                )
                            }
                        }
                    }
                }
            }
        }

        Text(
            text = L10n.t("Įrašai saugomi ${state.settings.auditRetentionDays} d., po to šalinami automatiškai.", "Records are kept for ${state.settings.auditRetentionDays} days, then deleted automatically.", "Записи хранятся ${state.settings.auditRetentionDays} дней, затем удаляются автоматически."),
            fontSize = 12.sp,
            color = Brand.colors.textTertiary,
        )
    }
}

/* -------------------------------------------------------------------------- */
/* Compliance                                                                 */
/* -------------------------------------------------------------------------- */

/** A read-only report: nothing here mutates data. */
@Composable
private fun CompliancePage(state: StudioState, onBack: () -> Unit) {
    val open = state.dataRequests.filter { it.closedAt == null }
    val overdue = open.count { it.isOverdue }

    val checklist = listOf(
        Triple(true, L10n.t("Duomenys saugomi vietoje", "Data stored locally", "Данные хранятся локально"), L10n.t("Sinchronizavimas — tik į studijos serverį", "Sync only to the studio's own server", "Синхронизация — только на сервер студии")),
        Triple(true, L10n.t("Sutikimai renkami aiškiai", "Consents collected explicitly", "Согласия собираются явно"), L10n.t("Niekas nepažymėta iš anksto", "Nothing pre-ticked", "Ничего не отмечено заранее")),
        Triple(true, L10n.t("Veiksmų žurnalas pildomas", "Audit journal is recording", "Журнал действий ведётся"), L10n.t("Įrašų: ${state.auditEvents.size}", "${state.auditEvents.size} records", "${state.auditEvents.size} записей")),
        Triple(true, L10n.t("Slaptažodžiai nesaugomi atviru tekstu", "Passwords not stored in plain text", "Пароли не хранятся в открытом виде"), L10n.t("PBKDF2, 150 000 iteracijų", "PBKDF2, 150,000 rounds", "PBKDF2, 150 000 раундов")),
        Triple(true, L10n.t("Prieiga ribojama pagal roles", "Role-based access", "Доступ разграничен по ролям"), L10n.t("Tikrinama atidarant skiltį", "Checked when a section opens", "Проверка при открытии раздела")),
        Triple(false, L10n.t("Duomenų tvarkymo veiklos įrašų registras", "Record of processing activities", "Реестр операций обработки данных"), L10n.t("Studijos organizacinė užduotis", "Studio's organisational task", "Организационная задача студии")),
        Triple(false, L10n.t("Įsakymas dėl duomenų apsaugos", "Data protection order", "Приказ о защите данных"), L10n.t("Studijos organizacinė užduotis", "Studio's organisational task", "Организационная задача студии")),
        Triple(false, L10n.t("Konfidencialumo sutartis", "Non-disclosure agreement", "Договор о неразглашении"), L10n.t("Studijos organizacinė užduotis", "Studio's organisational task", "Организационная задача студии")),
    )

    DetailScreen(title = L10n.t("Atitiktis", "Compliance", "Соответствие"), onBack = onBack) {
        BrandCard {
            Row(horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                StatBlock(L10n.t("Atvirų prašymų", "Open requests", "Открытых обращений"), open.size.toString(), Modifier.weight(1f))
                StatBlock(
                    L10n.t("Pavėluota", "Overdue", "Просрочено"),
                    overdue.toString(),
                    Modifier.weight(1f),
                    tint = if (overdue > 0) Brand.colors.accent else Brand.colors.success,
                )
                StatBlock(L10n.t("Sutikimų", "Consents", "Согласий"), state.consents.size.toString(), Modifier.weight(1f))
            }
        }

        BrandCard {
            Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
                SectionHeader(L10n.t("Saugojimo terminai", "Retention", "Сроки хранения"))
                InfoRow(Icons.Filled.History, L10n.t("Veiksmų žurnalas", "Audit journal", "Журнал действий"), L10n.t("${state.settings.auditRetentionDays} d.", "${state.settings.auditRetentionDays} d", "${state.settings.auditRetentionDays} дн."))
                InfoRow(Icons.Filled.CreditCard, L10n.t("Finansiniai įrašai", "Financial records", "Финансовые записи"), L10n.t("10 metų", "10 years", "10 лет"))
                InfoRow(Icons.Filled.Inbox, L10n.t("Duomenų subjektų prašymai", "Data subject requests", "Обращения субъектов"), L10n.t("3 metai", "3 years", "3 года"))
                InfoRow(Icons.Filled.FactCheck, L10n.t("Sutikimai", "Consents", "Согласия"), L10n.t("Neterminuotai", "Indefinite", "Бессрочно"))
            }
        }

        BrandCard {
            Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
                SectionHeader(L10n.t("Valdytojo kontrolinis sąrašas", "Controller checklist", "Чек-лист контролёра"))
                checklist.forEach { (done, title, detail) ->
                    Row(Modifier.fillMaxWidth()) {
                        Icon(
                            if (done) Icons.Filled.CheckCircle else Icons.Filled.RadioButtonUnchecked,
                            contentDescription = null,
                            tint = if (done) Brand.colors.success else Brand.colors.warning,
                            modifier = Modifier.size(18.dp),
                        )
                        Spacer(Modifier.width(10.dp))
                        Column(Modifier.weight(1f)) {
                            Text(
                                text = title,
                                fontSize = 14.sp,
                                fontWeight = FontWeight.Medium,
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
                Text(
                    text = L10n.t("Žalios žymos — tai, ką atlieka programėlė. Visa kita — ", "Green ticks are what the app does. Everything else is ", "Зелёные отметки — то, что делает приложение. Остальное — ") +
                        L10n.t("pačios studijos organizacinis darbas; programėlė negali jo atlikti už jus.", "the studio's own organisational work; the app cannot do it for you.", "организационная работа самой студии; приложение не может выполнить её за вас."),
                    fontSize = 12.sp,
                    color = Brand.colors.textTertiary,
                )
            }
        }
    }
}

/* -------------------------------------------------------------------------- */
/* Data subject requests                                                      */
/* -------------------------------------------------------------------------- */

@Composable
private fun RequestsPage(store: AppStore, state: StudioState, onBack: () -> Unit) {
    var isAdding by remember { mutableStateOf(false) }

    DetailScreen(
        title = L10n.t("Duomenų prašymai", "Data requests", "Обращения по данным"),
        subtitle = L10n.t("Iš viso: ${state.dataRequests.size}", "${state.dataRequests.size} total", "${state.dataRequests.size} всего"),
        onBack = onBack,
        actionBar = {
            PrimaryButton(L10n.t("Užregistruoti prašymą", "Log a request", "Принять обращение"), icon = Icons.Filled.Add) { isAdding = true }
        },
    ) {
        if (state.dataRequests.isEmpty()) {
            BrandCard {
                EmptyState(
                    icon = Icons.Filled.Inbox,
                    title = L10n.t("Prašymų nėra", "No requests", "Обращений нет"),
                    message = L10n.t("Čia atsiras klientų prašymai pateikti, ištaisyti ar ištrinti jų duomenis.", "Client requests to provide, correct or delete their data will appear here.", "Здесь появятся просьбы клиентов выдать, исправить или удалить их данные."),
                )
            }
        } else {
            state.dataRequests.forEach { request ->
                BrandCard(
                    borderColor = if (request.isOverdue) Brand.colors.accent.copy(alpha = 0.45f) else null,
                ) {
                    Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                        Row(verticalAlignment = Alignment.Top) {
                            Column(Modifier.weight(1f)) {
                                Text(
                                    text = request.subjectName,
                                    fontSize = 15.sp,
                                    fontWeight = FontWeight.SemiBold,
                                    color = Brand.colors.textPrimary,
                                )
                                Text(
                                    text = "${request.kind.title} · ${request.contact}",
                                    fontSize = 12.sp,
                                    color = Brand.colors.textSecondary,
                                )
                            }
                            Text(
                                text = request.status.title,
                                fontSize = 11.sp,
                                fontWeight = FontWeight.SemiBold,
                                color = when {
                                    request.closedAt != null -> Brand.colors.success
                                    request.isOverdue -> Color.White
                                    else -> Brand.colors.textSecondary
                                },
                                modifier = Modifier
                                    .clip(CircleShape)
                                    .background(
                                        when {
                                            request.closedAt != null ->
                                                Brand.colors.success.copy(alpha = 0.15f)
                                            request.isOverdue -> Brand.colors.accent
                                            else -> Brand.colors.surfaceElevated
                                        },
                                    )
                                    .padding(horizontal = 8.dp, vertical = 4.dp),
                            )
                        }

                        if (request.details.isNotEmpty()) {
                            Text(
                                text = request.details,
                                fontSize = 13.sp,
                                color = Brand.colors.textSecondary,
                            )
                        }

                        Text(
                            text = when {
                                request.closedAt != null ->
                                    L10n.t("Uždaryta ${Fmt.historyDate(request.closedAt)}", "Closed ${Fmt.historyDate(request.closedAt)}", "Закрыто ${Fmt.historyDate(request.closedAt)}")
                                request.isOverdue ->
                                    L10n.t("Pavėluota ${-request.daysLeft} d.", "${-request.daysLeft} days overdue", "Просрочено на ${-request.daysLeft} дн.")
                                else -> L10n.t("Liko ${request.daysLeft} d.", "${request.daysLeft} days left", "Осталось ${request.daysLeft} дн.")
                            },
                            fontSize = 12.sp,
                            fontWeight = FontWeight.SemiBold,
                            color = if (request.isOverdue) Brand.colors.accent
                            else Brand.colors.textTertiary,
                        )

                        if (request.closedAt == null) {
                            Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                                if (request.status == DataRequestStatus.NEW) {
                                    SecondaryButton(L10n.t("Imti vykdyti", "Start handling", "Взять в работу")) {
                                        store.advanceDataRequest(
                                            request.id, DataRequestStatus.IN_PROGRESS, "",
                                        )
                                    }
                                }
                                // Reception logs and advances; only a manager closes.
                                if (state.role == StaffRole.MANAGER) {
                                    SecondaryButton(L10n.t("Įvykdyta", "Completed", "Выполнено")) {
                                        store.advanceDataRequest(
                                            request.id, DataRequestStatus.COMPLETED, L10n.t("Įvykdyta", "Completed", "Выполнено"),
                                        )
                                    }
                                    SecondaryButton(L10n.t("Atmesti", "Reject", "Отклонить"), tint = Brand.colors.accent) {
                                        store.advanceDataRequest(
                                            request.id, DataRequestStatus.REJECTED, L10n.t("Atmesta", "Rejected", "Отклонено"),
                                        )
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }

        Text(
            text = L10n.t("Pagal BDAR atsakymui duomenų subjektui skiriamas 1 mėnuo (30 dienų) nuo prašymo gavimo.", "Under the GDPR the data subject must be answered within one month (30 days) of the request.", "По GDPR на ответ субъекту данных даётся 1 месяц (30 дней) с момента обращения."),
            fontSize = 12.sp,
            color = Brand.colors.textTertiary,
        )
    }

    if (isAdding) {
        var kind by remember { mutableStateOf(DataRequestKind.ACCESS) }
        var name by remember { mutableStateOf("") }
        var contact by remember { mutableStateOf("") }
        var details by remember { mutableStateOf("") }

        BrandSheet(title = L10n.t("Naujas prašymas", "New request", "Новое обращение"), onDismiss = { isAdding = false }) {
            Text(
                text = L10n.t("PRAŠYMO TIPAS", "REQUEST TYPE", "ТИП ОБРАЩЕНИЯ"),
                fontSize = 12.sp,
                fontWeight = FontWeight.SemiBold,
                color = Brand.colors.textSecondary,
            )
            ChoiceRow(
                options = DataRequestKind.entries.map { it to it.title },
                selection = kind,
            ) { kind = it }

            BrandField(L10n.t("Kas kreipėsi", "Who asked", "Кто обратился"), name, placeholder = L10n.t("Jonas Petraitis", "Jonas Petraitis", "Иван Петров")) { name = it }
            BrandField(L10n.t("Kontaktas atsakymui", "Contact for the reply", "Контакт для ответа"), contact, placeholder = L10n.t("Telefonas arba el. paštas", "Phone or e-mail", "Телефон или почта")) {
                contact = it
            }
            BrandField(L10n.t("Prašymo esmė", "What is requested", "Суть обращения"), details, minLines = 3) { details = it }

            PrimaryButton(
                title = L10n.t("Užregistruoti", "Register", "Зарегистрировать"),
                enabled = name.isNotBlank() && contact.isNotBlank(),
            ) {
                store.addDataRequest(kind, name.trim(), contact.trim(), details.trim())
                isAdding = false
            }
        }
    }
}

/* -------------------------------------------------------------------------- */
/* Appearance, notifications, sessions, permissions                           */
/* -------------------------------------------------------------------------- */

@Composable
private fun AppearancePage(store: AppStore, state: StudioState, onBack: () -> Unit) {
    DetailScreen(title = L10n.t("Išvaizda", "Appearance", "Оформление"), onBack = onBack) {
        GroupedList(
            title = L10n.t("Tema", "Theme", "Тема"),
            footer = L10n.t("Programėlė atsidaro tamsi: tai pagrindinė studijos paletė, pritaikyta boksui.", "The app opens dark: it's the studio's main palette, designed for the bay.", "Приложение открывается тёмным: это основная палитра студии, рассчитанная на бокс."),
        ) {
            AppAppearance.entries.forEachIndexed { index, appearance ->
                if (index > 0) RowDivider()
                NavRow(
                    icon = Icons.Filled.Palette,
                    title = appearance.title,
                    onClick = { store.setAppearance(appearance) },
                    trailing = {
                        if (state.settings.appearance == appearance) {
                            Icon(
                                Icons.Filled.CheckCircle,
                                contentDescription = null,
                                tint = Brand.colors.accent,
                                modifier = Modifier.size(18.dp),
                            )
                        } else {
                            Spacer(Modifier.size(18.dp))
                        }
                    },
                )
            }
        }

        GroupedList(title = L10n.t("Kalba", "Language", "Язык")) {
            AppLanguage.entries.forEachIndexed { index, language ->
                if (index > 0) RowDivider()
                NavRow(
                    icon = Icons.Filled.Language,
                    title = language.title,
                    onClick = { store.setLanguage(language) },
                    trailing = {
                        if (state.settings.language == language) {
                            Icon(
                                Icons.Filled.CheckCircle,
                                contentDescription = null,
                                tint = Brand.colors.accent,
                                modifier = Modifier.size(18.dp),
                            )
                        } else {
                            Spacer(Modifier.size(18.dp))
                        }
                    },
                )
            }
        }
    }
}

@Composable
private fun NotificationsPage(store: AppStore, state: StudioState, onBack: () -> Unit) {
    DetailScreen(title = L10n.t("Pranešimai", "Notifications", "Уведомления"), onBack = onBack) {
        GroupedList(title = L10n.t("Kategorijos", "Categories", "Категории")) {
            NotificationKind.entries.forEachIndexed { index, kind ->
                if (index > 0) RowDivider()
                NavRow(
                    icon = Icons.Filled.Notifications,
                    title = kind.title,
                    detail = kind.detail,
                    trailing = {
                        if (kind == NotificationKind.SECURITY) {
                            // Security reads «always» and has no switch.
                            Text(
                                text = L10n.t("visada", "always", "всегда"),
                                fontSize = 13.sp,
                                fontWeight = FontWeight.SemiBold,
                                color = Brand.colors.textSecondary,
                            )
                        } else {
                            BrandSwitch(
                                checked = state.settings.enabledNotificationKinds.contains(kind),
                            ) { store.setNotificationKind(kind, it) }
                        }
                    },
                )
            }
        }

        if (state.notifications.isNotEmpty()) {
            BrandCard {
                Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
                    SectionHeader(L10n.t("Naujausi", "Recent", "Последние"), state.notifications.size.toString())
                    state.notifications.take(12).forEach { entry ->
                        Row(Modifier.fillMaxWidth()) {
                            Box(
                                Modifier
                                    .padding(top = 5.dp)
                                    .size(8.dp)
                                    .clip(CircleShape)
                                    .background(
                                        if (entry.isRead) Brand.colors.textTertiary
                                        else Brand.colors.accent,
                                    ),
                            )
                            Spacer(Modifier.width(10.dp))
                            Column(Modifier.weight(1f)) {
                                Text(
                                    text = entry.title,
                                    fontSize = 14.sp,
                                    fontWeight = FontWeight.SemiBold,
                                    color = Brand.colors.textPrimary,
                                )
                                Text(
                                    text = entry.message,
                                    fontSize = 12.sp,
                                    color = Brand.colors.textSecondary,
                                )
                                Text(
                                    text = Fmt.historyDate(entry.date),
                                    fontSize = 11.sp,
                                    color = Brand.colors.textTertiary,
                                )
                            }
                        }
                    }
                    Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                        SecondaryButton(L10n.t("Perskaityta", "Read", "Прочитано"), modifier = Modifier.weight(1f)) {
                            store.markNotificationsRead()
                        }
                        SecondaryButton(L10n.t("Išvalyti", "Clear", "Очистить"), modifier = Modifier.weight(1f)) {
                            store.clearNotifications()
                        }
                    }
                }
            }
        }
    }
}

@Composable
private fun SessionsPage(store: AppStore, onBack: () -> Unit) {
    val sessions = store.accountSessions()
    DetailScreen(title = L10n.t("Aktyvios sesijos", "Active sessions", "Активные сессии"), onBack = onBack) {
        if (sessions.isEmpty()) {
            BrandCard {
                EmptyState(
                    icon = Icons.Filled.Devices,
                    title = L10n.t("Sesijų nėra", "No sessions", "Сессий нет"),
                    message = L10n.t("Čia atsiras įrenginiai, iš kurių prisijungta.", "Devices that signed in will appear here.", "Здесь появятся устройства, с которых выполнен вход."),
                )
            }
        } else {
            sessions.forEach { session ->
                BrandCard {
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        Icon(
                            Icons.Filled.Devices,
                            contentDescription = null,
                            tint = Brand.colors.textTertiary,
                            modifier = Modifier.size(18.dp),
                        )
                        Spacer(Modifier.width(12.dp))
                        Column(Modifier.weight(1f)) {
                            Text(
                                text = session.deviceName,
                                fontSize = 14.sp,
                                fontWeight = FontWeight.SemiBold,
                                color = Brand.colors.textPrimary,
                                maxLines = 1,
                                overflow = TextOverflow.Ellipsis,
                            )
                            Text(
                                text = Fmt.historyDate(session.startedAt),
                                fontSize = 12.sp,
                                color = Brand.colors.textSecondary,
                            )
                            Text(
                                text = session.endReason.title,
                                fontSize = 11.sp,
                                color = Brand.colors.textTertiary,
                            )
                        }
                        if (session.isActive) {
                            SecondaryButton(L10n.t("Baigti", "End", "Завершить")) { store.revokeSession(session.id) }
                        }
                    }
                }
            }
        }
    }
}

/** The matrix is rendered from the real Permission table, never a copy of it. */
@Composable
private fun PermissionsPage(onBack: () -> Unit) {
    DetailScreen(title = L10n.t("Rolių teisės", "Role permissions", "Права ролей"), onBack = onBack) {
        BrandCard {
            Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                Row(Modifier.fillMaxWidth()) {
                    Text(
                        text = L10n.t("TEISĖ", "PERMISSION", "ПРАВО"),
                        fontSize = 11.sp,
                        fontWeight = FontWeight.SemiBold,
                        color = Brand.colors.textSecondary,
                        modifier = Modifier.weight(1f),
                    )
                    StaffRole.entries.forEach { role ->
                        Text(
                            text = role.title.take(5),
                            fontSize = 10.sp,
                            fontWeight = FontWeight.SemiBold,
                            color = Brand.colors.textSecondary,
                            modifier = Modifier.width(52.dp),
                        )
                    }
                }
                RowDivider()
                Permission.entries.forEach { permission ->
                    Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
                        Text(
                            text = permission.title,
                            fontSize = 13.sp,
                            color = Brand.colors.textPrimary,
                            modifier = Modifier.weight(1f),
                            maxLines = 1,
                            overflow = TextOverflow.Ellipsis,
                        )
                        StaffRole.entries.forEach { role ->
                            Box(Modifier.width(52.dp)) {
                                Icon(
                                    if (role.can(permission)) Icons.Filled.CheckCircle
                                    else Icons.Filled.RadioButtonUnchecked,
                                    contentDescription = null,
                                    tint = if (role.can(permission)) Brand.colors.success
                                    else Brand.colors.textTertiary.copy(alpha = 0.4f),
                                    modifier = Modifier.size(16.dp),
                                )
                            }
                        }
                    }
                }
            }
        }
        Text(
            text = L10n.t("Lentelė sudaroma iš tų pačių taisyklių, kurias naudoja programėlė — ji ", "The table is built from the same rules the app uses — it ", "Таблица строится из тех же правил, которыми пользуется приложение — она не ") +
                L10n.t("negali skirtis nuo realios prieigos.", "cannot drift from real access.", "может разойтись с реальным доступом."),
            fontSize = 12.sp,
            color = Brand.colors.textTertiary,
        )
    }
}

/* -------------------------------------------------------------------------- */
/* Payments                                                                   */
/* -------------------------------------------------------------------------- */

@Composable
private fun PaymentsPage(store: AppStore, state: StudioState, onBack: () -> Unit) {
    var refunding by remember { mutableStateOf<String?>(null) }

    DetailScreen(
        title = L10n.t("Mokėjimai ir grąžinimai", "Payments and refunds", "Оплаты и возвраты"),
        subtitle = L10n.t("Operacijų: ${state.payments.size}", "${state.payments.size} transactions", "${state.payments.size} операций"),
        onBack = onBack,
    ) {
        // The front desk closes the drawer here (Reports are manager-only).
        CashUpCard(store, state)
        if (state.payments.isEmpty()) {
            BrandCard {
                EmptyState(
                    icon = Icons.Filled.CreditCard,
                    title = L10n.t("Operacijų nėra", "No transactions", "Операций нет"),
                    message = L10n.t("Čia atsiras visi studijos mokėjimai ir grąžinimai.", "All studio payments and refunds will appear here.", "Здесь появятся все оплаты и возвраты студии."),
                )
            }
        } else {
            state.payments.forEach { payment ->
                val job = state.jobs.firstOrNull { it.id == payment.jobID }
                BrandCard {
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        Box(
                            Modifier
                                .size(40.dp)
                                .clip(RoundedCornerShape(Metrics.controlRadius))
                                .background(
                                    if (payment.amount < 0) Brand.colors.accent.copy(alpha = 0.12f)
                                    else Brand.colors.success.copy(alpha = 0.12f),
                                ),
                            contentAlignment = Alignment.Center,
                        ) {
                            Icon(
                                Icons.Filled.CreditCard,
                                contentDescription = null,
                                tint = if (payment.amount < 0) Brand.colors.accent
                                else Brand.colors.success,
                                modifier = Modifier.size(17.dp),
                            )
                        }
                        Spacer(Modifier.width(12.dp))
                        Column(Modifier.weight(1f)) {
                            Text(
                                text = job?.let { "${it.vehicle} · ${it.plate}" } ?: L10n.t("Užsakymas pašalintas", "Order removed", "Заказ удалён"),
                                fontSize = 14.sp,
                                fontWeight = FontWeight.SemiBold,
                                color = Brand.colors.textPrimary,
                                maxLines = 1,
                                overflow = TextOverflow.Ellipsis,
                            )
                            Text(
                                text = "${payment.method.title} · ${payment.note.ifEmpty { "—" }}",
                                fontSize = 12.sp,
                                color = Brand.colors.textSecondary,
                                maxLines = 1,
                                overflow = TextOverflow.Ellipsis,
                            )
                            Text(
                                text = "${Fmt.historyDate(payment.date)} · ${payment.receivedBy}",
                                fontSize = 11.sp,
                                color = Brand.colors.textTertiary,
                            )
                        }
                        Column(horizontalAlignment = Alignment.End) {
                            Text(
                                text = Fmt.money(payment.amount),
                                fontSize = 15.sp,
                                fontWeight = FontWeight.Bold,
                                color = if (payment.amount < 0) Brand.colors.accent
                                else Brand.colors.textPrimary,
                            )
                            if (com.rork.uniquedetailingopsandroid.data.Rules.canRefund(payment, state.payments) && state.can(Permission.PAYMENTS_REFUND)) {
                                SecondaryButton(L10n.t("Grąžinti", "Refund", "Вернуть")) { refunding = payment.id }
                            }
                        }
                    }
                }
            }
        }

        Text(
            text = L10n.t("Finansiniai įrašai nekeičiami: grąžinimas išsaugomas kaip susijusi operacija su ", "Financial records are immutable: a refund is stored as a linked transaction with a ", "Финансовые записи неизменяемы: возврат сохраняется как связанная операция с ") +
                L10n.t("neigiama suma, o ne kaip pataisymas ar ištrynimas.", "negative amount, never as an edit or deletion.", "отрицательной суммой, а не как правка или удаление."),
            fontSize = 12.sp,
            color = Brand.colors.textTertiary,
        )
    }

    refunding?.let { paymentID ->
        val payment = state.payments.firstOrNull { it.id == paymentID }
        if (payment != null) {
            var reason by remember(paymentID) { mutableStateOf("") }
            BrandSheet(title = L10n.t("Mokėjimo grąžinimas", "Payment refund", "Возврат оплаты"), onDismiss = { refunding = null }) {
                Column(
                    Modifier
                        .fillMaxWidth()
                        .clip(RoundedCornerShape(Metrics.controlRadius))
                        .background(Brand.colors.canvas)
                        .padding(12.dp),
                ) {
                    Text(
                        text = L10n.t("Grąžinimo suma", "Refund amount", "Сумма возврата"),
                        fontSize = 12.sp,
                        color = Brand.colors.textSecondary,
                    )
                    Text(
                        text = Fmt.money(payment.amount),
                        fontSize = 24.sp,
                        fontWeight = FontWeight.Bold,
                        color = Brand.colors.accent,
                    )
                }
                BrandField(
                    L10n.t("Priežastis", "Reason", "Причина"), reason,
                    placeholder = L10n.t("Klientas atsisakė paslaugos", "The client cancelled the service", "Клиент отказался от услуги"),
                    hint = L10n.t("Priežastis pateks į veiksmų žurnalą ir užsakymo istoriją.", "The reason goes into the audit journal and the order history.", "Причина попадёт в журнал действий и в историю заказа."),
                ) { reason = it }
                PrimaryButton(title = L10n.t("Įforminti grąžinimą", "Issue refund", "Оформить возврат"), enabled = reason.isNotBlank()) {
                    store.refundPayment(paymentID, reason.trim())
                    refunding = null
                }
            }
        }
    }
}

/* -------------------------------------------------------------------------- */
/* System, integrations, support, account                                     */
/* -------------------------------------------------------------------------- */

/**
 * Nothing here is decorative: a component with no backing service reads
 * «not configured» rather than showing a fake green tick.
 */
@Composable
private fun SystemPage(state: StudioState, onBack: () -> Unit) {
    val components = listOf(
        Triple(true, L10n.t("Vietinė saugykla", "Local storage", "Локальное хранилище"), L10n.t("Veikia", "Operational", "Работает")),
        Triple(true, L10n.t("Slaptažodžių tikrinimas", "Password verification", "Проверка паролей"), L10n.t("PBKDF2, 150 000 iteracijų", "PBKDF2, 150,000 rounds", "PBKDF2, 150 000 раундов")),
        Triple(true, L10n.t("Veiksmų žurnalas", "Audit journal", "Журнал действий"), L10n.t("Įrašų: ${state.auditEvents.size}", "${state.auditEvents.size} records", "${state.auditEvents.size} записей")),
        Triple(false, L10n.t("Studijos serveris", "Studio server", "Сервер студии"), L10n.t("Neprijungta", "Not configured", "Не подключено")),
        Triple(false, L10n.t("Internetiniai mokėjimai", "Online payments", "Приём платежей онлайн"), L10n.t("Neprijungta", "Not configured", "Не подключено")),
        Triple(false, L10n.t("SMS siuntimas", "SMS sending", "Отправка SMS"), L10n.t("Neprijungta", "Not configured", "Не подключено")),
    )
    val healthy = components.count { it.first }

    DetailScreen(title = L10n.t("Sistemos būklė", "System health", "Состояние системы"), onBack = onBack) {
        BrandCard {
            Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
                SectionHeader(L10n.t("Komponentai", "Components", "Компоненты"), L10n.t("${healthy} iš ${components.size}", "${healthy} of ${components.size}", "${healthy} из ${components.size}"))
                components.forEach { (ok, title, detail) ->
                    Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
                        Box(
                            Modifier
                                .size(10.dp)
                                .clip(CircleShape)
                                .background(if (ok) Brand.colors.success else Brand.colors.textTertiary),
                        )
                        Spacer(Modifier.width(12.dp))
                        Text(
                            text = title,
                            fontSize = 14.sp,
                            color = Brand.colors.textPrimary,
                            modifier = Modifier.weight(1f),
                            maxLines = 1,
                            overflow = TextOverflow.Ellipsis,
                        )
                        Text(text = detail, fontSize = 12.sp, color = Brand.colors.textSecondary)
                    }
                }
            }
        }
        BrandCard {
            Text(
                text = L10n.t("Programėlė veikia ir be ryšio; vienintelė išorinė paslauga — studijos sinchronizavimo serveris, jei jis įjungtas. Punktai ", "The app works offline too; its only external service is the studio sync server, when turned on. Items marked ", "Приложение работает и без связи; единственный внешний сервис — сервер синхронизации студии, если он включён. Пункты ") +
                    L10n.t("„neprijungta“ — ne klaida: studija kol kas nenaudoja šių galimybių.", "“not connected” are not errors: the studio simply doesn't use them yet.", "«не подключено» — это не ошибка: студия пока не использует эти возможности."),
                fontSize = 13.sp,
                color = Brand.colors.textSecondary,
            )
        }
    }
}

@Composable
private fun IntegrationsPage(onBack: () -> Unit) {
    DetailScreen(title = L10n.t("Integracijos", "Integrations", "Интеграции"), onBack = onBack) {
        BrandCard {
            Text(
                text = L10n.t(
                    "Kitos išorinės paslaugos neprijungtos. Duomenys keliauja tik į studijos sinchronizavimo serverį (jei įjungtas); programėlė nenaudoja analitikos ir reklamos sekiklių.",
                    "No other external services are connected. Data travels only to the studio's own sync server (when turned on); the app uses no analytics and no ad trackers.",
                    "Другие внешние сервисы не подключены. Данные передаются только на сервер синхронизации студии (если он включён); приложение не использует аналитику и рекламные трекеры.",
                ),
                fontSize = 13.sp,
                color = Brand.colors.textSecondary,
            )
        }
        GroupedList(title = L10n.t("Bus vėliau", "Coming later", "Доступно позже")) {
            NavRow(Icons.Filled.CreditCard, L10n.t("Internetiniai mokėjimai", "Online payments", "Онлайн-эквайринг"), value = L10n.t("neprijungta", "not connected", "не подключено"))
            RowDivider()
            NavRow(Icons.Filled.Notifications, L10n.t("SMS priminimai", "SMS reminders", "SMS-напоминания"), value = L10n.t("neprijungta", "not connected", "не подключено"))
            RowDivider()
            NavRow(Icons.Filled.Inventory2, L10n.t("Tiekėjai ir pirkimai", "Suppliers and purchasing", "Поставщики и закупки"), value = L10n.t("neprijungta", "not connected", "не подключено"))
        }
    }
}

@Composable
private fun SupportPage(state: StudioState, onBack: () -> Unit) {
    DetailScreen(title = L10n.t("Pagalba", "Support", "Поддержка"), onBack = onBack) {
        BrandCard {
            Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
                SectionHeader(L10n.t("Studija", "Studio", "Студия"))
                InfoRow(Icons.Filled.Inventory2, L10n.t("Pavadinimas", "Name", "Название"), state.studioProfile.name)
                InfoRow(Icons.Filled.MonitorHeart, L10n.t("Adresas", "Address", "Адрес"), state.studioProfile.address)
                InfoRow(Icons.Filled.History, L10n.t("Programėlės versija", "App version", "Версия приложения"), "1.0")
            }
        }
        BrandCard {
            Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                SectionHeader(L10n.t("Kaip veikia programėlė", "How the app works", "Как работает приложение"))
                Text(
                    text = L10n.t("Visa studija valdoma per vieną užsakymo kortelę: rezervacija → priėmimas su nuotraukomis ", "The whole studio runs through one order card: booking → check-in with photos ", "Вся студия ведётся через одну карточку заказа: запись → приёмка с фото ") +
                        L10n.t("ir parašu → darbas su laikmačiais ir medžiagų nurašymu → atidavimas → mokėjimas ir ", "and signature → work with timers and material write-offs → handover → payment and ", "и подписью → работа с таймерами и списанием материалов → выдача → оплата и ") +
                        L10n.t("sąskaita. Klientai, automobiliai ir užklausos gyvena šiame cikle, ataskaitos tiesiog ", "invoice. Clients, cars and leads live inside this cycle; reports simply ", "счёт. Клиенты, машины и заявки живут внутри этого цикла, отчёты просто ") +
                        L10n.t("sudeda tai, kas įvesta.", "add up what was entered.", "складывают введённое."),
                    fontSize = 13.sp,
                    color = Brand.colors.textSecondary,
                )
            }
        }
    }
}

/** Studio → Studio details: the seller requisites printed on every invoice (same as iOS). */
@Composable
private fun StudioDetailsPage(store: AppStore, state: StudioState, onBack: () -> Unit) {
    var profile by remember { mutableStateOf(state.studioProfile) }
    var saved by remember { mutableStateOf(false) }
    DetailScreen(title = L10n.t("Studijos rekvizitai", "Studio details", "Реквизиты студии"), onBack = onBack) {
        BrandCard {
            Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
                if (saved) SuccessBanner(L10n.t("Rekvizitai išsaugoti", "Details saved", "Реквизиты сохранены"))
                BrandField(L10n.t("Pavadinimas", "Name", "Название"), profile.name) { profile = profile.copy(name = it) }
                BrandField(
                    L10n.t("Juridinis asmuo", "Legal entity or sole trader", "Юридическое лицо"), profile.legalName,
                    placeholder = L10n.t("UAB „Unique Motorworks“", "Unique Motorworks UAB", "ЗАО «Unique Motorworks»"),
                ) { profile = profile.copy(legalName = it) }
                BrandField(L10n.t("Įmonės kodas", "Company code", "Код предприятия"), profile.inn, placeholder = "305123456", keyboardType = KeyboardType.Number) {
                    profile = profile.copy(inn = it)
                }
                BrandField(
                    L10n.t("PVM mokėtojo kodas", "VAT number", "Код плательщика НДС"), profile.vatCode,
                    placeholder = "LT100012345678",
                    hint = L10n.t("Jei nurodytas, sąskaitose rodoma PVM suma.", "When set, invoices show the VAT amount.", "Если указан, в счетах показывается сумма НДС."),
                ) { profile = profile.copy(vatCode = it.trim().uppercase()) }
                BrandField(L10n.t("Telefonas", "Phone", "Телефон"), profile.phone, placeholder = "+370 600 00000", keyboardType = KeyboardType.Phone) {
                    profile = profile.copy(phone = it)
                }
                BrandField(L10n.t("El. paštas", "Email", "Почта"), profile.email, placeholder = "labas@uniquemotorworks.lt", keyboardType = KeyboardType.Email) {
                    profile = profile.copy(email = it.trim())
                }
                BrandField(L10n.t("Svetainė", "Website", "Сайт"), profile.website, placeholder = "uniquemotorworks.lt") {
                    profile = profile.copy(website = it.trim())
                }
                BrandField(L10n.t("Adresas", "Address", "Адрес"), profile.address, placeholder = "Priestočio g. 9, Klaipėda") { profile = profile.copy(address = it) }
                SecondaryButton(
                    L10n.t("Išsaugoti rekvizitus", "Save details", "Сохранить реквизиты"),
                    modifier = Modifier.fillMaxWidth(),
                ) {
                    store.updateStudioProfile(profile)
                    saved = true
                }
            }
        }
    }
}

@Composable
private fun AccountPage(store: AppStore, state: StudioState, onBack: () -> Unit) {
    val account = state.account ?: return
    var isChangingPassword by remember { mutableStateOf(false) }
    if (isChangingPassword) ChangePasswordSheet(store) { isChangingPassword = false }

    DetailScreen(title = L10n.t("Paskyra", "Account", "Аккаунт"), onBack = onBack) {
        BrandCard {
            Row(verticalAlignment = Alignment.CenterVertically) {
                Box(
                    Modifier
                        .size(56.dp)
                        .clip(CircleShape)
                        .background(Brand.colors.surfaceElevated),
                    contentAlignment = Alignment.Center,
                ) {
                    Text(
                        text = account.initials,
                        fontSize = 18.sp,
                        fontWeight = FontWeight.Bold,
                        color = Brand.colors.textPrimary,
                    )
                }
                Spacer(Modifier.width(12.dp))
                Column(Modifier.weight(1f)) {
                    Text(
                        text = account.fullName,
                        fontSize = 17.sp,
                        fontWeight = FontWeight.Bold,
                        color = Brand.colors.textPrimary,
                    )
                    Text(
                        text = account.email,
                        fontSize = 13.sp,
                        color = Brand.colors.textSecondary,
                        maxLines = 1,
                        overflow = TextOverflow.Ellipsis,
                    )
                    Text(
                        text = account.role.title,
                        fontSize = 12.sp,
                        color = Brand.colors.textTertiary,
                    )
                }
            }
        }

        GroupedList {
            NavRow(
                icon = Icons.Filled.VpnKey,
                title = L10n.t("Keisti slaptažodį", "Change password", "Сменить пароль"),
            ) { isChangingPassword = true }
        }

        GroupedList {
            NavRow(
                icon = Icons.Filled.Logout,
                title = L10n.t("Atsijungti nuo paskyros", "Sign out of the account", "Выйти из аккаунта"),
                tint = Brand.colors.accent,
            ) { store.signOut() }
        }
    }
}


/**
 * The prepared supplier orders: one e-mail per supplier, opened in the user's own
 * mail app. Nothing is sent without the manager pressing Send there.
 */
@Composable
internal fun SupplierOrdersSheet(orders: List<SupplierOrder>, onDismiss: () -> Unit) {
    val uriHandler = androidx.compose.ui.platform.LocalUriHandler.current
    val clipboard = androidx.compose.ui.platform.LocalClipboardManager.current
    var copied by remember { mutableStateOf<String?>(null) }
    BrandSheet(title = L10n.t("Užsakymai tiekėjams", "Supplier orders", "Заказы поставщикам"), onDismiss = onDismiss) {
        Text(
            text = L10n.t(
                "Laiškai paruošti pagal trūkstamas pozicijas. Peržiūrėkite ir išsiųskite iš savo pašto.",
                "E-mails are prepared from the items running low. Review and send them from your mail app.",
                "Письма подготовлены по заканчивающимся позициям. Проверьте и отправьте из своей почты.",
            ),
            fontSize = 13.sp,
            color = Brand.colors.textSecondary,
        )
        orders.forEach { order ->
            BrandCard {
                Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                    Text(order.supplier, fontSize = 15.sp, fontWeight = FontWeight.SemiBold, color = Brand.colors.textPrimary)
                    Text(
                        order.email.ifBlank { L10n.t("El. paštas nenurodytas", "No e-mail set", "Почта не указана") },
                        fontSize = 12.sp,
                        color = Brand.colors.textSecondary,
                    )
                    order.lines.forEach { line ->
                        Row(Modifier.fillMaxWidth()) {
                            Text(line.name, fontSize = 13.sp, color = Brand.colors.textSecondary, modifier = Modifier.weight(1f), maxLines = 1, overflow = TextOverflow.Ellipsis)
                            Text(Fmt.quantity(line.amount, line.unit), fontSize = 13.sp, fontWeight = FontWeight.SemiBold, color = Brand.colors.textPrimary)
                        }
                    }
                    order.mailto?.let { link ->
                        PrimaryButton(title = L10n.t("Atidaryti laišką", "Open e-mail", "Открыть письмо")) {
                            runCatching { uriHandler.openUri(link) }
                        }
                    }
                    SecondaryButton(
                        if (copied == order.supplier) L10n.t("Nukopijuota", "Copied", "Скопировано") else L10n.t("Kopijuoti tekstą", "Copy text", "Копировать текст"),
                        modifier = Modifier.fillMaxWidth(),
                    ) {
                        clipboard.setText(androidx.compose.ui.text.AnnotatedString(order.body))
                        copied = order.supplier
                    }
                }
            }
        }
    }
}


/* -------------------------------------------------------------------------- */
/* Cash-up and closing the drawer                                             */
/* -------------------------------------------------------------------------- */

@Composable
private fun CashUpCard(store: AppStore, state: StudioState) {
    val today = CashClosings.dayKey(state.now)
    var day by remember { mutableStateOf(today) }
    val (from, to) = CashClosings.dayRange(day)
    val cash = Pricing.cashUp(state.payments, from, to)
    val expected = cash.byMethod[PaymentMethod.CASH] ?: 0
    val closing = CashClosings.closingFor(state.cashClosings, day)
    var closingOpen by remember { mutableStateOf(false) }
    var countedText by remember { mutableStateOf("") }
    var note by remember { mutableStateOf("") }
    var error by remember { mutableStateOf<String?>(null) }
    fun shift(days: Long) {
        day = java.time.LocalDate.parse(day).plusDays(days).toString()
        closingOpen = false; error = null
    }

    BrandCard {
        Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
            Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
                Column(Modifier.weight(1f)) {
                    SectionHeader(L10n.t("Kasos suvestinė", "Cash-up", "Кассовая сводка"))
                    Text(if (day == today) L10n.t("šiandien", "today", "сегодня") else day, fontSize = 12.sp, color = Brand.colors.textSecondary)
                }
                Text("‹", fontSize = 22.sp, color = Brand.colors.textSecondary, modifier = Modifier.pressable { shift(-1) }.padding(horizontal = 14.dp, vertical = 4.dp))
                Text(
                    "›", fontSize = 22.sp,
                    color = if (day < today) Brand.colors.textSecondary else Brand.colors.textTertiary,
                    modifier = Modifier.pressable(enabled = day < today) { shift(1) }.padding(horizontal = 14.dp, vertical = 4.dp),
                )
            }
            Row(horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                StatBlock(L10n.t("Gauta", "Received", "Получено"), Fmt.money(cash.received), Modifier.weight(1f))
                StatBlock(L10n.t("Grąžinta", "Refunded", "Возвращено"), Fmt.money(cash.refunded), Modifier.weight(1f))
                StatBlock(L10n.t("Grynoji", "Net", "Итого"), Fmt.money(cash.net), Modifier.weight(1f))
            }
            if (cash.count == 0) {
                Text(L10n.t("Šią dieną mokėjimų nebuvo.", "No payments that day.", "В этот день оплат не было."), fontSize = 13.sp, color = Brand.colors.textTertiary)
            }
            PaymentMethod.entries.filter { cash.byMethod.containsKey(it) }.forEach { method ->
                Row(Modifier.fillMaxWidth()) {
                    Text(method.title, fontSize = 14.sp, color = Brand.colors.textPrimary, modifier = Modifier.weight(1f))
                    Text(Fmt.money(cash.byMethod[method] ?: 0), fontSize = 14.sp, fontWeight = FontWeight.SemiBold, color = Brand.colors.textPrimary)
                }
            }

            when {
                closing != null -> Column(verticalArrangement = Arrangement.spacedBy(2.dp)) {
                    Text(L10n.t("Kasa uždaryta", "Drawer closed", "Касса закрыта") + " · ${closing.closedBy}", fontSize = 13.sp, fontWeight = FontWeight.SemiBold, color = Brand.colors.textPrimary)
                    Text(
                        L10n.t("Suskaičiuota", "Counted", "Посчитано") + " ${Fmt.money(closing.counted)} · " + L10n.t("sistemoje", "system", "в системе") + " ${Fmt.money(closing.expected)} · " +
                            if (closing.difference == 0) L10n.t("sutampa", "matches", "совпадает") else (if (closing.difference > 0) "+" else "−") + Fmt.money(kotlin.math.abs(closing.difference)),
                        fontSize = 13.sp,
                        color = if (closing.difference == 0) Brand.colors.success else Brand.colors.accent,
                    )
                    if (closing.note.isNotEmpty()) Text(closing.note, fontSize = 13.sp, color = Brand.colors.textSecondary)
                }
                closingOpen -> Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                    Text(L10n.t("Grynųjų pagal sistemą", "Cash per the system", "Наличные по системе") + ": ${Fmt.money(expected)}", fontSize = 13.sp, color = Brand.colors.textSecondary)
                    BrandField(L10n.t("Suskaičiuota kasoje, €", "Counted in the drawer, €", "Посчитано в кассе, €"), countedText, keyboardType = KeyboardType.Decimal) {
                        countedText = it.filter { c -> c.isDigit() || c == ',' || c == '.' }
                    }
                    val counted = Fmt.parseMoney(countedText)
                    if (counted != null && counted != expected) {
                        Text(
                            (if (counted > expected) L10n.t("Perteklius", "Surplus", "Излишек") else L10n.t("Trūkumas", "Shortfall", "Недостача")) + " ${Fmt.money(kotlin.math.abs(counted - expected))}",
                            fontSize = 13.sp, fontWeight = FontWeight.SemiBold, color = Brand.colors.accent,
                        )
                    }
                    BrandField(L10n.t("Pastaba (privaloma, jei nesutampa)", "Note (required if different)", "Комментарий (обязателен при расхождении)"), note) { note = it }
                    error?.let { InlineErrorBanner(it) }
                    PrimaryButton(title = L10n.t("Uždaryti kasą", "Close the drawer", "Закрыть кассу"), enabled = counted != null) {
                        val block = store.closeCash(day, counted ?: -1, note)
                        if (block != null) error = block.message else { closingOpen = false; countedText = ""; note = "" }
                    }
                    SecondaryButton(L10n.t("Atšaukti", "Cancel", "Отмена")) { closingOpen = false }
                }
                state.can(Permission.PAYMENTS_CREATE) -> SecondaryButton(L10n.t("Uždaryti kasą", "Close the drawer", "Закрыть кассу")) { closingOpen = true; error = null }
            }
            Text(
                L10n.t(
                    "Dienos pabaigoje suskaičiuokite grynuosius ir uždarykite kasą: neatitikimas įrašomas į žurnalą ir praneša vadovui.",
                    "At closing, count the cash and close the drawer: a difference goes to the journal and notifies the manager.",
                    "В конце дня посчитайте наличные и закройте кассу: расхождение попадает в журнал и уведомляет руководителя.",
                ),
                fontSize = 12.sp,
                color = Brand.colors.textTertiary,
            )
        }
    }
}
