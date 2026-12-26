package com.rork.uniquedetailingopsandroid.ui.screens

import com.rork.uniquedetailingopsandroid.data.L10n
import com.rork.uniquedetailingopsandroid.data.isErased
import com.rork.uniquedetailingopsandroid.ui.components.ClientMessage
import com.rork.uniquedetailingopsandroid.ui.components.ContactActions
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
import androidx.compose.material.icons.filled.ContactPage
import androidx.compose.material.icons.filled.DirectionsCar
import androidx.compose.material.icons.filled.Delete
import androidx.compose.material.icons.filled.Inbox
import androidx.compose.material.icons.filled.MailOutline
import androidx.compose.material.icons.filled.Phone
import androidx.compose.material.icons.filled.Wallet
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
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
import com.rork.uniquedetailingopsandroid.data.Customer
import com.rork.uniquedetailingopsandroid.data.Fmt
import com.rork.uniquedetailingopsandroid.data.Lead
import com.rork.uniquedetailingopsandroid.data.LeadSource
import com.rork.uniquedetailingopsandroid.data.Permission
import com.rork.uniquedetailingopsandroid.data.StudioState
import com.rork.uniquedetailingopsandroid.data.Vehicle
import com.rork.uniquedetailingopsandroid.data.newId
import com.rork.uniquedetailingopsandroid.ui.components.BrandCard
import com.rork.uniquedetailingopsandroid.ui.components.BrandSheet
import com.rork.uniquedetailingopsandroid.ui.components.DetailScreen
import com.rork.uniquedetailingopsandroid.ui.components.EmptyState
import com.rork.uniquedetailingopsandroid.ui.components.InfoRow
import com.rork.uniquedetailingopsandroid.ui.components.PillOption
import com.rork.uniquedetailingopsandroid.ui.components.PrimaryButton
import com.rork.uniquedetailingopsandroid.ui.components.Screen
import com.rork.uniquedetailingopsandroid.ui.components.SecondaryButton
import com.rork.uniquedetailingopsandroid.ui.components.SectionHeader
import com.rork.uniquedetailingopsandroid.ui.components.AdaptiveGrid
import com.rork.uniquedetailingopsandroid.ui.components.Segmented
import com.rork.uniquedetailingopsandroid.ui.components.StatusBadge
import com.rork.uniquedetailingopsandroid.ui.theme.Brand

private enum class ClientSegment { CLIENTS, LEADS }

/**
 * Clients — a segment toggle over clients and incoming requests. A lead is
 * deliberately flat: one tap on «Book» turns it into a client plus an order.
 */
