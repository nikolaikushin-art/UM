package com.rork.uniquedetailingopsandroid.ui.components

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.rork.uniquedetailingopsandroid.data.BayOption
import com.rork.uniquedetailingopsandroid.data.L10n
import com.rork.uniquedetailingopsandroid.ui.theme.Brand

/**
 * Zona → Boksas picker: the zone first, then a bay of that zone only. Picking a
 * zone selects its first bay, so a bay of another zone can never stay chosen.
 * Options come from Studio → Zones and bays.
 */
@Composable
fun ZoneBayPicker(options: List<BayOption>, selection: String, showZone: Boolean = true, onSelect: (String) -> Unit) {
    val zones = options.map { it.zoneId to it.zoneName }.distinct()
    val current = options.firstOrNull { it.id == selection }
    val zoneID = current?.zoneId ?: zones.firstOrNull()?.first ?: ""
    Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
        if (showZone) {
            PickerLabel(L10n.t("Zona", "Zone", "Зона"))
            FilterPills(
                options = zones.map { (id, name) -> PillOption(id, name.ifEmpty { L10n.t("Be zonos", "No zone", "Без зоны") }) },
                selection = zoneID,
            ) { picked -> options.firstOrNull { it.zoneId == picked }?.let { onSelect(it.id) } }
        }
        PickerLabel(L10n.t("Boksas", "Bay", "Бокс"))
        FilterPills(
            options = options.filter { it.zoneId == zoneID }.map {
                PillOption(it.id, if (it.bookable) it.bayName else "${it.bayName} (${L10n.t("išjungtas", "inactive", "отключён")})")
            },
            selection = selection,
        ) { onSelect(it) }
    }
}

@Composable
private fun PickerLabel(text: String) {
    Text(text = text.uppercase(), fontSize = 11.sp, fontWeight = FontWeight.SemiBold, color = Brand.colors.textTertiary)
}
