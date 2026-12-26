package com.rork.uniquedetailingopsandroid.ui.components

import android.content.Intent
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Edit
import androidx.compose.material.icons.filled.Share
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.OutlinedTextFieldDefaults
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateMapOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.rork.uniquedetailingopsandroid.data.AppStore
import com.rork.uniquedetailingopsandroid.data.Fmt
import com.rork.uniquedetailingopsandroid.data.L10n
import com.rork.uniquedetailingopsandroid.data.OwnerPulse
import com.rork.uniquedetailingopsandroid.data.Payroll
import com.rork.uniquedetailingopsandroid.data.PublicLinks
import com.rork.uniquedetailingopsandroid.data.StaffRole
import com.rork.uniquedetailingopsandroid.data.StudioState
import com.rork.uniquedetailingopsandroid.ui.theme.Brand
import kotlinx.coroutines.launch
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale

/** Reports → the owner's pulse. Same content as web OwnerPulse and iOS OwnerPulseCard. */
@Composable
fun OwnerPulseCard(state: StudioState) {
    val pulse = remember(state.jobs, state.now) { OwnerPulse.of(state.jobs, state.now) }
    val peak = maxOf(pulse.trend.maxOrNull() ?: 1, 1)
    val topMaster = maxOf(pulse.masters.firstOrNull()?.revenue ?: 1, 1)
    BrandCard {
        Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
            SectionHeader(L10n.t("Savininko pulsas", "Owner's pulse", "Пульс владельца"))
            Text(
                L10n.t(
                    "Atiduotų užsakymų suma (po nuolaidų). % — palyginimas su tuo pačiu ankstesnio periodo laiku.",
                    "Value of handed-over orders (after discounts). % — against the same stretch of the previous period.",
                    "Сумма выданных заказов (после скидок). % — сравнение с тем же отрезком прошлого периода.",
                ),
                fontSize = 12.sp,
                color = Brand.colors.textSecondary,
            )
            Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                PulseFigure(L10n.t("Šiandien", "Today", "Сегодня"), pulse.today, Modifier.weight(1f))
                PulseFigure(L10n.t("Ši savaitė", "This week", "Эта неделя"), pulse.week, Modifier.weight(1f))
                PulseFigure(L10n.t("Šis mėnuo", "This month", "Этот месяц"), pulse.month, Modifier.weight(1f))
            }
            Row(horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                StatBlock(L10n.t("Vidutinis čekis", "Average check", "Средний чек"), Fmt.money(pulse.averageCheck), Modifier.weight(1f))
                StatBlock(L10n.t("Grįžtantys", "Returning", "Постоянные"), "${Math.round(pulse.returning * 100)}%", Modifier.weight(1f))
                StatBlock(L10n.t("Užsakyta", "Booked", "Записано"), Fmt.money(pulse.pipeline), Modifier.weight(1f))
            }
            Text(L10n.t("Pajamos per 30 dienų", "Revenue, last 30 days", "Выручка за 30 дней"), fontSize = 12.sp, fontWeight = FontWeight.SemiBold, color = Brand.colors.textSecondary)
            Row(
                Modifier
                    .fillMaxWidth()
                    .height(84.dp)
                    .semantics { contentDescription = L10n.t("Pajamų grafikas", "Revenue chart", "График выручки") },
                horizontalArrangement = Arrangement.spacedBy(3.dp),
                verticalAlignment = Alignment.Bottom,
            ) {
                pulse.trend.forEachIndexed { index, value ->
                    val color = when {
                        index == pulse.trend.lastIndex -> Brand.colors.accent
                        value > 0 -> Brand.colors.textSecondary.copy(alpha = 0.5f)
                        else -> Brand.colors.surfaceElevated
                    }
                    Box(
                        Modifier
                            .weight(1f)
                            .height((value.toFloat() / peak * 84f).coerceAtLeast(4f).dp)
                            .clip(RoundedCornerShape(2.dp))
                            .background(color),
                    )
                }
            }
            if (pulse.masters.isNotEmpty()) {
                Text(L10n.t("Meistrai šį mėnesį", "Masters this month", "Мастера в этом месяце"), fontSize = 12.sp, fontWeight = FontWeight.SemiBold, color = Brand.colors.textSecondary)
                pulse.masters.take(6).forEach { master ->
                    Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                        Text(master.name, Modifier.width(96.dp), fontSize = 13.sp, fontWeight = FontWeight.SemiBold, color = Brand.colors.textPrimary, maxLines = 1, overflow = TextOverflow.Ellipsis)
                        Box(Modifier.weight(1f).height(8.dp).clip(RoundedCornerShape(4.dp)).background(Brand.colors.surfaceElevated)) {
                            Box(Modifier.fillMaxWidth(master.revenue.toFloat() / topMaster).height(8.dp).clip(RoundedCornerShape(4.dp)).background(Brand.colors.accent))
                        }
                        Text(Fmt.money(master.revenue), fontSize = 13.sp, color = Brand.colors.textPrimary, maxLines = 1)
                    }
                }
            }
        }
    }
}