@Composable
fun ClientsScreen(
    store: AppStore,
    state: StudioState,
    onOpenClient: (String) -> Unit,
    onConvertLead: (String) -> Unit,
) {
    var segment by remember { mutableStateOf(ClientSegment.CLIENTS) }
    var query by remember { mutableStateOf("") }
    var isAddingLead by remember { mutableStateOf(false) }
    var isAddingClient by remember { mutableStateOf(false) }

    val needle = query.trim().lowercase()
    val listed = state.customers.filter { !it.isErased }
    val clients = listed
        .filter {
            needle.isEmpty() || it.fullName.lowercase().contains(needle) ||
                it.phone.lowercase().contains(needle)
        }
        .sortedBy { it.fullName }
    val leads = store.openLeads().filter {
        needle.isEmpty() || it.fullName.lowercase().contains(needle) ||
            it.phone.lowercase().contains(needle)
    }

    Screen(
        title = L10n.t("Klientai", "Clients", "Клиенты"),
        wide = true,
        // The action bar belongs to the segment that can use it — a button that
        // responds to touch and goes nowhere is the worst failure in the app.
        actionBar = if (state.can(Permission.CLIENTS_CREATE)) {
            {
                if (segment == ClientSegment.LEADS) {
                    PrimaryButton(title = L10n.t("Nauja užklausa", "New lead", "Новая заявка"), icon = Icons.Filled.Add) {
                        isAddingLead = true
                    }
                } else {
                    PrimaryButton(title = L10n.t("Naujas klientas", "New client", "Новый клиент"), icon = Icons.Filled.Add) {
                        isAddingClient = true
                    }
                }
            }
        } else {
            null
        },
    ) {
        Segmented(
            options = listOf(
                PillOption(ClientSegment.CLIENTS, L10n.t("Klientai · ${listed.size}", "Clients · ${listed.size}", "Клиенты · ${listed.size}")),
                PillOption(ClientSegment.LEADS, L10n.t("Užklausos · ${store.openLeads().size}", "Leads · ${store.openLeads().size}", "Заявки · ${store.openLeads().size}")),
            ),
            selection = segment,
        ) { segment = it }

        BrandField(
            label = L10n.t("Paieška", "Search", "Поиск"),
            value = query,
            placeholder = L10n.t("Vardas arba telefonas", "Name or phone", "Имя или телефон"),
        ) { query = it }

        if (segment == ClientSegment.CLIENTS) {
            if (needle.isEmpty()) com.rork.uniquedetailingopsandroid.ui.components.WinBackCard(store, state)
            if (clients.isEmpty()) {
                BrandCard {
                    EmptyState(
                        icon = Icons.Filled.ContactPage,
                        title = L10n.t("Klientų nėra", "No clients", "Клиентов нет"),
                        message = L10n.t("Klientas atsiranda čia, kai tik sukuriate jam rezervaciją.", "A client appears here as soon as you create a booking for them.", "Клиент появляется здесь, как только вы создадите для него запись."),
                    )
                }
            } else {
                AdaptiveGrid(clients) { customer ->
                    ClientRow(store, customer) { onOpenClient(customer.id) }
                }
            }
        } else {
            if (leads.isEmpty()) {
                BrandCard {
                    EmptyState(
                        icon = Icons.Filled.Inbox,
                        title = L10n.t("Užklausų nėra", "No leads", "Заявок нет"),
                        message = L10n.t("Naujos užklausos atsiras čia. Vienu mygtuku užklausa tampa rezervacija.", "New enquiries appear here. One button turns a lead into a booking.", "Новые обращения появятся здесь. Одна кнопка превращает заявку в запись."),
                    )
                }
            } else {
                AdaptiveGrid(leads) { lead ->
                    LeadCard(store, state, lead, onConvertLead)
                }
            }
        }
    }

    if (isAddingLead) {
        AddLeadSheet(store, state) { isAddingLead = false }
    }
    if (isAddingClient) {
        EditClientSheet(store, state, null, onCreated = onOpenClient) { isAddingClient = false }
    }
}

@Composable
private fun ClientRow(store: AppStore, customer: Customer, onClick: () -> Unit) {
    val balance = store.clientBalance(customer.id)
    val cars = store.vehiclesFor(customer.id)

    BrandCard(onClick = onClick) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Box(
                Modifier
                    .size(44.dp)
                    .clip(CircleShape)
                    .background(Brand.colors.surfaceElevated),
                contentAlignment = Alignment.Center,
            ) {
                Text(
                    text = customer.initials,
                    fontSize = 14.sp,
                    fontWeight = FontWeight.Bold,
                    color = Brand.colors.textPrimary,
                )
            }
            Spacer(Modifier.width(12.dp))
            Column(Modifier.weight(1f)) {
                Text(
                    text = customer.fullName,
                    fontSize = 15.sp,
                    fontWeight = FontWeight.SemiBold,
                    color = Brand.colors.textPrimary,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                )
                Text(
                    text = customer.phone +
                        if (cars.isNotEmpty()) " · ${cars.joinToString(", ") { it.model }}" else "",
                    fontSize = 12.sp,
                    color = Brand.colors.textSecondary,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                )
            }
            if (balance > 0) {
                Spacer(Modifier.width(8.dp))
                Text(
                    text = Fmt.money(balance),
                    fontSize = 12.sp,
                    fontWeight = FontWeight.SemiBold,
                    color = Brand.colors.accent,
                    modifier = Modifier
                        .clip(CircleShape)
                        .background(Brand.colors.accent.copy(alpha = 0.12f))
                        .padding(horizontal = 8.dp, vertical = 4.dp),
                )
            }
        }
    }
}

