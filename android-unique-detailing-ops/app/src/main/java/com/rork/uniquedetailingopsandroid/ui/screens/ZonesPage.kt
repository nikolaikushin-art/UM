package com.rork.uniquedetailingopsandroid.ui.screens

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Add
import androidx.compose.material.icons.filled.Delete
import androidx.compose.material.icons.filled.Edit
import androidx.compose.material.icons.filled.KeyboardArrowDown
import androidx.compose.material.icons.filled.KeyboardArrowUp
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateMapOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.rork.uniquedetailingopsandroid.data.AppStore
import com.rork.uniquedetailingopsandroid.data.Bay
import com.rork.uniquedetailingopsandroid.data.DeleteCheck
import com.rork.uniquedetailingopsandroid.data.L10n
import com.rork.uniquedetailingopsandroid.data.Permission
import com.rork.uniquedetailingopsandroid.data.StructureError
import com.rork.uniquedetailingopsandroid.data.StudioState
import com.rork.uniquedetailingopsandroid.data.Zone
import com.rork.uniquedetailingopsandroid.data.Zones
import com.rork.uniquedetailingopsandroid.ui.components.BrandCard
import com.rork.uniquedetailingopsandroid.ui.components.DetailScreen
import com.rork.uniquedetailingopsandroid.ui.components.FilterPills
import com.rork.uniquedetailingopsandroid.ui.components.PillOption
import com.rork.uniquedetailingopsandroid.ui.components.PrimaryButton
import com.rork.uniquedetailingopsandroid.ui.components.SecondaryButton
import com.rork.uniquedetailingopsandroid.ui.components.pressable
import com.rork.uniquedetailingopsandroid.ui.theme.Brand
import com.rork.uniquedetailingopsandroid.ui.theme.Metrics

/*
 * Studio → Zones and bays: the administrator's editor for Zona → Boksas.
 * Booking forms, the calendar, filters, labels and Senis all read from what is
 * configured here. Same safeguards as web and iOS: validated names, no delete
 * while unfinished orders use a bay, archive instead of delete when history
 * uses it, and every delete asks for confirmation first.
 */

private fun errorText(error: StructureError): String = when (error) {
    StructureError.EMPTY -> L10n.t("Įveskite pavadinimą.", "Enter a name.", "Введите название.")
    StructureError.TOO_LONG -> L10n.t("Pavadinimas per ilgas (iki 40 simbolių).", "Name is too long (40 characters max).", "Слишком длинное название (до 40 символов).")
    StructureError.DUPLICATE -> L10n.t("Toks pavadinimas jau yra.", "That name already exists.", "Такое название уже есть.")
}

private fun blockedText(what: String, count: Int) = L10n.t(
    "$what: yra nebaigtų užsakymų ($count). Pirmiausia juos perkelkite į kitą boksą arba užbaikite.",
    "$what: $count unfinished order(s). Move them to another bay or finish them first.",
    "$what: есть незавершённые заказы ($count). Сначала перенесите их в другой бокс или завершите.",
)