@Composable
private fun PulseFigure(label: String, figure: OwnerPulse.Figure, modifier: Modifier) {
    Column(
        modifier
            .clip(RoundedCornerShape(12.dp))
            .background(Brand.colors.surfaceElevated)
            .padding(10.dp),
        verticalArrangement = Arrangement.spacedBy(3.dp),
    ) {
        Text(label, fontSize = 12.sp, color = Brand.colors.textSecondary, maxLines = 1, overflow = TextOverflow.Ellipsis)
        Text(Fmt.money(figure.revenue), fontSize = 17.sp, fontWeight = FontWeight.Bold, color = Brand.colors.textPrimary, maxLines = 1, overflow = TextOverflow.Ellipsis)
        val change = figure.change
        if (change != null) {
            Text(
                "${if (change >= 0) "↑ +" else "↓ "}$change%",
                fontSize = 12.sp,
                fontWeight = FontWeight.SemiBold,
                color = if (change >= 0) Brand.colors.success else Brand.colors.accent,
            )
        } else {
            Text(L10n.t("${figure.orders} užs.", "${figure.orders} orders", "${figure.orders} зак."), fontSize = 12.sp, color = Brand.colors.textSecondary)
        }
    }
}

/**
 * Reports → pay for the month: commission on handed-over orders + fixed pay,
 * hours from shifts. Manager only; rates are kept on the server.
 */