@Composable
private fun LeadCard(
    store: AppStore,
    state: StudioState,
    lead: Lead,
    onConvert: (String) -> Unit,
) {
    BrandCard {
        Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
            Row(verticalAlignment = Alignment.Top) {
                Column(Modifier.weight(1f)) {
                    Text(
                        text = lead.fullName,
                        fontSize = 15.sp,
                        fontWeight = FontWeight.SemiBold,
                        color = Brand.colors.textPrimary,
                        maxLines = 1,
                        overflow = TextOverflow.Ellipsis,
                    )
                    Text(
                        text = lead.phone +
                            if (lead.vehicleModel.isNotEmpty()) " · ${lead.vehicleModel}" else "",
                        fontSize = 12.sp,
                        color = Brand.colors.textSecondary,
                        maxLines = 1,
                        overflow = TextOverflow.Ellipsis,
                    )
                }
                Spacer(Modifier.width(8.dp))
                Text(
                    text = lead.source.title,
                    fontSize = 11.sp,
                    fontWeight = FontWeight.SemiBold,
                    color = Brand.colors.textSecondary,
                    modifier = Modifier
                        .clip(CircleShape)
                        .background(Brand.colors.surfaceElevated)
                        .padding(horizontal = 8.dp, vertical = 4.dp),
                )
            }

            if (lead.serviceName.isNotEmpty()) {
                Text(text = lead.serviceName, fontSize = 13.sp, color = Brand.colors.textSecondary)
            }
            if (lead.note.isNotEmpty()) {
                Text(text = lead.note, fontSize = 12.sp, color = Brand.colors.textTertiary)
            }
            lead.callbackAt?.let {
                Text(
                    text = L10n.t("Perskambinti ${Fmt.historyDate(it)}", "Call back ${Fmt.historyDate(it)}", "Перезвонить ${Fmt.historyDate(it)}"),
                    fontSize = 12.sp,
                    fontWeight = FontWeight.SemiBold,
                    color = Brand.colors.accent,
                )
            }

            Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                if (state.can(Permission.ORDERS_CREATE)) {
                    SecondaryButton(
                        title = L10n.t("Registruoti", "Book", "Записать"),
                        icon = Icons.Filled.Add,
                        modifier = Modifier.weight(1f),
                    ) { onConvert(lead.id) }
                }
                SecondaryButton(
                    title = L10n.t("Pašalinti", "Delete", "Удалить"),
                    icon = Icons.Filled.Delete,
                    tint = Brand.colors.accent,
                ) { store.deleteLead(lead.id) }
            }
        }
    }
}

/* -------------------------------------------------------------------------- */
/* Client detail                                                              */
/* -------------------------------------------------------------------------- */