@OptIn(ExperimentalLayoutApi::class)
@Composable
internal fun ZonesPage(store: AppStore, state: StudioState, onBack: () -> Unit) {
    val canEdit = state.can(Permission.STRUCTURE_MANAGE)
    val zones = Zones.visibleZones(state.zones)
    val totalBays = zones.sumOf { Zones.zoneBays(state.bays, it.id, true).size }
    var newZone by remember { mutableStateOf("") }
    var newZoneError by remember { mutableStateOf<StructureError?>(null) }
    var renaming by remember { mutableStateOf<String?>(null) }
    var renameText by remember { mutableStateOf("") }
    var renameError by remember { mutableStateOf<StructureError?>(null) }
    var confirm by remember { mutableStateOf<String?>(null) }
    var notice by remember { mutableStateOf<Pair<Boolean, String>?>(null) }
    var moving by remember { mutableStateOf<String?>(null) }
    val counts = remember { mutableStateMapOf<String, String>() }
    val collapsed = remember { mutableStateMapOf<String, Boolean>() }

    fun startRename(id: String, name: String) { renaming = id; renameText = name; renameError = null }

    fun deleteResult(check: DeleteCheck, name: String) {
        notice = when (check) {
            is DeleteCheck.Blocked -> false to blockedText(name, check.activeJobs)
            is DeleteCheck.Allowed -> true to if (check.archive) {
                L10n.t("„$name“ archyvuota: senų užsakymų istorija išsaugota.", "“$name” archived: past orders keep their history.", "«$name» в архиве: история прошлых заказов сохранена.")
            } else {
                L10n.t("„$name“ pašalinta.", "“$name” deleted.", "«$name» удалено.")
            }
        }
        confirm = null
    }

    DetailScreen(
        title = L10n.t("Zonos ir boksai", "Zones and bays", "Зоны и боксы"),
        subtitle = L10n.t("Zonų: ${zones.size} · boksų: $totalBays", "${zones.size} zones · $totalBays bays", "Зон: ${zones.size} · боксов: $totalBays"),
        onBack = onBack,
    ) {
        Text(
            L10n.t(
                "Zona → Boksas. Pakeitimai iš karto matomi rezervacijose, kalendoriuje, filtruose ir visuose įrenginiuose.",
                "Zone → Bay. Changes appear at once in bookings, the calendar, filters and on every device.",
                "Зона → Бокс. Изменения сразу видны в записях, календаре, фильтрах и на всех устройствах.",
            ),
            fontSize = 13.sp,
            color = Brand.colors.textSecondary,
        )
        if (!canEdit) {
            Text(L10n.t("Keisti gali tik vadovas.", "Only a manager can change this.", "Изменять может только руководитель."), fontSize = 13.sp, color = Brand.colors.accent)
        }
        notice?.let { (ok, text) ->
            Text(
                text,
                fontSize = 13.sp,
                color = if (ok) Brand.colors.success else Brand.colors.accent,
                modifier = Modifier.fillMaxWidth().pressable { notice = null },
            )
        }

        if (canEdit) {
            BrandCard {
                Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                    BrandField(
                        label = L10n.t("Nauja zona", "New zone", "Новая зона"),
                        value = newZone,
                        placeholder = L10n.t("pvz. Poliravimas", "e.g. Polishing", "напр. Полировка"),
                        hint = newZoneError?.let { errorText(it) },
                    ) { newZone = it; newZoneError = null }
                    PrimaryButton(title = L10n.t("Pridėti zoną", "Add zone", "Добавить зону"), icon = Icons.Filled.Add) {
                        val error = store.addZone(newZone)
                        if (error != null) newZoneError = error else {
                            notice = true to L10n.t("Zona „${newZone.trim()}“ pridėta.", "Zone “${newZone.trim()}” added.", "Зона «${newZone.trim()}» добавлена.")
                            newZone = ""
                        }
                    }
                }
            }
        }

        zones.forEachIndexed { zoneIndex, zone ->
            val bays = Zones.zoneBays(state.bays, zone.id, true)
            val open = collapsed[zone.id] != true
            BrandCard {
                Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                    if (renaming == zone.id) {
                        RenameRow(renameText, renameError, { renameText = it; renameError = null }, onCancel = { renaming = null }) {
                            val error = store.renameZone(zone.id, renameText)
                            if (error != null) renameError = error else renaming = null
                        }
                    } else {
                        Row(
                            verticalAlignment = Alignment.CenterVertically,
                            modifier = Modifier.fillMaxWidth().pressable { collapsed[zone.id] = open },
                        ) {
                            Icon(
                                if (open) Icons.Filled.KeyboardArrowDown else Icons.Filled.KeyboardArrowUp,
                                contentDescription = null,
                                tint = Brand.colors.textSecondary,
                            )
                            Column(Modifier.weight(1f).padding(start = 6.dp)) {
                                Text(Zones.zoneTitle(zone.name), fontSize = 16.sp, fontWeight = FontWeight.Bold, color = if (zone.active) Brand.colors.textPrimary else Brand.colors.textTertiary, maxLines = 1, overflow = TextOverflow.Ellipsis)
                                Text(
                                    L10n.t("Boksų: ${bays.size} (aktyvių ${bays.count { it.active }})", "${bays.size} bays (${bays.count { it.active }} active)", "Боксов: ${bays.size} (активных ${bays.count { it.active }})"),
                                    fontSize = 12.sp,
                                    color = Brand.colors.textSecondary,
                                )
                            }
                        }
                        if (canEdit) {
                            FlowRow(horizontalArrangement = Arrangement.spacedBy(6.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
                                ActiveChip(zone.active, bay = false) { store.setZoneActive(zone.id, it) }
                                SmallIcon(Icons.Filled.KeyboardArrowUp, L10n.t("Aukštyn", "Up", "Вверх"), enabled = zoneIndex > 0) { store.moveZone(zone.id, -1) }
                                SmallIcon(Icons.Filled.KeyboardArrowDown, L10n.t("Žemyn", "Down", "Вниз"), enabled = zoneIndex < zones.lastIndex) { store.moveZone(zone.id, 1) }
                                SmallIcon(Icons.Filled.Edit, L10n.t("Pervadinti zoną", "Rename zone", "Переименовать зону")) { startRename(zone.id, zone.name) }
                                SmallIcon(Icons.Filled.Delete, L10n.t("Pašalinti zoną", "Delete zone", "Удалить зону"), danger = true) { confirm = zone.id }
                            }
                        }
                    }
                    if (confirm == zone.id) {
                        ConfirmBox(L10n.t("Pašalinti zoną „${zone.name}“ ir visus jos boksus?", "Delete zone “${zone.name}” and all its bays?", "Удалить зону «${zone.name}» и все её боксы?"), onCancel = { confirm = null }) {
                            deleteResult(store.deleteZone(zone.id), zone.name)
                        }
                    }

                    if (open) {
                        if (bays.isEmpty()) {
                            Text(L10n.t("Boksų nėra.", "No bays.", "Боксов нет."), fontSize = 13.sp, color = Brand.colors.textTertiary)
                        }
                        bays.forEachIndexed { index, bay ->
                            BayRow(
                                store, state, zone, bay, index, bays.size, zones, canEdit,
                                renaming = renaming == bay.id,
                                renameText = renameText,
                                renameError = renameError,
                                onRenameText = { renameText = it; renameError = null },
                                onStartRename = { startRename(bay.id, bay.name) },
                                onCancelRename = { renaming = null },
                                onSaveRename = {
                                    val error = store.renameBay(bay.id, renameText)
                                    if (error != null) renameError = error else renaming = null
                                },
                                moving = moving == bay.id,
                                onToggleMove = { moving = if (moving == bay.id) null else bay.id },
                                onMove = { target ->
                                    val error = store.moveBayToZone(bay.id, target.id)
                                    notice = if (error != null) {
                                        false to L10n.t("${target.name}: jau yra „${bay.name}“. Pirmiausia pervadinkite.", "${target.name} already has “${bay.name}”. Rename it first.", "В зоне «${target.name}» уже есть «${bay.name}». Сначала переименуйте.")
                                    } else {
                                        true to L10n.t("${bay.name} perkeltas į „${target.name}“ kartu su rezervacijomis.", "${bay.name} moved to “${target.name}” with its bookings.", "${bay.name} перенесён в «${target.name}» вместе с записями.")
                                    }
                                    moving = null
                                },
                                confirming = confirm == bay.id,
                                onAskDelete = { confirm = bay.id },
                                onCancelDelete = { confirm = null },
                                onDelete = { deleteResult(store.deleteBay(bay.id), bay.name) },
                            )
                        }
                        if (canEdit) {
                            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                                BrandField(
                                    label = L10n.t("Kiek", "How many", "Сколько"),
                                    value = counts[zone.id] ?: "1",
                                    keyboardType = KeyboardType.Number,
                                    modifier = Modifier.width(96.dp),
                                ) { counts[zone.id] = it.filter(Char::isDigit).take(3) }
                                SecondaryButton(title = L10n.t("Pridėti boksų", "Add bays", "Добавить боксы"), icon = Icons.Filled.Add, modifier = Modifier.weight(1f)) {
                                    val count = counts[zone.id]?.toIntOrNull() ?: 1
                                    if (count < 1) {
                                        notice = false to L10n.t("Įveskite boksų skaičių (1 ar daugiau).", "Enter how many bays (1 or more).", "Укажите число боксов (1 и больше).")
                                    } else {
                                        val added = store.addBays(zone.id, count)
                                        notice = true to L10n.t("${zone.name}: pridėta boksų $added.", "${zone.name}: $added bay(s) added.", "${zone.name}: добавлено боксов $added.")
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}

@OptIn(ExperimentalLayoutApi::class)
@Composable
private fun BayRow(
    store: AppStore,
    state: StudioState,
    zone: Zone,
    bay: Bay,
    index: Int,
    count: Int,
    zones: List<Zone>,
    canEdit: Boolean,
    renaming: Boolean,
    renameText: String,
    renameError: StructureError?,
    onRenameText: (String) -> Unit,
    onStartRename: () -> Unit,
    onCancelRename: () -> Unit,
    onSaveRename: () -> Unit,
    moving: Boolean,
    onToggleMove: () -> Unit,
    onMove: (Zone) -> Unit,
    confirming: Boolean,
    onAskDelete: () -> Unit,
    onCancelDelete: () -> Unit,
    onDelete: () -> Unit,
) {
    val active = Zones.activeJobsInBay(state.jobs, bay.id)
    Column(
        Modifier.fillMaxWidth().padding(top = 6.dp),
        verticalArrangement = Arrangement.spacedBy(6.dp),
    ) {
        if (renaming) {
            RenameRow(renameText, renameError, onRenameText, onCancel = onCancelRename, onSave = onSaveRename)
        } else {
            Text(Zones.bayTitle(bay.name), fontSize = 14.sp, fontWeight = FontWeight.SemiBold, color = if (bay.active) Brand.colors.textPrimary else Brand.colors.textTertiary)
            Text(
                if (active > 0) L10n.t("Nebaigtų užsakymų: $active", "Unfinished orders: $active", "Незавершённых заказов: $active") else L10n.t("Laisvas", "Free", "Свободен"),
                fontSize = 11.sp,
                color = Brand.colors.textTertiary,
            )
            if (canEdit) {
                FlowRow(horizontalArrangement = Arrangement.spacedBy(6.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
                    ActiveChip(bay.active, bay = true) { store.setBayActive(bay.id, it) }
                    SmallIcon(Icons.Filled.KeyboardArrowUp, L10n.t("Aukštyn", "Up", "Вверх"), enabled = index > 0) { store.moveBay(bay.id, -1) }
                    SmallIcon(Icons.Filled.KeyboardArrowDown, L10n.t("Žemyn", "Down", "Вниз"), enabled = index < count - 1) { store.moveBay(bay.id, 1) }
                    SmallIcon(Icons.Filled.Edit, L10n.t("Pervadinti", "Rename", "Переименовать"), onClick = onStartRename)
                    if (zones.size > 1) {
                        Chip(L10n.t("Perkelti", "Move", "Перенести"), onClick = onToggleMove)
                    }
                    SmallIcon(Icons.Filled.Delete, L10n.t("Pašalinti boksą", "Delete bay", "Удалить бокс"), danger = true, onClick = onAskDelete)
                }
                if (moving) {
                    FilterPills(
                        options = zones.filter { it.id != zone.id }.map { PillOption(it.id, "→ ${it.name}") },
                        selection = "",
                    ) { id -> zones.firstOrNull { it.id == id }?.let(onMove) }
                }
            }
        }
        if (confirming) {
            ConfirmBox(L10n.t("Pašalinti „${bay.name}“?", "Delete “${bay.name}”?", "Удалить «${bay.name}»?"), onCancel = onCancelDelete, onConfirm = onDelete)
        }
    }
}

@Composable
private fun RenameRow(value: String, error: StructureError?, onValue: (String) -> Unit, onCancel: () -> Unit, onSave: () -> Unit) {
    Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
        BrandField(label = L10n.t("Pavadinimas", "Name", "Название"), value = value, hint = error?.let { errorText(it) }, onValueChange = onValue)
        Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            PrimaryButton(title = L10n.t("Išsaugoti", "Save", "Сохранить"), modifier = Modifier.weight(1f), onClick = onSave)
            SecondaryButton(title = L10n.t("Atšaukti", "Cancel", "Отмена"), modifier = Modifier.weight(1f), onClick = onCancel)
        }
    }
}

@Composable
private fun ConfirmBox(message: String, onCancel: () -> Unit, onConfirm: () -> Unit) {
    Column(
        Modifier
            .fillMaxWidth()
            .clip(RoundedCornerShape(Metrics.controlRadius))
            .border(1.dp, Brand.colors.accent.copy(alpha = 0.4f), RoundedCornerShape(Metrics.controlRadius))
            .padding(10.dp),
        verticalArrangement = Arrangement.spacedBy(8.dp),
    ) {
        Text(message, fontSize = 13.sp, color = Brand.colors.textPrimary)
        Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            PrimaryButton(title = L10n.t("Pašalinti", "Delete", "Удалить"), modifier = Modifier.weight(1f), onClick = onConfirm)
            SecondaryButton(title = L10n.t("Atšaukti", "Cancel", "Отмена"), modifier = Modifier.weight(1f), onClick = onCancel)
        }
    }
}

@Composable
private fun ActiveChip(active: Boolean, bay: Boolean, onChange: (Boolean) -> Unit) {
    val text = when {
        bay && active -> L10n.t("Aktyvus", "Active", "Активен")
        bay -> L10n.t("Išjungtas", "Inactive", "Отключён")
        active -> L10n.t("Aktyvi", "Active", "Активна")
        else -> L10n.t("Išjungta", "Inactive", "Отключена")
    }
    Text(
        text,
        fontSize = 12.sp,
        fontWeight = FontWeight.SemiBold,
        color = if (active) Brand.colors.success else Brand.colors.textTertiary,
        modifier = Modifier
            .clip(RoundedCornerShape(Metrics.controlRadius))
            .background(if (active) Brand.colors.success.copy(alpha = 0.15f) else Brand.colors.surfaceElevated)
            .pressable { onChange(!active) }
            .padding(horizontal = 12.dp, vertical = 9.dp),
    )
}

@Composable
private fun Chip(text: String, onClick: () -> Unit) {
    Text(
        text,
        fontSize = 12.sp,
        fontWeight = FontWeight.SemiBold,
        color = Brand.colors.textSecondary,
        modifier = Modifier
            .clip(RoundedCornerShape(Metrics.controlRadius))
            .border(1.dp, Brand.colors.divider, RoundedCornerShape(Metrics.controlRadius))
            .pressable(onClick = onClick)
            .padding(horizontal = 12.dp, vertical = 9.dp),
    )
}

@Composable
private fun SmallIcon(icon: ImageVector, label: String, enabled: Boolean = true, danger: Boolean = false, onClick: () -> Unit) {
    Box(
        Modifier
            .size(38.dp)
            .clip(RoundedCornerShape(Metrics.controlRadius))
            .border(1.dp, Brand.colors.divider, RoundedCornerShape(Metrics.controlRadius))
            .pressable { if (enabled) onClick() },
        contentAlignment = Alignment.Center,
    ) {
        Icon(
            icon,
            contentDescription = label,
            tint = when {
                !enabled -> Brand.colors.textTertiary.copy(alpha = 0.4f)
                danger -> Brand.colors.accent
                else -> Brand.colors.textSecondary
            },
            modifier = Modifier.size(18.dp),
        )
    }
}