@Composable
fun PayrollCard(store: AppStore, state: StudioState) {
    if (state.account?.role != StaffRole.MANAGER || !store.publicLinks.available) return
    val links = store.publicLinks
    val scope = rememberCoroutineScope()
    val context = LocalContext.current
    var rates by remember { mutableStateOf<Map<String, Payroll.Rate>?>(null) }
    var offset by remember { mutableStateOf(0) }
    var editing by remember { mutableStateOf(false) }
    var error by remember { mutableStateOf<String?>(null) }
    var busy by remember { mutableStateOf(false) }
    val percentDraft = remember { mutableStateMapOf<String, String>() }
    val baseDraft = remember { mutableStateMapOf<String, String>() }
    val people = state.staff.filter { it.isActive }

    LaunchedEffect(Unit) {
        try { rates = links.payrollRates() } catch (failure: PublicLinks.Failure) { error = failure.text }
    }
    val result = rates?.let { Payroll.of(state.jobs, state.staff, state.shifts, it, offset, state.now) }

    BrandCard {
        Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
            SectionHeader(L10n.t("Atlyginimai", "Pay", "Зарплаты"), result?.let { monthName(it.from) })
            Segmented(
                options = listOf(
                    PillOption(0, L10n.t("Šis mėnuo", "This month", "Этот месяц")),
                    PillOption(-1, L10n.t("Praėjęs mėnuo", "Last month", "Прошлый месяц")),
                ),
                selection = offset,
            ) { offset = it }
            error?.let { InlineErrorBanner(it) }

            if (editing) {
                Text(
                    L10n.t(
                        "Procentas — nuo meistrui priskirtų atiduotų užsakymų sumos (po nuolaidos). Bazė — fiksuota mėnesio suma.",
                        "Percent — of the handed-over orders assigned to the person (after discount). Fixed — a monthly amount.",
                        "Процент — от суммы выданных заказов, назначенных сотруднику (после скидки). Оклад — фиксированная сумма в месяц.",
                    ),
                    fontSize = 12.sp,
                    color = Brand.colors.textSecondary,
                )
                people.forEach { person ->
                    // Name above, the two fields side by side: readable on the narrowest phone.
                    Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
                        Text(person.fullName, fontSize = 14.sp, fontWeight = FontWeight.SemiBold, color = Brand.colors.textPrimary, maxLines = 1, overflow = TextOverflow.Ellipsis)
                        Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                            RateField(percentDraft[person.id] ?: "", "%", Modifier.weight(1f)) { percentDraft[person.id] = it.take(6) }
                            RateField(baseDraft[person.id] ?: "", "€", Modifier.weight(1f)) { baseDraft[person.id] = it.take(9) }
                        }
                    }
                }
                Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    SecondaryButton(L10n.t("Atšaukti", "Cancel", "Отмена"), Modifier.weight(1f)) { editing = false; error = null }
                    PrimaryButton(
                        if (busy) L10n.t("Saugoma…", "Saving…", "Сохраняем…") else L10n.t("Išsaugoti", "Save", "Сохранить"),
                        Modifier.weight(1f),
                        enabled = !busy,
                    ) {
                        val next = mutableMapOf<String, Payroll.Rate>()
                        var problem: String? = null
                        for (person in people) {
                            val p = (percentDraft[person.id] ?: "").trim().replace(',', '.')
                            val b = (baseDraft[person.id] ?: "").trim().replace(',', '.')
                            val percent = if (p.isEmpty()) 0.0 else p.toDoubleOrNull()
                            val base = if (b.isEmpty()) 0 else b.toDoubleOrNull()?.let { Math.round(it * 100).toInt() }
                            if (percent == null || percent < 0 || percent > 100) { problem = L10n.t("Procentas turi būti nuo 0 iki 100.", "The percent must be 0–100.", "Процент должен быть от 0 до 100."); break }
                            if (base == null || base < 0) { problem = L10n.t("Bazinė suma negali būti neigiama.", "Fixed pay can't be negative.", "Оклад не может быть отрицательным."); break }
                            if (percent > 0 || base > 0) next[person.id.lowercase()] = Payroll.Rate(percent, base)
                        }
                        if (problem != null) {
                            error = problem
                        } else {
                            scope.launch {
                                busy = true; error = null
                                try { rates = links.savePayrollRates(next); editing = false } catch (failure: PublicLinks.Failure) { error = failure.text }
                                busy = false
                            }
                        }
                    }
                }
            } else if (result != null) {
                if (result.rows.isEmpty()) {
                    Text(
                        L10n.t("Šį mėnesį dar nėra atiduotų užsakymų. Nustatykite procentus — atlyginimai bus skaičiuojami automatiškai.", "No handed-over orders this month yet. Set the rates and pay is worked out automatically.", "В этом месяце ещё нет выданных заказов. Задайте ставки — зарплата посчитается автоматически."),
                        fontSize = 13.sp,
                        color = Brand.colors.textSecondary,
                    )
                } else {
                    Column {
                        result.rows.forEach { row ->
                            Row(Modifier.padding(vertical = 9.dp), verticalAlignment = Alignment.CenterVertically) {
                                Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                                    Text(row.name, fontSize = 14.sp, fontWeight = FontWeight.SemiBold, color = Brand.colors.textPrimary, maxLines = 1, overflow = TextOverflow.Ellipsis)
                                    Text(details(row), fontSize = 12.sp, color = Brand.colors.textSecondary, maxLines = 2, overflow = TextOverflow.Ellipsis)
                                }
                                Column(horizontalAlignment = Alignment.End, verticalArrangement = Arrangement.spacedBy(2.dp)) {
                                    Text(Fmt.money(row.total), fontSize = 15.sp, fontWeight = FontWeight.Bold, color = Brand.colors.textPrimary, maxLines = 1)
                                    Text(Fmt.money(row.revenue), fontSize = 12.sp, color = Brand.colors.textSecondary, maxLines = 1)
                                }
                            }
                            HorizontalDivider(color = Brand.colors.divider)
                        }
                        Row(Modifier.padding(top = 10.dp), verticalAlignment = Alignment.CenterVertically) {
                            Text(L10n.t("Iš viso", "Total", "Итого"), Modifier.weight(1f), fontSize = 14.sp, fontWeight = FontWeight.SemiBold, color = Brand.colors.textPrimary)
                            Text(Fmt.money(result.totalPay), fontSize = 16.sp, fontWeight = FontWeight.Bold, color = Brand.colors.accent)
                        }
                    }
                }
                Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    SecondaryButton(L10n.t("Tarifai", "Rates", "Ставки"), Modifier.weight(1f), icon = Icons.Filled.Edit) {
                        percentDraft.clear(); baseDraft.clear()
                        for (person in people) {
                            val rate = rates?.get(person.id.lowercase())
                            percentDraft[person.id] = rate?.percent?.takeIf { it > 0 }?.let { Payroll.number(it) } ?: ""
                            baseDraft[person.id] = rate?.base?.takeIf { it > 0 }?.let { Payroll.number(it / 100.0) } ?: ""
                        }
                        error = null
                        editing = true
                    }
                    SecondaryButton("CSV", Modifier.weight(1f), icon = Icons.Filled.Share, enabled = result.rows.isNotEmpty()) {
                        // Leaves the app only through the system share sheet.
                        val intent = Intent(Intent.ACTION_SEND).apply {
                            type = "text/csv"
                            putExtra(Intent.EXTRA_TITLE, "atlyginimai-${SimpleDateFormat("yyyy-MM", Locale.US).format(Date(result.from))}.csv")
                            putExtra(Intent.EXTRA_TEXT, result.csv())
                        }
                        context.startActivity(Intent.createChooser(intent, L10n.t("Atlyginimai", "Pay", "Зарплаты")))
                    }
                }
            } else if (error == null) {
                Text("…", color = Brand.colors.textSecondary)
            }
        }
    }
}