@Composable
fun ClientDetailScreen(
    store: AppStore,
    state: StudioState,
    customerID: String,
    onBack: () -> Unit,
    onOpenJob: (String) -> Unit,
) {
    val customer = state.customers.firstOrNull { it.id == customerID }
    var isAddingVehicle by remember { mutableStateOf(false) }
    var isEditing by remember { mutableStateOf(false) }

    if (customer == null) {
        DetailScreen(title = L10n.t("Klientas", "Client", "Клиент"), onBack = onBack) {
            BrandCard {
                EmptyState(
                    icon = Icons.Filled.ContactPage,
                    title = L10n.t("Klientas nerastas", "Client not found", "Клиент не найден"),
                    message = L10n.t("Galbūt jis buvo pašalintas.", "It may have been deleted.", "Возможно, он был удалён."),
                )
            }
        }
        return
    }

    val cars = store.vehiclesFor(customer.id)
    val jobs = store.jobsForCustomer(customer.id)
    val balance = store.clientBalance(customer.id)

    DetailScreen(title = customer.fullName, subtitle = customer.phone, onBack = onBack) {
        BrandCard {
            Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
                Row(verticalAlignment = Alignment.CenterVertically) {
                    Box(
                        Modifier
                            .size(56.dp)
                            .clip(CircleShape)
                            .background(Brand.colors.surfaceElevated),
                        contentAlignment = Alignment.Center,
                    ) {
                        Text(
                            text = customer.initials,
                            fontSize = 18.sp,
                            fontWeight = FontWeight.Bold,
                            color = Brand.colors.textPrimary,
                        )
                    }
                    Spacer(Modifier.width(12.dp))
                    Column(Modifier.weight(1f)) {
                        Text(
                            text = customer.fullName,
                            fontSize = 19.sp,
                            fontWeight = FontWeight.Bold,
                            color = Brand.colors.textPrimary,
                            maxLines = 1,
                            overflow = TextOverflow.Ellipsis,
                        )
                        Text(
                            text = L10n.t("Klientas nuo ${Fmt.longDate(customer.createdAt)}", "Client since ${Fmt.longDate(customer.createdAt)}", "Клиент с ${Fmt.longDate(customer.createdAt)}"),
                            fontSize = 13.sp,
                            color = Brand.colors.textSecondary,
                        )
                    }
                }

                Box(Modifier.fillMaxWidth().height(1.dp).background(Brand.colors.divider))

                InfoRow(Icons.Filled.Phone, L10n.t("Telefonas", "Phone", "Телефон"), customer.phone)
                if (customer.email.isNotEmpty()) {
                    InfoRow(Icons.Filled.MailOutline, L10n.t("El. paštas", "Email", "Почта"), customer.email)
                }
                InfoRow(
                    Icons.Filled.Wallet, L10n.t("Skola", "Debt", "Долг"), Fmt.money(balance),
                    if (balance > 0) Brand.colors.accent else Brand.colors.success,
                )
                ContactActions(
                    name = customer.fullName,
                    phone = customer.phone,
                    studio = state.studioProfile.name,
                    vehicle = state.vehicles.firstOrNull { it.customerID == customer.id }?.model ?: "",
                    suggested = listOf(ClientMessage.BLANK, ClientMessage.REMINDER, ClientMessage.CAR_READY),
                )

                if (customer.note.isNotEmpty()) {
                    Text(text = customer.note, fontSize = 13.sp, color = Brand.colors.textSecondary)
                }

                if (state.can(Permission.CLIENTS_UPDATE)) {
                    SecondaryButton(
                        title = L10n.t("Redaguoti duomenis", "Edit details", "Изменить данные"),
                        modifier = Modifier.fillMaxWidth(),
                    ) { isEditing = true }
                }
            }
        }

        com.rork.uniquedetailingopsandroid.ui.components.ClientValueCard(state, jobs)

        BrandCard {
            Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
                SectionHeader(L10n.t("Automobiliai", "Cars", "Автомобили"), cars.size.toString())
                if (cars.isEmpty()) {
                    Text(
                        text = L10n.t("Automobiliai atsiras čia po pirmos rezervacijos.", "Cars appear here after the first booking.", "Машины появятся здесь после первой записи."),
                        fontSize = 13.sp,
                        color = Brand.colors.textSecondary,
                    )
                } else {
                    cars.forEach { car ->
                        Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
                            androidx.compose.material3.Icon(
                                Icons.Filled.DirectionsCar,
                                contentDescription = null,
                                tint = Brand.colors.textTertiary,
                                modifier = Modifier.size(18.dp),
                            )
                            Spacer(Modifier.width(12.dp))
                            Column(Modifier.weight(1f)) {
                                Text(
                                    text = car.displayTitle,
                                    fontSize = 14.sp,
                                    fontWeight = FontWeight.SemiBold,
                                    color = Brand.colors.textPrimary,
                                    maxLines = 1,
                                    overflow = TextOverflow.Ellipsis,
                                )
                                Text(
                                    text = car.plate + if (car.color.isNotEmpty()) " · ${car.color}" else "",
                                    fontSize = 12.sp,
                                    color = Brand.colors.textSecondary,
                                )
                            }
                            Text(
                                text = L10n.t("Užsak.: ${store.jobsForVehicle(car.id).size}", "${store.jobsForVehicle(car.id).size} orders", "${store.jobsForVehicle(car.id).size} заказ."),
                                fontSize = 12.sp,
                                color = Brand.colors.textSecondary,
                            )
                        }
                    }
                }
                if (state.can(Permission.CLIENTS_UPDATE)) {
                    SecondaryButton(
                        title = L10n.t("Pridėti automobilį", "Add car", "Добавить автомобиль"),
                        icon = Icons.Filled.Add,
                        modifier = Modifier.fillMaxWidth(),
                    ) { isAddingVehicle = true }
                }
            }
        }

        BrandCard {
            Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
                SectionHeader(L10n.t("Užsakymų istorija", "Order history", "История заказов"), jobs.size.toString())
                if (jobs.isEmpty()) {
                    Text(
                        text = L10n.t("Užsakymų dar nebuvo.", "No orders yet.", "Заказов пока не было."),
                        fontSize = 13.sp,
                        color = Brand.colors.textSecondary,
                    )
                } else {
                    jobs.forEach { job ->
                        Row(
                            Modifier
                                .fillMaxWidth()
                                .clip(androidx.compose.foundation.shape.RoundedCornerShape(10.dp))
                                .let {
                                    it.then(
                                        Modifier.padding(vertical = 2.dp),
                                    )
                                },
                            verticalAlignment = Alignment.CenterVertically,
                        ) {
                            Column(
                                Modifier
                                    .weight(1f)
                                    .clip(androidx.compose.foundation.shape.RoundedCornerShape(8.dp)),
                            ) {
                                Text(
                                    text = job.service,
                                    fontSize = 14.sp,
                                    fontWeight = FontWeight.SemiBold,
                                    color = Brand.colors.textPrimary,
                                    maxLines = 1,
                                    overflow = TextOverflow.Ellipsis,
                                )
                                Text(
                                    text = "${job.vehicle} · ${Fmt.longDate(job.start)}",
                                    fontSize = 12.sp,
                                    color = Brand.colors.textSecondary,
                                    maxLines = 1,
                                    overflow = TextOverflow.Ellipsis,
                                )
                            }
                            StatusBadge(job.status, compact = true)
                            Spacer(Modifier.width(8.dp))
                            if (state.role.canSeeMoney) {
                                Text(
                                    text = Fmt.money(job.total),
                                    fontSize = 13.sp,
                                    fontWeight = FontWeight.SemiBold,
                                    color = Brand.colors.textPrimary,
                                )
                            }
                        }
                        SecondaryButton(
                            title = L10n.t("Atidaryti užsakymą", "Open order", "Открыть заказ"),
                            modifier = Modifier.fillMaxWidth(),
                        ) { onOpenJob(job.id) }
                    }
                }
            }
        }
    }

    if (isAddingVehicle) {
        AddVehicleSheet(store, customer.id) { isAddingVehicle = false }
    }
    if (isEditing) {
        EditClientSheet(store, state, customer) { isEditing = false }
    }
}

/* -------------------------------------------------------------------------- */
/* Sheets                                                                     */
/* -------------------------------------------------------------------------- */

@Composable
private fun AddLeadSheet(store: AppStore, state: StudioState, onDismiss: () -> Unit) {
    var fullName by remember { mutableStateOf("") }
    var phone by remember { mutableStateOf("") }
    var vehicleModel by remember { mutableStateOf("") }
    var serviceName by remember { mutableStateOf("") }
    var source by remember { mutableStateOf(LeadSource.PHONE) }
    var note by remember { mutableStateOf("") }

    BrandSheet(title = L10n.t("Nauja užklausa", "New lead", "Новая заявка"), onDismiss = onDismiss) {
        BrandField(L10n.t("Vardas", "Name", "Имя"), fullName, placeholder = L10n.t("Jonas Petraitis", "Jonas Petraitis", "Виктор Селезнёв")) { fullName = it }
        BrandField(L10n.t("Telefonas", "Phone", "Телефон"), phone, placeholder = "+370 600 00000", keyboardType = KeyboardType.Phone) {
            phone = it
        }
        BrandField(L10n.t("Automobilis", "Car", "Автомобиль"), vehicleModel, placeholder = "Range Rover Sport") {
            vehicleModel = it
        }

        Text(
            text = L10n.t("DOMINA PASLAUGA", "INTERESTED IN", "ИНТЕРЕСУЕТ УСЛУГА"),
            fontSize = 12.sp,
            fontWeight = FontWeight.SemiBold,
            color = Brand.colors.textSecondary,
        )
        ChoiceRow(
            options = state.services.map { it.name to it.name },
            selection = serviceName,
        ) { serviceName = it }

        Text(
            text = L10n.t("IŠ KUR SUŽINOJO", "SOURCE", "ОТКУДА УЗНАЛ"),
            fontSize = 12.sp,
            fontWeight = FontWeight.SemiBold,
            color = Brand.colors.textSecondary,
        )
        ChoiceRow(
            options = LeadSource.entries.map { it to it.title },
            selection = source,
        ) { source = it }

        BrandField(L10n.t("Komentaras", "Note", "Комментарий"), note, minLines = 2) { note = it }

        PrimaryButton(
            title = L10n.t("Išsaugoti užklausą", "Save lead", "Сохранить заявку"),
            enabled = fullName.isNotBlank() && phone.isNotBlank(),
        ) {
            store.addLead(
                Lead(
                    fullName = fullName.trim(),
                    phone = phone.trim(),
                    vehicleModel = vehicleModel.trim(),
                    serviceName = serviceName,
                    source = source,
                    note = note.trim(),
                ),
            )
            onDismiss()
        }
    }
}