@Composable
private fun RateField(value: String, suffix: String, modifier: Modifier, onChange: (String) -> Unit) {
    OutlinedTextField(
        value = value,
        onValueChange = onChange,
        modifier = modifier,
        singleLine = true,
        placeholder = { Text("0", Modifier.fillMaxWidth(), textAlign = TextAlign.End, color = Brand.colors.textTertiary) },
        suffix = { Text(suffix, color = Brand.colors.textTertiary) },
        textStyle = androidx.compose.ui.text.TextStyle(fontSize = 15.sp, textAlign = TextAlign.End, color = Brand.colors.textPrimary),
        keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Decimal),
        shape = RoundedCornerShape(10.dp),
        colors = OutlinedTextFieldDefaults.colors(
            focusedBorderColor = Brand.colors.accent,
            unfocusedBorderColor = Brand.colors.divider,
            focusedContainerColor = Brand.colors.surfaceElevated,
            unfocusedContainerColor = Brand.colors.surfaceElevated,
            cursorColor = Brand.colors.accent,
        ),
    )
}

private fun details(row: Payroll.Row): String = buildList {
    add(L10n.t("${row.orders} užs.", "${row.orders} orders", "${row.orders} зак."))
    if (row.percent > 0) add("${Payroll.number(row.percent)}%")
    if (row.base > 0) add("${L10n.t("bazė", "fixed", "оклад")} ${Fmt.money(row.base)}")
    if (row.hours > 0) add(L10n.t("${Payroll.number(row.hours)} val.", "${Payroll.number(row.hours)} h", "${Payroll.number(row.hours)} ч"))
    if (row.staffId == null) add(L10n.t("ne komandos narys", "not on the team", "не в команде"))
}.joinToString(" · ")

private fun monthName(at: Long): String {
    val lt = listOf("sausis", "vasaris", "kovas", "balandis", "gegužė", "birželis", "liepa", "rugpjūtis", "rugsėjis", "spalis", "lapkritis", "gruodis")
    val calendar = java.util.Calendar.getInstance().apply { timeInMillis = at }
    return when (L10n.t("lt", "en", "ru")) {
        "lt" -> "${calendar.get(java.util.Calendar.YEAR)} m. ${lt[calendar.get(java.util.Calendar.MONTH)]}"
        "ru" -> SimpleDateFormat("LLLL yyyy", Locale.forLanguageTag("ru")).format(Date(at))
        else -> SimpleDateFormat("MMMM yyyy", Locale.UK).format(Date(at))
    }
}