@Composable
private fun AddVehicleSheet(store: AppStore, customerID: String, onDismiss: () -> Unit) {
    var model by remember { mutableStateOf("") }
    var plate by remember { mutableStateOf("") }
    var year by remember { mutableStateOf("") }
    var color by remember { mutableStateOf("") }

    BrandSheet(title = L10n.t("Naujas automobilis", "New car", "Новый автомобиль"), onDismiss = onDismiss) {
        BrandField(L10n.t("Markė ir modelis", "Make and model", "Марка и модель"), model, placeholder = "BMW X5") { model = it }
        BrandField(L10n.t("Valst. numeris", "Plate", "Госномер"), plate, placeholder = L10n.t("ABC 123", "ABC 123", "А123ВС78")) { plate = it }
        BrandField(L10n.t("Metai", "Year", "Год"), year, placeholder = "2021", keyboardType = KeyboardType.Number) { year = it }
        BrandField(L10n.t("Spalva", "Colour", "Цвет"), color, placeholder = L10n.t("Juoda", "Black", "Чёрный")) { color = it }

        PrimaryButton(title = L10n.t("Pridėti", "Add", "Добавить"), enabled = model.isNotBlank()) {
            store.addVehicle(
                Vehicle(
                    id = newId(),
                    customerID = customerID,
                    model = model.trim(),
                    plate = plate.trim().uppercase(),
                    year = year.trim(),
                    color = color.trim(),
                ),
            )
            onDismiss()
        }
    }
}

/** Create (customer == null) or edit a client, with validation and a duplicate-phone check. */
@Composable
private fun EditClientSheet(
    store: AppStore,
    state: StudioState,
    customer: Customer?,
    onCreated: (String) -> Unit = {},
    onDismiss: () -> Unit,
) {
    var fullName by remember { mutableStateOf(customer?.fullName ?: "") }
    var phone by remember { mutableStateOf(customer?.phone ?: "") }
    var email by remember { mutableStateOf(customer?.email ?: "") }
    var note by remember { mutableStateOf(customer?.note ?: "") }
    var tried by remember { mutableStateOf(false) }

    val normalized = Fmt.normalizePhone(phone.trim())
    val duplicate = state.customers.firstOrNull { it.id != customer?.id && normalized.isNotEmpty() && it.phone == normalized }
    val error = when {
        fullName.trim().length < 2 -> L10n.t("Įveskite vardą ir pavardę.", "Enter the full name.", "Введите имя и фамилию.")
        normalized.count { it.isDigit() } < 8 -> L10n.t("Įveskite telefono numerį.", "Enter a phone number.", "Введите номер телефона.")
        duplicate != null -> L10n.t("Šis numeris jau priklauso klientui ${duplicate.fullName}.", "This number already belongs to ${duplicate.fullName}.", "Этот номер уже у клиента ${duplicate.fullName}.")
        email.isNotBlank() && !Regex("^[^\\s@]+@[^\\s@]+\\.[^\\s@]+$").matches(email.trim()) -> L10n.t("Neteisingas el. pašto adresas.", "Invalid email address.", "Неверный адрес почты.")
        else -> null
    }

    BrandSheet(
        title = if (customer == null) L10n.t("Naujas klientas", "New client", "Новый клиент") else L10n.t("Kliento duomenys", "Client data", "Данные клиента"),
        onDismiss = onDismiss,
    ) {
        BrandField(L10n.t("Vardas, pavardė *", "Full name *", "Имя, фамилия *"), fullName) { fullName = it }
        BrandField(L10n.t("Telefonas *", "Phone *", "Телефон *"), phone, keyboardType = KeyboardType.Phone) { phone = it }
        BrandField(L10n.t("El. paštas", "Email", "Почта"), email, keyboardType = KeyboardType.Email) { email = it }
        BrandField(L10n.t("Pastaba", "Note", "Заметка"), note, minLines = 3) { note = it }

        if (tried && error != null) {
            Text(error, fontSize = 13.sp, color = Brand.colors.accent)
        }

        PrimaryButton(title = if (customer == null) L10n.t("Sukurti klientą", "Create client", "Создать клиента") else L10n.t("Išsaugoti", "Save", "Сохранить")) {
            tried = true
            if (error != null) return@PrimaryButton
            val fields = Customer(
                id = customer?.id ?: newId(),
                fullName = fullName.trim(),
                phone = normalized,
                email = email.trim(),
                note = note.trim(),
                createdAt = customer?.createdAt ?: System.currentTimeMillis(),
            )
            if (customer != null) {
                store.updateCustomer(fields)
                onDismiss()
            } else {
                store.addCustomer(fields)
                onDismiss()
                onCreated(fields.id)
            }
        }
    }
}
